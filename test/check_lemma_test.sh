#!/usr/bin/env bash
set -uo pipefail

# Tests for scripts/check-lemma.sh. Lean is not needed: a stand-in `lake` on the PATH
# plays back a build log and an axiom report, so only the script's own logic is tested.
# Usage: test/check_lemma_test.sh

source_script="$(cd "$(dirname "$0")/.." && pwd)/scripts/check-lemma.sh"
work=$(mktemp -d "${TMPDIR:-/tmp}/check-lemma-test.XXXXXX")
trap 'rm -rf "$work"' EXIT

failures=0
ok() { echo "ok    $1"; }
bad() { echo "FAIL  $1"; failures=$((failures + 1)); }
expect() { if [ "$2" = "$3" ]; then ok "$1"; else bad "$1 (got '$2', wanted '$3')"; fi; }
shows() { case "$out" in *"$2"*) ok "$1" ;; *) bad "$1 (output lacks '$2')" ;; esac; }

mkdir -p "$work/root/scripts" "$work/bin"
cp "$source_script" "$work/root/scripts/check-lemma.sh"
printf '{"theorem_names": ["main_result"]}\n' > "$work/root/comparator.json"

# The stand-in: `lake build X` prints $BUILD_LOG and exits $BUILD_CODE;
# `lake env lean --stdin` prints $AXIOMS and exits $LEAN_CODE.
# It records what it was asked to build and what it was given to check, so a wrong module
# or a broken snippet fails a test.
cat > "$work/bin/lake" <<'EOF'
#!/bin/sh
if [ "$1" = "build" ]; then
  shift; printf '%s\n' "$*" > "$LOG_DIR/built"
  printf '%s\n' "$BUILD_LOG"; exit "${BUILD_CODE:-0}"
fi
printf '%s\n' "$*" > "$LOG_DIR/lean-args"
cat > "$LOG_DIR/snippet"
printf '%s\n' "$AXIOMS"; exit "${LEAN_CODE:-0}"
EOF
chmod +x "$work/bin/lake"
export LOG_DIR="$work/log"; mkdir -p "$LOG_DIR"

run() { # args...  -> sets $out and $code
  out=$(PATH="$work/bin:$PATH" "$work/root/scripts/check-lemma.sh" "$@" 2>&1); code=$?
}
clean="'foo' depends on axioms: [propext, Classical.choice, Quot.sound]"
warn="warning: Foo.lean:3:8: declaration uses 'sorry'"

export BUILD_LOG="Build completed" BUILD_CODE=0 AXIOMS="$clean"

run My.Module foo
expect "a clean lemma with its name exits 0" "$code" 0
shows "a clean lemma says the axioms were checked" "only permitted standard axioms"
expect "the named module is the one built" "$(cat "$LOG_DIR/built")" "My.Module"
expect "lean is run on standard input" "$(cat "$LOG_DIR/lean-args")" "env lean --stdin"
expect "the snippet imports the module" "$(sed -n 1p "$LOG_DIR/snippet")" "import My.Module"
expect "the snippet asks for the declaration's axioms" "$(sed -n 2p "$LOG_DIR/snippet")" "#print axioms foo"

# Several declarations: every one is asked about, and one bad one fails the lot.
two="'foo' depends on axioms: [propext]
'bar' depends on axioms: [propext, sorryAx]"
AXIOMS="$two" run My.Module foo bar
expect "one bad declaration among two exits 1" "$code" 1
shows "the bad declaration is named" "'bar' uses disallowed axioms"
expect "both declarations are asked about" "$(grep -c '^#print axioms' "$LOG_DIR/snippet")" 2
AXIOMS="'foo' depends on axioms: [propext]" run My.Module foo bar
expect "a declaration missing from the report exits 1" "$code" 1

AXIOMS="error: unknown module" LEAN_CODE=1 run My.Module foo
expect "a failing axiom report exits 1" "$code" 1
shows "a failing axiom report is explained" "axiom inspection failed"

run My.Module
expect "a module with no declaration names exits 2" "$code" 2
shows "a missing name is explained" "the axiom check cannot run"

AXIOMS="'foo' does not depend on any axioms" run My.Module foo
expect "a lemma with no axioms exits 0" "$code" 0

AXIOMS="'foo' depends on axioms: [propext, sorryAx]" run My.Module foo
expect "sorry behind a named declaration exits 1" "$code" 1
shows "sorry behind a named declaration is named" "sorryAx"

AXIOMS="'foo' depends on axioms: [Lean.ofReduceBool, propext]" run My.Module foo
expect "native_decide behind a named declaration exits 1" "$code" 1

AXIOMS="'foo' depends on axioms: [myAxiom]" run My.Module foo
expect "a declared axiom exits 1" "$code" 1

AXIOMS="unknown constant 'foo'" run My.Module foo
expect "an unreadable axiom report exits 1" "$code" 1

BUILD_LOG="$warn" run My.Module foo
expect "a sorry warning in the build exits 1" "$code" 1

BUILD_LOG="error: something" BUILD_CODE=1 run My.Module foo
expect "a failed build exits 1" "$code" 1

# --build-only: a skeleton with sorry compiles, and it is never DONE.
BUILD_LOG="$warn" run --build-only My.Module
expect "--build-only on a skeleton with sorry exits 0" "$code" 0
shows "--build-only says it is not DONE" "this is not DONE"
shows "--build-only counts the sorry warnings" "1 sorry warning"
BUILD_LOG="$warn" run My.Module --build-only
expect "--build-only after the module name works too" "$code" 0
BUILD_LOG="error: something" BUILD_CODE=1 run --build-only My.Module
expect "--build-only still fails when the build fails" "$code" 1
BUILD_LOG="$warn" run My.Module --build-only
expect "--build-only builds the module, not the option" "$(cat "$LOG_DIR/built")" "My.Module"
run --build-only My.Module foo
expect "--build-only with a declaration name exits 2" "$code" 2
shows "--build-only with a declaration name is explained" "takes a module and nothing else"
run --buildonly My.Module
expect "an unknown option exits 2" "$code" 2
shows "an unknown option is named" "unknown option --buildonly"
run --help
expect "--help is not taken for a module" "$code" 2

# Solution reads its names from comparator.json.
AXIOMS="'main_result' depends on axioms: [propext]" run Solution
expect "Solution reads the names from comparator.json" "$code" 0
shows "Solution checks the named theorem" "main_result"
printf '{ not json\n' > "$work/root/comparator.json"
run Solution
expect "a malformed comparator.json exits 1" "$code" 1
shows "a malformed comparator.json is explained" "could not read theorem_names"
printf '{"theorem_names": []}\n' > "$work/root/comparator.json"
run Solution
expect "a comparator.json with no theorems exits 2" "$code" 2
printf '{"theorem_names": "main_result"}\n' > "$work/root/comparator.json"
run Solution
expect "theorem_names that is not a list exits 1" "$code" 1
shows "theorem_names that is not a list is explained" "must be a list of names"
rm "$work/root/comparator.json"
run Solution
expect "a missing comparator.json exits 1" "$code" 1
shows "a missing comparator.json is explained" "comparator.json is missing"

run
expect "no arguments exits 2" "$code" 2

echo
if [ "$failures" -eq 0 ]; then echo "all passed"; else echo "$failures failed"; exit 1; fi
