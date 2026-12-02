# Changelog

## 0.14.2 — 2026-12-01

New:
- Stage 5 has the agent hand the owner a submission card before Gate 2: the registry form's fields as the owner will see them and what to enter in each, a short block of notes to paste, what was checked on commit `A`, and how many declarations the form's preview should list. Until now the owner was given an address and a commit and left to work out the rest. The notes are written from the repository's own files and never state the result of a run. The owner always makes their own statement of their relationship to the work. The status link is the owner's: an agent never asks for it in the conversation.

Clarified:
- The README says which Ruby is needed: 2.6 or later, so the one that comes with macOS is enough.

This changes Stage 5 and the submission guardrails, so `./scripts/update-guidance.sh` stops for the owner (exit 3) before applying it.

## 0.14.1 — 2026-12-01

Fixed:
- The update check ran before every stage, Stage 5 included. There it would add a guidance commit on top of commit `A`, the one already checked by CI and the preflight and about to be submitted. `A` itself would still be good, since every tool names it by its SHA, but the newest commit would no longer be the submitted one, which invites submitting the wrong SHA or running both checks again for nothing. The update is now held from the push of commit `A` until Palomar has registered it or the owner withdraws; the model check still runs. `--check`, which writes nothing, can still report that an update is waiting, and the hold ends early if a new commit is needed anyway.
- Stage 4 said that anything changing after the checks makes a new commit `A`. It now says anything in the submission: the proofs, the statement, the metadata or the README.

New:
- Stage 6 adds the all-versions DOI to `CITATION.cff`, as a top-level `doi:` line, in the follow-up commit that already adds it to the README. The repository then names its own archived copy in a form a program can read, and GitHub's "Cite this repository" shows it. The release script prints the line.

Clarified, from Palomar's own pages, three rules the protocol left out:
- Stage 1: the theorem recommended at Gate 1 must itself meet Palomar's two tests of research interest, not only a fallback. A correct proof of a result that fails either is rejected.
- Stage 2: `project.authors` and `project.responsible_maintainers` are for people only. A model, an agent or a tool is never listed there; its part goes under `automation.methods`.
- Stage 5: submit only when Stage 4 is complete, not as a dry run. A rejected submission can be revised and sent again only after a waiting period, which repeated submissions lengthen steeply.

This changes how updates are run, so `./scripts/update-guidance.sh` stops for the owner (exit 3) before applying it.

## 0.14.0 — 2026-11-30

Lessons from the first formalization to run the whole template, gathered in a debrief from its agent and an independent review of that debrief.

Fixes for things that could not work:
- `.github/workflows/palomar-preflight.yml` could not pass as shipped: Palomar's submission job requires a 12-character `request_id` and its render job a 32-character one, and the workflow sent the same value to both. It now derives the render job's id. Found by the first repository to run the preflight, and fixed there first; this is the same change.
- Nothing told the agent to write the README, and CI required a link in it that only the template's own README needs. Stage 4 now starts with the README; CI rejects a repository whose README is still the template's, and asks for the submission-form link only in the template repository.
- Lean can read the same statement differently under the proof's imports. Stage 2 now checks statement parity with the proof's real imports before the audit, and `scripts/check-statements.sh` explains this cause when the text is identical.

New:
- `scripts/check-frozen.py <freeze-commit>` confirms that no statement or definition fixed at the interface freeze has changed, nor the `namespace`, `variable`, `open`, notation and instance lines above it, while allowing new helper lemmas. Run after each prover. It compares source text, and its header says what that cannot see. Tests in `test/check_frozen_test.sh`, which runs in the template's CI.
- `docs/COMPUTATIONAL-PROOFS.md`: how to build a proof that rests on a large computation. The Stage 3 checklist moved there, with what the first such run learned about checker pitfalls, kernel speed, memory and imports.
- Stage 4 ends with a debrief the agent offers the owner: three questions about what the template helped with and where it failed.

