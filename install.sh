#!/bin/sh
# Merlin installer (plan 018, D-094 to D-097).
#
#   curl -fsSL https://raw.githubusercontent.com/marko0905/merlin-release/main/install.sh | sh
#
# What it does:
#   1. Finds the newest release of https://github.com/marko0905/merlin-release
#      (or the version in MERLIN_VERSION, for example MERLIN_VERSION=0.1.0).
#   2. Downloads the binary for this OS and CPU, SHA256SUMS and SHA256SUMS.sig.
#   3. Checks the signature of SHA256SUMS with ssh-keygen and the Merlin release key below.
#      Without ssh-keygen it prints a warning and checks only the SHA-256.
#   4. Checks the SHA-256 of the binary.
#   5. Installs it as $HOME/.local/bin/merlin (or $MERLIN_INSTALL_DIR/merlin). No sudo.
#   6. When that dir is not on your PATH, adds it in ONE shell start file, chosen by your login shell (D-105):
#      zsh ${ZDOTDIR:-$HOME}/.zshrc; bash ~/.bashrc (Linux) or ~/.bash_profile (macOS; an existing
#      ~/.bash_login or ~/.profile when there is no ~/.bash_profile); fish ~/.config/fish/conf.d/merlin.fish;
#      any other shell ~/.profile. A line that is already in the file is not added again.
#
# Platforms: macOS on Apple silicon (aarch64-macos), Linux on x86_64 (x86_64-linux).
#
# Variables:
#   MERLIN_VERSION       install this version (X.Y.Z) instead of the newest one
#   MERLIN_INSTALL_DIR   install into this dir instead of $HOME/.local/bin
#   MERLIN_NO_MODIFY_PATH=1  change no shell start file; only print the PATH line to add by hand
#   MERLIN_RELEASE_API   for tests only: the URL of the release list
#   MERLIN_RELEASE_BASE  for tests only: the download base URL (<base>/vX.Y.Z/<file>)
#
# POSIX sh. All the work is in main(), which runs on the last line: a cut download runs nothing.

# The Merlin release public key (fingerprint SHA256:RAq7l3L/eCTIyD0C7d4aFCVKtlPw3ID9bLHhY/VPoQc).
MERLIN_RELEASE_KEY='ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAILNP/I21SB2NkusC1DEVgeTvIREPyUrKBZZzOnDRX9CK merlin-release'
MERLIN_REPO='marko0905/merlin-release'
MERLIN_SIG_NAMESPACE='merlin-release'

say() {
    printf 'merlin install: %s\n' "$*"
}

die() {
    printf 'merlin install: error: %s\n' "$*" >&2
    exit 1
}

has() {
    command -v "$1" >/dev/null 2>&1
}

# fetch URL FILE: download URL into FILE with curl or wget. Returns non-zero on any failure.
fetch() {
    if has curl; then
        curl -fsSL --retry 2 --connect-timeout 15 -o "$2" "$1"
    elif has wget; then
        wget -q -T 30 -O "$2" "$1"
    else
        die "neither curl nor wget is installed. Install one of them and run the installer again."
    fi
}

# path_hint DIR: the line to add by hand (the old hint; also for the opt-out and a file that cannot be written).
path_hint() {
    say "$1 is not on your PATH. Add this line to your shell start file (~/.zshrc or ~/.bashrc):"
    printf '\n    export PATH="%s:$PATH"\n\n' "$1"
}

# start_file: the one shell start file for the PATH line, by the login shell $SHELL (D-105).
start_file() {
    case "${SHELL##*/}" in
    zsh) printf '%s/.zshrc\n' "${ZDOTDIR:-$HOME}" ;;
    bash)
        if [ "$(uname -s)" = Darwin ]; then
            # Terminal starts bash as a login shell: it reads the first of these that exists.
            for sf_name in .bash_profile .bash_login .profile; do
                if [ -f "$HOME/$sf_name" ]; then
                    printf '%s/%s\n' "$HOME" "$sf_name"
                    return 0
                fi
            done
            printf '%s/.bash_profile\n' "$HOME"
        else
            printf '%s/.bashrc\n' "$HOME"
        fi
        ;;
    fish) printf '%s/fish/conf.d/merlin.fish\n' "${XDG_CONFIG_HOME:-$HOME/.config}" ;;
    *) printf '%s/.profile\n' "$HOME" ;;
    esac
}

