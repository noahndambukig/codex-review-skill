#!/usr/bin/env bash
# Runs Codex over an implementation plan and writes numbered findings to
# ./.review/<plan-stem>/ in the CURRENT working directory. Each plan file gets
# its own history folder, so two plans in the same repo never share rounds or
# ledger. The script itself lives in ~/.claude/skills/codex-review/.
#
# Usage: run-codex.sh [path-to-plan]   (defaults to PLAN.md)
set -euo pipefail

PLAN="${1:-PLAN.md}"

if [[ ! -f "$PLAN" ]]; then
  echo "ERROR: plan file not found: $PLAN (cwd: $PWD)" >&2
  exit 1
fi

if ! command -v codex >/dev/null 2>&1; then
  echo "ERROR: codex not on PATH" >&2
  exit 1
fi

# Folder identity derives 1:1 from the plan filename stem. PLAN.md -> .review/PLAN/,
# PLAN-2.md -> .review/PLAN-2/. Distinct plans -> distinct files -> distinct folders.
STEM="$(basename "$PLAN")"
STEM="${STEM%.*}"
OUTDIR=".review/$STEM"
LEDGER="$OUTDIR/ledger.md"

mkdir -p "$OUTDIR"

# Next round number: round-1.md, round-2.md, ...
N=1
while [[ -e "$OUTDIR/round-$N.md" ]]; do N=$((N + 1)); done
OUT="$OUTDIR/round-$N.md"
LOG="$OUTDIR/round-$N.log"

read -r -d '' PROMPT <<'EOF' || true
You are reviewing an IMPLEMENTATION PLAN written by another engineer. You are not
reviewing code, and you are not writing any. Read the plan (provided on stdin)
and inspect the surrounding repository for the context needed to judge it.

The stdin may contain a "## PRIOR REVIEW HISTORY" section after the plan. It
records findings from earlier review rounds and what the author did with each
(APPLIED or REJECTED, with their reasoning). This plan has already converged
through those rounds. Treat that history as follows:
  - Do NOT re-raise a REJECTED finding unless you have concrete new evidence the
    author's reasoning is wrong. If so, state precisely why the reasoning fails
    now — do not merely restate the original point.
  - Do NOT re-raise an APPLIED finding that the current plan already addresses.
  - Prioritize issues INTRODUCED by the latest revisions over the plan as a whole.
  - Convergence is a valid, expected outcome. If nothing new is actionable,
    return nothing.

Flag only actionable problems:
  - assumptions about the codebase that are factually wrong
  - missing steps, or steps in an order that cannot work
  - unhandled failure modes and missing rollback paths
  - scope the plan silently expands or silently drops
  - risks the plan does not acknowledge

Ignore style, naming, wording, and anything cosmetic. If the plan is sound, say
so and return nothing else.

OUTPUT FORMAT — follow exactly:
A numbered markdown list, one finding per number, ordered most to least severe.
Each item is a bold short title, then one or two sentences of explanation.
No preamble. No summary. No closing remarks. Nothing before the "1." and
nothing after the last item. Assign each item a severity label from the following:
- Blocker: the plan cannot succeed as written, or will cause serious problems if it does.
- High: the plan has a significant flaw that should be addressed before proceeding.
- Medium: the plan has a flaw that should be addressed before proceeding.
- Low: the plan has a minor flaw that could be addressed before proceeding.

Example:
1. High. **LODF matrix assumed precomputed** — the plan reads `lodf.npy` at step 3,
   but nothing in the repo generates it outside the nightly job.
2. **No rollback if migration halts** — step 5 drops the old table before
   verifying the new one.
EOF

# Build stdin: the plan, followed by prior rounds + ledger from THIS plan's
# folder only. A fresh plan (no prior rounds) sends just the plan.
STDIN="$OUTDIR/.stdin-$N.md"
{
  cat "$PLAN"
  shopt -s nullglob
  PRIOR=("$OUTDIR"/round-*.md)
  if [[ -f "$LEDGER" || ${#PRIOR[@]} -gt 0 ]]; then
    echo
    echo "## PRIOR REVIEW HISTORY"
    if [[ -f "$LEDGER" ]]; then
      echo
      echo "### Ledger (dispositions)"
      echo
      cat "$LEDGER"
    fi
    for f in "${PRIOR[@]}"; do
      echo
      echo "### ${f##*/}"
      echo
      cat "$f"
    done
  fi
} > "$STDIN"

echo "Reviewing $PLAN in $PWD -> $OUT" >&2

codex exec \
  --sandbox read-only \
  --ephemeral \
  "$PROMPT" \
  < "$STDIN" \
  > "$OUT" \
  2> "$LOG"

rm -f "$STDIN"

echo "$OUT"
