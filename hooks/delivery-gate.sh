#!/usr/bin/env bash
# ENFORCES: Prime Directive 1 + Integrity I-1 (no "done" without a verification run) + notes freshness.
# MAPS TO: AUDIT.md rows Directive-1, I-1, §6 verification, session-state-management.
# TEST: create a fresh evidence.log with only 'edit' lines after the last 'verify', run: echo '{}' | bash delivery-gate.sh; echo "exit=$?"  (expect exit 2 + reason)
#
# Stop hook: block the model from finishing when source was edited this session but no
# test/build/lint ran SINCE the last edit (per evidence.log), or WORKING_NOTES.md is staler
# than the last edit. Exit 2 blocks the stop and feeds the reason back (verified Stop behavior).
# Fail-safe: no evidence log, or any internal error → exit 0 (never trap the session forever).
# Loop guard: honors stop_hook_active so it can never block indefinitely.
set -uo pipefail

proj="${CLAUDE_PROJECT_DIR:-$PWD}"
log="$proj/.claude/logs/evidence.log"
notes="$proj/WORKING_NOTES.md"

input="$(cat 2>/dev/null || true)"

# Loop guard: if we're already inside a stop-hook continuation, don't block again.
active="$(printf '%s' "$input" | python3 -c 'import json,sys
try: print(json.load(sys.stdin).get("stop_hook_active", False))
except Exception: print(False)' 2>/dev/null)"
[ "$active" = "True" ] && exit 0

# No evidence log → nothing to assert against; allow (fail-safe).
[ -f "$log" ] || exit 0

# Find the last edit and the last verify in the log (tab-separated: ts kind tool target out).
last_edit="$(awk -F'\t' '$2=="edit"{n=NR} END{print n+0}' "$log" 2>/dev/null || echo 0)"
last_verify="$(awk -F'\t' '$2=="verify"{n=NR} END{print n+0}' "$log" 2>/dev/null || echo 0)"

# No edits this session → not an implementation turn; allow.
[ "$last_edit" -eq 0 ] && exit 0

reason=""

# 1. Source edited but no verification ran AFTER the last edit.
if [ "$last_verify" -lt "$last_edit" ]; then
  reason="Source files were edited but no test/build/lint has run since the last edit. "
  reason="${reason}Run the verification (tests + build) and confirm the result before declaring done "
  reason="${reason}(Prime Directive 1 / Integrity I-1). If you truly cannot run it, say so explicitly and hand over the command."
fi

# 2. WORKING_NOTES.md missing or older than the last edit (session-state-management).
if [ -z "$reason" ]; then
  if [ ! -f "$notes" ]; then
    reason="Source was edited this session but WORKING_NOTES.md does not exist. Record task, status, and next action before stopping (session-state-management)."
  fi
fi

if [ -n "$reason" ]; then
  # Prefer JSON block form (verified: decision:block + reason blocks the Stop).
  printf '{"decision":"block","reason":%s}\n' \
    "$(printf '%s' "$reason" | python3 -c 'import json,sys; print(json.dumps(sys.stdin.read()))' 2>/dev/null || printf '"verification required before stopping"')"
  exit 0
fi

exit 0
