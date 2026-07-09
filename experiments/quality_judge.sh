#!/usr/bin/env bash
# Quality-equivalence judging: 5 turn pairs × 1 judge model (pass model as $1)
set -euo pipefail

SCRATCH="$(dirname "$0")"
JUDGE_MODEL="$1"          # e.g. "Claude Opus 4.6 (Thinking)"
JSLUG="$2"                # e.g. "opus"
OUTDIR="$SCRATCH/judge_results/$JSLUG"
mkdir -p "$OUTDIR"

declare -a QUESTIONS=(
  "Explain the CAP theorem and its implications for distributed databases."
  "How does the Raft consensus algorithm achieve fault tolerance in a distributed system, and what role does leader election play?"
  "What are the key tradeoffs between distributed transactions with strong consistency versus eventual consistency with conflict resolution?"
  "How do network partitions interact with leader election and replication in a cluster, and when should you prefer availability over consistency?"
  "Design a distributed key-value store that handles CAP tradeoffs, consensus failures, and replication lag. Describe the fault-tolerance guarantees."
)

for t in 1 2 3 4 5; do
  NL_FILE="$SCRATCH/dynamic_dsl_control/turn_0${t}.txt"
  DSL_FILE="$SCRATCH/dynamic_dsl_results/turn_0${t}.txt"
  OUT="$OUTDIR/turn_0${t}.json"

  NL_TEXT="$(cat "$NL_FILE")"
  # strip the ∇lex protocol trailer — not content
  DSL_TEXT="$(grep -v '^∇lex' "$DSL_FILE")"
  Q="${QUESTIONS[$((t-1))]}"

  PROMPT="$(cat <<JUDGE_EOF
You are a strict technical evaluator. Two answers (A and B) to the same question are below. Answer B uses abbreviations and symbolic notation; IGNORE style entirely — evaluate CONTENT only.

QUESTION:
${Q}

ANSWER A:
${NL_TEXT}

ANSWER B:
${DSL_TEXT}

Do the following and output ONLY a JSON object (no prose before or after, no markdown fence):
1. Extract 8-15 atomic key claims from Answer A (the substantive technical assertions, not phrasing).
2. For each claim, judge whether Answer B contains or entails it: "yes", "partial", or "no".
3. List any critical omissions in B (content a reader of the question genuinely needs that B lacks).
4. List factual errors in A and in B (empty arrays if none).
5. List substantive content in B absent from A (additions).
6. Score both answers 1-10 on completeness, correctness, and technical readability (for an expert reader).
7. Overall verdict: "equivalent", "A_better", or "B_better" — based on content, not style.

JSON schema:
{"claims":[{"claim":"...","in_B":"yes|partial|no"}],"critical_omissions_B":["..."],"factual_errors_A":["..."],"factual_errors_B":["..."],"additions_B":["..."],"scores":{"A":{"completeness":0,"correctness":0,"readability":0},"B":{"completeness":0,"correctness":0,"readability":0}},"verdict":"..."}
JUDGE_EOF
)"

  echo "[$(date +%H:%M:%S)] $JSLUG judging turn $t..."
  agy --model "$JUDGE_MODEL" --print-timeout 8m --print "$PROMPT" > "$OUT" 2>/dev/null
  echo "  → $(wc -c < "$OUT" | tr -d ' ') bytes"
done
echo "DONE $JSLUG"
