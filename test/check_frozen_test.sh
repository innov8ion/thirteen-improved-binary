#!/usr/bin/env bash
set -uo pipefail

# Tests for scripts/check-frozen.py, in a throwaway repository. Lean is not needed.
# Usage: test/check_frozen_test.sh

script="$(cd "$(dirname "$0")/.." && pwd)/scripts/check-frozen.py"
work=$(mktemp -d "${TMPDIR:-/tmp}/check-frozen-test.XXXXXX")
trap 'rm -rf "$work"' EXIT
export GIT_AUTHOR_NAME=test GIT_AUTHOR_EMAIL=test@example.invalid
export GIT_COMMITTER_NAME=test GIT_COMMITTER_EMAIL=test@example.invalid

failures=0
ok() { echo "ok    $1"; }
bad() { echo "FAIL  $1"; failures=$((failures + 1)); }
expect() { if [ "$2" = "$3" ]; then ok "$1"; else bad "$1 (got '$2', wanted '$3')"; fi; }
shows() { case "$out" in *"$2"*) ok "$1" ;; *) bad "$1 (output lacks '$2')" ;; esac; }

repo="$work/repo"
A="$repo/P/Lemmas/A.lean"
C="$repo/P/Lemmas/C.lean"
mkdir -p "$repo/P/Lemmas"
cd "$repo" && git init -q

# The skeleton at the freeze: statements fixed, proofs open.
cat > "$A" <<'EOF'
module

namespace P

/-- Twice a number. -/
def double (n : Nat) : Nat := n + n

@[simp]
theorem double_zero : double 0 = 0 := by
  sorry

theorem double_le (n : Nat) (h : 0 < n)
    (k : Nat := 0) :
    n ≤ double n := by
  sorry

instance : Inhabited Nat := ⟨0⟩

theorem cases_on : ∀ n : Nat, n = n
  | 0 => by sorry
  | _ + 1 => by sorry

end P
EOF
# Syntax that is easy to misread.
cat > "$C" <<'EOF'
module

namespace P

theorem with_let (n : Nat) : let m := n + 1; m > n := by
  sorry

theorem with_match (b : Bool) :
    match b with
    | true => 1 = 1
    | false => 2 = 2 := by
  sorry

@[aesop unsafe [constructors]] theorem nested_attr : 1 = 1 := by sorry

@[simp]
theorem attr_above : 2 = 2 := by sorry

instance instDec : Decidable (3 = 3) := by sorry

def witness : { x : Nat // x = x } := ⟨0, by sorry⟩

def quoteChar : Char := '"'

theorem after_quote : 4 = 4 := by sorry

def usesOpen : Nat :=
  open Nat in
  succ 0

end P
EOF
printf 'theorem pinned : True := trivial\n' > Challenge.lean
git add -A && git commit -q -m "Freeze"
freeze=$(git rev-parse HEAD)

run() { out=$(cd "$repo" && python3 -I "$script" "$@" 2>&1); code=$?; }
restore() { git -C "$repo" checkout -q "$freeze" -- P/Lemmas; }
edit() { # file, sed expression: change one thing in a fresh copy of the frozen files
  restore; sed -i.bak "$2" "$1"; rm -f "$1.bak"
  if git -C "$repo" diff --quiet -- "$1"; then bad "the edit '$2' changed nothing in $(basename "$1")"; fi
}
place() { # where, file, pattern, text: put text before or after the first line matching pattern
  restore
  python3 -I - "$1" "$2" "$3" "$4" <<'PY' || { bad "could not insert text into $2"; return; }
import re, sys
where, path, pattern, text = sys.argv[1:5]
lines = open(path, encoding="utf-8").read().split("\n")
for i, line in enumerate(lines):
    if re.search(pattern, line):
        lines[i + (where == "after") : i + (where == "after")] = text.split("\n")
        break
else:
    sys.exit(f"no line matches {pattern}")
open(path, "w", encoding="utf-8").write("\n".join(lines))
PY
}
insert_after() { place after "$@"; }
insert_before() { place before "$@"; }
inserted() { # description, file, text that must now be in the file
  if grep -qF -- "$3" "$2"; then ok "$1"; else bad "$1 (the text was not inserted)"; fi
}

run "$freeze"
expect "nothing changed exits 0" "$code" 0
shows "the frozen declarations are counted" "A.lean: 5 frozen declaration(s) unchanged"
shows "every declaration in the tricky file is found" "C.lean: 9 frozen declaration(s) unchanged"
case "$out" in *Challenge.lean*) bad "Challenge.lean is left to the audit pin" ;; *) ok "Challenge.lean is left to the audit pin" ;; esac

