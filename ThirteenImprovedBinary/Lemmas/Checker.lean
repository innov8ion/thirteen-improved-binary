module

public import Init

@[expose] public section

/-!
Computable checks for cyclic code certificates.
-/

namespace ThirteenImprovedBinary.Certificate

/-- A deterministic lookup table. A block packs up to 32 keys and values in separate
64-bit fields. The soundness argument uses only the lookup results. -/
inductive Table where
  | block (entries keys values : Nat)
  | split (cut : Nat) (before after : Table)

def field (packed index : Nat) : Nat := (packed >>> (64 * index)) % 18446744073709551616

def lookupBlock (key keys values : Nat) : Nat → Nat → Nat → Nat
  | 0, low, _ => field values low
  | fuel + 1, low, high =>
    if Nat.blt low high then
      let middle := (low + high) / 2
      if Nat.blt key (field keys (middle + 1)) then lookupBlock key keys values fuel low middle
      else lookupBlock key keys values fuel (middle + 1) high
    else field values low

def Table.lookup (key : Nat) : Table → Nat
  | .block entries keys values => lookupBlock key keys values 5 0 (entries - 1)
  | .split cut before after =>
    if Nat.blt key cut then before.lookup key else after.lookup key

def choose (xs : List Nat) (k : Nat) : List (List Nat) :=
  match xs with
  | [] => if k == 0 then [[]] else []
  | x :: tail =>
    match k with
    | 0 => [[]]
    | k + 1 => (choose tail k).map (x :: ·) ++ choose tail (k + 1)

/-- Rotate each of the first `b` consecutive blocks of size `q`. -/
def shift (q b j i : Nat) : Nat :=
  if i / q < b then q * (i / q) + (i % q + j) % q else i

def mask (q b j : Nat) : List Nat → Nat
  | [] => 0
  | i :: xs => (1 <<< shift q b j i) ||| mask q b j xs

def anchor (q i : Nat) : Nat := (q - i % q) % q

def allAnchors (q b : Nat) (xs : List Nat) (check : Nat → Bool) : Bool :=
  xs.all fun i => if i / q < b then check (anchor q i) else true

def increasing (head : Nat) : List Nat → Bool
  | [] => true
  | i :: tail => Nat.blt head i && increasing i tail

def displacement (q first i : Nat) : Nat := (i % q + (q - first % q)) % q

/-- An earlier rotation fixing the word must send its first coordinate to another
coordinate in the same block. Check exactly those possible displacements. -/
def periodValid (q b p : Nat) (first : Nat) (word : List Nat) : Bool :=
  let original := mask q b 0 word
  word.all fun i =>
    if i / q == first / q then
      let j := displacement q first i
      j == 0 || Nat.ble p j || mask q b j word != original
    else true

/-- Check a word and the distance records for rotations taking a selected coordinate
to the start of its cycle. The owner table identifies the representative of a word,
and the distance table identifies the word containing each normalized subset. -/
def checkWord (q b n w t : Nat) (owners distances : Table)
    (index p : Nat) (word : List Nat) : Bool :=
  match word with
  | [] => false
  | first :: tail =>
    word.length == w && word.all (Nat.blt · n) && increasing first tail &&
    Nat.blt 0 p && Nat.ble p q && Nat.blt (first / q) b &&
    periodValid q b p first word &&
    allAnchors q b word (fun j => owners.lookup (mask q b j word) == index) &&
    (choose word t).all fun subset =>
      allAnchors q b subset fun j =>
        distances.lookup (mask q b j subset) == mask q b j word

def checkRows (q b n w t : Nat) (owners distances : Table) (start : Nat)
    (rows : List (Nat × List Nat)) : Bool :=
  (rows.zipIdx start).all fun ((period, word), index) =>
    checkWord q b n w t owners distances index period word

def singletonOwners : Table := .block 1 0 0

def singletonDistances : Table := .block 1 0 1

theorem checker_accepts_singleton_orbit :
    checkRows 3 1 3 1 1 singletonOwners singletonDistances 0 [(3, [0])] = true := by
  decide +kernel

theorem checker_rejects_wrong_subset_record :
    checkRows 3 1 3 1 1 singletonOwners (.block 1 0 0) 0 [(3, [0])] = false := by
  decide +kernel

theorem checker_rejects_wrong_owner :
    checkRows 3 1 3 1 1 (.block 1 0 1) singletonDistances 0 [(3, [0])] = false := by
  decide +kernel

end ThirteenImprovedBinary.Certificate
