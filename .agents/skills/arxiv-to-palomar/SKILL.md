---
name: arxiv-to-palomar
description: End-to-end Lean 4 formalization workflow from pinned arXiv LaTeX source to Palomar Registry verification and Zenodo release. Works with Claude Code, Codex, Antigravity, Grok Build, GitHub Copilot, or another agent.
---

# arXiv-to-Palomar Formalization Skill (Cross-Harness Adapter)

This is a thin Agent Skills adapter compatible with any harness supporting `.agents/skills/`.

**Single source of truth:** always read and follow:
1. `AGENTS.md` (invariants, working with helpers, and release rules)
2. `docs/PROTOCOL.md` (detailed 6-stage runbook — read only the active stage)
3. `.claude/rules/lean.md` (Lean rules; read it before editing any `.lean` file, since most harnesses do not load it for you)
4. `.claude/agents/*.md` (portable Markdown role briefs for `statement-auditor`, `mathlib-scout`, `computational-skeptic`, and `lean-prover` — reusable verbatim in any harness)

## Key Execution Rules

- **Template updates:** At the start of every stage, follow `Template Updates` in `AGENTS.md`, which says when to run the update check and when to hold it, then run the model check at the top of `docs/PROTOCOL.md`. The update refreshes the guidance files from the latest tagged version of the template this repository was created from; if it cannot run, that is a failure to report, not "up to date".
- **Independent Statement Audit:** Audit `Challenge.lean` in a fresh context, read-only, on a different model from the one that drafted it (say so plainly if your harness could not provide one), from your own harness and with the prompt in `.swarm/audit-prompt.md`. A different model family (e.g. Claude ↔ Gemini ↔ OpenAI ↔ Grok) is a further check the owner can opt into.
- **Tier 1 vs. Tier 2 subagents:** For 1–3 lemmas, stay single-agent + separate-context Statement Audit. For 4+ lemmas, freeze `<Name>/Defs.lean` and the `sorry`d skeleton first, verify `./scripts/check-statements.sh`, then fan out parallel `lean-prover` subagents on disjoint `<Name>/Lemmas/*.lean` files in the single checkout (never duplicate `.lake` per prover).
- **Authoritative DONE gate:** Always run `./scripts/check-lemma.sh <Module> <Decl...>` yourself, with the declaration names, after any worker finishes; never accept prose claims or bare `lake env lean` exit 0.
- **No stray `.lean` files:** Probe Mathlib with `lake env lean --stdin`, and put Python `fractions` skeptic scripts outside the repository (`/tmp` or your harness's scratch folder) — never inside the git repo.
- **Harness-agnostic pre-commit guard:** Run `./scripts/install-git-hooks.sh` once after cloning so git enforces `.audit-pin`, `check-lean-sources.py`, and `lint-claims.py` regardless of which agent harness runs `git commit`.
- **Author notification (draft-only):** After Palomar registration and Zenodo release, confirm the author's address via arXiv's "view email" link, generate `.palomar/author-email.txt` with `scripts/draft-author-email.py --to <confirmed-email>`, and paste it into your mail client's Drafts (or use `gmail mutate create-draft` in Antigravity with the Gmail plugin — never auto-send).