# --- allowed: proofs filled in, a helper added, comments and spacing changed ---
cat > "$A" <<'EOF'
module

namespace P

/-- Twice a number, restated. -/
def double (n : Nat) : Nat := n + n

-- a helper the prover needed
theorem helper (n : Nat) : n ≤ n + n := Nat.le_add_right n n

@[simp]
theorem double_zero : double 0 = 0 := by
  rfl

theorem double_le (n : Nat) (h : 0 < n) (k : Nat := 0) :
    n ≤ double n := by
  exact helper n

instance : Inhabited Nat := ⟨0⟩

theorem cases_on : ∀ n : Nat, n = n
  | 0 => rfl
  | _ + 1 => rfl

end P
EOF
run "$freeze"
expect "finished proofs and a new helper exit 0" "$code" 0
shows "the added helper is counted" "1 added"

# --- not allowed: the statement itself ---
edit "$A" 's/(h : 0 < n)/(h : 5 < n)/'; run "$freeze"
expect "a changed hypothesis exits 1" "$code" 1
shows "the changed theorem is named" "changed: theorem P.double_le"
shows "the new text is shown" "5 < n"
edit "$A" 's/double 0 = 0/double 0 = double 0/'; run "$freeze"
expect "a changed conclusion exits 1" "$code" 1
edit "$A" 's/(k : Nat := 0)/(k : Nat := 1)/'; run "$freeze"
expect "a changed default value in a binder exits 1" "$code" 1
edit "$A" 's/def double (n : Nat) : Nat := n + n/def double (n : Nat) : Nat := n/'; run "$freeze"
expect "a changed definition body exits 1" "$code" 1
shows "the changed definition is named" "changed: def P.double"
edit "$A" 's/∀ n : Nat, n = n/∀ n : Nat, n ≤ n/'; run "$freeze"
expect "a changed statement of a proof by cases exits 1" "$code" 1
edit "$A" '/^@\[simp\]$/d'; run "$freeze"
expect "a dropped attribute exits 1" "$code" 1
edit "$A" 's/Inhabited Nat := ⟨0⟩/Inhabited Nat := ⟨1⟩/'; run "$freeze"
expect "a changed instance exits 1" "$code" 1
edit "$A" 's/theorem double_zero/theorem double_zero_renamed/'; run "$freeze"
expect "a renamed theorem exits 1" "$code" 1
shows "the missing theorem is named" "removed or renamed: theorem P.double_zero"
restore; rm "$A"; run "$freeze"
expect "a deleted file exits 1" "$code" 1

# --- not allowed: the context a frozen statement is read in ---
insert_after "$A" '^namespace P' 'variable (h : False)'; run "$freeze"
inserted "the variable line is in the file" "$A" "variable (h : False)"
expect "a variable added above frozen statements exits 1" "$code" 1
shows "the changed context is reported" "the context above it changed"
insert_after "$A" '^namespace P' 'open Nat'; run "$freeze"
expect "an open added above frozen statements exits 1" "$code" 1
shows "the open line is the reason" "open Nat"
insert_after "$A" '^namespace P' 'local notation "double" => Nat.succ'; run "$freeze"
expect "a notation added above frozen statements exits 1" "$code" 1
shows "the notation line is the reason" "local notation"
insert_after "$A" '^namespace P' 'attribute [-instance] instInhabitedNat'; run "$freeze"
expect "an instance removed above frozen statements exits 1" "$code" 1
shows "the removed instance is the reason" "attribute [-instance]"
edit "$A" 's/^namespace P$/namespace Q/'; run "$freeze"
expect "a renamed namespace exits 1" "$code" 1

