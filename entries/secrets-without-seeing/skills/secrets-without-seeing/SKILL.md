---
name: secrets-without-seeing
description: Use an API key, token, password or other secret from a .env file, OS keychain or secret manager without reading or printing its value. Use whenever a task needs credentials, calls an authenticated API, or touches .env files.
---

# Use secrets without seeing them

The value must go from where it is stored to the program that needs it without
passing through your output. What you see is key names and results, never values.

## Steps

1. **Find out what exists, by name only.** List keys without values:

   ```bash
   sed -nE 's/^[[:space:]]*(export[[:space:]]+)?([A-Za-z_][A-Za-z0-9_]*)[[:space:]]*=.*/\2/p' path/to/.env
   ```

   Never `cat`, `grep KEY`, `source`, or open the file with the Read tool. A
   hook in this plugin blocks those; that is the expected behavior, not an
   obstacle to work around. It also blocks recursive searches that would read
   `.env`: use `grep -r --exclude='.env*'`, or plain `rg`.

2. **Write or reuse a runner script** that loads only the keys it needs and
   hands them to the consumer. Patterns, in `examples/` at the plugin root:
   - `examples/bash/use-secret.sh`: parse `.env` in pure bash, load named keys
     into `SECRET_*` variables, send them to `curl` as a config on stdin (`-K -`).
   - `examples/python/use_secret.py`: same in Python, with the places Python
     leaks secrets by default marked `LEAK TRAP`.
   - `examples/keychain/use-secret.sh`: no file at all, the value comes from the
     OS secret store (`security`, `secret-tool`, `op read`).

   The runner should find the `.env` itself so your command line never names it.

3. **Run it and read only its output.** It prints key names, what was called, and
   the result.

## Rules for any runner you write

- Load only the keys you need, under a prefix (`SECRET_*`), never every key in
  the file: a key named `PATH` or `BASH_ENV` would change how the script runs.
- Parse the file; never `source` it or `export $(cat .env)`. Sourcing executes it.
- Pass values on stdin, in a config file, or in a request header. Never as
  command-line arguments (visible in `ps`) or in URLs (logged everywhere).
- Escape values for whatever format they're written into (curl config needs `\\`
  and `\"`). Strip `\r` and surrounding quotes.
- Print names, counts, status codes. Never values, never the whole config
  object, never a raw exception from an HTTP library.
- No `set -x`, `bash -x`, `curl -v`, `NODE_DEBUG=http`, or HTTP debug logging.

## If you're blocked

If the task truly needs the raw value (for example, the user asks what the
token is), stop and tell the user. Don't try another way to read the file.
