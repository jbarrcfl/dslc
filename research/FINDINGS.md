# Dynamic DSL Compression — First Measured Result + Amortization Theorems

**Date:** 2026-07-09
**Status:** measured (n=1 session pair), math proved (Lean, sorry-free), quality scored

## What was tested

A **self-establishing session lexicon**: a seed protocol (injected turn 1) instructs the model to coin abbreviations on second use of any multi-word term (`network partition [=NP]`), use bare abbreviations thereafter, and report lexicon size per turn (`∇lex N [...]`). This is distinct from a static, pre-declared lexicon (fixed abbreviation table shipped in a system prompt): the vocabulary here is domain-adaptive and grows online — LZ78/LZW-style dictionary coding where the declaration is the "transmit in clear" step and the stream is self-describing. This design supersedes an earlier internal lexicon design that used a fixed, pre-declared abbreviation table.

**Setup:** 5-turn session on distributed systems (high term-reuse domain), Claude Sonnet 4.6 (Thinking), vs an identical-prompt NL control session. Both conditions pinned to inline-only responses (an earlier run found the DSL mandate suppresses agentic file-creation — a behavioral side effect that invalidated naive baselines).

## Headline numbers (real BPE tokens, o200k_base)

| Turn | NL tok | DSL tok | Reduction | Lexicon |
|------|--------|---------|-----------|---------|
| 1 | 1,142 | 682 | 40.3% | 4 |
| 2 | 2,240 | 1,044 | 53.4% | 7 |
| 3 | 2,904 | 1,372 | 52.8% | 11 |
| 4 | 3,431 | 1,694 | 50.6% | 12 |
| 5 | 5,950 | 2,707 | **54.5%** | 19 |
| **Σ** | **15,667** | **7,499** | **52.1%** | 19 |

Trend: +14.2pp T1→T5. Char-based measurement (52.9%) survives token recount (52.1%).

Static-lexicon baselines (5 single-turn prompts, same protocol family):
Gemini 3.5 Flash 43.0% (chars) · Sonnet 4.6 31.4% chars / **28.7% tokens** · Opus 4.6 9.7% (chars — already-terse baseline, plus rigor-expansion outliers).

## The decomposition (the honest part)

Attribution of the 8,168 saved tokens:

| Mechanism | Contribution | Verdict |
|---|---|---|
| Coined lexicon (18 terms, net of declaration overhead) | **~198 tok ≈ 2.4%** | real but marginal |
| Logic symbols (∴ ∵ → ↔) | **−12 tok, negative** | ∴/∵/↔/∃ are 2 BPE tokens; "therefore"/"because"/"iff" are 1 |
| Structural: filler elimination + dense-style prior | **~97%** | the actual driver |

∴ "the DSL compresses" is true but misattributed: the mandate's *style prior* (say less, no filler, no throat-clearing) does nearly all the work; the lexicon is a small additive win; the symbol table is a small loss on modern tokenizers. This corrects the sign of a set of hand-estimated per-symbol token-savings figures from an earlier internal design doc (which had assumed 0.3–3.0 tok/occurrence savings for symbols; measured savings are ≤ 0 for ∴ ∵ ↔ ∃ ∑:).

Per-term ledger extremes: `WAL` +25 (4 tok → 1, 10 uses) · `EC` +30 (29 uses) · `2PC` −5 (3 tok → 3 tok: zero savings/use, pure declaration loss) · `KVS`/`GP`/`DS`/`CH` ≈ 0 or negative (coined too eagerly).

## The math (proved in Lean)

Model (token units): full term ℓ, abbreviation a, declaration markup δ, occurrences k.
Protocol cost = 1st plain (ℓ) + 2nd declaring (ℓ+a+δ) + (k−2)·a.

**S(k) = (k−2)(ℓ−a) − (a+δ)**

Proved in [`proofs/dynamic_lexicon_savings.lean`](../proofs/dynamic_lexicon_savings.lean) (Lean 4.29.1 + Mathlib, zero `sorry`, axioms `[propext, Classical.choice, Quot.sound]`):

- `savings_closed_form` — the identity above
- `savings_at_declaration` — S(2) = −(a+δ): the declaration turn is pure overhead
- `savings_step` / `savings_strictMono` — each use past declaration recovers exactly ℓ−a; strictly monotone iff a < ℓ
- `savings_pos_iff` — integer break-even: S(k) > 0 ↔ (k−2)(ℓ−a) > a+δ
- `coin_futile` — ℓ ≤ a → S(k) ≤ 0 ∀k≥2 (the `2PC` theorem)
- `symbol_negative` — pre-declared symbol with s > w loses k(s−w) tokens (the ∴ theorem)
- `oracle_policy_dominates` — coin-iff-profitable ≥ coin-always at session level

