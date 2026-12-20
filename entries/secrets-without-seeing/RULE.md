# Secrets without seeing them

Paste this into `CLAUDE.md`, `AGENTS.md`, or a project's custom instructions.

```markdown
## Secrets

- Never read, print, or echo a secret (API keys, tokens, passwords, private keys,
  `.env` values). Not with the Read tool, `cat`, `grep`, `env`, `printenv`, or a debug print.
- To use a secret, run a script that loads it and passes it straight to the program
  that needs it. The script prints key names and results, never values.
- To learn what secrets exist, list key names only (the part before `=`).
- Pass secrets on stdin or in a file the tool reads, never as command-line arguments
  or in URLs.
- Never run such scripts with `bash -x` / `set -x`, `curl -v`, or HTTP debug logging:
  they print headers and expanded values.
- If a task seems to need the raw value, stop and ask me instead.
```

Why it's worth stating: anything a tool prints goes into the model's context and into local transcript files, so one `cat .env` leaks the value in two places.
