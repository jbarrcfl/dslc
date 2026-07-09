#!/usr/bin/env bash
# Dynamic DSL session experiment
# The model coins its own abbreviations as terms repeat across turns.
# Compression ratio should improve monotonically as the lexicon accumulates.

set -euo pipefail

SCRATCHDIR="$(dirname "$0")"
OUTDIR="$SCRATCHDIR/dynamic_dsl_results"
mkdir -p "$OUTDIR"

MODEL="Claude Sonnet 4.6 (Thinking)"

# ── Seed prompt injected at turn 1 ──────────────────────────────────────────
# Teaches the model the self-establishing compression protocol.
SEED='DYNAMIC COMPRESSION PROTOCOL — active for this entire session:

1. COIN: When you use a multi-word term for the second time, compress it:
   write it as `full term [=ABBREV]` on the first compressed occurrence.
   All subsequent uses in this and future turns: just ABBREV.

2. COIN RULE: only coin abbreviations for terms you will use ≥3 times total.
   Single-use terms stay expanded. No premature compression.

3. BASE SYMBOLS (always active):
   ∴ = therefore  |  ∵ = because  |  → = implies  |  ↔ = iff
   ∀ = for all    |  ∃ = there exists  |  ∑: = in summary
   w.r.t. = with respect to  |  e.g. = for example

4. FILLER BAN: never write "let me", "I will", "certainly", "it is worth
   noting", "as you can see", "in order to" (use "to").

5. END MARKER: close every response with exactly one line:
   ∇lex {total_abbreviations_coined_so_far} [{new_this_turn}]
   Example after turn 2 where you coined DC and RF:
   ∇lex 2 [DC=distributed consensus, RF=replication factor]

Respond inline. Do not create files.

'

# ── Topic sequence: distributed systems ─────────────────────────────────────
# Designed so later turns reuse terms coined in earlier ones.
declare -a TURNS=(
  "Explain the CAP theorem and its implications for distributed databases."
  "How does the Raft consensus algorithm achieve fault tolerance in a distributed system, and what role does leader election play?"
  "What are the key tradeoffs between distributed transactions with strong consistency versus eventual consistency with conflict resolution?"
  "How do network partitions interact with leader election and replication in a cluster, and when should you prefer availability over consistency?"
  "Design a distributed key-value store that handles CAP tradeoffs, consensus failures, and replication lag. Describe the fault-tolerance guarantees."
)

# ── Results tracking ─────────────────────────────────────────────────────────
RESULTS="$OUTDIR/results.tsv"
echo -e "turn\tchars\tlex_size\tnew_terms" > "$RESULTS"

echo "=== Dynamic DSL Session Experiment ==="
echo "Model: $MODEL"
echo "Turns: ${#TURNS[@]}"
echo "Topic: distributed systems (high term-reuse domain)"
echo ""

for i in "${!TURNS[@]}"; do
  turn=$((i+1))
  outfile="$OUTDIR/turn_$(printf '%02d' $turn).txt"

  if [[ $turn -eq 1 ]]; then
    # Turn 1: inject seed + first prompt (no --continue yet)
    prompt="${SEED}${TURNS[$i]}"
    echo "[$(date +%H:%M:%S)] Turn $turn (seed + prompt)..."
    agy --model "$MODEL" --print-timeout 5m --print "$prompt" > "$outfile" 2>/dev/null
  else
    # Turns 2+: continue the session with just the new prompt
    echo "[$(date +%H:%M:%S)] Turn $turn (continue)..."
    agy --model "$MODEL" --continue --print-timeout 5m --print "${TURNS[$i]}" > "$outfile" 2>/dev/null
  fi

  chars=$(wc -c < "$outfile" | tr -d ' ')

  # Parse ∇lex marker: "∇lex 5 [DC=..., RF=...]"
  lex_line=$(grep -oE '∇lex [0-9]+ \[.*\]' "$outfile" | tail -1 || echo "∇lex 0 []")
  lex_size=$(echo "$lex_line" | grep -oE '[0-9]+' | head -1 || echo "0")
  new_terms=$(echo "$lex_line" | grep -oE '\[.*\]' | sed 's/^\[//;s/\]$//' || echo "")

  echo -e "${turn}\t${chars}\t${lex_size}\t${new_terms}" >> "$RESULTS"
  echo "  → ${chars} chars | lexicon: ${lex_size} entries | new: ${new_terms:-none}"
done

echo ""
echo "=== SUMMARY ==="
python3 - "$RESULTS" <<'PYEOF'
import sys, csv

rows = []
with open(sys.argv[1]) as f:
    rows = list(csv.DictReader(f, delimiter='\t'))

print(f"  {'Turn':<6} {'Chars':>8} {'Lex':>6}  New terms")
print(f"  {'-'*60}")
for r in rows:
    print(f"  {r['turn']:<6} {r['chars']:>8} {r['lex_size']:>6}  {r['new_terms'] or '—'}")

chars = [int(r['chars']) for r in rows]
lex   = [int(r['lex_size']) for r in rows]

if len(chars) >= 2:
    early = sum(chars[:2]) / 2
    late  = sum(chars[-2:]) / 2
    trend = (1 - late/early) * 100
    print(f"\n  Early avg (T1-2): {early:.0f} chars")
    print(f"  Late avg  (T4-5): {late:.0f} chars")
    print(f"  Length trend:     {trend:+.1f}% (negative = shorter over time)")

print(f"\n  Final lexicon size: {lex[-1]} entries")
PYEOF

echo ""
echo "Raw outputs: $OUTDIR"
echo "To inspect a turn: cat $OUTDIR/turn_NN.txt"
