#!/usr/bin/env python3
"""Check that statements frozen at the interface freeze have not changed since.

Usage:
  scripts/check-frozen.py <freeze-commit> [path ...]

Compares each Lean file as it was at <freeze-commit> with the file now. With no paths,
every Lean file that existed at the freeze is checked, except Challenge.lean, which the
audit pin already guards.

What must not change:
  - a theorem or lemma: its name, attributes and statement (everything before the proof);
  - a definition, abbreviation, instance, structure, class or inductive type: all of it,
    since its body is part of what later lemmas mean. If its body held a `sorry` at the
    freeze, only its signature is frozen, so the gap can be filled;
  - the context a frozen declaration sits in: the `namespace`, `variable`, `universe`,
    `open` and notation lines in force above it, instances declared or removed above it,
    and `set_option autoImplicit`. These change what its text means.
What may change freely: proofs, comments, blank space, other `set_option` lines, and new
declarations added anywhere, so a prover can add helper lemmas. Helpers that need their
own `variable` or `open` lines go in their own `section ... end`, or use `open ... in`.
A new instance is context wherever it is put, because an instance outlives its section
unless it is `local`.

Limits. This compares source text, not what Lean elaborates, and it expects commands to
start at the left margin, as in Mathlib. It will not see a change of meaning that comes
from another file, from what a macro expands to, or from a `let rec` written with `|`
arms inside a statement. It catches a prover altering a statement it was given; it does
not replace scripts/check-statements.sh or the final build.

Exit codes: 0 nothing frozen changed; 1 something did; 2 usage or git error.
"""

from __future__ import annotations

import pathlib
import re
import subprocess
import sys

KINDS = "theorem|lemma|def|abbrev|instance|structure|class|inductive|opaque|axiom"
MODIFIERS = "private|protected|noncomputable|public|unsafe|partial|nonrec|scoped|local|meta"
DECL_RE = re.compile(rf"^(?:(?:{MODIFIERS})\s+)*({KINDS})\b[ \t]*([^\s:({{\[⦃]*)")
SECTION_RE = re.compile(rf"^(?:(?:{MODIFIERS})\s+)*section\b[ \t]*(\S*)")
NAMESPACE_RE = re.compile(r"^namespace\s+(\S+)")
END_RE = re.compile(r"^end\b[ \t]*(\S*)")
MUTUAL_RE = re.compile(r"^mutual\b")
# Options that change how a statement is read. Others, such as maxHeartbeats, do not.
OPTION_RE = re.compile(r"^set_option\s+(?:autoImplicit|relaxedAutoImplicit)\b")
# Lines that change what later text means, within the section or namespace they are in.
CONTEXT_RE = re.compile(
    r"^(?:variable|universe|open|export|include|omit|"
    r"(?:local\s+|scoped\s+)?(?:notation|infix|infixl|infixr|prefix|postfix|macro|syntax|macro_rules)|"
    r"attribute\s*\[[^\]]*instance)"
)
# `open Foo in`, `omit [X] in`, `include h in` and `set_option x y in` apply to the next command.
IN_PREFIX_RE = re.compile(r"^(open|omit|include|set_option)\b[^\n]*?\bin\b[ \t]*")
# A line at the left margin that continues the command above it.
CONTINUATION_RE = re.compile(r"^(?:\||\)|\]|\}|⟩|⦄|termination_by\b|decreasing_by\b|where\b|deriving\b|with\b)")
PROOF_ONLY = {"theorem", "lemma"}
OPEN, CLOSE = "([{⟨⦃", ")]}⟩⦄"
WORD = re.compile(r"[A-Za-z_][A-Za-z0-9_'!?]*")


def skip_literal(text: str, i: int) -> int | None:
    """If a string or a quote-character literal starts at i, return the index after it."""
    if text.startswith(("'\"'", "'\\\"'"), i):
        return i + (3 if text[i + 1] == '"' else 4)
    if text[i] == '"':
        j = i + 1
        while j < len(text) and text[j] != '"':
            j += 2 if text[j] == "\\" else 1
        return j + 1
    return None


def strip_comments(text: str) -> str:
    """Remove line comments, nested block comments and doc comments; keep literals."""
    out, i, n, depth = [], 0, len(text), 0
    while i < n:
        two = text[i : i + 2]
        if depth:
            if two == "/-":
                depth, i = depth + 1, i + 2
            elif two == "-/":
                depth, i = depth - 1, i + 2
            else:
                if text[i] == "\n":
                    out.append("\n")
                i += 1
            continue
        end = skip_literal(text, i)
        if end is not None:
            out.append(text[i:end])
            i = end
        elif two == "/-":
            depth, i = 1, i + 2
        elif two == "--":
            while i < n and text[i] != "\n":
                i += 1
        else:
            out.append(text[i])
            i += 1
    return "".join(out)


