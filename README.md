# dslc — quality-controlled token compression for LLM text

Prompting an LLM to "compress" its output works, but naively — it silently drops content along with the filler. This repo measures the length↔quality tradeoff directly (not by assumption), proves the abbreviation-amortization math in Lean 4, and ships a compressor (`dslc`) whose default tier is judged content-lossless.

## Quick start

```bash
git clone https://github.com/jbarrcfl/dslc && cd dslc
ln -s "$PWD/bin/dslc" ~/.local/bin/dslc     # or anywhere on your PATH
mkdir -p ~/.config/dslc && printf 'READER=human
STATS=1
' > ~/.config/dslc/config
```

Then — no parameters needed:

```bash
dslc report.md            # level 1 (default, always on): lossless (judged recall 1.000)
dslc --level 2 handoff.md # level 2: LLM-destined, ~49% (implies llm reader)
cat notes.txt | dslc           # stdin works too
```

Defaults live in `~/.config/dslc/config` (KEY=VALUE: `TIER`, `READER`, `MODEL`,
`MIN_REDUCTION`, `STATS`, `LEXICON_FILE`, `EMIT_LEXICON`). Precedence:
flags > `DSLC_READER`/`DSLC_MODEL` env > config > built-ins. A stats line
(`dslc: tier=neutral reader=human 9463→9234 chars (−2%)`) prints to stderr on
every run. The only decision you ever make is who reads the output; everything
else is preconfigured.

**Prerequisite:** `dslc` shells out to a local `agy` CLI for model calls — adapt
the single `run_pass()` function in `bin/dslc` to your model CLI/API first (one
function, one call site).

## The measured curve

Same 5 prompts, same natural-language control, same dual-judge protocol, three compression mandates:

| Variant | Mandate | Token reduction | Pooled claim recall | Verdicts | Result |
|---|---|---|---|---|---|
| v1 | style mandate (filler ban + symbols + lexicon) | 52.1% | 0.767 | 8/10 judged "NL better" | **FAIL** |
| v2 | zero-content-loss mandate, single pass | 54.1% | 0.804 | 4/10 "NL better", 3/10 "B better" | **FAIL** |
| v3 | two-pass: compress the draft, wording-only | **12.7%** | **1.000** | **10/10 judged equivalent** | **PASS** |

Judged by two cross-family models that did not generate the text (Claude Opus 4.6 + Gemini 3.1 Pro), against pre-registered pass criteria (mean claim recall ≥ 0.90, no critical omission flagged by both judges, no compression-only factual error). v3 is what `dslc`'s default (`neutral`) tier implements.

## Key findings

1. **Quality-neutral compression from wording alone is ~13%.** The other 40 points of the 52%+ headline "DSL compression" number you see quoted elsewhere is content-thinning, not style — omitted claims, mechanisms, and examples, not tighter prose.
2. **Logic symbols are token-*negative* on modern BPE tokenizers.** ∴ ∵ ↔ ∃ each cost 2 tokens under o200k_base; the words they replace ("therefore", "because", "iff", "there exists") cost 1. Symbol substitution loses tokens on every use — proved as `symbol_negative` below, not just measured.
3. **Abbreviation coining has a provable break-even point.** For a term of length ℓ tokens, abbreviation length a, and declaration overhead δ, coining pays iff `(k−2)(ℓ−a) > a+δ` at k occurrences. In practice: coin 3+-word terms at ≥4 uses, 2-word terms at ≥8 uses, and never coin when the abbreviation isn't strictly shorter than the term (`ℓ ≤ a` is provably futile at any k).
4. **Single-pass "preserve everything" mandates plateau at ~0.80 recall** because the model can't audit its own output for completeness against a draft it never wrote. The two-pass structure — draft in natural language, then compress that draft wording-only — is what makes losslessness achievable, not a stronger invariant statement.

## Tool: `dslc`

```
usage: dslc [options] [FILE]           (reads stdin if no FILE)
  --level 1|2                      1 = lossless (default, always on), 2 = LLM-destined
                                   (--level 2 implies --reader llm unless reader given)
  -i, --in-place                   rewrite FILE in place (refuses on empty output)
  --reader human|llm               who consumes the output (default: config or human)
  --model "NAME"                   model to call (default Sonnet 4.6 Thinking)
  --min-reduction N                integer %; bump level 1→2 if under N (llm reader only)
  --lexicon FILE                   pre-declared abbreviations (error if unreadable)
  --emit-lexicon FILE              append abbreviations coined in this run (deduped)
  --json                           stats as JSON on stderr instead of text
  --stats / --no-stats             stats line on stderr (default: on)
  --print-config                   show resolved config and exit (no model call)
  --force                          allow level 2 for human readers (recall ~0.80)
  --tier neutral|aggressive|auto   advanced — --level sets this; prefer --level

stats note: live counts are characters (proxy), not the validated token metric.
exit codes: 0 ok · 1 usage/io/model error · 2 gate refusal (level 2 for a human
reader — use --reader llm, or --force only on explicit user request)
```

