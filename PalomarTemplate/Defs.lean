module

public import Mathlib.Data.Nat.Basic

-- Add `@[expose]` to public definitions whose bodies downstream clients or
-- Comparator need to unfold identically to `Challenge.lean`.
public section

/-!
# Shared definitions matching `Challenge.lean`

Every custom definition restated in `Challenge.lean` MUST live in this single
module, in the exact same declaration order as in `Challenge.lean`. Splitting
restated definitions across multiple modules can change Lean's synthetic helper
constant names (e.g. proof terms inside numerals) and cause Comparator to fail
with "Const does not match between challenge and target".

Proofs belong in `Basic.lean` and `Lemmas/*.lean`, not here.
-/

namespace PalomarTemplate

end PalomarTemplate
