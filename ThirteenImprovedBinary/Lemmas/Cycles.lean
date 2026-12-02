module

public import ThirteenImprovedBinary.Lemmas.Checker
public import Mathlib.Data.Finset.Card
public import Mathlib.Data.Nat.Bitwise
public import Mathlib.Data.Nat.ModEq
import Mathlib.Tactic

@[expose] public section

/-!
Coordinate rotations, normalization at a moving coordinate, and bit masks.
-/

namespace ThirteenImprovedBinary.Certificate

@[simp] theorem shift_div (hq : 0 < q) (b j i : Nat) :
    shift q b j i / q = i / q := by
  unfold shift
  split
  · rw [Nat.mul_add_div hq, Nat.div_eq_of_lt (Nat.mod_lt _ hq), Nat.add_zero]
  · rfl

theorem shift_mod (hj : i / q < b) (j : Nat) :
    shift q b j i % q = (i % q + j) % q := by
  simp [shift, hj]

@[simp] theorem shift_zero (q b i : Nat) : shift q b 0 i = i := by
  by_cases hi : i / q < b
  · simpa [shift, hi, Nat.add_comm] using Nat.mod_add_div i q
  · simp [shift, hi]

theorem shift_add (hq : 0 < q) (b j k i : Nat) :
    shift q b k (shift q b j i) = shift q b (j + k) i := by
  by_cases hi : i / q < b
  · have hshift : shift q b j i / q < b := by simpa [shift_div hq] using hi
    calc
      _ = q * (shift q b j i / q) + (shift q b j i % q + k) % q := ite_eq_left hshift
      _ = _ := by rw [shift_div hq, shift_mod hi, Nat.mod_add_mod, Nat.add_assoc]; simp [shift, hi]
  · simp [shift, hi]

theorem shift_reduce (q b j i : Nat) :
    shift q b (j % q) i = shift q b j i := by
  unfold shift
  split <;> simp [Nat.add_mod_mod]

theorem shift_inverse_amount (hq : 0 < q) (j : Nat) : (j + (q - j % q)) % q = 0 := by
  have hj : j % q < q := Nat.mod_lt j hq
  have ha : j % q + (q - j % q) = q := by omega
  rw [← Nat.mod_add_mod, ha, Nat.mod_self]

def shiftPerm (hq : 0 < q) (b j : Nat) : Equiv.Perm Nat where
  toFun := shift q b j
  invFun := shift q b (q - j % q)
  left_inv i := by rw [shift_add hq, ← shift_reduce q b (j + _) i, shift_inverse_amount hq, shift_zero]
  right_inv i := by
    rw [shift_add hq, Nat.add_comm, ← shift_reduce q b (j + _) i,
      shift_inverse_amount hq, shift_zero]

theorem shift_lt (hq : 0 < q) (hb : q * b ≤ n) (j : Nat) (hi : i < n) :
    shift q b j i < n := by
  by_cases hm : i / q < b
  · have hd : shift q b j i / q < b := by simpa [shift_div hq] using hm
    apply lt_of_lt_of_le _ hb
    simpa [Nat.mul_comm] using (Nat.div_lt_iff_lt_mul hq).mp hd
  · simpa [shift, hm] using hi

def rotated (hq : 0 < q) (b j : Nat) (s : Finset Nat) : Finset Nat :=
  s.map (shiftPerm hq b j).toEmbedding

@[simp] theorem mem_rotated (hq : 0 < q) (b j : Nat) (s : Finset Nat) (x : Nat) :
    x ∈ rotated hq b j s ↔ ∃ i ∈ s, shift q b j i = x := by
  simp only [rotated, Finset.mem_map, Equiv.toEmbedding_apply]
  rfl

@[simp] theorem rotated_zero (hq : 0 < q) (b : Nat) (s : Finset Nat) :
    rotated hq b 0 s = s := by
  ext x
  simp

theorem rotated_injective (hq : 0 < q) (b j : Nat) :
    Function.Injective (rotated hq b j) := Finset.map_injective _

