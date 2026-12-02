#!/usr/bin/env bash
set -euo pipefail

# Install a harness-agnostic local Git pre-commit hook enforcing:
# - Challenge.lean + comparator.json SHA-256 audit pin (`scripts/check-audit-pin.py`)
# - Lean source requirements (`scripts/check-lean-sources.py`)
# - No unlinked run-specific kernel claims (`scripts/lint-claims.py`)
#
# Works identically across Claude Code, Codex, Antigravity, Grok Build, GitHub Copilot,
# another agent, or manual terminal commits.

root=$(cd "$(dirname "$0")/.." && pwd)
cd "$root"
hook_dir=$(git rev-parse --git-path hooks)
mkdir -p "$hook_dir"
hook="$hook_dir/pre-commit"

cat > "$hook" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
root=$(git rev-parse --show-toplevel)
cd "$root"
python3 scripts/check-audit-pin.py
python3 scripts/check-lean-sources.py
python3 scripts/lint-claims.py
if git ls-files | grep -E '(^|/)outreach\.json$'; then
  echo "FAIL: outreach.json must never be tracked in git." >&2
  exit 1
fi
if grep -Ein '(^|[^A-Za-z_])(POST|PUT|PATCH|DELETE)([^A-Za-z_]|$)|method *=|data *=|/register|/withdraw|/session' scripts/palomar-monitor.py scripts/check-prior-work.py; then
  echo "FAIL: read-only Palomar scripts must not contain mutating HTTP or registration tokens." >&2
  exit 1
fi
EOF

chmod +x "$hook"
echo "Installed harness-agnostic pre-commit hook at $root/$hook"