- **Level 1 (default, human-safe):** two-pass wording-only rewrite (v3 above) — judged recall 1.000, 10/10 equivalent.
- **Level 2 (gated to `--reader llm`):** v2-grade content-thinning, measured 48.6% token reduction. Validated with a downstream-task battery — 40 factual questions generated from the source documents, answered by a consumer model from compressed-only vs. full context, graded against reference answers by a separate judge model — scoring **40/40 in both conditions** (parity; pre-registered criterion of ≤5pp accuracy drop passed). Caveat: 100% in both arms is a ceiling effect — it confirms parity but can't rule out a small deficit a harder battery would catch. The human-reader gate is unchanged: level 2 refuses for human readers unless `--force`, since human-facing claim recall (~0.80) remains below the bar for unattended use.
- **`-i / --in-place`:** rewrite the input file in place. Safe: refuses on empty model output, so a model failure never destroys the original. Prevents the `dslc FILE > FILE` truncation footgun.
- **`--min-reduction N`:** adaptive escalation — if the level 1 pass undershoots N% and the reader is an LLM, automatically re-runs at level 2.
- **`--lexicon` / `--emit-lexicon`:** persist coined abbreviations across calls; harvest dedupes against existing entries.
- **`--json`:** stats line as JSON (`{"tier":"neutral","reader":"human","orig_chars":9463,"out_chars":9234,"reduction_pct":2,...}`) for machine relay.

## Lean proofs

[`proofs/dynamic_lexicon_savings.lean`](proofs/dynamic_lexicon_savings.lean) — verified with **Lean 4.29.1 + Mathlib**, zero `sorry`, axioms `[propext, Classical.choice, Quot.sound]` (the standard Mathlib axiom set — no extra assumptions).

| Theorem | Statement |
|---|---|
| `savings_closed_form` | Closed form: `S(k) = (k−2)(ℓ−a) − (a+δ)` |
| `savings_pos_iff` | Integer break-even: `S(k) > 0 ↔ (k−2)(ℓ−a) > a+δ` |
| `savings_strictMono` | Savings strictly increase with occurrence count `k` whenever `a < ℓ` |
| `coin_futile` | If the abbreviation isn't strictly shorter (`ℓ ≤ a`), coining never pays at any `k ≥ 2` |
| `symbol_negative` | A pre-declared symbol wider than the word it replaces (`s > w`) loses `k(s−w)` tokens on every use |
| `oracle_policy_dominates` | Coining only when profitable dominates coining every recurring term, at the whole-session level |

## Honest limitations

- **n=1 session pair per curve point.** No variance estimate across runs.
- **One domain** (distributed systems — a high term-reuse domain chosen to favor the lexicon mechanism).
- **One generator model** (Claude Sonnet 4.6, Thinking mode).
- **o200k_base as tokenizer proxy** — directionally correct for the symbol-negativity finding, but exact token counts may shift under other tokenizers.
- **Aggressive-tier downstream battery has a ceiling effect** (40/40 in both arms) — parity is confirmed at this difficulty level, but the battery isn't hard enough to detect a small accuracy deficit. A harder, adversarial battery is future work.

## Related work

- [LLMLingua](https://llmlingua.com/llmlingua.html) — input-side prompt compression (up to 20×). Orthogonal to this repo: LLMLingua compresses what you send an LLM; `dslc` compresses what an LLM sends you.
- ["How Well do LLMs Compress Their Own Chain-of-Thought?"](https://arxiv.org/html/2503.01141) (arXiv 2503.01141) — establishes a general token-length ↔ accuracy tradeoff with an intrinsic per-task token floor. This repo's curve is a direct empirical instance of that tradeoff.
- [TokenSqueeze](https://arxiv.org/html/2511.13223) (arXiv 2511.13223) — reports ~50% output-token reduction with preserved accuracy on MATH500, a similar magnitude to the aggressive tier here, suggesting this compression region is broadly achievable, not an artifact of one setup.

## License

MIT — see [LICENSE](LICENSE).
