#!/usr/bin/env bash
set -euo pipefail

# Post-Palomar release script:
# 1. Validates .zenodo.json + CITATION.cff FROM THE TARGET COMMIT (not the working tree).
# 2. Verifies CI check runs on the target commit are non-empty and all "success".
# 3. Verifies an active Zenodo webhook exists on GitHub BEFORE creating the tag.
# 4. Tags the EXACT Palomar-registered commit A (`--target <commit>`), so the
#    Zenodo tarball matches Palomar's registered tree byte-for-byte.
# 5. Polls Zenodo's public API by exact title from commit A's .zenodo.json.
#
# Usage:
#   scripts/release.sh <OWNER/REPO> <vX.Y.Z> <40-hex-registered-commit>

usage() {
  echo "Usage: $0 <OWNER/REPO> <vX.Y.Z> <40-hex-registered-commit>" >&2
  exit 2
}

[ $# -eq 3 ] || usage
repo="$1"
tag="$2"
target_sha="$3"

if ! [[ "$tag" =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
  echo "error: tag must look like v1.0.0, got $tag" >&2
  exit 1
fi
if ! [[ "$target_sha" =~ ^[0-9a-f]{40}$ ]]; then
  echo "error: target commit must be a full 40-character lowercase SHA" >&2
  exit 1
fi

root=$(cd "$(dirname "$0")/.." && pwd)
cd "$root"

if ! git cat-file -e "${target_sha}^{commit}" 2>/dev/null; then
  echo "error: commit $target_sha not found in local git history (fetch/pull first)" >&2
  exit 1
fi

tmpdir=$(mktemp -d "${TMPDIR:-/tmp}/palomar-release.XXXXXX")
trap 'rm -rf "$tmpdir"' EXIT

echo "==> Extracting metadata files from exact commit $target_sha"
git archive "$target_sha" .zenodo.json CITATION.cff formalization.yaml scripts/validate-zenodo.py | tar -x -C "$tmpdir"

echo "==> Validating .zenodo.json and CITATION.cff from commit $target_sha against $tag"
python3 "$tmpdir/scripts/validate-zenodo.py" --tag "$tag"

title=$(python3 - "$tmpdir/.zenodo.json" <<'PY'
import json, sys
print(json.load(open(sys.argv[1], encoding="utf-8"))["title"])
PY
)

echo "==> Verifying CI check runs on $repo@$target_sha"
ci_ok=$(gh api "repos/${repo}/commits/${target_sha}/check-runs" \
  --jq '[.check_runs[].conclusion] | (length > 0) and all(. == "success")')
if [ "$ci_ok" != "true" ]; then
  echo "FAIL: CI check runs on $repo@$target_sha are not all successful (got: $ci_ok)" >&2
  exit 1
fi
echo "PASS: all CI check runs on $target_sha succeeded."

echo "==> Checking that Zenodo webhook is active on $repo"
hooks=$(gh api "repos/${repo}/hooks" 2>&1) || {
  echo "error: could not inspect webhooks on $repo (requires admin:repo_hook / repo scope): $hooks" >&2
  exit 1
}
if ! printf '%s' "$hooks" | python3 -c 'import json,sys; hs=json.load(sys.stdin); sys.exit(0 if any("zenodo.org" in str(h.get("config",{}).get("url","")) and h.get("active") for h in hs) else 1)'; then
  echo "FAIL: No active Zenodo webhook found on $repo!" >&2
  echo "Enable this repository in https://zenodo.org/account/settings/github/ BEFORE tagging." >&2
  exit 1
fi
echo "PASS: active Zenodo webhook confirmed."

if [ -f "$root/.palomar/outreach.json" ] && [ -f "$tmpdir/formalization.yaml" ]; then
  python3 "$root/scripts/author-contact.py" status --check-yaml "$tmpdir/formalization.yaml" || true
fi

if [ ! -t 0 ]; then
  echo "error: release.sh requires an interactive terminal for release confirmation." >&2
  exit 1
fi

echo
echo "Ready to publish a permanent public release (and trigger Zenodo DOI minting):"
echo "  Repository: $repo"
echo "  Tag:        $tag"
echo "  Commit:     $target_sha"
echo "  Title:      $title"
echo
read -r -p "Type '$tag' to confirm creating this release: " confirm
if [ "$confirm" != "$tag" ]; then
  echo "Aborted."
  exit 1
fi

echo "==> Creating GitHub release $tag targeting exact commit $target_sha"
gh release create "$tag" \
  --repo "$repo" \
  --target "$target_sha" \
  --title "$tag" \
  --notes "Machine-checked Lean 4 formalization archived at commit \`${target_sha}\`."

echo "==> Polling Zenodo for newly minted DOI by title (up to 3 minutes)..."
escaped_title=$(python3 - "$title" <<'PY'
import sys
print(sys.argv[1].replace("\\", "\\\\").replace('"', '\\"'))
PY
)
resp_file="$tmpdir/zenodo-response.json"
for attempt in $(seq 1 18); do
  sleep 10
  doi=""
  if curl -fsSL -G "https://zenodo.org/api/records" \
    --data-urlencode "q=metadata.title:\"${escaped_title}\"" \
    --data-urlencode "all_versions=true" \
    --data-urlencode "sort=mostrecent" \
    --data-urlencode "size=5" \
    -o "$resp_file" 2>/dev/null; then
    doi=$(python3 - "$resp_file" "$tag" "$title" <<'PY' || true
import json, sys
resp_path, tag, expected_title = sys.argv[1], sys.argv[2], sys.argv[3]
try:
    with open(resp_path, encoding="utf-8") as fh:
        hits = json.load(fh).get("hits", {}).get("hits", [])
except Exception:
    raise SystemExit(0)
for h in hits:
    meta = h.get("metadata", {})
    ver = str(meta.get("version", ""))
    if meta.get("title") == expected_title and ver in (tag, tag.lstrip("v")):
        print(h.get("doi", ""), h.get("conceptdoi", ""))
        raise SystemExit(0)
PY
)
  fi
  if [ -n "$doi" ]; then
    echo "Zenodo record minted! Version DOI / All-versions DOI: $doi"
    echo "Post-release checklist:"
    echo "  1. Edit the Zenodo record metadata (no new version) to add the Palomar URL."
    echo "  2. Add the all-versions DOI to ORCID manually and verify visibility, role, and citation format."
    echo "  3. Add the Palomar + Zenodo links to README.md in an untagged commit on main."
    # The all-versions DOI is the second of the two just printed.
    echo "  4. In the same commit, add this top-level line to CITATION.cff:"
    echo "       doi: ${doi##* }"
    exit 0
  fi
  echo "  waiting... (${attempt}/18)"
done

echo "Release $tag created, but Zenodo DOI did not appear within 3 minutes. Check https://zenodo.org/account/settings/github/."
