#!/usr/bin/env bash
# saltator installer bootstrap
#   from a clone:  ./install.sh [--install | --uninstall]
#   from the web:  curl -fsSL https://raw.githubusercontent.com/ignatiliya1/saltator/main/install.sh | bash
#                  (downloads the latest GitHub release into ~/.local/share/saltator/src)
set -euo pipefail

# the tools this script needs first (a fresh Void or minimal Fedora may lack them)
need() {
    local miss=() c
    for c in "$@"; do command -v "$c" >/dev/null || miss+=("$c"); done
    ((${#miss[@]})) || return 0
    if command -v pacman >/dev/null; then
        sudo pacman -S --needed --noconfirm "${miss[@]/python3/python}"
    elif command -v xbps-install >/dev/null; then
        sudo xbps-install -Sy "${miss[@]}"
    elif command -v dnf >/dev/null; then
        sudo dnf install -y "${miss[@]}"
    else
        echo "saltator: needs Arch (pacman), Void (xbps) or Fedora (dnf)" >&2; exit 1
    fi
}

here=$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" 2>/dev/null && pwd || true)
if [[ -n $here && -f $here/installer/install.py ]]; then
    need python3
    exec python3 "$here/installer/install.py" "$@"
fi

need curl tar gzip python3
repo=https://github.com/ignatiliya1/saltator
src=${XDG_DATA_HOME:-$HOME/.local/share}/saltator/src

# releases/latest redirects to .../releases/tag/vX.Y.Z
latest=$(curl -fsSL -o /dev/null -w '%{url_effective}' "$repo/releases/latest")
tag=${latest##*/}
if [[ ! $tag =~ ^v[0-9][0-9A-Za-z.-]*$ ]]; then
    echo "saltator: can't find the latest release on $repo/releases" >&2; exit 1
fi
ver=${tag#v}

# already have this release: don't download it again
if [[ -d $src/.git || ! -f $src/installer/install.py || $(cat "$src/VERSION" 2>/dev/null) != "$ver" ]]; then
    mkdir -p "$(dirname "$src")"
    tmp=$(mktemp -d "$(dirname "$src")/.download.XXXXXX")
    trap 'rm -rf "$tmp"' EXIT
    echo "saltator: downloading $ver"
    curl -fL --progress-bar -o "$tmp/saltator.tar.gz" "$repo/releases/download/$tag/saltator-$ver.tar.gz"
    mkdir "$tmp/src"
    tar xzf "$tmp/saltator.tar.gz" -C "$tmp/src" --strip-components=1
    if [[ ! -f $tmp/src/installer/install.py ]]; then
        echo "saltator: the downloaded release looks broken" >&2; exit 1
    fi
    if [[ -d $src/.git ]]; then
        # older installs were a git clone: set it aside, it may have local edits
        mv "$src" "$src.git-$(date +%Y%m%d-%H%M%S)"
    else
        rm -rf "$src"
    fi
    mv "$tmp/src" "$src"
    rm -rf "$tmp"
    trap - EXIT
fi
# piped through curl: the TUI reads keys from the terminal, not the pipe
exec python3 "$src/installer/install.py" "$@" </dev/tty
