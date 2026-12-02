#!/usr/bin/env python3
"""PreToolUse guard for `lean-prover` subagents.

Blocks Edit/Write to protected files and restricts prover writes strictly to
`<Name>/Lemmas/<file>.lean` inside the repository root (`$CLAUDE_PROJECT_DIR`).
Exits 2 (Claude Code blocking code) on violation.
Note: covers Edit and Write tools only; the Orchestrator must still check
`git status` before accepting DONE.
"""
import json
import os
import pathlib
import sys


def main() -> int:
    raw = sys.stdin.read()
    if not raw.strip():
        return 0
    try:
        payload = json.loads(raw)
    except json.JSONDecodeError:
        print("Blocked: prover-file-guard received malformed hook JSON.", file=sys.stderr)
        return 2

    tool_input = payload.get("tool_input") or {}
    file_path = tool_input.get("file_path") or tool_input.get("path") or ""
    if not file_path:
        return 0

    project_env = os.environ.get("CLAUDE_PROJECT_DIR", "").strip()
    project_root = pathlib.Path(project_env).resolve() if project_env else pathlib.Path(__file__).resolve().parents[2]

    candidate = pathlib.Path(file_path)
    if not candidate.is_absolute():
        candidate = project_root / candidate
    resolved = candidate.resolve()
    name = resolved.name

    forbidden_names = {"Challenge.lean", "comparator.json", "formalization.yaml", "Defs.lean"}
    if name in forbidden_names:
        print(
            f"Blocked: lean-prover cannot modify protected file '{name}'. Escalate to Orchestrator.",
            file=sys.stderr,
        )
        return 2

    if not resolved.is_relative_to(project_root):
        print(
            f"Blocked: lean-prover cannot write outside project root '{project_root}': '{resolved}'.",
            file=sys.stderr,
        )
        return 2

    rel = resolved.relative_to(project_root)
    if (
        len(rel.parts) != 3
        or rel.parts[0] in {"Challenge", "Solution"}
        or rel.parts[1] != "Lemmas"
        or resolved.suffix != ".lean"
        or not (project_root / f"{rel.parts[0]}.lean").is_file()
    ):
        print(
            f"Blocked: lean-prover may only write <Name>/Lemmas/<file>.lean (for an existing library <Name>.lean), not '{rel}'.",
            file=sys.stderr,
        )
        return 2

    return 0


if __name__ == "__main__":
    raise SystemExit(main())
