#!/usr/bin/env bash
set -euo pipefail

# Linux CI wrapper around `lake comparator` allowing separate required (nanoda)
# and time-boxed advisory (con-ron) jobs without altering vendored verify-comparator.sh.
#
# Usage:
#   scripts/run-comparator.sh [nanoda|con-ron|all] [--skip-cache]

mode="nanoda"
skip_cache=false
while [ $# -gt 0 ]; do
  case "$1" in
    nanoda|con-ron|all)
      mode="$1"
      shift
      ;;
    --skip-cache)
      skip_cache=true
      shift
      ;;
    *)
      echo "Usage: $0 [nanoda|con-ron|all] [--skip-cache]" >&2
      exit 2
      ;;
  esac
done

root=$(cd "$(dirname "$0")/.." && pwd)
cd "$root"

for required_command in bwrap lake lean python3; do
  if ! command -v "$required_command" >/dev/null 2>&1; then
    echo "error: $required_command is required to run lake comparator" >&2
    exit 1
  fi
done

prefix=$(lean --print-prefix)
config=$(mktemp "${TMPDIR:-/tmp}/palomar-comparator.XXXXXX")
trap 'rm -f "$config"' EXIT

python3 - comparator.json "$config" "$prefix" "$mode" <<'PY'
import json
import pathlib
import sys

source, destination, prefix, mode = sys.argv[1:]
config = json.loads(pathlib.Path(source).read_text(encoding="utf-8"))
if not isinstance(config, dict):
    raise SystemExit(f"error: {source} must contain one JSON object")
if "external_kernels" in config:
    raise SystemExit(f"error: {source}: external_kernels is not a submitter field; Palomar rejects it")

config.pop("enable_nanoda", None)
kernels = {}
if mode in ("nanoda", "all"):
    kernels["nanoda"] = [f"{prefix}/bin/nanoda_bin"]
if mode in ("con-ron", "all"):
    kernels["con-ron"] = [f"{prefix}/bin/con-ron"]
config["external_kernels"] = kernels
pathlib.Path(destination).write_text(json.dumps(config, indent=2) + "\n", encoding="utf-8")
PY

if [ "$skip_cache" = false ]; then
  lake exe cache get
fi
lake comparator --config "$config"
