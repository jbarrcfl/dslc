import Mathlib

/-!
# Dynamic lexicon savings — the amortization theorems

Model for the coin-on-second-use session lexicon protocol (dynamic-dsl
experiment, 2026-07-09). All quantities are token counts (ℤ).

- `ℓ` : tokens of the full surface term (e.g. " network partition" = 2)
- `a` : tokens of the coined abbreviation (e.g. " NP" = 1)
- `δ` : declaration markup overhead beyond writing term+abbrev (" [=" … "]" ≈ 4)
- `k` : total occurrences of the term in the session

Protocol cost: 1st use plain (ℓ), 2nd use declares (ℓ + a + δ), uses 3..k abbreviated (a).
-/

def costNL (ℓ k : ℤ) : ℤ := k * ℓ

def costDyn (ℓ a δ k : ℤ) : ℤ := 2 * ℓ + a + δ + (k - 2) * a

def savings (ℓ a δ k : ℤ) : ℤ := costNL ℓ k - costDyn ℓ a δ k

/-- Closed form: `S(k) = (k−2)(ℓ−a) − (a+δ)`. -/
theorem savings_closed_form (ℓ a δ k : ℤ) :
    savings ℓ a δ k = (k - 2) * (ℓ - a) - (a + δ) := by
  simp only [savings, costNL, costDyn]; ring

/-- The declaration turn is pure overhead: at `k = 2`, savings are exactly `−(a+δ)`. -/
theorem savings_at_declaration (ℓ a δ : ℤ) : savings ℓ a δ 2 = -(a + δ) := by
  simp [savings_closed_form]

/-- Each additional use past the declaration recovers exactly `ℓ − a` tokens. -/
theorem savings_step (ℓ a δ k : ℤ) :
    savings ℓ a δ (k + 1) - savings ℓ a δ k = ℓ - a := by
  simp only [savings_closed_form]; ring

/-- Strict monotonicity in `k` whenever the abbreviation is strictly shorter. -/
theorem savings_strictMono (ℓ a δ : ℤ) (h : a < ℓ) :
    StrictMono (fun k => savings ℓ a δ k) := by
  have hstep : ∀ k : ℤ, savings ℓ a δ k < savings ℓ a δ (k + 1) := by
    intro k
    have := savings_step ℓ a δ k
    linarith
  exact strictMono_int_of_lt_succ hstep

/-- Break-even threshold (integer form, no division):
    coining pays iff `k` exceeds `2 + (a+δ)/(ℓ−a)`, i.e. `(k−2)(ℓ−a) > a+δ`. -/
theorem savings_pos_iff (ℓ a δ k : ℤ) :
    0 < savings ℓ a δ k ↔ a + δ < (k - 2) * (ℓ - a) := by
  rw [savings_closed_form]
  constructor <;> intro h <;> linarith

/-- Futility theorem: if the abbreviation is not strictly shorter (`ℓ ≤ a`),
    coining can never pay at any `k ≥ 2`, for any nonneg overhead.
    (Empirical instance: `2PC` for "two-phase commit" — both 3 tokens.) -/
theorem coin_futile (ℓ a δ k : ℤ) (hla : ℓ ≤ a) (ha : 0 ≤ a) (hδ : 0 ≤ δ)
    (hk : 2 ≤ k) : savings ℓ a δ k ≤ 0 := by
  rw [savings_closed_form]
  have hprod : (k - 2) * (ℓ - a) ≤ 0 :=
    mul_nonpos_of_nonneg_of_nonpos (by linarith) (by linarith)
  linarith

/-- The coin-rule threshold: for the modal case ℓ=2, a=1, δ=4 the protocol's
    "coin at ≥3 uses" rule is too eager — break-even is k = 7, profit from k = 8. -/
example : savings 2 1 4 6 < 0 := by norm_num [savings_closed_form]
example : savings 2 1 4 7 = 0 := by norm_num [savings_closed_form]
example : 0 < savings 2 1 4 8 := by norm_num [savings_closed_form]

/-- Long-term-friendly terms break even fast: ℓ=4, a=1 (e.g. "write-ahead log"→WAL)
    pays from k = 4 onward. -/
example : savings 4 1 4 3 < 0 := by norm_num [savings_closed_form]
example : 0 < savings 4 1 4 4 := by norm_num [savings_closed_form]

/-- Empirical instances from the 2026-07-09 session (o200k_base counts). -/
example : savings 2 1 4 29 = 22 := by norm_num [savings_closed_form]   -- NP, 29 uses
example : savings 4 1 4 10 = 19 := by norm_num [savings_closed_form]   -- WAL, 10 uses
example : savings 2 1 4 4 < 0 := by norm_num [savings_closed_form]     -- GP, 4 uses: loss
example : ∀ k, 2 ≤ k → savings 3 3 4 k ≤ 0 := fun k hk =>
  coin_futile 3 3 4 k le_rfl (by norm_num) (by norm_num) hk             -- 2PC: futile ∀k

/-! ## Pre-declared symbol substitution (the static-lexicon special case)

A context-safe symbol has no declaration cost (`δ = 0` — the seed prompt pays it once),
and substitutes from the first use: savings = `k (w − s)` where `w` = word tokens,
`s` = symbol tokens. Sign is decided entirely by the tokenizer. -/

def symbolSavings (w s k : ℤ) : ℤ := k * (w - s)

/-- If the tokenizer renders the symbol wider than the word (`w < s`),
    every use loses tokens. Empirical: '∴' = 2 tokens, ' therefore' = 1 (o200k_base). -/
theorem symbol_negative (w s k : ℤ) (h : w < s) (hk : 0 < k) :
    symbolSavings w s k < 0 :=
  mul_neg_of_pos_of_neg hk (by linarith)

example : symbolSavings 1 2 6 = -6 := by norm_num [symbolSavings]  -- ∴ used 6×: −6 tokens

/-! ## Session level: the optimal coining policy dominates coin-always -/

/-- Total session savings over a list of (ℓ, a, δ, k) terms. -/
def totalSavings (terms : List (ℤ × ℤ × ℤ × ℤ)) : ℤ :=
  (terms.map (fun t => savings t.1 t.2.1 t.2.2.1 t.2.2.2)).sum

/-- Coining only when profitable (oracle policy) dominates coining everything. -/
theorem oracle_policy_dominates (terms : List (ℤ × ℤ × ℤ × ℤ)) :
    totalSavings terms ≤
      (terms.map (fun t => max (savings t.1 t.2.1 t.2.2.1 t.2.2.2) 0)).sum := by
  unfold totalSavings
  apply List.sum_le_sum
  intro t _
  exact le_max_left _ _

#print axioms savings_closed_form
#print axioms savings_pos_iff
#print axioms savings_strictMono
#print axioms coin_futile
#print axioms symbol_negative
#print axioms oracle_policy_dominates
