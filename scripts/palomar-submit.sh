#!/usr/bin/env bash
set -euo pipefail

# Fallback agent submission via Palomar's documented 5-step `gh` protocol.
# Primary route: browser sign-in at https://submit.palomar-registry.org/
# (browser sign-in establishes stronger single-account verification in Palomar's private state).
#
# Notes:
# - POST /api/submit expects `"authorization_relationship": "maintainer"`
#   (NOT the full sentence used in palomar-preflight.yml options).
# - A `trap` guarantees the temporary tag and secret gist are always deleted.
# - Stores the returned access_token in `.palomar/token` (gitignored, chmod 600).
#
# Usage:
#   scripts/palomar-submit.sh <OWNER/REPO> <40-hex-commit> [existing_palomar_id]

usage() {
  echo "Usage: $0 <OWNER/REPO> <40-hex-commit> [PALOMAR-YYYY-MM-DD-NNNNNN]" >&2
  exit 2
}

[ $# -ge 2 ] && [ $# -le 3 ] || usage
repo="$1"
commit="$2"
existing_id="${3:-}"

if ! [[ "$commit" =~ ^[0-9a-f]{40}$ ]]; then
  echo "error: commit must be a full 40-character lowercase SHA" >&2
  exit 1
fi

for cmd in gh curl python3; do
  command -v "$cmd" >/dev/null 2>&1 || { echo "error: missing $cmd" >&2; exit 1; }
done

root=$(cd "$(dirname "$0")/.." && pwd)
cd "$root"

echo "Repository:                 $repo"
echo "Commit SHA:                 $commit"
echo "Comparator config:          comparator.json"
echo "Authorization relationship: maintainer (via gh tag + secret gist fallback)"
[ -n "$existing_id" ] && echo "Existing Palomar ID:        $existing_id"
echo
echo "Reminder: Browser sign-in at https://submit.palomar-registry.org/ is preferred."
echo "Confirm you ran palomar-preflight.yml with status=pass on this exact commit."
if [ ! -t 0 ]; then
  echo "error: palomar-submit.sh requires an interactive terminal for confirmation." >&2
  exit 1
fi
read -r -p "Proceed with gh fallback intake? [y/N] " ans
[[ "$ans" =~ ^[Yy]$ ]] || { echo "Aborted."; exit 0; }

tag_created=""
gist_id=""
cleanup() {
  if [ -n "$tag_created" ]; then
    gh api -X DELETE "repos/${repo}/git/refs/tags/${tag_created}" >/dev/null 2>&1 || true
  fi
  if [ -n "$gist_id" ]; then
    gh api -X DELETE "gists/${gist_id}" >/dev/null 2>&1 || true
  fi
}
trap cleanup EXIT

payload=$(python3 - "$repo" "$commit" "$existing_id" <<'PY'
import json, sys
repo, commit, existing_id = sys.argv[1:]
obj = {
    "repository": repo,
    "commit": commit,
    "comparator_config_path": "comparator.json",
    "authorization_relationship": "maintainer",
}
if existing_id:
    obj["existing_id"] = existing_id
print(json.dumps(obj))
PY
)

echo "==> Step 1/5: POST /api/submit"
intake=$(curl --fail-with-body -sSL -X POST "https://submit.palomar-registry.org/api/submit" \
  -H "Content-Type: application/json" \
  -d "$payload") || { printf '%s\n' "$intake" >&2; exit 1; }

pending_secret=$(printf '%s' "$intake" | python3 -c 'import json,sys; print(json.load(sys.stdin)["pending_secret"])')
challenge=$(printf '%s' "$intake" | python3 -c 'import json,sys; print(json.load(sys.stdin)["challenge"])')

echo "==> Step 2/5: Creating temporary verification tag"
tag_name="palomar-verify-${challenge}"
gh api -X POST "repos/${repo}/git/refs" -f "ref=refs/tags/${tag_name}" -f "sha=${commit}" >/dev/null
tag_created="$tag_name"

echo "==> Step 3/5: Creating temporary secret gist"
gist_payload=$(python3 - "$challenge" <<'PY'
import json, sys
print(json.dumps({"public": False, "files": {"palomar.txt": {"content": sys.argv[1]}}}))
PY
)
gist_id=$(printf '%s' "$gist_payload" | gh api -X POST gists --input - --jq .id)

echo "==> Step 4/5: POST /api/verify"
verify_payload=$(python3 - "$pending_secret" "$gist_id" <<'PY'
import json, sys
print(json.dumps({"pending_secret": sys.argv[1], "gist_id": sys.argv[2]}))
PY
)
verified=$(curl --fail-with-body -sSL -X POST "https://submit.palomar-registry.org/api/verify" \
  -H "Content-Type: application/json" \
  -d "$verify_payload") || { printf '%s\n' "$verified" >&2; exit 1; }

mkdir -p "$root/.palomar"
chmod 700 "$root/.palomar"
printf '%s\n' "$verified" > "$root/.palomar/token"
chmod 600 "$root/.palomar/token"

echo "==> Step 5/5: Cleaning up tag and secret gist (via trap)"
sub_id=$(printf '%s' "$verified" | python3 -c 'import json,sys; print(json.load(sys.stdin)["submission_id"])')
echo "Submitted! submission_id=${sub_id}"
echo "Credentials saved to .palomar/token (chmod 600, gitignored)."
echo "Monitor status with: python3 scripts/palomar-monitor.py --review"