# An instance added above frozen statements is context, wherever it is put.
insert_after "$A" '^namespace P' 'local instance helperInst : Inhabited Nat := ⟨1⟩'; run "$freeze"
expect "a local instance added above frozen statements exits 1" "$code" 1
shows "the added instance is the reason" "helperInst"
insert_after "$A" '^namespace P' 'section Helper
instance leaky : Inhabited Nat := ⟨2⟩
end Helper'; run "$freeze"
expect "an instance in a closed section still counts, since it outlives the section" "$code" 1
insert_after "$A" '^namespace P' 'section Helper
local instance contained : Inhabited Nat := ⟨3⟩
theorem helper6 : True := trivial
end Helper'; run "$freeze"
expect "a local instance in its own closed section exits 0" "$code" 0
insert_after "$A" '^theorem cases_on' 'PLACEHOLDER'; sed -i.bak '/^PLACEHOLDER$/d' "$A"; rm -f "$A.bak"
printf '\ninstance afterAll : Inhabited Bool := ⟨true⟩\n' >> "$A"; run "$freeze"
expect "an instance added below every frozen statement exits 0" "$code" 0

# Options: one that changes how statements are read, and one that does not.
insert_after "$A" '^namespace P' 'set_option autoImplicit true'; run "$freeze"
expect "'set_option autoImplicit' above frozen statements exits 1" "$code" 1
insert_after "$A" '^namespace P' 'set_option maxHeartbeats 400000'; run "$freeze"
expect "'set_option maxHeartbeats' above frozen statements exits 0" "$code" 0

# A helper in a dotted namespace, closed one name at a time, must not close the namespace around it.
insert_after "$A" '^namespace P' 'namespace H.K
theorem hk : True := trivial
end K
end H'; run "$freeze"
inserted "the dotted helper namespace is in the file" "$A" "theorem hk"
expect "a helper in a dotted namespace closed in two steps exits 0" "$code" 0

# A mutual block has its own 'end', which must not close the namespace.
insert_after "$A" '^namespace P' 'mutual
theorem m1 : True := trivial
theorem m2 : True := trivial
end'; run "$freeze"
inserted "the mutual block is in the file" "$A" "theorem m2"
expect "a helper mutual block exits 0" "$code" 0
shows "its helpers are counted" "2 added"

# --- allowed: a helper with its own context, kept away from the frozen statements ---
insert_after "$A" '^namespace P' 'section Helper
variable (m : Nat)
open Nat
theorem helper2 : m = m := rfl
end Helper'; run "$freeze"
inserted "the helper section is in the file" "$A" "theorem helper2 : m = m"
expect "a helper in its own closed section exits 0" "$code" 0
insert_after "$A" '^namespace P' 'open Nat in
theorem helper3 : succ 0 = 1 := rfl'; run "$freeze"
inserted "the 'open ... in' helper is in the file" "$A" "theorem helper3"
expect "a helper under 'open ... in' exits 0" "$code" 0
insert_before "$A" '^theorem double_zero' 'set_option maxHeartbeats 400000 in'; run "$freeze"
inserted "the set_option line is in the file" "$A" "set_option maxHeartbeats 400000 in"
expect "'set_option ... in' between an attribute and its theorem exits 0" "$code" 0
insert_after "$A" '^def double' 'example : double 1 = 2 := rfl
omit [Inhabited Nat] in
theorem helper4 : True := trivial
noncomputable section
theorem helper5 : True := trivial
end'; run "$freeze"
inserted "the example and sections are in the file" "$A" "theorem helper5"
expect "an example, 'omit ... in' and a noncomputable section after a definition exit 0" "$code" 0

