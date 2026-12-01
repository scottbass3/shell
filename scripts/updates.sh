#!/bin/sh
# Pending package updates, for UpdateService.
#   updates.sh check     one "source<TAB>package" line per pending update, and
#                        "!source<TAB>reason" for a check that couldn't run
#   updates.sh upgrade   run the interactive upgrade (in a terminal)
# Both accept --no-aur and --no-flatpak to leave those sources out.
# "~system<TAB>text" is a note about the system, shown in the panel.
# Checks never need root. checkupdates, the AUR helpers, dnf, xbps and Flatpak
# query their repositories as the current user. apt, zypper and apk only read
# the metadata already on disk: their results are as fresh as its last refresh
# (a system timer, or `apt update`, `zypper refresh`, `apk update`).

has() { command -v "$1" >/dev/null 2>&1; }

# Each source has its own time limit, so a stalled one doesn't lose the others.
# UpdateService's limit on the whole check must stay above their sum.
limit() { timeout 90 "$@"; }

# On NixOS, system updates come from the configuration: nothing to list.
is_nixos() { [ -e /etc/NIXOS ]; }

# The system package manager: the first one found.
manager() {
    is_nixos && return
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
        *)
            if [ "$2" = 124 ]; then fail "$1" "check timed out"
            else fail "$1" "check failed (exit $2)"; fi ;;
    esac
}

check() {
    # Parsed output must not be translated.
    export LC_ALL=C
    if is_nixos; then
        printf '~system\t%s\n' "NixOS: system updates are managed by your configuration"
    fi
    case "$(manager)" in
        pacman)
            # checkupdates syncs a private database; `pacman -Qu` alone would be stale.
            if has checkupdates; then
                out=$(limit checkupdates 2>/dev/null); report pacman $? "0 2" "$out"
            else
                fail pacman "install pacman-contrib (checkupdates)"
            fi
            h=$(aur_helper)
            if [ -n "$h" ]; then
                # Exits 1 both when there is nothing to update and on errors;
                # only an error writes to stderr ("warning:" lines aside).
                if errlog=$(mktemp); then
                    out=$(limit "$h" -Qua 2>"$errlog"); st=$?
                    [ "$st" = 1 ] && [ -z "$out" ] \
                        && ! grep -qv -e '^warning:' -e '^[[:space:]]*$' "$errlog" && st=0
                    rm -f "$errlog"
                else
                    out='' st=1
                fi
                report aur "$st" 0 "$(printf '%s\n' "$out" | grep -v '\[ignored\]')"
            fi ;;
        apt-get)
            out=$(limit apt-get -s -o Debug::NoLocking=true dist-upgrade 2>/dev/null); st=$?
            report apt "$st" 0 "$(printf '%s\n' "$out" | awk '$1 == "Inst" { print $2 }')" ;;
        dnf)
            # Exit 100 means updates are available.
            out=$(limit dnf -q check-update 2>/dev/null); st=$?
            # A long name is alone on its line, version and repo on the next.
            report dnf "$st" "0 100" "$(printf '%s\n' "$out" | awk '
                /^Obsoleting/ { exit }
                NF == 3 { print $1 }
                NF == 2 && /^[ \t]/ && name != "" { print name }
                { name = (NF == 1 && /^[^ \t]+\.[^ \t]+$/) ? $1 : "" }')" ;;
        zypper)
            out=$(limit zypper --non-interactive --quiet list-updates 2>/dev/null); st=$?
            report zypper "$st" 0 "$(printf '%s\n' "$out" | awk -F'|' '$1 ~ /^v *$/ { gsub(/ /, "", $3); print $3 }')" ;;
        apk)
            out=$(limit apk list --upgradable 2>/dev/null); st=$?
            report apk "$st" 0 "$(printf '%s\n' "$out" | awk '{ sub(/-[^-]+-r[0-9]+$/, "", $1); print $1 }')" ;;
        xbps-install)
            # -M syncs the repository index in memory only.
            out=$(limit xbps-install -Mun 2>/dev/null); st=$?
            report xbps "$st" 0 "$(printf '%s\n' "$out" | awk '{ sub(/-[^-]+$/, "", $1); print $1 }')" ;;
    esac
    if [ -n "$use_flatpak" ] && has flatpak; then
        out=$(limit flatpak remote-ls --updates --columns=application,branch 2>/dev/null); st=$?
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
