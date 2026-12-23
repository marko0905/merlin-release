# Merlin

Merlin is a coding agent for the terminal. It connects to an OpenAI-compatible model server that you choose,
and it reads, edits and runs code in your project with your approval.

This repository holds only the releases, the installer (`install.sh`) and this file. The source code is not public.

Status: pre-release. Versions before 0.5.0 are test versions. They can change in ways that are not compatible.

## Platforms

| OS | CPU | Release file |
|---|---|---|
| macOS | Apple silicon (arm64) | `merlin-aarch64-macos` |
| Linux | x86_64 | `merlin-x86_64-linux` (static, no libc needed) |

Intel Macs and Linux on arm64 are not supported. Windows is not supported.

## Install

```sh
curl -fsSL https://raw.githubusercontent.com/marko0905/merlin-release/main/install.sh | sh
```

The installer:

1. Finds the newest release in this repository.
2. Downloads the binary for your OS and CPU, `SHA256SUMS` and `SHA256SUMS.sig`.
3. Checks the signature of `SHA256SUMS` with `ssh-keygen` and the Merlin release key (see below).
   A bad signature stops the installation. Without `ssh-keygen` (OpenSSH 8.1 or later), the installer
   prints a warning and checks only the SHA-256.
4. Checks the SHA-256 of the binary.
5. Installs it as `~/.local/bin/merlin`. It does not use `sudo`.
6. If `~/.local/bin` is not on your `PATH`, it adds this line to the start file of your login shell:
   `export PATH="$HOME/.local/bin:$PATH"`. The file is `~/.zshrc` for zsh, `~/.bashrc` for bash on Linux,
   `~/.bash_profile` for bash on macOS (or `~/.bash_login` / `~/.profile` when one of them exists and
   `~/.bash_profile` does not), `~/.config/fish/conf.d/merlin.fish` for fish, and `~/.profile` for other shells.
   A comment line above it says that the installer added it. A second install does not add it again.
   Open a new terminal after the install, or run the line that the installer prints.

The installer does not run as root. Options (environment variables):

| Variable | Effect |
|---|---|
| `MERLIN_VERSION=0.1.0` | Install this version, not the newest |
| `MERLIN_INSTALL_DIR=/path/bin` | Install into this dir, not `~/.local/bin` |
| `MERLIN_NO_MODIFY_PATH=1` | Change no shell start file; only print the line to add |

```sh
curl -fsSL https://raw.githubusercontent.com/marko0905/merlin-release/main/install.sh | MERLIN_VERSION=0.1.0 sh
```

## First start

```sh
merlin            # interactive mode
```

Merlin needs a model server. In interactive mode, type `/connect` to add one (URL, model and API key).
Print mode runs one prompt and exits: `merlin -p "explain this repo"`. `merlin --help` lists all flags.

## Usage

```
merlin                      interactive mode (a terminal on stdin and stdout)
merlin "first prompt"       interactive mode, the first prompt is sent at once
merlin -p "prompt"          run one prompt (print mode)
cmd | merlin -p ["prompt"]  prompt from stdin (after the prompt words)
merlin --resume 1 -p "..."  continue the newest session in this directory
merlin --resume [N]         list sessions, or continue the N-th newest
merlin --trust [--list]     trust this project root / list trusted roots
merlin --version            print the version
merlin update [--check]     install the newest release (--check: only show it)
merlin sessions search <text>  find sessions (all folders) that hold each word
```

All words that are not flags make the prompt. Flags can come before or after the prompt words.

## Limits

[!] Read this before you use Merlin in a project that matters to you.

- **Rules are not a security boundary.** Bash rules match the command text. A deny rule such as `Bash(rm:*)` does
  not stop `\rm x`, `/bin/rm x` or `env rm x`. An allow rule such as `Bash(ls:*)` also lets `ls > ~/.bashrc`
  through. The approval prompt is the real check: read each command before you allow it. `--yes` allows every
  call that no deny rule blocks.
