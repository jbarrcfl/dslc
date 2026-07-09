#!/usr/bin/env bash
# Generate downstream-task QA battery from the NL control answers (ground truth).
set -euo pipefail
SCRATCH="$(dirname "$0")"
OUTDIR="$SCRATCH/qa_battery"
mkdir -p "$OUTDIR"

for t in 1 2 3 4 5; do
  SRC="$SCRATCH/dynamic_dsl_control/turn_0${t}.txt"
  OUT="$OUTDIR/turn_0${t}_questions.json"
  PROMPT="$(cat <<QEOF
From the technical document below, write 8 factual questions that test whether a reader absorbed its substantive content. Each question must be answerable SOLELY from the document. Cover mechanisms, numbers, tradeoffs, and caveats — not trivia about phrasing. For each, give the reference answer (1-2 sentences, from the document).

Output ONLY JSON: {"questions":[{"q":"...","ref_answer":"..."}]}

DOCUMENT:
$(cat "$SRC")
QEOF
)"
  echo "[$(date +%H:%M:%S)] generating QA for turn $t" >&2
  agy --model "Claude Opus 4.6 (Thinking)" --print-timeout 6m --print "$PROMPT" > "$OUT" 2>/dev/null
done
echo "DONE qa-gen" >&2
