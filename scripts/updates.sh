#!/bin/sh
# Pending package updates, for UpdateService.
#   updates.sh check     one "source<TAB>package" line per pending update, and
#                        "!source<TAB>reason" for a check that couldn't run
#   updates.sh upgrade   run the interactive upgrade (in a terminal)
# Both accept --no-aur and --no-flatpak to leave those sources out.
# Checks never need root. apt only reads the package lists already on disk (the
# distribution's timer or `apt update` refreshes them); the others query their
# repositories as the current user.

has() { command -v "$1" >/dev/null 2>&1; }

# The system package manager: the first one found.
manager() {
    for m in pacman apt-get dnf zypper apk xbps-install; do
        has "$m" && { echo "$m"; return; }
    done
}
aur_helper() {
    [ -n "$use_aur" ] || return 0
    for h in paru yay; do has "$h" && { echo "$h"; return; }; done
}

fail() { printf '!%s\t%s\n' "$1" "$2"; }

# report <source> <exit status> <ok statuses> <output>, package names one per line
report() {
    case " $3 " in
        *" $2 "*) printf '%s\n' "$4" | awk -v s="$1" 'NF { print s "\t" $1 }' ;;
        *) fail "$1" "check failed (exit $2)" ;;
    esac
}

check() {
    # Parsed output must not be translated.
    export LC_ALL=C
    case "$(manager)" in
        pacman)
            # checkupdates syncs a private database; `pacman -Qu` alone would be stale.
            if has checkupdates; then
                out=$(checkupdates 2>/dev/null); report pacman $? "0 2" "$out"
            else
                fail pacman "install pacman-contrib (checkupdates)"
            fi
            h=$(aur_helper)
            if [ -n "$h" ]; then
                # Exits 1 when there is nothing to update.
                out=$("$h" -Qua 2>/dev/null); st=$?
                [ "$st" = 1 ] && [ -z "$out" ] && st=0
                report aur "$st" 0 "$(printf '%s\n' "$out" | grep -v '\[ignored\]')"
            fi ;;
        apt-get)
            out=$(apt-get -s -o Debug::NoLocking=true dist-upgrade 2>/dev/null); st=$?
            report apt "$st" 0 "$(printf '%s\n' "$out" | awk '$1 == "Inst" { print $2 }')" ;;
        dnf)
            # Exit 100 means updates are available.
            out=$(dnf -q check-update 2>/dev/null); st=$?
            report dnf "$st" "0 100" "$(printf '%s\n' "$out" | awk '/^Obsoleting/ { exit } NF == 3 { print $1 }')" ;;
        zypper)
            out=$(zypper --non-interactive --quiet list-updates 2>/dev/null); st=$?
            report zypper "$st" 0 "$(printf '%s\n' "$out" | awk -F'|' '$1 ~ /^v *$/ { gsub(/ /, "", $3); print $3 }')" ;;
        apk)
            out=$(apk list --upgradable 2>/dev/null); st=$?
            report apk "$st" 0 "$(printf '%s\n' "$out" | awk '{ sub(/-[^-]+-r[0-9]+$/, "", $1); print $1 }')" ;;
        xbps-install)
            # -M syncs the repository index in memory only.
            out=$(xbps-install -Mun 2>/dev/null); st=$?
            report xbps "$st" 0 "$(printf '%s\n' "$out" | awk '{ sub(/-[^-]+$/, "", $1); print $1 }')" ;;
    esac
    if [ -n "$use_flatpak" ] && has flatpak; then
        out=$(flatpak remote-ls --updates --columns=application,branch 2>/dev/null); st=$?
        # One ref per branch: the same runtime is often installed in several.
        report flatpak "$st" 0 "$(printf '%s\n' "$out" | awk 'NF { print $1 (NF > 1 ? "//" $2 : "") }')"
    fi
}

upgrade() {
    case "$(manager)" in
        pacman)
            h=$(aur_helper)
            if [ -n "$h" ]; then "$h" -Syu; else sudo pacman -Syu; fi ;;
        apt-get) sudo apt-get update && sudo apt-get dist-upgrade ;;
        dnf) sudo dnf upgrade ;;
        zypper)
            # Tumbleweed is a rolling release, upgraded with dup.
            if grep -q 'tumbleweed' /etc/os-release; then sudo zypper dup; else sudo zypper update; fi ;;
        apk) sudo apk update && sudo apk upgrade ;;
        xbps-install) sudo xbps-install -Su ;;
    esac
    if [ -n "$use_flatpak" ] && has flatpak; then flatpak update; fi
}

action=$1
[ $# -gt 0 ] && shift
use_aur=1 use_flatpak=1
for arg in "$@"; do
    case "$arg" in
        --no-aur) use_aur= ;;
        --no-flatpak) use_flatpak= ;;
    esac
done

case "$action" in
    check) check ;;
    upgrade)
        upgrade
        # Refresh the bar icon now rather than at the next scheduled check.
        "$(dirname -- "$0")/../launch.sh" ipc call updates check >/dev/null 2>&1
        printf '\nPress Enter to close'; read -r _ ;;
    *) echo "usage: updates.sh check|upgrade [--no-aur] [--no-flatpak]" >&2; exit 2 ;;
esac
