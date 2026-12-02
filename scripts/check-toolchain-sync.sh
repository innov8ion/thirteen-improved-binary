#!/usr/bin/env bash
set -euo pipefail

# Palomar requires the project's `lean-toolchain` to match the pinned Mathlib
# revision's `lean-toolchain` exactly (including patch and rc suffixes).
root=$(cd "$(dirname "$0")/.." && pwd)
cd "$root"

mathlib_tc=".lake/packages/mathlib/lean-toolchain"
if [ ! -f "$mathlib_tc" ]; then
  echo "error: $mathlib_tc not found (run 'lake update' or 'lake exe cache get' first)" >&2
  exit 1
fi

proj=$(tr -d '[:space:]' < lean-toolchain)
mathlib=$(tr -d '[:space:]' < "$mathlib_tc")

if [ "$proj" != "$mathlib" ]; then
  echo "FAIL: lean-toolchain mismatch!" >&2
  echo "  project: $proj" >&2
  echo "  mathlib: $mathlib" >&2
  exit 1
fi

echo "PASS: lean-toolchain matches mathlib ($proj)."
