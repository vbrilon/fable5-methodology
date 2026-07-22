#!/usr/bin/env bash
# ENFORCES: Prime Directive 1 + Integrity I-1 (no "done" without a verification run) + notes freshness.
# MAPS TO: AUDIT.md rows Directive-1, I-1, §6 verification, session-state-management. See MEMORY.md 2026-07-06.
# TEST: log an 'edit' of a .py (path UNDER this checkout, NOT inside .claude/worktrees/) after the
# TEST: last 'verify' → echo '{}' | bash delivery-gate.sh (expect block JSON). A .md/.json-only edit,
# TEST: OR a .py edit inside a sibling worktree, must NOT block.
#
# Stop hook: block finishing when a CODE file was edited this session but no test/build/lint ran
# SINCE that edit (per evidence.log) — scoped to THIS checkout's own edits, since the log is shared
# across sibling git worktrees — or WORKING_NOTES.md is missing. Docs/config-only turns
# (.md/.json/.yaml/.toml/.txt/…) are NOT gated — their verification is validity + review, not a
# build. Exit via {"decision":"block"} (verified Stop behavior). Fail-safe: no log / any error →
# allow. Loop guard: honors stop_hook_active so it can never block indefinitely.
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

# Tab-separated log: ts \t kind \t tool \t target \t out.
# Gate only on CODE edits — files with a real build/test story. Docs/config (.md/.json/.yaml/
# .toml/.txt/…) are excluded so documentation- and config-only turns are not forced to run a
# build that does not exist for them; their correct verification is validity + review.
#
# SCOPE the edit scan to THIS session's own checkout. The evidence log is project-global: a
# concurrent agent in a sibling git worktree (<root>/.claude/worktrees/<name>/) appends its edits
# to the SAME log, so a session-blind scan blocks THIS Stop for a NEIGHBOR's un-verified code edit
# (observed 2026-07-22: a read-only main-checkout Stop blocked by a worktree session's .py edits).
# root = the firing session's working tree, from $PWD — per-session even when CLAUDE_PROJECT_DIR is
# the shared main checkout. Count only code edits UNDER root and NOT inside a nested worktree below
# it. NOTE: verify rows are Bash commands with no path, so the verify scan stays global — a
# neighbor's verify can still (harmlessly) satisfy this gate; only a per-session id in the log
# (writer-side change) would close that. Fail-open: git failure → fall back to the project ($proj).
root="$(git -C "$PWD" rev-parse --show-toplevel 2>/dev/null || printf '%s' "$proj")"
last_verify="$(awk -F'\t' '$2=="verify"{n=NR} END{print n+0}' "$log" 2>/dev/null || echo 0)"
last_code_edit="$(ROOT="$root" awk -F'\t' '
  BEGIN{ base=ENVIRON["ROOT"] "/"; wt=ENVIRON["ROOT"] "/.claude/worktrees/" }
  $2=="edit" && index($4,base)==1 && index($4,wt)!=1 &&
  tolower($4) ~ /\.(py|pyi|ts|tsx|js|jsx|mjs|cjs|rs|go|java|kt|kts|scala|rb|php|swift|c|cc|cpp|cxx|h|hpp|hh|sh|bash|zsh|sql)([^a-z0-9]|$)/ {n=NR}
  END{print n+0}' "$log" 2>/dev/null || echo 0)"

# No CODE edits recorded → docs/config-only or read-only turn; nothing to gate. Allow.
[ "$last_code_edit" -eq 0 ] && exit 0

reason=""

# 1. Code edited but no verification ran AFTER the last code edit.
if [ "$last_verify" -lt "$last_code_edit" ]; then
  reason="Source code was edited but no test/build/lint has run since the last edit. "
  reason="${reason}Run the verification (tests + build) and confirm the result before declaring done "
  reason="${reason}(Prime Directive 1 / Integrity I-1). If you truly cannot run it, say so explicitly and hand over the command."
fi

# 2. WORKING_NOTES.md missing (session-state-management) — only reached when code was edited.
if [ -z "$reason" ] && [ ! -f "$notes" ]; then
  reason="Code was edited this session but WORKING_NOTES.md does not exist. Record task, status, and next action before stopping (session-state-management)."
fi

if [ -n "$reason" ]; then
  # Block the Stop (verified: decision:block + reason blocks it; loop guard prevents a trap).
  printf '{"decision":"block","reason":%s}\n' \
    "$(printf '%s' "$reason" | python3 -c 'import json,sys; print(json.dumps(sys.stdin.read()))' 2>/dev/null || printf '"verification required before stopping"')"
  exit 0
fi

exit 0
