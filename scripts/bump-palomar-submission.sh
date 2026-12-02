#!/usr/bin/env bash
set -euo pipefail

# Verify or atomically bump the pinned PalomarSubmission commit SHA in
# `.github/workflows/palomar-preflight.yml`, keeping every `uses:` ref and
# `pipeline_commit:` input strictly equal.
#
# Usage:
#   scripts/bump-palomar-submission.sh --check
#   scripts/bump-palomar-submission.sh <40-hex-sha>

root=$(cd "$(dirname "$0")/.." && pwd)
wf="$root/.github/workflows/palomar-preflight.yml"

if [ ! -f "$wf" ]; then
  echo "error: $wf not found" >&2
  exit 1
fi

if [ "${1:-}" = "--check" ]; then
  python3 - "$wf" <<'PY'
import pathlib, re, sys

text = pathlib.Path(sys.argv[1]).read_text(encoding="utf-8")
uses = re.findall(r"uses:\s*PalomarRegistry/PalomarSubmission/\.github/workflows/[a-zA-Z0-9._-]+@([0-9a-f]{40})", text)
pipes = re.findall(r"pipeline_commit:\s*([0-9a-f]{40})", text)

if not uses or not pipes:
    print("FAIL: could not find pinned PalomarSubmission uses/pipeline_commit SHAs", file=sys.stderr)
    raise SystemExit(1)
if len(uses) != len(pipes) or len(set(uses + pipes)) != 1:
    print(f"FAIL: PalomarSubmission SHA mismatch! uses={uses}, pipeline_commit={pipes}", file=sys.stderr)
    print("Run scripts/bump-palomar-submission.sh <40-hex-sha> to update all pins together.", file=sys.stderr)
    raise SystemExit(1)
print(f"PASS: all PalomarSubmission uses and pipeline_commit pins match ({uses[0][:12]}...).")
PY
  exit 0
fi

if [ $# -ne 1 ] || ! [[ "$1" =~ ^[0-9a-f]{40}$ ]]; then
  echo "Usage: $0 --check | <40-lowercase-hex-sha>" >&2
  exit 2
fi

new_sha="$1"
python3 - "$wf" "$new_sha" <<'PY'
import pathlib, re, sys

wf = pathlib.Path(sys.argv[1])
sha = sys.argv[2]
text = wf.read_text(encoding="utf-8")
text = re.sub(
    r"(uses:\s*PalomarRegistry/PalomarSubmission/\.github/workflows/[a-zA-Z0-9._-]+@)[0-9a-f]{40}",
    rf"\g<1>{sha}",
    text,
)
text = re.sub(r"(pipeline_commit:\s*)[0-9a-f]{40}", rf"\g<1>{sha}", text)
wf.write_text(text, encoding="utf-8")
PY

"$0" --check