# --- syntax that is easy to misread ---
edit "$C" 's/let m := n + 1; m > n/let m := n + 2; m > n/'; run "$freeze"
expect "a change inside a 'let' in a statement exits 1" "$code" 1
shows "that theorem is the one named" "changed: theorem P.with_let"
edit "$C" 's/let m := n + 1; m > n/let m := n + 1; m ≥ n/'; run "$freeze"
expect "a change after a 'let' in a statement exits 1" "$code" 1
edit "$C" 's/| false => 2 = 2/| false => 2 = 3/'; run "$freeze"
expect "a change inside a 'match' in a statement exits 1" "$code" 1
shows "that theorem is the one named" "changed: theorem P.with_match"
edit "$C" 's/theorem nested_attr : 1 = 1/theorem nested_attr : 1 = 2/'; run "$freeze"
expect "a theorem behind an attribute with nested brackets is frozen" "$code" 1
shows "that theorem is the one named" "changed: theorem P.nested_attr"
edit "$C" 's/theorem after_quote : 4 = 4/theorem after_quote : 4 = 5/'; run "$freeze"
expect "a theorem after a quote character is still read" "$code" 1
edit "$C" 's/  succ 0/  succ 1/'; run "$freeze"
expect "a change after 'open ... in' inside a definition exits 1" "$code" 1
edit "$C" 's/Decidable (3 = 3) := by sorry/Decidable (3 = 3) := inferInstance/'; run "$freeze"
expect "filling the gap in an instance exits 0" "$code" 0
edit "$C" 's/⟨0, by sorry⟩/⟨0, rfl⟩/'; run "$freeze"
expect "filling the gap in a definition that carries a proof exits 0" "$code" 0
edit "$C" 's/Decidable (3 = 3) := by sorry/Decidable (3 = 4) := inferInstance/'; run "$freeze"
expect "changing the type of an instance with a gap exits 1" "$code" 1
edit "$C" 's/def witness : { x : Nat \/\/ x = x }/def witness : { x : Nat \/\/ x = 0 }/'; run "$freeze"
expect "changing the type of a definition with a gap exits 1" "$code" 1
restore

# --- the same name in two namespaces, with a helper added above the first ---
cat > "$repo/P/Lemmas/D.lean" <<'EOF'
namespace One
theorem aux : 1 = 1 := by sorry
end One
namespace Two
theorem aux : 2 = 2 := by sorry
end Two
EOF
git -C "$repo" add -A && git -C "$repo" commit -q -m "Freeze again"
freeze2=$(git -C "$repo" rev-parse HEAD)
cat > "$repo/P/Lemmas/D.lean" <<'EOF'
namespace Zero
theorem aux : 0 = 0 := rfl
end Zero
namespace One
theorem aux : 1 = 1 := rfl
end One
namespace Two
theorem aux : 2 = 2 := rfl
end Two
EOF
run "$freeze2" P/Lemmas/D.lean
expect "a same-named helper in another namespace exits 0" "$code" 0
shows "both frozen declarations are found" "2 frozen declaration(s) unchanged, 1 added"
git -C "$repo" checkout -q "$freeze2" -- P/Lemmas/D.lean

# --- `namespace A.B` opens two namespaces, which may be closed one at a time ---
cat > "$repo/P/Lemmas/E.lean" <<'EOF'
namespace A.B
theorem inner : 1 = 1 := by sorry
end B
end A
namespace R
theorem outer : 2 = 2 := by sorry
end R
EOF
git -C "$repo" add -A && git -C "$repo" commit -q -m "Freeze a third time"
freeze3=$(git -C "$repo" rev-parse HEAD)
run "$freeze3" P/Lemmas/E.lean
expect "a dotted namespace closed in two steps exits 0" "$code" 0
sed -i.bak 's/^end B$/end B\
theorem between : True := trivial/' "$repo/P/Lemmas/E.lean"; rm -f "$repo/P/Lemmas/E.lean.bak"
run "$freeze3" P/Lemmas/E.lean
expect "a helper between the two 'end' lines exits 0" "$code" 0
shows "the helper between them is counted" "2 frozen declaration(s) unchanged, 1 added"
sed -i.bak 's/^namespace R$/namespace S/' "$repo/P/Lemmas/E.lean"; rm -f "$repo/P/Lemmas/E.lean.bak"
run "$freeze3" P/Lemmas/E.lean
expect "renaming the namespace after it exits 1" "$code" 1
shows "the theorem that moved is named" "theorem R.outer"
git -C "$repo" checkout -q "$freeze3" -- P/Lemmas/E.lean

# --- usage ---
printf 'theorem late : True := trivial\n' > "$repo/P/Lemmas/B.lean"
run "$freeze" P/Lemmas/A.lean P/Lemmas/B.lean
expect "naming files exits 0 when they are unchanged" "$code" 0
shows "a file newer than the freeze is reported" "not in the freeze commit"
run not-a-commit
expect "an unknown commit exits 2" "$code" 2
run
expect "no arguments exits 2" "$code" 2

echo
if [ "$failures" -eq 0 ]; then echo "all passed"; else echo "$failures failed"; exit 1; fi
