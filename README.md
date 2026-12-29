# Golden instructions for AI coding agents

Things you'd otherwise keep re-explaining to your coding agent, written down once, tested, and packaged so you can drop them into any project.

Each entry is a **golden instruction**: a short principle that should always hold, plus whatever it takes to make it stick.

## Three layers

| Layer | What it is | How it ships | Loaded |
|---|---|---|---|
| **Rule** | The principle in a few lines | Snippet for `AGENTS.md` or `CLAUDE.md` (`RULE.md`) | Always |
| **Recipe** | How to do it, with working scripts | Skill (`SKILL.md`) | When the task calls for it |
| **Guardrail** | Turns the rule from a request into a limit | Hook and permission rules for Claude Code | Enforced by the tool, not the model |

The rule is always-on on purpose. A skill only loads when the agent decides it's relevant, which may be after the mistake. Not every entry needs all three layers; a style rule only needs the Rule.

## Which tools it works with

- **Rules** are plain markdown, so they work in any tool that reads an instructions file, such as `AGENTS.md` or `CLAUDE.md`.
- **Example scripts** work with any agent that can run a command.
- **Skills** use the open [Agent Skills](https://agentskills.io/home) format, which several tools can read.
- **Hooks and the plugin install** are packaged and tested for Claude Code only. Codex, Cursor, and Gemini CLI have hooks too, but each describes an action in its own way, so expect to adapt the script, and test it before you trust it.

## Entries

| Entry | Problem it solves | Layers |
|---|---|---|
| [Secrets without seeing them](entries/secrets-without-seeing/) | Use API keys, tokens and passwords without the agent ever reading or printing them | Rule, Recipe, Guardrail |

## Install

**Just the rule:** copy the fenced block from an entry's `RULE.md` into your `AGENTS.md`, `CLAUDE.md`, or your tool's own instructions file.

**Rule plus skill plus hooks (Claude Code):** add this repo as a plugin marketplace, then install the entries you want.

```
/plugin marketplace add sachinfrayne/golden-instructions
/plugin install secrets-without-seeing@golden-instructions
```

Entries that come with permission deny rules keep them in a `settings-snippet.json`, which you merge into your project's `.claude/settings.json` by hand.

## Layout

```
.claude-plugin/marketplace.json   lists every entry as a plugin
entries/<name>/
  README.md                       for humans: problem, why, how, limits
  RULE.md                         the golden instruction, paste-ready
  .claude-plugin/plugin.json      makes the entry an installable plugin
  skills/<name>/SKILL.md          the recipe
  hooks/                          guardrail hooks (optional)
  settings-snippet.json           permission rules (optional)
  examples/                       small, working, runnable
  tests/run.sh                    every entry is tested in CI
```

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md).

## License

[MIT](LICENSE).
