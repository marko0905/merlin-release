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
5. Installs it as `~/.local/bin/merlin`. It does not use `sudo` and does not change your shell files.
   If `~/.local/bin` is not on your `PATH`, it prints the line to add.

The installer does not run as root. Options (environment variables):

| Variable | Effect |
|---|---|
| `MERLIN_VERSION=0.1.0` | Install this version, not the newest |
| `MERLIN_INSTALL_DIR=/path/bin` | Install into this dir, not `~/.local/bin` |

```sh
curl -fsSL https://raw.githubusercontent.com/marko0905/merlin-release/main/install.sh | MERLIN_VERSION=0.1.0 sh
```

## First start

```sh
merlin            # interactive mode
```

Merlin needs a model server. In interactive mode, type `/connect` to add one (URL, model and API key).
Print mode runs one prompt and exits: `merlin -p "explain this repo"`. `merlin --help` lists all flags.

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

Remove `~/.config/merlin` only if you do not want to keep your settings and sessions. It contains your
API keys in `auth.json`.

## License

Copyright (c) 2026 Marko Mijacevic. All rights reserved.

You may download, install and use the Merlin binaries from this repository free of charge. You may not
sell them, change them, or give them to other people as your own product. The source code is not part of
this license.

The software is provided "as is", without a warranty of any kind, express or implied. The author is not
liable for any claim, damage or other liability that comes from the software or from its use.