- **No sandbox.** A command that the model runs has the rights of your user account. It can read and change your
  files. Merlin removes the API key variables from the environment of these commands, but a command can still read
  `~/.config/merlin/auth.json` and the environment that Merlin started with.
- **Compaction needs a known context size.** Automatic compaction runs only when Merlin knows the context size of
  the model (`contextWindow` in `connections.json`, or the server's model list). Else use `/compact` before the
  context is full, or start a new session with `/clear`. The summary is written by the model: a small model can
  get a fact wrong.
- **`/undo` restores only `write` and `edit` changes.** Merlin keeps a copy of a file before these tools change it.
  Changes that a `bash` command makes are not tracked: use git for them. An undo cannot be undone.
- **The `grep` tool needs ripgrep (`rg`).** Without `rg` on your `PATH`, the `grep` tool is off, and the start screen
  shows the install command for your system. The model then uses `bash` for the search (with your approval).

## Flags

`merlin --help` prints the same list.

### Run

| Flag | Argument | What it does |
|---|---|---|
| `-p`, `--print` | — | Run one prompt, print the answer to stdout and exit. Tool calls that need approval are denied, unless `--yes` is given. |
| `--yes` | — | Allow all tool calls that need approval. A `deny` rule still blocks a call. [!] Use it only where it is safe for the model to run any command. |
| `-c`, `--connect` | name | Use the connection `<name>` from `connections.json`. |
| `-m`, `--model` | name | Use this model name in place of the model of the connection. |
| `--mode` | `default`, `acceptEdits` or `plan` | The start mode. |
| `--no-context-files` | — | Do not load `AGENTS.md` / `CLAUDE.md` files and `@path` imports. |

Examples:

```sh
merlin -p "explain this repo"
merlin -c opencode-go -m qwen3.8-flash          # pick a connection and a model
merlin --mode plan "add a --dry-run flag"       # start in plan mode: no edits before you approve the plan
merlin -p --yes "format all Zig files"          # allow all tool calls (careful)
```

### Permissions and trust

| Flag | Argument | What it does |
|---|---|---|
| `--allowedTools` | `"<rule>,<rule>"` | Add `allow` rules for this run, for example `"Bash(make test:*),Edit(src/**)"`. |
| `--disallowedTools` | `"<rule>,<rule>"` | Add `deny` rules for this run, for example `"Bash(rm -rf:*),Read(.env)"`. |
| `--trust` | — | Trust this project root (saved in `config.json`) and exit. |
| `--list` | — | With `--trust`: print the trusted project roots. |

[!] Bash rules match the command text. They are not a security boundary (see Limits).

Examples:

```sh
merlin --trust                                         # trust this project (once per project)
merlin -p --allowedTools "Bash(make test:*)" "run the tests and fix the first failure"
merlin --disallowedTools "Bash(rm -rf:*),Read(.env)"   # block these calls for this run
```

### Sessions

| Flag | Argument | What it does |
|---|---|---|
| `--resume` | optional N | Without N: list the sessions (1 = newest). With N: continue session N (`--resume 1` = the newest). |
| `-s`, `--session` | id | Continue the session with this id, or make a new one with it. The id has 1 to 64 characters of `A-Z a-z 0-9 _ -`. |

Examples:

```sh
merlin --resume 1                       # continue the newest session of this directory
merlin --resume                         # list the sessions
merlin --resume 2                       # continue the second newest session
merlin -s ci-fix-42 -p "go on with the fix"
```

### Print mode only

| Flag | Argument | What it does |
|---|---|---|
| `-f`, `--file` | path | Attach a text file to the prompt (repeatable, at most 10 MiB each). Permission rules apply. |
| `--max-steps` | N (1 or more) | Stop after N model requests. The model then gives a final answer without tools. Exit code 3. |
| `--timeout` | S seconds (1 or more) | Stop the run after S seconds. Exit code 124. |
| `--format` | `default` or `json` | `json` writes one JSON event per line on stdout. The last line is the `result`. |
| `-q`, `--quiet` | — | No tool call and tool result lines on stderr. |

[!] A CI job should set both `--max-steps` and `--timeout`.

Examples:

```sh
merlin -p -f src/main.zig "explain this file"
git diff | merlin -p "review this diff"
merlin -p --max-steps 20 --timeout 600 --yes "fix the failing test"   # CI: both limits
merlin -p --format json "list the TODO comments" > events.jsonl
```

### Other

| Flag | What it does |
|---|---|
| `-h`, `--help` | Print the usage and the flags. |
| `-v`, `--version` | Print `merlin <version>`. |
| `update` | Install the newest release (a subcommand, not a flag). |
| `update --check` | Only show the newest release; install nothing. |
| `sessions search <text>` | Find the sessions of all folders whose prompts and answers hold each word (not case-sensitive). Prints `date  id  cwd` and up to 3 matching lines per session; exit 1 when none matches. |

Examples:

```sh
merlin --version
merlin update --check   # only show the newest release
merlin update           # install the newest release
```

## Connect a model server

Start the server first. Then type `/connect` in Merlin and fill in the three fields. The examples below show the
values for each server. Merlin adds `/chat/completions` (after `/v1`) or `/v1/chat/completions` to the base URL.

[!] Merlin is an agent: the model must support tool calls (OpenAI `tools`). A server without tool call support gives
answers, but the model cannot read or edit files.

### llama.cpp (`llama-server`, local)

```bash
llama-server -m ~/models/my-model.gguf --jinja --port 8080 --alias my-model -c 32768
```

| Field | Value |
|---|---|
| `Name:` | `llama` |
| `Base URL:` | `http://127.0.0.1:8080/v1` |
| `Key:` | empty (or the value of `llama-server --api-key`, if you set one) |

- `llama-server --jinja` turns on tool calls. Without it, the model cannot use the tools.
- `llama-server` serves one model. The model name is the `--alias` value.

### vLLM (local or on a LAN host)

```bash
vllm serve Qwen/Qwen3-8B --port 8000 --served-model-name qwen3-8b \
  --enable-auto-tool-choice --tool-call-parser hermes --api-key "$VLLM_API_KEY"
```

| Field | Value |
|---|---|
| `Name:` | `vllm` |
| `Base URL:` | `http://127.0.0.1:8000/v1` (or `http://<host>:8000/v1`) |
| `Key:` | `$VLLM_API_KEY` (empty when the server has no `vllm serve --api-key`) |

- `vllm serve --enable-auto-tool-choice` and `--tool-call-parser` turn on tool calls. The parser depends on the model
  family: see the vLLM tool calling docs.
- [!] A key over plain `http` to another host is not encrypted. Merlin shows a yellow warning. Use `https` or a
  private network (for example a VPN) for a remote server.

### Ollama (local)

| Field | Value |
|---|---|
| `Name:` | `ollama` |
| `Base URL:` | `http://127.0.0.1:11434/v1` |
| `Key:` | empty |

### OpenRouter (remote, opt-in)

```bash
export OPENROUTER_API_KEY=sk-or-...   # for example in ~/.zshrc
```

| Field | Value |
|---|---|
| `Name:` | `openrouter` |
| `Base URL:` | `https://openrouter.ai/api/v1` |
| `Key:` | `$OPENROUTER_API_KEY` |

- The model list is long. Type to search it, then pick a model that supports tools.
- [!] Your prompts and files go to OpenRouter and the model provider.

### OpenCode Go (remote)

| Field | Value |
|---|---|
| `Name:` | `opencode-go` |
| `Base URL:` | `https://opencode.ai/inference/go/openai/v1` |
| `Key:` | `$OPENCODE_GO_API_KEY` |

`/connect` adds the session header `x-opencode-session` for an `opencode.ai` URL. OpenCode Go refuses a chat request
without it.

### Edit the files by hand

`/connect` writes `~/.config/merlin/connections.json` and `~/.config/merlin/auth.json`. You can also write them
yourself. This `connections.json` holds all the examples above:

```json
{"connections": [
  {"name": "llama", "kind": "openai", "baseUrl": "http://127.0.0.1:8080/v1", "model": "my-model",
   "contextWindow": 32768},
  {"name": "vllm", "kind": "openai", "baseUrl": "http://127.0.0.1:8000/v1", "model": "qwen3-8b",
   "apiKeyRef": "vllm"},
  {"name": "ollama", "kind": "openai", "baseUrl": "http://127.0.0.1:11434/v1", "model": "qwen3:8b"},
  {"name": "openrouter", "kind": "openai", "baseUrl": "https://openrouter.ai/api/v1",
   "model": "qwen/qwen3-coder", "apiKeyRef": "openrouter"},
  {"name": "opencode-go", "kind": "openai", "baseUrl": "https://opencode.ai/inference/go/openai/v1",
   "model": "qwen3.8-flash", "apiKeyRef": "opencode-go", "sessionHeader": "x-opencode-session"}
]}
```

`auth.json` (mode 0600; a `"$NAME"` value reads the environment variable `NAME`):

```json
{
  "vllm": "$VLLM_API_KEY",
  "openrouter": "$OPENROUTER_API_KEY",
  "opencode-go": "$OPENCODE_GO_API_KEY"
}
```

- `contextWindow` (optional) is the context size in tokens. Without it, Merlin asks the server (`GET <baseUrl>/models`).
  The chat footer shows `(used/size)` when the size is known.
- `headers` (optional) adds request headers, for example for a proxy.
- Use a connection for one run: `merlin -c openrouter`. Change the model for one run: `merlin -c openrouter -m <model>`.
  In the chat, `/model` picks the connection and the model and saves them as the default.
- [!] Use `127.0.0.1` or a host name. An IPv6 address such as `http://[::1]:8080` is not supported yet.

## Update

```sh
merlin update            # install the newest release, if it is newer
merlin update --check    # only show the newest release
```

Merlin connects to GitHub for updates only when you run `merlin update`. It checks the signature with the
release key that is built into merlin, then the SHA-256, then replaces the binary. If a step fails, the old
binary stays. If Merlin is in a dir that you cannot write, run the install command again.

## Check a download by hand

Each release has the two binaries, `SHA256SUMS` and `SHA256SUMS.sig`. The signature is an SSH signature
(`ssh-keygen -Y sign`, namespace `merlin-release`) of `SHA256SUMS`.

The Merlin release key:

```
ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAILNP/I21SB2NkusC1DEVgeTvIREPyUrKBZZzOnDRX9CK merlin-release
```

Fingerprint: `SHA256:RAq7l3L/eCTIyD0C7d4aFCVKtlPw3ID9bLHhY/VPoQc`

In the dir with the downloaded files:

```sh
echo 'merlin-release namespaces="merlin-release" ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAILNP/I21SB2NkusC1DEVgeTvIREPyUrKBZZzOnDRX9CK' > allowed_signers
ssh-keygen -Y verify -f allowed_signers -I merlin-release -n merlin-release -s SHA256SUMS.sig < SHA256SUMS
grep ' merlin-x86_64-linux$' SHA256SUMS | sha256sum -c -          # Linux
grep ' merlin-aarch64-macos$' SHA256SUMS | shasum -a 256 -c -     # macOS
```

The first command must print `Good "merlin-release" signature`. The second must print `OK`.

## Uninstall

```sh
rm ~/.local/bin/merlin       # the binary (or $MERLIN_INSTALL_DIR/merlin)
rm -rf ~/.config/merlin      # settings, connections, API keys (auth.json) and sessions
```

If the installer added the `PATH` line, remove it and the comment line above it from your shell start file
(for example `~/.zshrc`).

Remove `~/.config/merlin` only if you do not want to keep your settings and sessions. It contains your
API keys in `auth.json`.

## License

Copyright (c) 2026. All rights reserved.

You may download, install and use the Merlin binaries from this repository free of charge. You may not
sell them, change them, or give them to other people as your own product. The source code is not part of
this license.

The software is provided "as is", without a warranty of any kind, express or implied. The author is not
liable for any claim, damage or other liability that comes from the software or from its use.
