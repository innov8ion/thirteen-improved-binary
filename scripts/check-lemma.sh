#!/usr/bin/env bash
set -euo pipefail

# Authoritative Orchestrator DONE gate for a Lean module and target declaration(s).
# Never rely on `lake env lean` alone (it reads stale .oleans and exits 0 on `sorry`).
#
# Usage:
#   scripts/check-lemma.sh <Module> <DeclName ...>
#   scripts/check-lemma.sh Solution            (reads theorem_names from comparator.json)
#   scripts/check-lemma.sh --build-only <Module>
#
# The declaration names are what the axiom check runs on, and that check is the one that
# counts: a `sorry` anywhere behind a named declaration shows up as the axiom `sorryAx`,
# as do `axiom`, `native_decide` and `bv_decide`, whether or not anything was rebuilt.
# The scan of the build log for `sorry` warnings is a second net only: `lake build` may not
# recompile a module that is already built, so an old warning can go unseen.
#
# --build-only checks that a skeleton compiles. It allows `sorry`, runs no axiom check,
# and never makes a module DONE.

usage() {
  echo "Usage: $0 <Module> <DeclName ...>   |   $0 Solution   |   $0 --build-only <Module>" >&2
  exit 2
}

build_only=0
args=()
for a in "$@"; do
  case "$a" in
    --build-only) build_only=1 ;;
    -*) echo "error: unknown option $a" >&2; usage ;;
    *) args+=("$a") ;;
  esac
done
[ ${#args[@]} -ge 1 ] || usage
module="${args[0]}"
decls=("${args[@]:1}")

if [ "$build_only" -eq 1 ] && [ ${#decls[@]} -gt 0 ]; then
  echo "error: --build-only takes a module and nothing else. To check ${decls[*]}, leave --build-only out." >&2
  exit 2
fi

root=$(cd "$(dirname "$0")/.." && pwd)
cd "$root"

if [ "$build_only" -eq 0 ] && [ ${#decls[@]} -eq 0 ] && [ "$module" = "Solution" ]; then
  if [ ! -f comparator.json ]; then
    echo "FAIL: comparator.json is missing, so there are no theorem names to check for Solution." >&2
    exit 1
  fi
  if ! names=$(python3 -c '
import json, sys
names = json.load(open("comparator.json")).get("theorem_names", [])
if not isinstance(names, list) or not all(isinstance(n, str) and n.strip() for n in names):
    sys.exit("theorem_names must be a list of names")
print("\n".join(names))' 2>&1); then
    echo "FAIL: could not read theorem_names from comparator.json: $names" >&2
    exit 1
  fi
  while IFS= read -r line; do
    [ -n "$line" ] && decls+=("$line")
  done <<EOF
$names
EOF
fi

if [ "$build_only" -eq 0 ] && [ ${#decls[@]} -eq 0 ]; then
  echo "FAIL: no declaration names given for $module, so the axiom check cannot run." >&2
  echo "      Name the declarations to check, or pass --build-only if you only want the build." >&2
  exit 2
fi

build_log=$(mktemp "${TMPDIR:-/tmp}/check-lemma-build.XXXXXX")
trap 'rm -f "$build_log"' EXIT

echo "==> lake build $module"
if ! lake build "$module" 2>&1 | tee "$build_log"; then
  echo "FAIL: lake build $module failed" >&2
  exit 1
fi

if [ "$build_only" -eq 1 ]; then
  n=$(grep -Ec "declaration uses 'sorry'|uses \`sorry\`" "$build_log" || true)
  echo "BUILD ONLY: lake build $module succeeded ($n sorry warning(s) in this build). The axiom check did NOT run; this is not DONE."
  exit 0
fi

if grep -Eq "declaration uses 'sorry'|uses \`sorry\`" "$build_log"; then
  echo "FAIL: $module (or a rebuilt dependency) emitted a sorry warning" >&2
  exit 1
fi

lean_snippet="import ${module}"$'\n'
for decl in "${decls[@]}"; do
  lean_snippet+="#print axioms ${decl}"$'\n'
done

echo "==> Checking axioms for: ${decls[*]}"
axiom_out=$(printf '%s' "$lean_snippet" | lake env lean --stdin 2>&1) || {
  echo "$axiom_out" >&2
  echo "FAIL: axiom inspection failed" >&2
  exit 1
}
echo "$axiom_out"

python3 - "$axiom_out" "${decls[@]}" <<'PY'
import re
import sys

output = sys.argv[1]
decls = sys.argv[2:]
allowed = {"propext", "Classical.choice", "Quot.sound"}

failed = False
for decl in decls:
    pattern_no = re.compile(rf"'{re.escape(decl)}' does not depend on any axioms")
    pattern_yes = re.compile(rf"'{re.escape(decl)}' depends on axioms:\s*\[([^\]]*)\]")
    if pattern_no.search(output):
        continue
    m = pattern_yes.search(output)
    if not m:
        print(f"FAIL: could not parse axioms for '{decl}'", file=sys.stderr)
        failed = True
        continue
    used = {a.strip() for a in m.group(1).split(",") if a.strip()}
    bad = sorted(used - allowed)
    if bad:
        print(f"FAIL: '{decl}' uses disallowed axioms: {', '.join(bad)}", file=sys.stderr)
        failed = True

if failed:
    raise SystemExit(1)
PY

echo "PASS: $module built cleanly; all checked declarations use only permitted standard axioms."
