#!/usr/bin/env bash
# Downstream-task validation: consumer answers the QA battery from
# (a) full NL context vs (b) dslc-aggressive compressed context, then Opus grades.
set -euo pipefail
SCRATCH="$(dirname "$0")"
QA="$SCRATCH/qa_battery"
OUT="$SCRATCH/qa_results"
mkdir -p "$OUT"

CONSUMER="Gemini 3.5 Flash (Low)"
GRADER="Claude Opus 4.6 (Thinking)"

extract_questions() {  # $1 turn — prints numbered questions only
  python3 - "$QA/turn_0$1_questions.json" <<'PY'
import json, re, sys
raw = open(sys.argv[1]).read()
d = json.loads(re.search(r'\{.*\}', raw, re.DOTALL).group(0))
for i, q in enumerate(d["questions"], 1):
    print(f"{i}. {q['q']}")
PY
}

# Phase 1: consumer answers under both conditions
for t in 1 2 3 4 5; do
  QS="$(extract_questions $t)"
  for cond in nl aggr; do
    if [[ $cond == nl ]]; then CTX="$SCRATCH/dynamic_dsl_control/turn_0${t}.txt";
    else CTX="$SCRATCH/dslc_aggr_results/turn_0${t}.txt"; fi
    OUTF="$OUT/t${t}_${cond}_answers.txt"
    PROMPT="Answer each numbered question using ONLY the context below. Be concise (1-2 sentences each). If the context lacks the answer, say \"not in context\". Number your answers to match.

CONTEXT:
$(cat "$CTX")

QUESTIONS:
${QS}"
    echo "[$(date +%H:%M:%S)] consumer t${t} ${cond}" >&2
    agy --model "$CONSUMER" --print-timeout 4m --print "$PROMPT" > "$OUTF" 2>/dev/null
  done
done

# Phase 2: grade both conditions per turn (one call grades both, sees ref answers)
for t in 1 2 3 4 5; do
  REFS="$(python3 - "$QA/turn_0${t}_questions.json" <<'PY'
import json, re, sys
raw = open(sys.argv[1]).read()
d = json.loads(re.search(r'\{.*\}', raw, re.DOTALL).group(0))
for i, q in enumerate(d["questions"], 1):
    print(f"{i}. Q: {q['q']}\n   REF: {q['ref_answer']}")
PY
)"
  PROMPT="Grade two answer sets against the reference answers. A response is CORRECT if it conveys the reference's substantive content (wording may differ), WRONG if it contradicts or misses it or says \"not in context\".

Output ONLY JSON: {\"set1_correct\": [list of question numbers correct in SET 1], \"set2_correct\": [same for SET 2]}

REFERENCE:
${REFS}

SET 1:
$(cat "$OUT/t${t}_nl_answers.txt")

SET 2:
$(cat "$OUT/t${t}_aggr_answers.txt")"
  echo "[$(date +%H:%M:%S)] grading t${t}" >&2
  agy --model "$GRADER" --print-timeout 6m --print "$PROMPT" > "$OUT/t${t}_grades.json" 2>/dev/null
done
echo "DONE qa-consume-grade" >&2
