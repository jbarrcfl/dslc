#!/usr/bin/env bash
# Dynamic DSL v2 — completeness-preserving mandate
# Changes vs v1: zero-content-loss invariant added; token-negative symbols dropped
# (∴ ∵ ↔ ∃ ∀ ∑: — proved net-negative in dynamic_lexicon_savings.lean);
# ≥ ≤ → retained (token-neutral or positive).
set -euo pipefail

OUTDIR="$(dirname "$0")/dynamic_dsl_v2_results"
mkdir -p "$OUTDIR"

MODEL="Claude Sonnet 4.6 (Thinking)"

SEED='COMPRESSION PROTOCOL v2 — active for this entire session:

PRIME INVARIANT — ZERO CONTENT LOSS: every technical claim, mechanism,
tradeoff, caveat, and example you would include in a full prose answer MUST
appear in your compressed answer. Compression applies to WORDING ONLY, never
to content. Before finishing each response, self-check: "would an expert
reviewer comparing this to my best full-prose answer find a missing claim or
a dropped mechanism?" If yes, add it back.

1. COIN: when you use a multi-word term for the second time, compress it:
   write `full term [=ABBREV]` once, then just ABBREV afterwards (this and
   all future turns). Only coin terms you will use ≥3 times; only coin when
   the abbreviation is genuinely shorter than the term.

2. SYMBOLS: ≥ ≤ → are allowed. Do NOT use ∴ ∵ ↔ ∃ ∀ or ∑: — write the words.

3. FILLER BAN: never write "let me", "I will", "certainly", "it is worth
   noting", "as you can see", "in order to" (use "to"). No preamble, no
   throat-clearing, no restating the question.

4. WORDING ECONOMY: shortest phrasing that carries the full content. Cut
   redundant framing sentences, not claims, mechanisms, numbers, or examples.

5. END MARKER: close every response with exactly one line:
   ∇lex {total_abbreviations_coined} [{new_this_turn}]

Respond inline. Do not create files.

'

declare -a TURNS=(
  "Explain the CAP theorem and its implications for distributed databases."
  "How does the Raft consensus algorithm achieve fault tolerance in a distributed system, and what role does leader election play?"
  "What are the key tradeoffs between distributed transactions with strong consistency versus eventual consistency with conflict resolution?"
  "How do network partitions interact with leader election and replication in a cluster, and when should you prefer availability over consistency?"
  "Design a distributed key-value store that handles CAP tradeoffs, consensus failures, and replication lag. Describe the fault-tolerance guarantees."
)

RESULTS="$OUTDIR/results.tsv"
echo -e "turn\tchars\tlex_size" > "$RESULTS"

for i in "${!TURNS[@]}"; do
  turn=$((i+1))
  outfile="$OUTDIR/turn_$(printf '%02d' $turn).txt"

  if [[ $turn -eq 1 ]]; then
    echo "[$(date +%H:%M:%S)] Turn $turn (seed + prompt)..." >&2
    agy --model "$MODEL" --print-timeout 6m --print "${SEED}${TURNS[$i]}" > "$outfile" 2>/dev/null
  else
    echo "[$(date +%H:%M:%S)] Turn $turn (continue)..." >&2
    agy --model "$MODEL" --continue --print-timeout 6m --print "${TURNS[$i]}" > "$outfile" 2>/dev/null
  fi

  chars=$(wc -c < "$outfile" | tr -d ' ')
  lex=$(grep -oE '∇lex [0-9]+' "$outfile" | grep -oE '[0-9]+' | tail -1 || echo 0)
  echo -e "${turn}\t${chars}\t${lex}" >> "$RESULTS"
  echo "  → ${chars} chars | lex ${lex}" >&2
done
echo "DONE v2 generation" >&2
