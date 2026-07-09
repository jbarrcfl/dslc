#!/usr/bin/env bash
# v3 — two-pass: compress the NL control answers wording-only.
# The content baseline is in-context, so omissions are compression failures,
# not generation variance. This measures the rate at distortion ≈ 0.
set -euo pipefail

SCRATCH="$(dirname "$0")"
OUTDIR="$SCRATCH/dynamic_dsl_v3_results"
mkdir -p "$OUTDIR"

MODEL="Claude Sonnet 4.6 (Thinking)"

PROTOCOL='Rewrite the following technical answer to minimize tokens with ZERO content loss.

HARD INVARIANT: every technical claim, mechanism, tradeoff, caveat, number,
and example in the original MUST appear in the rewrite. Deleting or thinning
content is failure. Only the wording compresses.

Rules:
1. Cut filler, framing sentences, restatements, and rhetorical transitions.
2. When a multi-word term appears ≥3 times, coin an abbreviation: write
   `full term [=AB]` at first use, then AB. Only coin if strictly shorter.
3. Symbols ≥ ≤ → allowed; do not use ∴ ∵ ↔ ∃ ∀ ∑.
4. Keep tables and code blocks (compress their prose labels only).
5. Output ONLY the rewritten answer. No commentary.

ORIGINAL ANSWER:
'

for t in 1 2 3 4 5; do
  IN="$SCRATCH/dynamic_dsl_control/turn_0${t}.txt"
  OUT="$OUTDIR/turn_0${t}.txt"
  echo "[$(date +%H:%M:%S)] compressing turn $t..." >&2
  agy --model "$MODEL" --print-timeout 6m --print "${PROTOCOL}$(cat "$IN")" > "$OUT" 2>/dev/null
  echo "  → $(wc -c < "$OUT" | tr -d ' ') chars (orig $(wc -c < "$IN" | tr -d ' '))" >&2
done
echo "DONE v3" >&2