theorem rotated_add (hq : 0 < q) (b j k : Nat) (s : Finset Nat) :
    rotated hq b k (rotated hq b j s) = rotated hq b (j + k) s := by
  ext y
  simp only [mem_rotated]
  constructor
  · rintro ⟨_, ⟨i, hi, rfl⟩, rfl⟩
    exact ⟨i, hi, (shift_add hq b j k i).symm⟩
  · rintro ⟨i, hi, rfl⟩
    exact ⟨_, ⟨i, hi, rfl⟩, shift_add hq b j k i⟩

theorem rotated_modEq (hq : 0 < q) (b : Nat) (s : Finset Nat) (hj : j ≡ k [MOD q]) :
    rotated hq b j s = rotated hq b k s := by
  have he (i : Nat) : shift q b j i = shift q b k i := by
    rw [← shift_reduce q b j i, ← shift_reduce q b k i, hj]
  simp only [Finset.ext_iff, mem_rotated, he, forall_const]

theorem shift_anchor (hq : 0 < q) (hi : i / q < b) :
    shift q b (anchor q i) i = q * (i / q) := by
  rw [anchor, shift_reduce, shift, ite_eq_left hi]
  have ha : i % q + (q - i % q) = q := by have := Nat.mod_lt i hq; omega
  rw [ha, Nat.mod_self, Nat.add_zero]

theorem shift_eq_mod (hi : i / q < b) (h : shift q b j i = shift q b k i) : j ≡ k [MOD q] := by
  have hh := congrArg (· % q) h
  rw [shift_mod hi, shift_mod hi] at hh
  exact Nat.ModEq.add_left_cancel' (i % q) hh

theorem displacement_of_shift (hq : 0 < q) (hm : first / q < b) (hj : j < q) :
    displacement q first (shift q b j first) = j := by
  have hsum : first % q + (q - first % q) = q := by have := Nat.mod_lt first hq; omega
  unfold displacement
  rw [shift_mod hm, Nat.mod_add_mod, show first % q + j + (q - first % q) = j + q by omega,
    Nat.add_mod_right, Nat.mod_eq_of_lt hj]

theorem anchor_rotated (hq : 0 < q) (b j : Nat) (s : Finset Nat)
    (hi : i / q < b) (hz : shift q b j i = z) :
    rotated hq b (anchor q i) s = rotated hq b (anchor q z) (rotated hq b j s) := by
  rw [rotated_add]
  apply rotated_modEq
  apply shift_eq_mod hi
  have hzd : z / q = i / q := by rw [← hz, shift_div hq]
  have hzm : z / q < b := hzd ▸ hi
  rw [shift_anchor hq hi, ← shift_add hq, hz, shift_anchor hq hzm, hzd]

def pack : List Nat → Nat
  | [] => 0
  | i :: xs => (1 <<< i) ||| pack xs

@[simp] theorem testBit_pack (xs : List Nat) (i : Nat) :
    (pack xs).testBit i = xs.contains i := by
  induction xs with
  | nil => simp [pack]
  | cons x xs ih =>
    simp [pack, ih, Nat.shiftLeft_eq, Nat.testBit_two_pow, eq_comm]

theorem pack_eq_iff (xs ys : List Nat) : pack xs = pack ys ↔ xs.toFinset = ys.toFinset := by
  constructor
  · intro h
    ext i
    have ht := congrArg (Nat.testBit · i) h
    simpa [List.contains_iff_mem] using congrArg (· = true) ht |>.to_iff
  · intro h
    apply Nat.eq_of_testBit_eq
    intro i
    simp only [testBit_pack]
    apply Bool.eq_iff_iff.mpr
    simpa [List.contains_iff_mem] using Finset.ext_iff.mp h i

theorem rotated_eq_map (hq : 0 < q) (b j : Nat) (xs : List Nat) :
    rotated hq b j xs.toFinset = (xs.map (shift q b j)).toFinset := by
  ext x
  simp

end ThirteenImprovedBinary.Certificate
