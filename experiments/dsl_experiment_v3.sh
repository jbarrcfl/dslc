#!/usr/bin/env bash
# DSL A/B experiment — multi-model run
# Models: Claude Sonnet 4.6 (Thinking), Claude Opus 4.6 (Thinking)

set -euo pipefail

SCRATCHDIR="$(dirname "$0")"
OUTDIR="$SCRATCHDIR/dsl_results_v3"
mkdir -p "$OUTDIR"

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

declare -a MODELS=(
  "Claude Sonnet 4.6 (Thinking)"
  "Claude Opus 4.6 (Thinking)"
)

run_prompt() {
  local model="$1"
  local label="$2"
  local full_prompt="$3"
  local outfile="$4"
  echo "[$(date +%H:%M:%S)] $label..." >&2
  agy --model "$model" --print-timeout 5m --print "$full_prompt" > "$outfile" 2>/dev/null
  # emit only the integer char count to stdout
  wc -c < "$outfile" | tr -d ' '
}

RESULTS_FILE="$OUTDIR/results.tsv"
echo -e "model\tprompt_id\tcondition\tchars" > "$RESULTS_FILE"

for model in "${MODELS[@]}"; do
  mslug="${model// /-}"
  mslug="${mslug//(/}"
  mslug="${mslug//)/}"
  mdir="$OUTDIR/$mslug"
  mkdir -p "$mdir"

  echo ""
  echo "=============================="
  echo "MODEL: $model"
  echo "=============================="

  for i in "${!PROMPTS[@]}"; do
    p="${PROMPTS[$i]}"
    pid=$((i+1))
    echo "--- P$pid: ${p:0:55}..."

    outA="$mdir/p${pid}_A_nl.txt"
    chars_A=$(run_prompt "$model" "  P${pid}-A NL" "${INLINE_RULE}${p}" "$outA")
    echo -e "${model}\t${pid}\tNL\t${chars_A}" >> "$RESULTS_FILE"

    outB="$mdir/p${pid}_B_dsl.txt"
    chars_B=$(run_prompt "$model" "  P${pid}-B DSL" "${INLINE_RULE}${DSL_MANDATE}${p}" "$outB")
    echo -e "${model}\t${pid}\tDSL\t${chars_B}" >> "$RESULTS_FILE"

    ratio=$(python3 -c "print(f'{(1-$chars_B/$chars_A)*100:.1f}%')")
    echo "  NL $chars_A | DSL $chars_B | reduction $ratio"
  done
done

echo ""
echo "=============================="
echo "SUMMARY"
echo "=============================="
python3 - "$RESULTS_FILE" <<'PYEOF'
import sys, csv
from collections import defaultdict

rows = []
with open(sys.argv[1]) as f:
    rows = list(csv.DictReader(f, delimiter='\t'))

# Per model summary
models = list(dict.fromkeys(r['model'] for r in rows))
for model in models:
    mrows = [r for r in rows if r['model'] == model]
    nl  = {r['prompt_id']: int(r['chars']) for r in mrows if r['condition'] == 'NL'}
    dsl = {r['prompt_id']: int(r['chars']) for r in mrows if r['condition'] == 'DSL'}
    print(f"\n{model}")
    print(f"  {'PID':<4} {'NL':>8} {'DSL':>8} {'reduction':>10}")
    print(f"  {'-'*34}")
    tot_nl = tot_dsl = 0
    for pid in sorted(nl):
        n, d = nl[pid], dsl.get(pid, 0)
        r = (1 - d/n)*100 if n else 0
        print(f"  {pid:<4} {n:>8} {d:>8} {r:>9.1f}%")
        tot_nl += n; tot_dsl += d
    overall = (1 - tot_dsl/tot_nl)*100 if tot_nl else 0
    print(f"  {'-'*34}")
    print(f"  {'TOT':<4} {tot_nl:>8} {tot_dsl:>8} {overall:>9.1f}%")

# Cross-model comparison
print("\n--- Cross-model (total chars, all 5 prompts) ---")
print(f"  {'Model':<35} {'NL':>8} {'DSL':>8} {'reduction':>10}")
for model in models:
    mrows = [r for r in rows if r['model'] == model]
    nl_tot  = sum(int(r['chars']) for r in mrows if r['condition'] == 'NL')
    dsl_tot = sum(int(r['chars']) for r in mrows if r['condition'] == 'DSL')
    r = (1 - dsl_tot/nl_tot)*100 if nl_tot else 0
    print(f"  {model:<35} {nl_tot:>8} {dsl_tot:>8} {r:>9.1f}%")
PYEOF

echo ""
echo "Raw outputs: $OUTDIR"
