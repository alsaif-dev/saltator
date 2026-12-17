#!/usr/bin/env bash
# saltator installer bootstrap
#   from a clone:  ./install.sh [--install | --uninstall]
#   from the web:  curl -fsSL https://raw.githubusercontent.com/ignatiliya1/saltator/main/install.sh | bash
set -euo pipefail

here=$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" 2>/dev/null && pwd || true)
if [[ -n $here && -f $here/installer/install.py ]]; then
    exec python3 "$here/installer/install.py" "$@"
fi

command -v pacman >/dev/null || { echo "saltator: needs an Arch-based distro (pacman)" >&2; exit 1; }
for p in git python; do
    command -v "$p" >/dev/null || sudo pacman -S --needed --noconfirm "$p"
done
src=${XDG_DATA_HOME:-$HOME/.local/share}/saltator/src
if [[ -d $src/.git ]]; then
    git -C "$src" pull --ff-only
else
    mkdir -p "$(dirname "$src")"
    git clone --depth 1 https://github.com/ignatiliya1/saltator "$src"
fi
# piped through curl: the TUI reads keys from the terminal, not the pipe
exec python3 "$src/installer/install.py" "$@" </dev/tty
