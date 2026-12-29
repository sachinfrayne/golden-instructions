# Contributing an entry

A good entry is something people keep re-explaining to AI assistants, where getting it wrong costs something real.

## Checklist

- [ ] **The rule fits in about 8 lines.** If it needs more, the extra is recipe, and belongs in the skill.
- [ ] **The rule says what to do, not only what not to do.** "Never read secrets" alone leaves the agent stuck. "Run a script that loads them" gives it a way forward.
- [ ] **It adds something the defaults don't.** Coding tools already tell their agents some basics. An entry should be stricter, enforced, or cover a gap.
- [ ] **Examples are small and run.** One canonical example, in bash if the idea allows. Add another language only when it changes the risk or the technique.
- [ ] **Examples are safe to run.** No real network calls by default (use the reserved `.invalid` domain or a local fake), no real credentials, nothing destructive.
- [ ] **There's a test** in `tests/run.sh`, and it passes in CI.
- [ ] **The README has a Limits section** saying honestly what the entry does not protect against.
- [ ] **Listed** in `.claude-plugin/marketplace.json` (if it has a skill or hooks) and in the top-level README.

## Template

```
entries/<kebab-case-name>/
  README.md                    Problem / Idea / Why it matters / Use it / Examples / Limits / Tests
  RULE.md                      One fenced markdown block, ready to paste
  .claude-plugin/plugin.json   name, version, description
  skills/<name>/SKILL.md       frontmatter name + description, then the steps
  hooks/hooks.json             optional
  settings-snippet.json        optional
  examples/
  tests/run.sh
```

## Style

- Plain language, short sentences, American English.
- No em dashes.
- Write for someone skimming: lead with the problem and the rule.
