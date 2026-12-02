module

public import ThirteenImprovedBinary.Defs
public import ThirteenImprovedBinary.Lemmas.CertificateSoundness
import Mathlib.Tactic

public section

/-!
Disjoint cyclic orbits, subset packing, and the conversion to Mathlib Hamming distance.
-/

namespace ThirteenImprovedBinary.Certificate

section Orbit

variable {q : Nat} {hq : 0 < q}

theorem mask_eq_pack_finset (hq : 0 < q) {b j : Nat} {xs : List Nat} {s : Finset Nat}
    (h : rotated hq b j xs.toFinset = s) : mask q b j xs = pack s.toList := by
  rw [mask_eq_pack, pack_eq_iff, ← rotated_eq_map hq, h, Finset.toList_toFinset]

theorem anchored_owner (hv : ValidWord hq b n w t owners distances index p word)
    {j : Nat} {u : Finset Nat} {z : Nat} (hu : rotated hq b j word.toFinset = u)
    (hz : z ∈ u) (hm : z / q < b) :
    owners.lookup (pack (rotated hq b (anchor q z) u).toList) = index := by
  rw [← hu] at hz
  obtain ⟨i, hi, hs⟩ := (mem_rotated hq b j _ z).mp hz
  have he : i / q = z / q := by rw [← hs, shift_div hq]
  have him : i / q < b := he ▸ hm
  have ho := hv.owner i (List.mem_toFinset.mp hi) him
  have hn := anchor_rotated hq b j word.toFinset him hs
  rw [hu] at hn
  rwa [← mask_eq_pack_finset hq hn]

theorem anchored_distance (hv : ValidWord hq b n w t owners distances index p word)
    {j : Nat} {u s : Finset Nat} {z : Nat} (hu : rotated hq b j word.toFinset = u)
    (hsub : s ⊆ u) (hc : s.card = t) (hz : z ∈ s) (hm : z / q < b) :
    distances.lookup (pack (rotated hq b (anchor q z) s).toList) =
      pack (rotated hq b (anchor q z) u).toList := by
  let xs := word.filter (fun i => shift q b j i ∈ s)
  have hs : rotated hq b j xs.toFinset = s :=
    rotated_subset_filter hq b j word (hu ▸ hsub)
  have hxs : List.Sublist xs word := List.filter_sublist
  have hlen : xs.length = t := by
    rw [← List.toFinset_card_of_nodup (hxs.nodup hv.nodup), ← Finset.card_map (shiftPerm hq b j).toEmbedding]
    exact hc ▸ congrArg Finset.card hs
  rw [← hs] at hz
  obtain ⟨i, hi, he⟩ := (mem_rotated hq b j _ z).mp hz
  have hdiv : i / q = z / q := by rw [← he, shift_div hq]
  have him : i / q < b := hdiv ▸ hm
  have hD := hv.distance xs hxs hlen i (List.mem_toFinset.mp hi) him
  have ha := anchor_rotated hq b j xs.toFinset him he
  have hw := anchor_rotated hq b j word.toFinset him he
  rw [hs] at ha
  rw [hu] at hw
  simpa only [mask_eq_pack_finset hq ha, mask_eq_pack_finset hq hw] using hD

def orbitSlice (hq : 0 < q) (b : Nat) (row : Nat × List Nat) : Finset (Finset Nat) :=
  (Finset.range row.1).image (fun j => rotated hq b j row.2.toFinset)

theorem mem_orbitSlice (hq : 0 < q) (b : Nat) (row : Nat × List Nat) (s : Finset Nat) :
    s ∈ orbitSlice hq b row ↔ ∃ j < row.1, rotated hq b j row.2.toFinset = s := by
  simp [orbitSlice, Finset.mem_image]

theorem orbitSlice_card (hv : ValidWord hq b n w t owners distances index p word) :
    (orbitSlice hq b (p, word)).card = p := by
  change ((Finset.range p).image _).card = p
  conv_rhs => rw [← Finset.card_range p]
  rw [Finset.card_image_iff]
  intro j hj k hk he
  simp only [Finset.mem_coe, Finset.mem_range] at hj hk
  by_contra hn
  rcases lt_or_gt_of_ne hn with h | h
  · apply hv.noFix (k-j) (by omega) (by omega)
    apply rotated_injective hq b j
    rw [rotated_add, show k-j+j=k by omega]
    exact he.symm
  · apply hv.noFix (j-k) (by omega) (by omega)
    apply rotated_injective hq b k
    rw [rotated_add, show j-k+k=j by omega]
    exact he

theorem distinct_owners (ha : ValidWord hq b n w t owners distances a p word)
    (hb : ValidWord hq b n w t owners distances a' p' word') (hn : a ≠ a') :
    Disjoint (orbitSlice hq b (p, word)) (orbitSlice hq b (p', word')) := by
  apply Finset.disjoint_left.mpr
  intro s hs ht
  obtain ⟨j, _, hjs⟩ := (mem_orbitSlice hq b _ s).mp hs
  obtain ⟨k, _, hks⟩ := (mem_orbitSlice hq b _ s).mp ht
  obtain ⟨i, hi, hm⟩ := ha.moving
  let z := shift q b j i
  have hzs : z ∈ s := hjs ▸ (mem_rotated hq b j _ z).2 ⟨i, List.mem_toFinset.mpr hi, rfl⟩
  have hzm : z / q < b := by simpa [z, shift_div hq] using hm
  exact hn ((anchored_owner ha hjs hzs hzm).symm.trans (anchored_owner hb hks hzs hzm))

