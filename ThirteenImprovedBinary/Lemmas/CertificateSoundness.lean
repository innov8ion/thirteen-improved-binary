module

public import ThirteenImprovedBinary.Lemmas.Cycles
public import Mathlib.Data.List.Sublists
import Mathlib.Tactic

public section

/-!
Consequences of a successful check for an individual representative.
-/

namespace ThirteenImprovedBinary.Certificate

theorem mask_eq_pack (q b j : Nat) (word : List Nat) :
    mask q b j word = pack (word.map (shift q b j)) := by
  induction word with
  | nil => rfl
  | cons i word ih => simp [mask, pack, ih]

theorem mask_eq_iff (hq : 0 < q) (b j k : Nat) (xs ys : List Nat) :
    mask q b j xs = mask q b k ys ↔ rotated hq b j xs.toFinset = rotated hq b k ys.toFinset := by
  rw [mask_eq_pack, mask_eq_pack, pack_eq_iff, rotated_eq_map, rotated_eq_map]

theorem pairs_of_increasing (x : Nat) (xs : List Nat) (h : increasing x xs = true) :
    (x :: xs).Pairwise (· < ·) := by
  induction xs generalizing x with
  | nil => simp
  | cons y ys ih =>
    have h' : x < y ∧ increasing y ys = true := by simpa [increasing] using h
    have ht := ih y h'.2
    refine List.pairwise_cons.mpr ⟨?_, ht⟩
    intro i hi
    rcases List.mem_cons.mp hi with rfl | hi
    · exact h'.1
    · exact h'.1.trans ((List.pairwise_cons.mp ht).1 _ hi)

theorem mem_choose_of_sublist {xs ys : List Nat} (h : List.Sublist ys xs) :
    ys ∈ choose xs ys.length := by
  induction h with
  | slnil => simp [choose]
  | @cons zs ts x _ ih =>
    cases zs with
    | nil => simp [choose]
    | cons y zs =>
      simp only [List.length_cons, choose, List.mem_append]
      exact Or.inr (by simpa only [List.length_cons] using ih)
  | cons_cons x _ ih =>
    simp only [List.length_cons, choose, List.mem_append, List.mem_map]
    exact Or.inl ⟨_, ih, rfl⟩

theorem allAnchors_sound (hc : allAnchors q b xs f = true) (hi : i ∈ xs) (hm : i / q < b) :
    f (anchor q i) = true := by
  have hh := List.all_eq_true.mp hc i hi
  simpa [hm] using hh

structure ValidWord {q : Nat} (hq : 0 < q) (b n w t : Nat) (owners distances : Table)
    (index p : Nat) (word : List Nat) : Prop where
  weight : word.length = w
  nodup : word.Nodup
  bounded : ∀ i ∈ word, i < n
  periodPos : 0 < p
  moving : ∃ i ∈ word, i / q < b
  noFix : ∀ j, 0 < j → j < p → rotated hq b j word.toFinset ≠ word.toFinset
  owner : ∀ i ∈ word, i / q < b → owners.lookup (mask q b (anchor q i) word) = index
  distance : ∀ xs : List Nat, List.Sublist xs word → xs.length = t → ∀ i ∈ xs, i / q < b →
    distances.lookup (mask q b (anchor q i) xs) = mask q b (anchor q i) word

theorem checkWord_sound (hq : 0 < q)
    (h : checkWord q b n w t owners distances index p word = true) :
    ValidWord hq b n w t owners distances index p word := by
  cases word with
  | nil => simp [checkWord] at h
  | cons first tail =>
    simp only [checkWord, Bool.and_eq_true, beq_iff_eq, Nat.blt_eq, Nat.ble_eq,
      List.all_eq_true] at h
    rcases h with ⟨⟨⟨⟨⟨⟨⟨⟨hw, hb⟩, hi⟩, hp⟩, hq'⟩, hm⟩, hf⟩, ho⟩, hd⟩
    have hn := (pairs_of_increasing first tail hi).imp (fun hlt => Nat.ne_of_lt hlt)
    refine ⟨hw, hn, hb, hp, ⟨first, by simp, hm⟩, ?_, ?_, ?_⟩
    · intro j hj hjp hf'
      have hfirst : first ∈ (first :: tail).toFinset := by simp
      let y := shift q b j first
      have hy : y ∈ first :: tail := by
        have hrot : y ∈ rotated hq b j (first :: tail).toFinset :=
          (mem_rotated hq b j _ y).2 ⟨first, hfirst, rfl⟩
        rw [hf'] at hrot
        exact List.mem_toFinset.mp hrot
      have he : y / q = first / q := shift_div hq b j first
      have hj' : displacement q first y = j :=
        displacement_of_shift hq hm (hjp.trans_le hq')
      unfold periodValid at hf
      have H := List.all_eq_true.mp hf y hy
      simp only [he, beq_self_eq_true, ite_true, hj', Bool.or_eq_true, beq_iff_eq,
        Nat.ble_eq, bne_iff_ne] at H
      rcases H with (hz | hg) | hmask
      · omega
      · omega
      · apply hmask
        exact (mask_eq_iff hq b j 0 _ _).mpr (by simpa using hf')
    · intro i hm' hi'
      exact beq_iff_eq.mp (allAnchors_sound ho hm' hi')
    · intro xs hs ht i hi' hm'
      exact beq_iff_eq.mp (allAnchors_sound (hd xs (ht ▸ mem_choose_of_sublist hs)) hi' hm')

theorem moving_lt {s : Finset Nat} (hq : 0 < q) (hs : t > n - q * b)
    (hbound : ∀ i ∈ s, i < n) (hcard : s.card = t) : ∃ i ∈ s, i / q < b := by
  by_contra! hbad
  have hsubset : s ⊆ Finset.Ico (q * b) n := by
    intro i hi
    have H : ¬ i / q < b := not_lt.mpr (hbad i hi)
    rw [Nat.div_lt_iff_lt_mul hq, Nat.mul_comm] at H
    exact Finset.mem_Ico.mpr ⟨Nat.le_of_not_gt H, hbound i hi⟩
  have H := Finset.card_le_card hsubset
  rw [Nat.card_Ico, hcard] at H
  omega

theorem rotated_subset_filter (hq : 0 < q) (b j : Nat) (xs : List Nat)
    (hsub : s ⊆ rotated hq b j xs.toFinset) :
    rotated hq b j (xs.filter (fun i => shift q b j i ∈ s)).toFinset = s := by
  ext x
  simp only [mem_rotated, List.mem_toFinset, List.mem_filter, decide_eq_true_eq]
  constructor
  · rintro ⟨i, ⟨_, hin⟩, rfl⟩
    exact hin
  · intro hx
    obtain ⟨i, hi, he⟩ := (mem_rotated hq b j xs.toFinset x).mp (hsub hx)
    exact ⟨i, ⟨List.mem_toFinset.mp hi, he ▸ hx⟩, he⟩

end ThirteenImprovedBinary.Certificate
