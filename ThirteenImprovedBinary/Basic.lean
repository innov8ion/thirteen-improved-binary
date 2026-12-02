module

public import ThirteenImprovedBinary.Defs

public section

namespace ThirteenImprovedBinary

private def leftWord : Fin 2 → Fin 2 := fun i => i

private def rightWord : Fin 2 → Fin 2 := fun i => if i = 0 then 1 else 0

/-- The two words of length two and weight one attain distance two. -/
theorem example_code : HasCode 2 2 1 2 := by
  refine ⟨{leftWord, rightWord}, ?_, ?_, ?_⟩
  · decide +kernel
  · intro c hc
    simp only [Finset.mem_insert, Finset.mem_singleton] at hc
    rcases hc with rfl | rfl <;> decide +kernel
  · intro x hx y hy hne
    change x ∈ ({leftWord, rightWord} : Finset (Fin 2 → Fin 2)) at hx
    change y ∈ ({leftWord, rightWord} : Finset (Fin 2 → Fin 2)) at hy
    simp only [Finset.mem_insert, Finset.mem_singleton] at hx hy
    rcases hx with rfl | rfl <;> rcases hy with rfl | rfl
    · exact (hne rfl).elim
    · decide +kernel
    · decide +kernel
    · exact (hne rfl).elim

end ThirteenImprovedBinary
