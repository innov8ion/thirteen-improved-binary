#!/usr/bin/env bash
set -euo pipefail

# Local macOS/Linux external kernel replay without bubblewrap.
# Exports `Solution` via the toolchain's `leanexport` and replays it through
# `nanoda_bin` (required, time-boxed, hard-error on unpermitted axioms) and
# `con-ron` (time-boxed advisory).
#
# Usage:
#   scripts/kernels-local.sh [--nanoda-timeout SECONDS] [--con-ron-timeout SECONDS]

nanoda_timeout=300
con_ron_timeout=120
while [ $# -gt 0 ]; do
  case "$1" in
    --nanoda-timeout)
      nanoda_timeout="$2"
      shift 2
      ;;
    --con-ron-timeout)
      con_ron_timeout="$2"
      shift 2
      ;;
    *)
      echo "Usage: $0 [--nanoda-timeout SECONDS] [--con-ron-timeout SECONDS]" >&2
      exit 2
      ;;
  esac
done

root=$(cd "$(dirname "$0")/.." && pwd)
cd "$root"

prefix=$(lean --print-prefix)
for tool in leanexport nanoda_bin con-ron; do
  if [ ! -x "$prefix/bin/$tool" ]; then
    echo "error: toolchain at $prefix does not bundle $tool (requires v4.35.0-rc2 or later)" >&2
    exit 1
  fi
done

solution_mod=$(python3 -c 'import json; print(json.load(open("comparator.json"))["solution_module"])')
decls=()
while IFS= read -r line; do
  [ -n "$line" ] && decls+=("$line")
done < <(python3 -c 'import json; d = json.load(open("comparator.json")); print("\n".join(d.get("theorem_names", []) + d.get("definition_names", [])))')

echo "==> Building $solution_mod"
lake build "$solution_mod"

tmpdir=$(mktemp -d "${TMPDIR:-/tmp}/palomar-kernels.XXXXXX")
trap 'rm -rf "$tmpdir"' EXIT
export_file="$tmpdir/export.ndjson"
nanoda_cfg="$tmpdir/nanoda.json"

echo "==> Exporting $solution_mod (${decls[*]}) via leanexport"
lake env "$prefix/bin/leanexport" "$solution_mod" -- "${decls[@]}" > "$export_file"

python3 - comparator.json "$export_file" "$nanoda_cfg" <<'PY'
import json, pathlib, sys

comp_cfg = json.loads(pathlib.Path(sys.argv[1]).read_text(encoding="utf-8"))
export_file, out_path = sys.argv[2], sys.argv[3]
cfg = {
    "export_file_path": export_file,
    "permitted_axioms": comp_cfg.get("permitted_axioms", ["propext", "Quot.sound", "Classical.choice"]),
    "unpermitted_axiom_hard_error": True,
    "nat_extension": True,
    "string_extension": True,
    "print_success_message": True,
}
pathlib.Path(out_path).write_text(json.dumps(cfg, indent=2) + "\n", encoding="utf-8")
PY

echo "==> Replaying through nanoda_bin (required, timeout ${nanoda_timeout}s)"
python3 - "$prefix/bin/nanoda_bin" "$nanoda_cfg" "$nanoda_timeout" <<'PY'
import subprocess, sys

binary, cfg_path, timeout_s = sys.argv[1], sys.argv[2], int(sys.argv[3])
try:
    res = subprocess.run([binary, cfg_path], timeout=timeout_s)
except subprocess.TimeoutExpired:
    print(f"FAIL: nanoda_bin timed out after {timeout_s}s (required kernel; restructure proof or raise --nanoda-timeout).", file=sys.stderr)
    raise SystemExit(124)
if res.returncode != 0:
    print(f"FAIL: nanoda_bin rejected export with exit code {res.returncode}!", file=sys.stderr)
    raise SystemExit(res.returncode)
print("PASS: nanoda_bin accepted export.")
PY

echo "==> Replaying through con-ron (advisory, timeout ${con_ron_timeout}s)"
python3 - "$prefix/bin/con-ron" "$export_file" "$con_ron_timeout" <<'PY'
import subprocess, sys

binary, export_file, timeout_s = sys.argv[1], sys.argv[2], int(sys.argv[3])
try:
    res = subprocess.run([binary, export_file], timeout=timeout_s)
except subprocess.TimeoutExpired:
    print(f"WARN: con-ron timed out after {timeout_s}s (advisory only; NanoDa passed).")
    raise SystemExit(0)
if res.returncode == 0:
    print("PASS: con-ron accepted export.")
    raise SystemExit(0)
if res.returncode == 2:
    print("WARN: con-ron declined export (exit 2, advisory only; NanoDa passed).")
    raise SystemExit(0)
print(f"FAIL: con-ron rejected/errored with exit code {res.returncode}!", file=sys.stderr)
raise SystemExit(res.returncode)
PY