# add_to_path DIR: add DIR to PATH in the start file of the login shell (D-105). Never stops the install:
# when the file cannot be written, it prints the old hint.
add_to_path() {
    ap_dir=$1
    case "${MERLIN_NO_MODIFY_PATH:-0}" in
    "" | 0) ;;
    *)
        path_hint "$ap_dir"
        say "MERLIN_NO_MODIFY_PATH is set: no shell start file was changed."
        return 0
        ;;
    esac
    # A dir with a quote, $, backslash or backquote cannot go safely into the line: the hint only.
    case "$ap_dir" in
    *[\"\\\`\$]*)
        path_hint "$ap_dir"
        return 0
        ;;
    esac
    # The line keeps $HOME as text, so it stays right when the home dir moves.
    case "$ap_dir" in
    "$HOME"/*) ap_expr="\$HOME/${ap_dir#"$HOME"/}" ;;
    *) ap_expr=$ap_dir ;;
    esac
    ap_file=$(start_file)
    case "$ap_file" in
    */fish/conf.d/*) ap_line="contains -- \"$ap_expr\" \$PATH; or set -gx PATH \"$ap_expr\" \$PATH" ;;
    *) ap_line="export PATH=\"$ap_expr:\$PATH\"" ;;
    esac
    case "$ap_file" in
    "$HOME"/*) ap_show="~/${ap_file#"$HOME"/}" ;;
    *) ap_show=$ap_file ;;
    esac

    if [ -f "$ap_file" ] && grep -qF -- "$ap_line" "$ap_file" 2>/dev/null; then
        say "$ap_show already adds $ap_dir to PATH. Open a new terminal to use merlin."
        return 0
    fi
    mkdir -p "${ap_file%/*}" 2>/dev/null
    if printf '\n# Added by the Merlin installer (set MERLIN_NO_MODIFY_PATH=1 to skip this)\n%s\n' "$ap_line" \
        >>"$ap_file" 2>/dev/null; then
        say "added $ap_dir to PATH in $ap_show."
        say "Open a new terminal, or run this line to use merlin in this terminal now:"
        printf '\n    %s\n\n' "$ap_line"
    else
        say "cannot write $ap_show."
        path_hint "$ap_dir"
    fi
}

# detect_target: print the release target name for this machine, or stop with the reason.
detect_target() {
    os=$(uname -s)
    cpu=$(uname -m)
    case "$os" in
    Darwin)
        if [ "$cpu" = "x86_64" ]; then
            # A shell under Rosetta 2 on Apple silicon reports x86_64.
            if [ "$(sysctl -n sysctl.proc_translated 2>/dev/null)" = "1" ]; then
                cpu=arm64
            fi
        fi
        case "$cpu" in
        arm64 | aarch64) echo "aarch64-macos" ;;
        *) die "this Mac has an Intel CPU ($cpu). Merlin runs on macOS only on Apple silicon." ;;
        esac
        ;;
    Linux)
        case "$cpu" in
        x86_64 | amd64) echo "x86_64-linux" ;;
        *) die "Merlin runs on Linux only on x86_64. This CPU is $cpu." ;;
        esac
        ;;
    *)
        die "Merlin runs only on macOS (Apple silicon) and Linux (x86_64). This OS is $os."
        ;;
    esac
}

# sha256_of FILE: print the SHA-256 of FILE in lowercase hex.
sha256_of() {
    if has sha256sum; then
        sha256sum "$1" | cut -d ' ' -f 1
    elif has shasum; then
        shasum -a 256 "$1" | cut -d ' ' -f 1
    else
        die "no SHA-256 tool found (sha256sum or shasum). The download cannot be checked."
    fi
}

# check_signature DIR: check DIR/SHA256SUMS.sig against DIR/SHA256SUMS with the release key.
check_signature() {
    if ! has ssh-keygen; then
        say "WARNING: ssh-keygen is not installed, so the signature is not checked."
        say "WARNING: only the SHA-256 of the download is checked."
        return 0
    fi
    printf '%s namespaces="%s" %s\n' "$MERLIN_SIG_NAMESPACE" "$MERLIN_SIG_NAMESPACE" \
        "$MERLIN_RELEASE_KEY" >"$1/allowed_signers"
    if ssh-keygen -Y verify -f "$1/allowed_signers" -I "$MERLIN_SIG_NAMESPACE" -n "$MERLIN_SIG_NAMESPACE" \
        -s "$1/SHA256SUMS.sig" <"$1/SHA256SUMS" >"$1/verify.out" 2>&1; then
        say "signature OK (Merlin release key)"
        return 0
    fi
    # OpenSSH before 8.1 has no "-Y": treat it as no ssh-keygen.
    if grep -Eqi 'illegal option|unknown option|invalid option' "$1/verify.out"; then
        say "WARNING: this ssh-keygen cannot check signatures (OpenSSH 8.1 or later is needed)."
        say "WARNING: only the SHA-256 of the download is checked."
        return 0
    fi
    sed 's/^/  ssh-keygen: /' "$1/verify.out" >&2
    die "the signature of SHA256SUMS is not valid. The download was changed or is broken. Nothing was installed."
}

main() {
    if [ "$(id -u)" = "0" ]; then
        die "do not run the installer as root. Run it as your own user; it installs into your home dir."
    fi

    target=$(detect_target) || exit 1

    api=${MERLIN_RELEASE_API:-https://api.github.com/repos/$MERLIN_REPO/releases?per_page=10}
    base=${MERLIN_RELEASE_BASE:-https://github.com/$MERLIN_REPO/releases/download}
    dir=${MERLIN_INSTALL_DIR:-$HOME/.local/bin}

    tmp=$(mktemp -d 2>/dev/null || mktemp -d -t merlin-install) || die "cannot make a temp dir."
    trap 'rm -rf "$tmp"' EXIT
    trap 'exit 130' INT
    trap 'exit 143' TERM

    if [ -n "${MERLIN_VERSION:-}" ]; then
        version=${MERLIN_VERSION#v}
    else
        fetch "$api" "$tmp/releases.json" ||
            die "cannot read the release list from GitHub ($api). Check the network. GitHub allows 60 requests per hour per address; MERLIN_VERSION=X.Y.Z skips this step."
        # The list is newest first; take the first tag_name.
        version=$(tr ',' '\n' <"$tmp/releases.json" | grep '"tag_name"' | head -n 1 |
            sed 's/.*"tag_name"[[:space:]]*:[[:space:]]*"v\{0,1\}\([^"]*\)".*/\1/')
        [ -n "$version" ] || die "the release list has no release."
    fi
    if ! printf '%s\n' "$version" | grep -Eq '^[0-9]+\.[0-9]+\.[0-9]+$'; then
        die "not a version number: '$version' (expected X.Y.Z)."
    fi

    file="merlin-$target"
    url="$base/v$version"
    say "installing Merlin $version ($target)"

    fetch "$url/$file" "$tmp/$file" || die "cannot download $url/$file. Is $version a Merlin release?"
    fetch "$url/SHA256SUMS" "$tmp/SHA256SUMS" || die "cannot download $url/SHA256SUMS."
    fetch "$url/SHA256SUMS.sig" "$tmp/SHA256SUMS.sig" || die "cannot download $url/SHA256SUMS.sig."

    check_signature "$tmp"

    want=$(grep "  $file\$" "$tmp/SHA256SUMS" | head -n 1 | cut -d ' ' -f 1)
    [ -n "$want" ] || die "SHA256SUMS has no line for $file."
    got=$(sha256_of "$tmp/$file") || exit 1
    if [ "$got" != "$want" ]; then
        die "the SHA-256 of $file does not match SHA256SUMS. The download is broken or was changed. Nothing was installed."
    fi
    say "SHA-256 OK"

    chmod 755 "$tmp/$file" || die "cannot make $file executable."
    if ! "$tmp/$file" --version </dev/null >"$tmp/version.out" 2>&1; then
        die "the downloaded binary does not run on this machine. Nothing was installed."
    fi

    mkdir -p "$dir" || die "cannot make the dir $dir."
    # Copy into the target dir first, then rename: the old merlin stays until the new one is complete.
    part="$dir/.merlin.install.$$"
    if ! cp "$tmp/$file" "$part" 2>/dev/null; then
        rm -f "$part"
        die "cannot write into $dir. Set MERLIN_INSTALL_DIR to a dir that you can write."
    fi
    chmod 755 "$part" && mv -f "$part" "$dir/merlin" || {
        rm -f "$part"
        die "cannot install $dir/merlin."
    }

    say "installed $dir/merlin ($(head -n 1 "$tmp/version.out"))"

    case ":$PATH:" in
    *":$dir:"*)
        found=$(command -v merlin 2>/dev/null)
        if [ -n "$found" ] && [ "$found" != "$dir/merlin" ]; then
            say "note: another merlin comes first on your PATH: $found"
        fi
        ;;
    *)
        add_to_path "$dir"
        ;;
    esac
    say "run 'merlin' to start. 'merlin update' gets new versions."
}

main "$@"