def take_attributes(text: str) -> tuple[str, str]:
    """Split leading `@[...]` blocks, with brackets balanced, from the rest."""
    attrs, rest = [], text.lstrip()
    while rest.startswith("@["):
        depth, i = 0, 1
        while i < len(rest):
            if rest[i] == "[":
                depth += 1
            elif rest[i] == "]":
                depth -= 1
                if depth == 0:
                    break
            i += 1
        attrs.append(rest[: i + 1])
        rest = rest[i + 1 :].lstrip()
    return " ".join(attrs), rest


def signature_of(text: str) -> str:
    """The part before the proof or body: up to the first top-level `:=`, `where`, or a
    leading `|`. A `:=` that belongs to a `let` or `have` inside the statement is skipped,
    and `|` lines belong to the statement when it contains a `match`."""
    depth, i, n, bindings, saw_match = 0, 0, len(text), 0, False
    while i < n:
        end = skip_literal(text, i)
        if end is not None:
            i = end
            continue
        c = text[i]
        if c in OPEN:
            depth += 1
        elif c in CLOSE:
            depth = max(0, depth - 1)
        elif depth == 0:
            m = WORD.match(text, i) if (i == 0 or not (text[i - 1].isalnum() or text[i - 1] in "_'.")) else None
            if m:
                word = m.group(0)
                if word in ("let", "have", "letI", "haveI"):
                    bindings += 1
                elif word == "match":
                    saw_match = True
                elif word == "where":
                    return text[:i]
                i = m.end()
                continue
            if text.startswith(":=", i):
                if bindings:
                    bindings -= 1
                    i += 2
                    continue
                return text[:i]
            if c == "|" and not saw_match and text[:i].rstrip(" \t").endswith("\n"):
                return text[:i]
        i += 1
    return text


def squash(text: str) -> str:
    return " ".join(text.split())


class Frozen:
    def __init__(self, kind: str, full: str, signature: str, context: str):
        self.kind, self.full, self.signature, self.context = kind, full, signature, context
        self.open_body = kind not in PROOF_ONLY and re.search(r"\bsorry\b", full) is not None

    def text(self, signature_only: bool) -> str:
        return self.signature if (self.kind in PROOF_ONLY or signature_only) else self.full


def split_commands(source: str) -> list[str]:
    """Cut a file into commands. A command starts at the left margin, or wherever an
    indented line begins a declaration; everything else continues the command above."""
    commands: list[list[str]] = []
    for line in strip_comments(source).splitlines():
        if not line.strip():
            continue
        at_margin = not line[0].isspace()
        _, rest = take_attributes(line)
        begins_decl = bool(DECL_RE.match(rest))
        if commands and ((at_margin and CONTINUATION_RE.match(line)) or (not at_margin and not begins_decl)):
            commands[-1].append(line)
        else:
            commands.append([line])
    return ["\n".join(c) for c in commands]


def home_scope(scopes: list[list], text: str) -> list:
    """The scope a context line lives in. `local` things, and `variable`, `open` and the
    like, end with the section or namespace they are in. `scoped` things end with the
    namespace. Everything else, such as a plain notation or instance, never ends."""
    head = text.lstrip()
    if (
        head.startswith("local ")
        or re.match(r"^(?:variable|universe|open|include|omit|set_option)\b", head)
        or re.match(r"^attribute\s*\[\s*(?:-|local\b)", head)
    ):
        return scopes[-1]
    if head.startswith("scoped ") or re.match(r"^attribute\s*\[\s*scoped\b", head):
        for scope in reversed(scopes):
            if scope[0] == "namespace":
                return scope
    return scopes[0]


