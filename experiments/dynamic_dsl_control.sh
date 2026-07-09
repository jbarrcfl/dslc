#!/usr/bin/env bash
# Control session: same 5 prompts, no DSL, plain NL with --continue
set -euo pipefail

OUTDIR="$(dirname "$0")/dynamic_dsl_control"
mkdir -p "$OUTDIR"

MODEL="Claude Sonnet 4.6 (Thinking)"

INLINE_RULE='IMPORTANT: respond fully inline. Do not create files or write artifacts. Put all content in your reply.

'

declare -a TURNS=(
  "Explain the CAP theorem and its implications for distributed databases."
  "How does the Raft consensus algorithm achieve fault tolerance in a distributed system, and what role does leader election play?"
  "What are the key tradeoffs between distributed transactions with strong consistency versus eventual consistency with conflict resolution?"
  "How do network partitions interact with leader election and replication in a cluster, and when should you prefer availability over consistency?"
  "Design a distributed key-value store that handles CAP tradeoffs, consensus failures, and replication lag. Describe the fault-tolerance guarantees."
)

RESULTS="$(dirname "$0")/dynamic_dsl_control/results.tsv"
echo -e "turn\tchars" > "$RESULTS"

echo "=== NL Control Session ==="
echo "Model: $MODEL"
echo ""

for i in "${!TURNS[@]}"; do
  turn=$((i+1))
  outfile="$OUTDIR/turn_$(printf '%02d' $turn).txt"

  if [[ $turn -eq 1 ]]; then
    echo "[$(date +%H:%M:%S)] Turn $turn..."
    agy --model "$MODEL" --print-timeout 5m --print "${INLINE_RULE}${TURNS[$i]}" > "$outfile" 2>/dev/null
  else
    echo "[$(date +%H:%M:%S)] Turn $turn (continue)..."
    agy --model "$MODEL" --continue --print-timeout 5m --print "${TURNS[$i]}" > "$outfile" 2>/dev/null
  fi

  chars=$(wc -c < "$outfile" | tr -d ' ')
  echo -e "${turn}\t${chars}" >> "$RESULTS"
  echo "  → ${chars} chars"
done

echo ""
echo "Results: $RESULTS"
