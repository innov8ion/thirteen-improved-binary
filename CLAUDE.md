@AGENTS.md

## Claude Code Notes

- Lean rules load by themselves from `.claude/rules/lean.md` when you edit a `.lean` file, and the role briefs in `.claude/agents/` are registered as subagents, but only when the session was started inside this repository. If it was started in a parent folder, read them yourself.
- Give each helper its model with the subagent tool's model setting. The briefs' `model:` lines are defaults, and `statement-auditor` must never run on the model that drafted the statement.
- `.claude/settings.json` guards `Challenge.lean`, `comparator.json` and the publish commands, and `lean-prover` may edit only `<Name>/Lemmas/*.lean`. These guards also load only inside this repository.
- Subagents cannot start subagents.
