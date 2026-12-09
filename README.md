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
| `Key:` | empty (or the value of `--api-key`, if you set one) |

- `--jinja` turns on tool calls. Without it, the model cannot use the tools.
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
| `Key:` | `$VLLM_API_KEY` (empty when the server has no `--api-key`) |

- `--enable-auto-tool-choice` and `--tool-call-parser` turn on tool calls. The parser depends on the model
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

- `contextWindow` (optional) is the context size in tokens. The chat footer then shows `(used/size)`.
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

Copyright (c) 2026 Marko Mijacevic. All rights reserved.

You may download, install and use the Merlin binaries from this repository free of charge. You may not
sell them, change them, or give them to other people as your own product. The source code is not part of
this license.

The software is provided "as is", without a warranty of any kind, express or implied. The author is not
liable for any claim, damage or other liability that comes from the software or from its use.