theorem weight_of_rotated (hv : ValidWord hq b n w t owners distances index p word)
    (h : rotated hq b j word.toFinset = s) : s.card = w := by
  rw [← h, rotated, Finset.card_map, List.toFinset_card_of_nodup hv.nodup, hv.weight]

theorem bound_of_rotated (hv : ValidWord hq b n w t owners distances index p word)
    (hb : q * b ≤ n) (h : rotated hq b j word.toFinset = s) :
    ∀ i ∈ s, i < n := by
  intro i hi
  rw [← h] at hi
  obtain ⟨a, ha, rfl⟩ := (mem_rotated hq b j _ i).mp hi
  exact shift_lt hq hb j (hv.bounded a (List.mem_toFinset.mp ha))

theorem intersection_lt (ha : ValidWord hq b n w t owners distances a p word)
    (hb : ValidWord hq b n w t owners distances a' p' word')
    (hblocks : q * b ≤ n) (ht : t > n - q * b)
    (hu : rotated hq b j word.toFinset = u) (hv : rotated hq b k word'.toFinset = v)
    (hne : u ≠ v) : (u ∩ v).card < t := by
  by_contra! hc
  obtain ⟨s, hs, hcard⟩ := Finset.exists_subset_card_eq hc
  have hsu : s ⊆ u := hs.trans Finset.inter_subset_left
  have hsv : s ⊆ v := hs.trans Finset.inter_subset_right
  obtain ⟨z, hz, hm⟩ := moving_lt hq ht (fun i hi => bound_of_rotated ha hblocks hu i (hsu hi)) hcard
  have hU := anchored_distance ha hu hsu hcard hz hm
  have hV := anchored_distance hb hv hsv hcard hz hm
  have hpack := hU.symm.trans hV
  have hrot := (pack_eq_iff _ _).1 hpack
  simp only [Finset.toList_toFinset] at hrot
  exact hne (rotated_injective hq b _ hrot)

end Orbit

def binaryWord (n : Nat) (s : Finset Nat) (i : Fin n) : Fin 2 :=
  if i.val ∈ s then 1 else 0

def finiteRestriction (n : Nat) (s : Finset Nat) : Finset (Fin n) :=
  Finset.univ.filter (fun i => i.val ∈ s)

theorem restriction_map (hn : ∀ i ∈ s, i < n) :
    (finiteRestriction n s).map Fin.valEmbedding = s := by
  ext i
  simp only [Finset.mem_map, finiteRestriction, Finset.mem_filter, Finset.mem_univ, true_and,
    Fin.valEmbedding_apply]
  exact ⟨fun ⟨_, h, he⟩ => he ▸ h, fun h => ⟨⟨i, hn i h⟩, h, rfl⟩⟩

theorem restriction_card (hn : ∀ i ∈ s, i < n) : (finiteRestriction n s).card = s.card := by
  rw [← Finset.card_map Fin.valEmbedding, restriction_map hn]

theorem binaryWeight (hs : ∀ i ∈ s, i < n) : hammingNorm (binaryWord n s) = s.card := by
  rw [hammingNorm, ← restriction_card hs]
  congr 1
  ext i
  by_cases h : i.val ∈ s <;> simp [binaryWord, finiteRestriction, h]

theorem binaryDistance (hs : ∀ i ∈ s, i < n) (ht : ∀ i ∈ t, i < n) :
    hammingDist (binaryWord n s) (binaryWord n t) + 2 * (s ∩ t).card = s.card + t.card := by
  have hfilter : (Finset.univ.filter (fun i => binaryWord n s i ≠ binaryWord n t i)) =
      finiteRestriction n ((s \ t) ∪ (t \ s)) := by
    ext i
    simp only [finiteRestriction, Finset.mem_filter, Finset.mem_univ, true_and, Finset.mem_union,
      Finset.mem_sdiff]
    by_cases hsi : i.val ∈ s <;> by_cases hti : i.val ∈ t <;>
      simp [binaryWord, hsi, hti]
  have hbound : ∀ i ∈ (s \ t) ∪ (t \ s), i < n := by
    simp only [Finset.mem_union, Finset.mem_sdiff]
    rintro i (⟨hi, _⟩ | ⟨hi, _⟩)
    · exact hs i hi
    · exact ht i hi
  have hd : Disjoint (s \ t) (t \ s) := by
    apply Finset.disjoint_left.mpr
    intro i hi hj
    exact (Finset.mem_sdiff.mp hi).2 (Finset.mem_sdiff.mp hj).1
  rw [hammingDist, hfilter, restriction_card hbound, Finset.card_union_of_disjoint hd]
  have hl := Finset.card_sdiff_add_card_inter s t
  have hr := Finset.card_sdiff_add_card_inter t s
  rw [Finset.inter_comm] at hr
  omega

theorem binaryWord_injOn (n : Nat) :
    Set.InjOn (binaryWord n) {s | ∀ i ∈ s, i < n} := by
  intro s hs t ht he
  ext i
  by_cases hi : i < n
  · have H := congrFun he (⟨i, hi⟩ : Fin n)
    by_cases hsi : i ∈ s <;> by_cases hti : i ∈ t <;> simp [binaryWord, hsi, hti] at H ⊢
  · exact ⟨fun h => False.elim (hi (hs i h)), fun h => False.elim (hi (ht i h))⟩

theorem checkRows_append (xs ys : List (Nat × List Nat)) :
    checkRows q b n w t owners distances start (xs ++ ys) =
      (checkRows q b n w t owners distances start xs &&
        checkRows q b n w t owners distances (start+xs.length) ys) := by
  simp [checkRows, List.zipIdx_append, List.all_append]

theorem valid_of_checkRows (hq : 0 < q) {rows : List (Nat × List Nat)}
    (h : checkRows q b n w t owners distances 0 rows = true) (i : Fin rows.length) :
    ValidWord hq b n w t owners distances i rows[i.val].1 rows[i.val].2 := by
  have hm : (rows[i.val], i.val) ∈ rows.zipIdx :=
    List.mk_mem_zipIdx_iff_getElem?.mpr (List.getElem?_eq_getElem i.isLt)
  exact checkWord_sound hq (List.all_eq_true.mp h _ hm)

theorem sum_periods (rows : List (Nat × List Nat)) :
    (∑ i : Fin rows.length, rows[i.val].1) = (rows.map Prod.fst).sum := by
  induction rows with
  | nil => simp
  | cons r rows ih =>
    simp [Fin.sum_univ_succ, ih]

/-- Turn a checked list of cyclic witnesses into a binary code of the advertised size. -/
theorem code_of_checkRows (hq : 0 < q) (hb : q * b ≤ n) (ht : n - q * b < t)
    (hd : d + 2*t ≤ 2*w+2) {rows : List (Nat × List Nat)}
    (h : checkRows q b n w t owners distances 0 rows = true)
    (hsize : (rows.map Prod.fst).sum = m) :
    HasCode n d w m := by
  let slices := fun i : Fin rows.length => orbitSlice hq b rows[i.val]
  let support := Finset.univ.biUnion slices
  have hv := valid_of_checkRows hq h
  have hm : ∀ s ∈ support, ∃ i : Fin rows.length, ∃ j < rows[i.val].1,
      rotated hq b j rows[i.val].2.toFinset = s := by
    intro s hs
    simp only [support, Finset.mem_biUnion, Finset.mem_univ, true_and, slices, mem_orbitSlice] at hs
    exact hs
  have hbound : ∀ s ∈ support, ∀ i ∈ s, i < n := by
    intro s hs
    obtain ⟨i, j, _, he⟩ := hm s hs
    exact bound_of_rotated (hv i) hb he
  have hweight : ∀ s ∈ support, s.card = w := by
    intro s hs
    obtain ⟨i, j, _, he⟩ := hm s hs
    exact weight_of_rotated (hv i) he
  have hdisjoint : ((Finset.univ : Finset (Fin rows.length)) : Set (Fin rows.length)).PairwiseDisjoint slices := by
    intro i _ j _ hne
    exact distinct_owners (hv i) (hv j) (fun he => hne (Fin.ext he))
  have hcard : support.card = m := by
    change (Finset.univ.biUnion slices).card = m
    calc
      _ = ∑ i : Fin rows.length, (slices i).card := Finset.card_biUnion hdisjoint
      _ = ∑ i : Fin rows.length, rows[i.val].1 :=
        Finset.sum_congr rfl fun i _ => orbitSlice_card (hv i)
      _ = (rows.map Prod.fst).sum := sum_periods rows
      _ = m := hsize
  let code := support.image (binaryWord n)
  refine ⟨code, (Finset.card_image_iff.mpr ((binaryWord_injOn n).mono hbound)).trans hcard, ?_, ?_⟩
  · intro c hc
    obtain ⟨s, hs, rfl⟩ := Finset.mem_image.mp hc
    exact (binaryWeight (hbound s hs)).trans (hweight s hs)
  · intro c hc c' hc' hne
    obtain ⟨s, hs, rfl⟩ := Finset.mem_image.mp (Finset.mem_coe.mp hc)
    obtain ⟨s', hs', rfl⟩ := Finset.mem_image.mp (Finset.mem_coe.mp hc')
    obtain ⟨i, j, _, hj⟩ := hm s hs
    obtain ⟨i', j', _, hj'⟩ := hm s' hs'
    have hi := intersection_lt (hv i) (hv i') hb ht hj hj' (fun he => hne (congrArg (binaryWord n) he))
    have hdist := binaryDistance (hbound s hs) (hbound s' hs')
    rw [hweight s hs, hweight s' hs'] at hdist
    omega

end ThirteenImprovedBinary.Certificate
