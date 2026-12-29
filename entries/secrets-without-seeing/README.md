# Secrets without seeing them

**The problem:** a task needs an API key, token or password, but the coding agent should never read or print it.

**The idea:** the secret goes from where it's stored to the program that needs it without passing through the agent's output. The agent runs a script. The script reads the secret and uses it. The agent sees key names and results, never values.

**Why it matters:** whatever a tool prints goes into the model's context and often into local transcript files (for Claude Code, `~/.claude/projects/*.jsonl`). One `cat .env` can leak the value in two places, and you can't take it back.

## Use it

Pick the layers you want. Each one works alone, and they're stronger together.

| Layer | What | How |
|---|---|---|
| Rule | The always-on instruction | Paste [`RULE.md`](RULE.md) into `AGENTS.md` or `CLAUDE.md` |
| Recipe | How to write runner scripts, on demand | The [`secrets-without-seeing` skill](skills/secrets-without-seeing/SKILL.md) |
| Guardrail | Blocks direct reads of `.env` files | [`hooks/guard-secrets.sh`](hooks/guard-secrets.sh) and [`settings-snippet.json`](settings-snippet.json) |

The rule and the example scripts work with any coding agent. The skill and the hook come together as a Claude Code plugin (see the [top-level README](../../README.md#install)), and the hook is only tested there. The deny rules in `settings-snippet.json` go into your project's `.claude/settings.json` by hand.

## Examples

All three read the same kind of input and print the same kind of output. The `.env` ones look for `examples/.env` (copy [`examples/.env.example`](examples/.env.example) to start).

| Example | Shows |
|---|---|
| [`examples/bash/use-secret.sh`](examples/bash/use-secret.sh) | The canonical version. Pure bash parsing, credentials to `curl` on stdin. Basic auth or bearer token. |
| [`examples/python/use_secret.py`](examples/python/use_secret.py) | Same in Python, standard library only. Marks the places Python leaks secrets by default (`LEAK TRAP`). |
| [`examples/keychain/use-secret.sh`](examples/keychain/use-secret.sh) | No `.env` at all. The token comes from the macOS keychain or Linux secret store. The best option when you can use it. |

```bash
cp examples/.env.example examples/.env
./examples/bash/use-secret.sh
./examples/bash/use-secret.sh bearer
python3 -I examples/python/use_secret.py
```

Output:

```
Keys found in .env: USERNAME PASSWORD API_TOKEN
Called https://api.example.invalid/login with basic auth from USERNAME, PASSWORD. Result: no response
```

The default URL uses the reserved `.invalid` domain, so it never resolves and nothing leaves the machine. Set `API_URL` to make a real call.

## What the bash script does, and why

1. **Lists key names.** So the agent knows what exists without seeing values.
2. **Loads only the keys it needs**, into `SECRET_*` variables. Loading every key in the file would let a key named `PATH`, `IFS` or `BASH_ENV` change how the script runs.
3. **Parses the file instead of `source`-ing it.** Sourcing would execute anything in it.
4. **Handles real-world `.env` files:** `export KEY=...`, quoted values, CRLF line endings.
5. **Sends credentials to curl as a config on stdin** (`-K -`), escaped for curl's config format. Not as arguments, so they never show in `ps` or shell history. Not in the URL.
6. **Prints names and a status.** Never values.

## Limits

Be clear about what this protects against.

- **It stops accidents.** A curious `cat .env`, a debug print, a value in a log, a copy-pasted command with the token in it. Those are the leaks that happen in normal work.
- **It does not stop a determined or prompt-injected agent with a shell.** `python -c "print(open('.e'+'nv').read())"` gets past the hook. So does editing the runner script to add an `echo`. Hooks match text; they can't understand intent.
- **For stronger protection, keep secrets out of the workspace.** Use the OS keychain or a secret manager (`op run`, `security`, `secret-tool`), scope tokens to the least they need, and prefer short-lived ones. Run your tool in a sandbox if it has one, so a command can't reach files outside the project.
- **Recursive searches are blocked unless they skip `.env`.** `grep -r KEY .` prints the matching line from `.env`. The hook asks for `grep -r --exclude='.env*' KEY .` instead, even if the folder has no `.env`. An `--include='*.py'` that can't match `.env` is fine too, and so is plain `rg`, which skips hidden files.
- **Other indirect reads still get through,** such as `find . -type f | xargs grep KEY`, `printenv`, or a search inside `bash -c "..."`. There, only the rule applies.
- The hook also blocks `.envrc` (direnv files often hold secrets) and globs like `.e*`. It allows `.env.example`, `.env.sample`, `.env.template` and `.env.dist`.
- It needs `jq`. Without it, the hook warns and lets the call through rather than breaking every tool.

## Tests

```bash
tests/run.sh
```

- `tests/leak-test.sh` runs both `.env` examples against a local fake API with canary values (quotes, backslashes, CRLF, `export`, and a hostile `PATH=` key). It checks the server received the exact credentials and that no canary appears in the output.
- `tests/hook-test.sh` feeds the hook sample tool calls and checks which are blocked.