Clarified:
- An update brings guidance, not scripts or workflows: a script or option the guidance names may be missing from an older repository, which is not a failure. An update does not reopen a gate that has been passed.
- Commit `A` is the last commit, with everything verified on it; any later change makes a new `A`.
- Where checkers and generated data go; one tamper test for each certificate checker; `status.sorry_count` is for the submitted state; scratch work goes outside the repository, not only in `/tmp`; quick checks need no helper; longer shell work goes in a `bash` script file.
- The estimate for a hosted runner uses a factor of 2, as a rough rule of thumb.
- A second audit by another model family is skipped when the tool would use a light or legacy model, and a refusal caused by the tool's own settings is reported as a settings problem.
- Stage 4 says how to read a failed preflight: a failure while the job is setting up is not a result, so dispatch again on the same commit and change nothing; a failure in a checking step is a result.

Repositories created before this version keep their old scripts and workflows. Stage 4 tells them to copy the corrected preflight workflow.

## 0.13.1 — 2026-11-30

Fixes from a third independent review, of the 0.13.0 fixes themselves. It found nothing blocking.

- `scripts/check-audit-pin.py --record` now requires `--drafter`, compares the two names loosely, and records `same_model_audit` in `.audit-pin`; the warning goes to standard error. `AGENTS.md` and `README.md` show the full command. Existing pins stay valid.
- `scripts/check-lemma.sh` rejects unknown options and declaration names given with `--build-only`, and explains a missing or malformed `comparator.json`, including `theorem_names` that is not a list.
- `scripts/update-guidance.sh` accepts a template only in the form `OWNER/NAME`, with no `.` or `..` parts.
- The statement auditor is told never to guess its own model name.
- Tests: the stand-in for `lake` now records what it was asked to build and check, so a wrong module or a broken snippet fails a test; new cases for several declarations, a failing axiom report and the option errors; and a new `test/check_audit_pin_test.sh`, which also runs in the template's CI.

## 0.13.0 — 2026-11-30

Fixes from two independent reviews, of 0.12.0 and then of this version's first build, carried out in a different harness by a different model family.

- `scripts/update-guidance.sh`:
  - a failed network call or `gh` sign-in is an error (exit 1), not "nothing to do";
  - a refused commit is undone exactly, so nothing is left half-applied and the next run does the update;
  - a local edit the owner has approved over no longer blocks every later update, and `--owner-approved` needs the `--tag` the owner reviewed;
  - guidance files that exist only in a repository are never deleted, and one the owner deleted is not brought back without asking;
  - symbolic links in a template are refused;
  - it also stops for the owner when an update changes the `Hard Repository Invariants`, how updates are run in `AGENTS.md`, anything after the submission and release rules, or the statement auditor's instructions. These stops guard against a rule changing unnoticed, not against a hostile template.
  - Its tests grew from 26 to 89 checks.
- `scripts/check-lemma.sh` no longer passes a module without declaration names, because the axiom check runs on them. `--build-only` checks that a skeleton compiles, placeholders included, and says it is not `DONE`. New tests in `test/check_lemma_test.sh` (23 checks) use a stand-in for `lake`.
- `scripts/check-audit-pin.py --record` takes `--drafter` and warns when drafter and auditor are the same.
- Statement audit: the auditor never falls back silently to the drafter's model or a weaker one, reports the model it ran on, and a same-model audit is recorded as such. The audit prompt includes `<Name>/Basic.lean`. A second audit by another model family is raised once, in Stage 2, and only when it is likely to matter.
- Author identity is settled at Gate 1 in one line when it is on record; Stage 2 does not ask again.
- Every harness is told to read `.claude/rules/lean.md` and the role briefs itself, since only Claude Code started inside the repository loads them. `.agents/rules/lean.md` points to it, and so does the prover's brief. `GEMINI.md` is rewritten for Antigravity: helpers, the missing guard settings, and the sandbox.
- Model check: no recommendation when the session is already on the strongest model; the owner is told they can switch back as soon as the design work is committed; an Antigravity row in the model table. The stale per-stage tier lines on Stages 4 to 6 are removed.
- Timing a CI run: CI runs on a push to `main`, a pull request or a manual run, not on a pushed branch alone.
- Stage 3 says what to do when the statement, or a step of the paper, turns out to be wrong. Stage 4 checks the non-vacuity theorem and the generators, and asks the owner before the first push of the proofs.
- `AGENTS.md` is about a fifth shorter, and `README.md` matches the current stages.

