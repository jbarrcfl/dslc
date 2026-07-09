---
name: compress
description: Compress text/files token-efficiently with dslc (validated two-pass wording-only compression, or aggressive tier for LLM-destined content). Use when asked to compress, shorten, or token-optimize a document, response, handoff, or context artifact.
---

# compress — quality-controlled token compression via dslc

`dslc` (installed at `~/.local/bin/dslc`, source `bin/dslc` in the [dslc](https://github.com/jbarrcfl/dslc) repo) implements the measured curve documented in `research/FINDINGS.md`:

- **neutral** tier (default): two-pass wording-only rewrite. Judged recall 1.000, 10/10 equivalent. Expect ~10–17% on normal prose, ~0–2% on already-dense text (it will NOT invent savings by dropping content — that is correct behavior, not failure).
- **aggressive** tier: v2-grade thinning. Measured 48.6% token reduction on a 5-document corpus with a downstream-task battery (40 questions, reference-graded) scoring 40/40 in both compressed-only and full-context conditions — parity, pre-registered criterion passed (accuracy drop ≤5pp). Note: 100% in both arms is a ceiling effect, so this confirms parity but can't rule out a small undetected deficit; a harder battery is future work. Gated to `--reader llm`; refuses for human readers unless `--force` (human-facing claim recall is still ~0.80 — that gate is unchanged).
- **Escalation**: `--min-reduction N` bumps neutral→aggressive automatically when the neutral pass lands under N% AND the reader is an LLM.

## Usage

```bash
dslc --stats FILE                          # neutral, human-safe (default)
dslc --reader llm --stats FILE             # aggressive (LLM-destined content)
dslc --reader llm --tier neutral --min-reduction 10 --stats FILE   # adaptive bump-up
cat text | dslc --stats                    # stdin
dslc --lexicon lex.txt --emit-lexicon lex.txt FILE   # session-lexicon persistence
```

## Decision rule

1. Output read by a human → neutral. Never force aggressive for humans.
2. Output re-enters LLM context (agent handoff, memory write, session summary, context stuffing) → `--reader llm`, optionally with `--min-reduction 10` for adaptive escalation.
3. Report the `--stats` line to the user after compressing.
4. A low % on dense input is success (content preserved), not a reason to retry with a stronger tier for human readers.

Model override: `--model "NAME"` or `DSLC_MODEL` env (default Sonnet 4.6 Thinking; requires `agy`).
