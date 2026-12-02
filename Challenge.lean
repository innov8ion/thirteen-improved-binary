module

public import Mathlib.InformationTheory.Hamming

public section

namespace ThirteenImprovedBinary

/-!
# Thirteen binary constant-weight code bounds

The statements express the constructive lower bounds of Table 1 in arXiv:2611.24958v1.
The first argument of `HasCode` is the word length, followed by minimum distance,
weight, and code size.
-/

/-- A finite family of exactly `m` binary words of length `n`, each of Hamming
weight `w`, with Hamming distance at least `d` between distinct words. -/
@[expose] def HasCode (n d w m : Nat) : Prop :=
  ∃ C : Finset (Fin n → Fin 2), C.card = m ∧ (∀ c ∈ C, hammingNorm c = w) ∧
    (C : Set (Fin n → Fin 2)).Pairwise (fun x y => d ≤ hammingDist x y)

/-- The lower bound `A(16, 4, 7) ≥ 841` from Table 1. -/
theorem code16d4 : HasCode 16 4 7 841 := by
  sorry

/-- The lower bound `A(20, 4, 5) ≥ 876` from Table 1. -/
theorem code20d4 : HasCode 20 4 5 876 := by
  sorry

/-- The lower bound `A(25, 4, 6) ≥ 7800` from Table 1. -/
theorem code25d4 : HasCode 25 4 6 7800 := by
  sorry

/-- The lower bound `A(29, 4, 5) ≥ 4491` from Table 1. -/
theorem code29d4 : HasCode 29 4 5 4491 := by
  sorry

/-- The lower bound `A(29, 6, 5) ≥ 333` from Table 1. -/
theorem code29d6 : HasCode 29 6 5 333 := by
  sorry

/-- The lower bound `A(36, 4, 5) ≥ 11207` from Table 1. -/
theorem code36d4 : HasCode 36 4 5 11207 := by
  sorry

/-- The lower bound `A(38, 4, 5) ≥ 13737` from Table 1. -/
theorem code38d4 : HasCode 38 4 5 13737 := by
  sorry

/-- The lower bound `A(39, 4, 5) ≥ 15618` from Table 1. -/
theorem code39d4 : HasCode 39 4 5 15618 := by
  sorry

/-- The lower bound `A(44, 4, 5) ≥ 25585` from Table 1. -/
theorem code44d4 : HasCode 44 4 5 25585 := by
  sorry

/-- The lower bound `A(54, 4, 5) ≥ 60632` from Table 1. -/
theorem code54d4 : HasCode 54 4 5 60632 := by
  sorry

/-- The lower bound `A(55, 4, 5) ≥ 66144` from Table 1. -/
theorem code55d4 : HasCode 55 4 5 66144 := by
  sorry

/-- The lower bound `A(60, 4, 5) ≥ 94105` from Table 1. -/
theorem code60d4 : HasCode 60 4 5 94105 := by
  sorry

/-- The lower bound `A(62, 4, 5) ≥ 107360` from Table 1. -/
theorem code62d4 : HasCode 62 4 5 107360 := by
  sorry

end ThirteenImprovedBinary
