#!/usr/bin/env bash
# pending updates for the bar's UPD widget
#   updates.sh count   how many packages have a newer version (repos + AUR), one number
#   updates.sh run     update everything in this terminal, then wait for a key
set -uo pipefail

aur=""
for h in yay paru; do command -v "$h" >/dev/null && { aur=$h; break; }; done

count() {
    if command -v pacman >/dev/null; then
        # checkupdates (pacman-contrib) syncs a private copy of the db, so it sees what's new without root
        { if command -v checkupdates >/dev/null; then checkupdates 2>/dev/null; else pacman -Qu 2>/dev/null; fi
          [[ -n $aur ]] && "$aur" -Qua 2>/dev/null; } | grep -c . || true
    elif command -v xbps-install >/dev/null; then
        xbps-install -Mun 2>/dev/null | grep -c . || true
    elif command -v dnf >/dev/null; then
        dnf -q check-update 2>/dev/null | awk 'NF == 3 && $1 ~ /\./' | grep -c . || true
    else
        echo 0
    fi
}

run() {
    printf '\e[1msaltator: updating\e[0m\n\n'
    if command -v pacman >/dev/null; then
        if [[ -n $aur ]]; then "$aur" -Syu; else sudo pacman -Syu; fi
    elif command -v xbps-install >/dev/null; then
        sudo xbps-install -Su
    elif command -v dnf >/dev/null; then
        sudo dnf upgrade
    fi
    printf '\n\e[1mdone.\e[0m press any key to close\n'
    read -rsn1
}

case ${1:-count} in
    count) count ;;
    run) run ;;
    *) echo "updates.sh count | run" >&2; exit 1 ;;
esac
