#!/usr/bin/env bash
# DSL-as-response-language A/B experiment
# Condition A: natural language  |  Condition B: Jacobian lexicon mandate
# Metric: output character count (proxy for tokens; ~4 chars/token for English)

set -euo pipefail

OUTDIR="$(dirname "$0")/dsl_results_v2"
mkdir -p "$OUTDIR"

# Pinned to both conditions: no file creation, full inline answer
INLINE_RULE='IMPORTANT: respond fully inline. Do not create files or write artifacts. Put all content in your reply.

'

DSL_MANDATE='RESPONSE RULES — apply without exception:
Symbols: ∴ (therefore/as a result), ∵ (because), → (implies), ↔ (iff), ≥ ≤ ∀ ∃, w.r.t., e.g., i.e., ∑: (in conclusion/summary)
Abbreviations: inv=invariant, spec=specification, decomp=decomposition, cal=calibration, vuln=vulnerability, EV=expected value
Filler elimination — NEVER write: "let me", "I will", "I need to", "certainly", "of course", "absolutely", "it is worth noting", "as you can see", "I would like to", "going forward", "in order to" (use "to" instead)
Style: maximally dense, no padding, no preamble, no trailing summary unless content requires it.

'

declare -a PROMPTS=(
  "Explain why the sum of interior angles of a triangle is always 180 degrees."
  "What does Big-O notation mean and why does it matter for software engineers?"
  "What are the key tradeoffs between microservices and monolithic architectures?"
  "Compare SQL and NoSQL databases: when should you use each?"
  "Explain the Kelly criterion and how a trader should use it to size positions."
)

MODEL="Gemini 3.5 Flash (Low)"

run_prompt() {
  local label="$1"
  local full_prompt="$2"
  local outfile="$3"
  echo "[$(date +%H:%M:%S)] Running $label..."
  agy --model "$MODEL" --print-timeout 3m --print "$full_prompt" > "$outfile" 2>/dev/null
  local chars
  chars=$(wc -c < "$outfile")
  echo "  → $chars chars"
}

echo "=== DSL A/B Experiment ==="
echo "Model: $MODEL"
echo "Prompts: ${#PROMPTS[@]}"
echo ""

# Results table
RESULTS_FILE="$OUTDIR/results.tsv"
echo -e "prompt_id\tcondition\tchars\twords" > "$RESULTS_FILE"

for i in "${!PROMPTS[@]}"; do
  p="${PROMPTS[$i]}"
  pid=$((i+1))
  echo "--- Prompt $pid: ${p:0:60}..."

  # Condition A: natural language (inline-only, no files)
  outA="$OUTDIR/p${pid}_A_nl.txt"
  run_prompt "P${pid}-A (NL)" "${INLINE_RULE}${p}" "$outA"
  chars_A=$(wc -c < "$outA")
  words_A=$(wc -w < "$outA")
  echo -e "${pid}\tNL\t${chars_A}\t${words_A}" >> "$RESULTS_FILE"

  # Condition B: DSL mandate + inline-only
  outB="$OUTDIR/p${pid}_B_dsl.txt"
  run_prompt "P${pid}-B (DSL)" "${INLINE_RULE}${DSL_MANDATE}${p}" "$outB"
  chars_B=$(wc -c < "$outB")
  words_B=$(wc -w < "$outB")
  echo -e "${pid}\tDSL\t${chars_B}\t${words_B}" >> "$RESULTS_FILE"

  # Per-prompt compression ratio
  ratio=$(python3 -c "print(f'{(1 - $chars_B/$chars_A)*100:.1f}%')" 2>/dev/null || echo "n/a")
  echo "  NL: ${chars_A} chars | DSL: ${chars_B} chars | reduction: ${ratio}"
  echo ""
done

# Summary
echo "=== SUMMARY ==="
python3 - <<'PYEOF'
import os, csv

results_file = os.path.join(os.path.dirname(os.environ.get('BASH_SOURCE', '.')), 'dsl_results/results.tsv')
# fallback path
if not os.path.exists(results_file):
    results_file = '/private/tmp/claude-501/-Users-jacob-projects-personal-found-superintelligence/f2e47d0a-d50d-4559-ba73-b8dd09ac6baf/scratchpad/dsl_results_v2/results.tsv'

rows = []
with open(results_file) as f:
    reader = csv.DictReader(f, delimiter='\t')
    rows = list(reader)

nl = {r['prompt_id']: int(r['chars']) for r in rows if r['condition'] == 'NL'}
dsl = {r['prompt_id']: int(r['chars']) for r in rows if r['condition'] == 'DSL'}

print(f"{'PID':<5} {'NL chars':>10} {'DSL chars':>10} {'reduction':>10}")
print("-" * 40)
total_nl, total_dsl = 0, 0
for pid in sorted(nl.keys()):
    n, d = nl[pid], dsl.get(pid, 0)
    r = (1 - d/n) * 100 if n else 0
    print(f"  {pid:<3} {n:>10} {d:>10} {r:>9.1f}%")
    total_nl += n
    total_dsl += d

overall = (1 - total_dsl/total_nl) * 100 if total_nl else 0
print("-" * 40)
print(f"{'TOT':<5} {total_nl:>10} {total_dsl:>10} {overall:>9.1f}%")
print(f"\nEstimated token reduction (÷4): {overall:.1f}%")
PYEOF

echo ""
echo "Raw outputs in: $OUTDIR"