Both test scripts now run in the template's own CI.

Because this version changes protected sections, existing repositories will show their owner the difference before applying it.

## 0.12.0 — 2026-11-30

- Owner decisions are asked the same way every time: one question at a time, after the report, through the harness's question tool where it has one (recommended option first), otherwise as a question on its own line with lettered choices. The rule covers how to ask, not how often.

## 0.11.0 — 2026-11-30

- Model guidance adapts to the paper instead of fixing a tier per stage. At Gate 1 the agent profiles the paper (exhibit an object, rule every object out, or an analytic argument; how much computation; what theory Mathlib lacks) and says where a stronger model would help, or that the current one is fine throughout. Afterwards it recommends a stronger model only on a trigger (a named design step is about to start, a lemma reached `DEAD END` twice, or the audit failed on fidelity), in one line, before the work, stating that staying is fine and that a stronger model uses more of the owner's plan. It says without asking when the owner can switch back. Helpers' models remain the agent's to assign.

## 0.10.0 — 2026-11-30

- The Statement Audit runs from the drafting agent's own harness, with no step for the owner: a fresh-context, read-only subagent on a different model from the drafter's, given only the files and the paper's source. A different model family becomes an opt-in further check (Codex's read-only command is given; other tools only with a confirmed read-only mode), since it needs a second tool and sends files to another provider. `review.notes` records which model audited and whether it was the same family. "Cross-Family Statement Audit" is renamed "Independent Statement Audit".

## 0.9.0 — 2026-11-30

- Author identity is settled once, at Gate 1 (proposed from what is already on record, else from Git; ORCID and affiliation optional), and written in the form each file needs: one string in `formalization.yaml`, family and given names with a full ORCID link in `CITATION.cff`, "Family, Given" with the bare ORCID in `.zenodo.json`. The agent shows the exact lines and asks the owner to confirm before writing; the statement auditor checks the three files agree.

## 0.8.0 — 2026-11-30

- Model check at the start of each stage: every stage names the tier it needs; the agent says which harness and model it is on, asks the owner to switch only when they differ (naming the exact model and setting from a dated table), and records which model did which stage for `formalization.yaml`.
- `scripts/update-guidance.sh` performs the template update the same way every time: latest `vX.Y.Z` tag, guidance files only, its own commit, and exit code 3 with the difference when the owner must see it first. `test/update_guidance_test.sh` covers it offline.
- Feasibility lessons from a real run: NanoDa's memory grows across theorems and is not bounded by splitting them; the CI job checks in Lean's kernel twice; and one time-boxed optimization pass is recommended before the fallback when specific reductions can be named.

## 0.7.0 — 2026-11-30

- Feasibility is judged against the real limits, read rather than remembered: Palomar's pinned `verification-profile.json` for time and memory, and this repository's own CI job limit, which the owner can raise. Three outcomes: fits; fits Palomar but needs the owner's yes to raise the CI limit; or the Gate 1 fallback.
- Gate 1's computation check becomes a foundations check: computation, results cited from other work, and theory Mathlib lacks. A cited result Mathlib lacks may be a hypothesis only with the owner's agreement and a theorem advertised as conditional. A narrower fallback must itself meet Palomar's suitability tests; otherwise the only fallback is to release the claim.
- Template updates follow the latest `vX.Y.Z` tag, never the tip of `main`, and any change to the submission and release guardrails, Stages 5–6 or the update rule itself is shown to the owner before it is applied.
- `AGENTS.md` is shorter: the update steps and the computational-proof checklist (now stated for any paper) moved to `docs/PROTOCOL.md`, which is read on demand.