def declarations(source: str) -> dict[str, Frozen]:
    scopes: list[list] = [["file", "", []]]  # kind, name, context lines
    prefix: list[str] = []  # attributes and `... in` lines waiting for their declaration
    result: dict[str, Frozen] = {}
    for command in split_commands(source):
        attrs, rest = take_attributes(command)
        carried: list[str] = [attrs] if attrs else []
        while True:  # `open Foo in theorem ...` on one line, possibly repeated
            m = IN_PREFIX_RE.match(rest)
            if not m:
                break
            if m.group(1) != "set_option":
                carried.append(squash(m.group(0)))
            rest = rest[m.end() :]
            more, rest = take_attributes(rest)
            if more:
                carried.append(more)
        if not rest.strip():  # the whole command was a prefix for the next one
            prefix += carried
            continue
        decl = DECL_RE.match(rest)
        if decl:
            kind, name = decl.group(1), decl.group(2)
            namespace = ".".join(n for k, n, _ in scopes if k == "namespace" and n)
            text = " ".join(prefix + carried + [rest])
            signature = " ".join(prefix + carried + [signature_of(rest)])
            context = " ; ".join(line for _, _, lines in scopes for line in lines)
            if namespace:
                context = f"namespace {namespace} ; {context}" if context else f"namespace {namespace}"
            label = name or squash(signature_of(rest))[:80]  # an unnamed instance is known by its type
            base = f"{kind} {namespace + '.' if namespace and name else ''}{label}"
            key, count = base, 2
            while key in result:
                key = f"{base} (#{count})"
                count += 1
            result[key] = Frozen(kind, squash(text), squash(signature), context)
            if kind == "instance":  # an instance changes how everything after it is read
                home_scope(scopes, rest)[2].append(squash(signature))
            prefix = []
            continue
        prefix = []
        if NAMESPACE_RE.match(rest):
            for part in NAMESPACE_RE.match(rest).group(1).split("."):  # `namespace A.B` opens two
                scopes.append(["namespace", part, []])
        elif SECTION_RE.match(rest):
            scopes.append(["section", SECTION_RE.match(rest).group(1), []])
        elif MUTUAL_RE.match(rest):
            scopes.append(["mutual", "", []])
        elif END_RE.match(rest):
            closing = END_RE.match(rest).group(1)
            for _ in range(max(1, len(closing.split("."))) if closing else 1):  # `end A.B` closes two
                if len(scopes) > 1:
                    scopes.pop()
        elif CONTEXT_RE.match(rest) or OPTION_RE.match(rest):
            line = squash(" ".join(carried + [rest]))
            home_scope(scopes, rest)[2].append(line)
    return result


def git(*args: str) -> tuple[int, str]:
    p = subprocess.run(["git", *args], capture_output=True, text=True)
    return p.returncode, p.stdout


def main() -> int:
    if len(sys.argv) < 2 or sys.argv[1].startswith("-"):
        print(__doc__, file=sys.stderr)
        return 2
    commit, paths = sys.argv[1], sys.argv[2:]
    code, top = git("rev-parse", "--show-toplevel")
    if code:
        print("error: not inside a git repository", file=sys.stderr)
        return 2
    root = pathlib.Path(top.strip())
    if git("cat-file", "-e", f"{commit}^{{commit}}")[0]:
        print(f"error: {commit} is not a commit in this repository", file=sys.stderr)
        return 2
    if not paths:
        _, listing = git("-C", str(root), "ls-tree", "-r", "--name-only", commit)
        paths = [p for p in listing.splitlines() if p.endswith(".lean") and p != "Challenge.lean"]

    failed = False
    for rel in paths:
        code, before = git("-C", str(root), "show", f"{commit}:{rel}")
        if code:
            print(f"{rel}: not in the freeze commit, so nothing in it is frozen")
            continue
        old = declarations(before)
        now_path = root / rel
        if not now_path.is_file():
            print(f"FAIL  {rel}: the file is gone; it held {len(old)} frozen declaration(s)")
            failed = True
            continue
        new = declarations(now_path.read_text(encoding="utf-8"))
        problems: list[str] = []
        for key, was in old.items():
            if key not in new:
                problems.append(f"  removed or renamed: {key}")
                continue
            now = new[key]
            a, b = was.text(was.open_body), now.text(was.open_body)
            if a != b:
                problems.append(f"  changed: {key}\n    at the freeze: {a[:300]}\n    now:           {b[:300]}")
            elif was.context != now.context:
                problems.append(
                    f"  the context above it changed: {key}\n"
                    f"    at the freeze: {was.context[:300] or '(none)'}\n"
                    f"    now:           {now.context[:300] or '(none)'}"
                )
        if problems:
            failed = True
            print(f"FAIL  {rel}")
            print("\n".join(problems))
        else:
            added = len([k for k in new if k not in old])
            extra = f", {added} added" if added else ""
            print(f"ok    {rel}: {len(old)} frozen declaration(s) unchanged{extra}")
    if failed:
        print(
            "\nA frozen statement, or the context it is read in, changed. Restore it, or tell the owner "
            "why it has to change. A helper that needs its own `variable` or `open` line belongs in its "
            "own `section ... end`.",
            file=sys.stderr,
        )
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
