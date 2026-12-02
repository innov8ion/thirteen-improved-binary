module

public import Mathlib.Data.Nat.Basic
public import PalomarTemplate.Defs

public section

/-!
# Supporting proof development

Replace this example with the library containing your proof. Code imported only
by `Solution.lean` may use arbitrary pinned Git dependencies. Keep the trusted
statement surface in `Challenge.lean` much smaller.

Always include a non-vacuity / hypothesis-satisfiability sanity check proving
that your main theorem's hypotheses are simultaneously satisfiable.
-/

namespace PalomarTemplate

/-- The elementary library result used to prove the template's advertised statement. -/
theorem add_self_eq_two_mul (n : ℕ) : n + n = 2 * n := by
  exact (Nat.two_mul n).symm

/-- Non-vacuity sanity check: confirm that the hypotheses of the main theorem
are simultaneously satisfiable (preventing accidentally vacuous formalizations). -/
theorem main_result_hypotheses_satisfiable : ∃ _n : ℕ, True :=
  ⟨0, trivial⟩

end PalomarTemplate