Concrete threshold (modal case ℓ=2, a=1, δ=4): break-even k=7, profit from k=8. **The protocol's "coin at ≥3 uses" rule is provably too eager** — proved as `example`s with the session's empirical instances (NP: S(29)=22 ✓, WAL: S(10)=19 ✓, GP: S(4)=−3 ✓).

Corrected coin rule: **coin iff predicted uses k̂ satisfies (k̂−2)(ℓ−a) > a+δ** — length-aware, not a flat count. For ℓ≥4,a=1: coin from k̂=4. For ℓ=2: only coin workhorse terms. Never coin ℓ≤a.

## Positioning vs literature

- Input-side prompt compression ([LLMLingua](https://llmlingua.com/llmlingua.html), up to 20×) is orthogonal — ours is output-side.
- [Token-complexity study (arXiv 2503.01141)](https://arxiv.org/html/2503.01141): universal length↔accuracy tradeoff with an intrinsic per-task token floor — the binding risk on our 97% structural component.
- [TokenSqueeze (arXiv 2511.13223)](https://arxiv.org/html/2511.13223): 50% output reduction with preserved MATH500 accuracy — same magnitude as our 52%, evidence the region is feasible.
- A related unpublished internal study on inter-agent latent-message handoff (34.6–75.6% compression, certified separately) composes with this: latent handoff is inter-agent, this is model↔human/context surface.

## Quality-equivalence judging (2026-07-09, same day) — FAILED

Pre-registered protocol: 2 cross-family judges (Claude Opus 4.6 Thinking, Gemini 3.1 Pro High — both ≠ generator), claim-recall from NL reference + omissions/errors/additions + holistic 1–10, pass iff mean recall ≥ 0.90 ∧ no dual-flagged critical omission ∧ no DSL-only confirmed factual error.

**Result: all three criteria failed.**

| Judge | Mean recall | Crit. omissions | DSL errors | Verdicts |
|---|---|---|---|---|
| Opus | 0.712 | 20 | 4 | 5/5 A_better |
| Gemini | 0.823 | 6 | 2 | 3/5 A_better, 2/5 equivalent |
| **Pooled** | **0.767** | dual-flagged on T1, T2, T4, T5 | — | 8/10 A_better |

Holistic means: completeness NL 9.0 vs DSL 7.9 · correctness 9.4 vs 8.7 · readability 9.1 vs 8.1.

Substantive dual-flagged omissions (not just enrichment): quorum mechanics (W+R>N), odd-cluster-size majority reasoning, Raft one-vote-per-term rule. Confirmed DSL-only errors include a genuine architectural flaw in the T5 design (same shards simultaneously Raft-ordered and leaderless-concurrent) and an incorrect "iff" vote condition in T2.

**∴ the corrected headline: 52.1% token reduction at a measurable quality cost** (−0.23 claim recall, −1.1 completeness). The token-complexity tradeoff (arXiv 2503.01141) is confirmed in this setting: the style-prior component (~97% of savings) is not free. The provably-safe component is the lexicon (~2.4%, pure notation — the Lean theorems govern exactly this part). Judged limitation cutting the other way: NL-as-reference penalizes brevity, and some flagged omissions are enrichment beyond the question's scope — recall is a floor-biased estimate. Verdict stands regardless: the pre-registered bar was not met.

## Aggressive-tier validation (LLM readers) — PASS on parity, ceiling-limited

A downstream-task battery validated the aggressive tier for LLM-reader use: 40 factual questions generated from the 5 original documents (with reference answers), a consumer model answered each from compressed-only context vs full context, and a separate judge model graded both sets against the references.

- **Compression:** 48.6% token reduction on the same 5-document corpus (aggressive tier).
- **Accuracy:** 40/40 correct in both the compressed-context and full-context conditions — parity.
- **Pre-registered criterion (accuracy drop ≤5pp): PASS.**
- **Honest caveat:** 100% in both arms is a ceiling effect — the battery was not hard enough to detect a small accuracy deficit, so this confirms parity within the battery's resolution but not the absence of any small gap. A harder, adversarial question battery is future work.

This validates aggressive tier for `--reader llm` use. The human-reader gate is unchanged: aggressive tier still refuses for human readers (`--force` required) because claim recall for human-facing prose remains ~0.80, below the bar for unattended human use.

## Caveats ledger

1. **n=1 session pair**, one model, one domain. No variance estimate.
2. **Quality: measured and failed** (see above). The 52.1% number must always be quoted with its quality cost.
3. **o200k_base is a proxy** for Claude's tokenizer (directionally right for the symbol findings; exact counts may shift).
4. **δ≈4 is estimated** from markup shape, not measured per-declaration.
5. Seed-prompt cost (~260 tok input, once) and `∇lex` markers (~15 tok/turn output) not netted out; both are small and would shave ≲1pp.
6. Prior art check was two web sweeps, not exhaustive.
7. **Aggressive-tier downstream battery has a ceiling effect** (40/40 both arms) — parity confirmed, small deficits undetectable at this difficulty level.

## Artifacts

- Proof: [`proofs/dynamic_lexicon_savings.lean`](../proofs/dynamic_lexicon_savings.lean)
- Transcripts: [`data/transcripts/`](../data/transcripts/) (`dynamic_dsl_results/`, `dynamic_dsl_control/`, `dynamic_dsl_v2_results/`, `dynamic_dsl_v3_results/`)
- Judge verdicts: [`data/judge-verdicts/`](../data/judge-verdicts/) (`v1/`, `v2/`, `v3/`)
- Generation/judging scripts: [`experiments/`](../experiments/)
- Prior static A/B (this session): Gemini 43.0%c · Sonnet 28.7%t · Opus 9.7%c

## The tradeoff curve (v1 → v2 → v3, 2026-07-09)

Three measured points, same 5 prompts, same NL control, same dual-judge protocol:

| Variant | Mandate | Compression (tok) | Pooled recall | Dual-flagged crit. om. | Verdicts | Criteria |
|---|---|---|---|---|---|---|
| v1 | style + lexicon + symbols | 52.1% | 0.767 | 4/5 turns | 8/10 A_better | **FAIL** |
| v2 | + zero-content-loss inv, − symbols | 54.1% | 0.804 | 2/5 turns | 4/10 A_better, 3/10 B_better | **FAIL** |
| v3 | two-pass: compress the NL draft, wording-only | **12.7%** | **1.000** | **0** | **10/10 equivalent** | **PASS** |

**The quality-neutral point is ≈13%** (below the 15–25% hypothesis). Only flagged v3 defects: the ⌊N/2⌋ inconsistency *inherited from the NL original and faithfully preserved* (both judges flagged it identically in A and B — evidence of lossless rewriting), plus one cosmetic struct-name typo.

Findings from the curve:

1. **v2 strictly dominates v1** (more compression AND more quality) — the completeness invariant moved the frontier rather than trading along it; v1 was simply below the frontier. But single-pass mandates plateau at ~0.80 recall: the model cannot audit completeness against a full-prose counterfactual it never wrote.
2. **The gap 13% → 54% is all content-thinning.** Roughly: ~13pp of the 52–54% headline is wording (filler, framing, lexicon); the other ~40pp is dropped claims, mechanisms, and examples. This decomposes the token-complexity tradeoff (arXiv 2503.01141) for our setting.
3. **Task-complexity dependence:** in v2, T1–T4 pooled recall 0.85 vs T5 (open-ended design) 0.62 — harder tasks have higher intrinsic token floors; the wording-only rate is also highest on T5 (16.9%) where the draft is most verbose.
4. **Two-pass economics:** v3 buys distortion-free compression at the cost of a second inference pass — worthwhile when the response re-enters context (session histories, agent handoffs, memory writes), not for one-shot replies. For one-shot generation, v2's single-pass ~54% at recall ~0.80 may still be the right trade when the reader is an LLM that mainly needs the skeleton — but that's a different, unmeasured claim.

## Next

1. ~~Quality-equivalence scoring~~ **Done — v1/v2 failed, v3 passed; quality-neutral point ≈ 13% (two-pass, wording-only).**
2. ~~Aggressive-tier validation for LLM readers~~ **Done — 48.6% reduction, 40/40 parity on downstream battery; ceiling effect noted, harder battery is future work.**
3. Cross-session lexicon persistence (checkpoint `∇lex` state → seed next session).
4. Variance: ≥5 session pairs, ≥2 domains, ≥2 models — for compression, recall, and the ~13% neutral point.
5. A harder, adversarial downstream-task battery for the aggressive tier, to get past the current ceiling effect.
