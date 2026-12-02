#!/usr/bin/env bash
set -euo pipefail

# Local statement parity check between Challenge and Solution (macOS and Linux).
#
# Comparator requires every compared theorem, and every project constant its
# statement depends on, to be identical in the Challenge and in the Solution.
# That includes the bodies of definitions restated in the Challenge and the
# helper constants Lean generates for them (for example `Foo._proof_1`), which
# never appear in `comparator.json`.
#
# So this script:
#   1. takes the theorems and definitions named in comparator.json;
#   2. computes, in the Challenge, every constant declared in the Challenge
#      module that they depend on (through types, and through the values of
#      definitions; never through the proofs of theorems);
#   3. prints each of those constants from the Challenge and from the Solution
#      with `pp.all`, and diffs the two.
# A definition named in `definition_names` is a deliberate hole in the
# Challenge, so only its type is compared.

root=$(cd "$(dirname "$0")/.." && pwd)
cd "$root"

if [ ! -f "comparator.json" ]; then
  echo "error: comparator.json not found" >&2
  exit 1
fi

challenge_mod=$(python3 -c 'import json; print(json.load(open("comparator.json"))["challenge_module"])')
solution_mod=$(python3 -c 'import json; print(json.load(open("comparator.json"))["solution_module"])')

echo "==> Building $challenge_mod and $solution_mod"
lake build "$challenge_mod" "$solution_mod" >/dev/null

tmpdir=$(mktemp -d "${TMPDIR:-/tmp}/check-statements.XXXXXX")
trap 'rm -rf "$tmpdir"' EXIT

# Lean source that prints the closure (mode "closure") or the constants listed
# in a file (mode "print").
gen() {
  python3 - "$@" <<'PY'
import json, sys

mode, mod, challenge_mod = sys.argv[1], sys.argv[2], sys.argv[3]
cfg = json.load(open("comparator.json"))
holes = cfg.get("definition_names", [])
roots = cfg.get("theorem_names", []) + holes


def names(xs):
    return "[" + ", ".join("`" + x for x in xs) + "]"


print("import Lean")
print(f"import {mod}")
print("open Lean Elab Command Meta")
print("set_option pp.all true")
print("set_option pp.proofs true")
print("set_option maxRecDepth 100000")
if mode == "closure":
    print(f"""
#eval show CommandElabM Unit from do
  let env ← getEnv
  let some idx := env.getModuleIdx? `{challenge_mod} | throwError "module {challenge_mod} not found"
  let holes : List Name := {names(holes)}
  let mut seen : Array Name := #[]
  let mut todo : List Name := {names(roots)}
  while !todo.isEmpty do
    let n := todo.head!
    todo := todo.tail!
    if seen.contains n then continue
    let some ci := env.find? n | throwError "unknown constant {{n}} in {challenge_mod}"
    unless env.getModuleIdxFor? n == some idx do continue
    seen := seen.push n
    let mut used := ci.type.getUsedConstants
    match ci with
    | .defnInfo v => unless holes.contains n do used := used ++ v.value.getUsedConstants
    | .opaqueInfo v => used := used ++ v.value.getUsedConstants
    | .inductInfo v => used := used ++ v.ctors.toArray
    | _ => pure ()
    todo := used.toList ++ todo
  for n in seen.qsort Name.lt do
    IO.println n
""")
else:
    wanted = [l.strip() for l in open(sys.argv[4], encoding="utf-8") if l.strip()]
    print(f"""
#eval show CommandElabM Unit from do
  let env ← getEnv
  let holes : List Name := {names(holes)}
  for n in ({names(wanted)} : List Name) do
    match env.find? n with
    | none => IO.println s!"MISSING {{n}}"
    | some ci =>
      let kind := match ci with
        | .defnInfo _ => "def" | .thmInfo _ => "theorem" | .inductInfo _ => "inductive"
        | .ctorInfo _ => "constructor" | .recInfo _ => "recursor" | .opaqueInfo _ => "opaque"
        | .axiomInfo _ => "axiom" | .quotInfo _ => "quot"
      let ty ← liftTermElabM (ppExpr ci.type)
      IO.println s!"{{kind}} {{n}} {{ci.levelParams}} :\\n{{ty}}"
      match ci with
      | .defnInfo v =>
        unless holes.contains n do
          let val ← liftTermElabM (ppExpr v.value)
          IO.println s!":=\\n{{val}}"
      | .inductInfo v => IO.println s!"constructors: {{v.ctors}}"
      | _ => pure ()
""")
PY
}

run_lean() {
  # $1 = output file; Lean source on stdin
  if ! lake env lean --stdin > "$1" 2>&1; then
    cat "$1" >&2
    echo "FAIL: Lean reported an error while reading the statements (see above)." >&2
    exit 1
  fi
}

gen closure "$challenge_mod" "$challenge_mod" | run_lean "$tmpdir/names.txt"
count=$(grep -c . "$tmpdir/names.txt" || true)
echo "==> Comparing $count constants declared in $challenge_mod"

gen print "$challenge_mod" "$challenge_mod" "$tmpdir/names.txt" | run_lean "$tmpdir/challenge.txt"
gen print "$solution_mod" "$challenge_mod" "$tmpdir/names.txt" | run_lean "$tmpdir/solution.txt"

if diff -u --label "$challenge_mod" --label "$solution_mod" "$tmpdir/challenge.txt" "$tmpdir/solution.txt"; then
  echo "PASS: the $count compared constants are identical in $challenge_mod and $solution_mod."
else
  echo "FAIL: $challenge_mod and $solution_mod differ (see the diff above)." >&2
  echo "Restated definitions must live in one module, in the Challenge's order, with identical bodies." >&2
  echo "If the source text is identical, the two files are being read differently: Lean can pick a" >&2
  echo "different instance or notation for the same text when the imports differ. Compare the imports" >&2
  echo "of the two files, and in Solution spell out the term the Challenge elaborates to." >&2
  exit 1
fi
