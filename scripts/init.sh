#!/usr/bin/env bash
set -euo pipefail

# Rename the template library from `PalomarTemplate` to `<Name>` across the
# repository so derived projects never collide on a generic namespace.
usage() {
  echo "Usage: $0 <PascalCaseName>" >&2
  echo "Example: $0 HeavyBallRate" >&2
  exit 2
}

[ $# -eq 1 ] || usage
new_name="$1"

if ! [[ "$new_name" =~ ^[A-Z][A-Za-z0-9_]*$ ]]; then
  echo "error: name must be a valid Lean PascalCase identifier (^[A-Z][A-Za-z0-9_]*$): $new_name" >&2
  exit 1
fi

case "$new_name" in
  PalomarTemplate|Challenge|Solution|Mathlib|Lean|Init|Std|Batteries)
    echo "error: '$new_name' is reserved; choose a project-specific library name" >&2
    exit 1
    ;;
esac

root=$(cd "$(dirname "$0")/.." && pwd)
cd "$root"

if [ ! -f "PalomarTemplate.lean" ] || [ ! -d "PalomarTemplate" ]; then
  echo "error: PalomarTemplate.lean or PalomarTemplate/ not found (already initialized?)" >&2
  exit 1
fi

if [ -e "${new_name}.lean" ] || [ -e "${new_name}" ]; then
  echo "error: ${new_name} already exists" >&2
  exit 1
fi

mv "PalomarTemplate.lean" "${new_name}.lean"
mv "PalomarTemplate" "${new_name}"

python3 - "$new_name" <<'PY'
import pathlib
import sys

new_name = sys.argv[1]
targets = [
    pathlib.Path("lakefile.toml"),
    pathlib.Path("lake-manifest.json"),
    pathlib.Path("comparator.json"),
    pathlib.Path("Challenge.lean"),
    pathlib.Path("Solution.lean"),
    pathlib.Path(f"{new_name}.lean"),
]
targets.extend(sorted(pathlib.Path(new_name).rglob("*.lean")))

for path in targets:
    if not path.is_file():
        continue
    text = path.read_text(encoding="utf-8")
    updated = text.replace("PalomarTemplate", new_name)
    if updated != text:
        path.write_text(updated, encoding="utf-8")
PY

echo "Initialized project library as '${new_name}'."
echo "Next steps:"
echo "  1. Fill in formalization.yaml, .zenodo.json, and CITATION.cff (remove all TEMPLATE values)."
echo "  2. Fetch your arXiv source with: python3 scripts/fetch-arxiv.py <arXiv-ID-with-version>"
echo "  3. Replace Challenge.lean, ${new_name}/Defs.lean, ${new_name}/Basic.lean, and Solution.lean."
