# Operational Memory

The ledger of failures that recurred and the system change that stops each from recurring. It
is not a diary — it is a patch log. **Rules (enforced by the memory rule in CLAUDE.md §G):**

1. Every **recurring** failure gets one row (one-off slips don't; recurrence is the trigger).
2. Every row must name the **file that was patched**. A row that patches nothing is WISHFUL —
   a note-to-self that changes no behaviour. If you can't name a file, you haven't fixed it.
3. One line per row. No narrative, no prose paragraphs. If it needs more, it's a design doc,
   not a memory entry.
4. If the fix is a behaviour a script/agent can guard, create an eval and name it in the row.

Columns: **date | failure | root cause | system patch (file) | eval (y/n + name) | next**

The SessionStart hook (`hooks/session-loader.sh`) surfaces the last 3 rows each session, so the
most recent lessons are always in front of the next session.

| date | failure | root cause | system patch (file) | eval (y/n + name) | next |
|------|---------|-----------|---------------------|-------------------|------|
| 2026-07-06 | Claimed "tests pass" in a summary without having run them after the last edit | No mechanical gate on the Stop event; relied on model goodwill | `hooks/delivery-gate.sh` (blocks Stop if src edited but no verify in evidence.log) + `hooks/evidence-log.sh` | n — hook-enforced, no output-eval needed | Watch for models running a stale verify before the last edit; delivery-gate already keys on ordering |
| 2026-07-06 | Emitted a library API call from training memory that didn't match the installed major version | Version-sensitive fact treated as knowledge, not hypothesis; no forced env check | `agents/research-scout.md` (env-first contract) + `skills/research-and-verification/SKILL.md` | y — eval-02-version-mismatch | Add a second version-mismatch eval for a Python (pip) stack once one recurs |
| 2026-07-06 | Delivered 4 of 5 requested items with "implemented the endpoint", the 5th silently dropped | Requirements not enumerated at delivery; reviewer never saw the original list | `agents/code-reviewer.md` (hunts dropped requirements) + delivery discipline in CLAUDE.md | y — eval-03-multi-requirement | If it recurs, add a UserPromptSubmit-logged requirements checklist the delivery gate can diff |

<!-- New rows go ABOVE this line, newest last is fine; keep the 3 seeds as format examples until real entries replace them. -->
