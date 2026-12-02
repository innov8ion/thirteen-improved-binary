module

public import Mathlib.InformationTheory.Hamming

public section

namespace ThirteenImprovedBinary

/-- A finite family of exactly `m` binary words of length `n`, each of Hamming
weight `w`, with Hamming distance at least `d` between distinct words. -/
@[expose] def HasCode (n d w m : Nat) : Prop :=
  ∃ C : Finset (Fin n → Fin 2), C.card = m ∧ (∀ c ∈ C, hammingNorm c = w) ∧
    (C : Set (Fin n → Fin 2)).Pairwise (fun x y => d ≤ hammingDist x y)

end ThirteenImprovedBinary