## 0.6.0 — 2026-11-30

- Template updates without the owner asking: at the start of every stage, the agent finds the template its repository was created from (GitHub records it), compares `.template-version`, and if the template is newer refreshes only the guidance files (`AGENTS.md`, `CLAUDE.md`, `GEMINI.md`, `docs/PROTOCOL.md`, role briefs, rules, skill, changelog), commits that on its own, and says in one line what changed. Scripts, workflows, settings, Lean files, metadata and vendored files are never touched; locally edited guidance is shown to the owner instead of overwritten.
- Model tiers for any harness: strongest for the Orchestrator, the Statement Auditor and hard lemmas (work no machine checks, or that blocks progress); standard for routine lemmas, the Mathlib Scout and the Computational Skeptic (work the kernel or a script checks). Each role brief states its tier, each lemma's tier is recorded on `.swarm/BOARD.md`, and a `DEAD END` is retried once on the strongest model. Parallel provers only at Tier 2, since each agent multiplies usage.

## 0.5.0 — 2026-11-30

- Cross-family Statement Audit hand-off: the drafting agent writes a ready-to-paste auditor prompt to `.swarm/audit-prompt.md` (repository path, role file, every file and `.tex` path, output format), names which agents count as a different model family, and asks the owner to paste the auditor's reply back. Without another family, a fresh-context subagent runs the audit and it is recorded as same-family. The auditor role states it never writes when started from a pasted prompt.

## 0.4.0 — 2026-11-30

- The Stage 2 feasibility test now times a NanoDa replay of the heaviest slice as well as Lean's kernel, and compares the estimate with CI's 60-minute build-and-verify limit. It continues on its own when the estimate uses at most half the limit, and stops for the owner only when it fails or is borderline.
- New invariant for computational proofs: statements in Mathlib's terms with encodings only in proofs, proved-sound pruning, data derived in Lean, sound certificate checkers with a tamper test committed as a theorem, and generators committed to `tools/` with a regeneration command. The statement auditor checks the statement-side rules.

## 0.3.0 — 2026-11-30

- Stage 1 adds a computation check: list proof steps that rest on computation, judge whether the kernel can check them without `native_decide` or `bv_decide`, and plan a time-boxed feasibility test where doubtful (run first in Stage 2).
- Human Gate 1 asks for one recommendation the owner can accept with a yes, including the fallback if a feasibility test fails.
- New invariant: never state a result the paper proves as a hypothesis of the main theorem; the statement auditor treats one as blocking. `bv_decide` joins `native_decide` in the Lean rules.

## 0.2.0 — 2026-11-29

- Add local gitignored author contact record (`scripts/author-contact.py`, `.palomar/outreach.json`), do-not-contact list checks in `scripts/draft-author-email.py`, non-blocking `release.sh` endorsement warning, and CI guard against committing `outreach.json`.
- Extend read-only `scripts/palomar-monitor.py` with `--wait`, `--ready`, and `--registered`, plus `$PALOMAR_TOKEN` / `getpass` token handling and full secret redaction.
- Add read-only prior-work search helper (`scripts/check-prior-work.py`) and CI + pre-commit enforcement keeping both Palomar read scripts strictly GET-only.
- Add `.template-version` (`0.2.0`) and this changelog.

## 0.1.0 — 2026-11-29

- Initial `palomar-agent-template` built on `PalomarRegistry/PalomarTemplate` (`2891de4`) with vendored checks, cross-harness adapters, `init.sh`, `fetch-arxiv.py`, `draft-author-email.py`, `release.sh`, `palomar-submit.sh`, `lint-claims.py`, and audit hardening (`35cce2e`).
