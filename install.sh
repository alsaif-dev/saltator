#!/usr/bin/env bash
# saltator installer bootstrap
#   from a clone:  ./install.sh [--install | --uninstall]
#   from the web:  curl -fsSL https://raw.githubusercontent.com/ignatiliya1/saltator/main/install.sh | bash
set -euo pipefail

# git + python3 first (a fresh Void or minimal Fedora may lack them)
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

need git python3
src=${XDG_DATA_HOME:-$HOME/.local/share}/saltator/src
if [[ -d $src/.git ]]; then
    git -C "$src" pull --ff-only
else
    mkdir -p "$(dirname "$src")"
    git clone --depth 1 https://github.com/ignatiliya1/saltator "$src"
fi
# piped through curl: the TUI reads keys from the terminal, not the pipe
exec python3 "$src/installer/install.py" "$@" </dev/tty
