#!/usr/bin/env bash
# Safe updater for the TV rice, driven by GitHub tags.
#
# Safety rules:
#   - Only touches ~/.config/hypr-tv (never ~/.config/hypr).
#   - Only installs tagged releases (vX.Y.Z), never raw branch commits.
#   - Checks the download before installing, and asks you first.
#   - Backs up the current version, keeps the last 5, and can roll back.
#   - Your settings.conf and user.lua are carried over, never overwritten.
#
# Usage: tvupdate.sh [menu|check|update [--yes]|rollback [--yes]|backups|status]
#   --yes   don't ask (used by the settings screen, which asks with its own buttons)
#   status  one line for the settings screen: "<current>|<latest or ->|<checked epoch>|<backups>"
set -uo pipefail
. "$(dirname "$(readlink -f "$0")")/lib.sh"

STATE="${XDG_DATA_HOME:-$HOME/.local/share}/hypr-tv"
CACHE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/hypr-tv"
BACKUPS="$STATE/backups"
STAGING="$STATE/staging"
mkdir -p "$BACKUPS" "$CACHE_DIR"
export GIT_TERMINAL_PROMPT=0

O=$(rgb "$(get accent)"); M=$'\e[38;2;122;106;92m'; T=$'\e[38;2;217;205;189m'; X=$'\e[0m'

cur() { local v; v=$(tr -d '[:space:]' < "$DIR/VERSION" 2>/dev/null); echo "${v:-0.0.0}"; }

# Backups are named YYYYmmdd-HHMMSS-vX.Y.Z, so sorting by name is sorting by age.
# (Not by mtime: cp -a keeps the copied folder's old modification time.)
list_backups() { ls -1d "$BACKUPS"/*/ 2>/dev/null | sed 's#/$##' | sort -r; }

repo_url() {
    # TV_REPO_URL is only a testing hook.
    if [ -n "${TV_REPO_URL:-}" ]; then echo "$TV_REPO_URL"; return 0; fi
    local r
    r=$(get repo)
    [[ $r =~ ^[A-Za-z0-9._-]+/[A-Za-z0-9._-]+$ ]] || return 1
    echo "https://github.com/$r.git"
}

latest_tag() {
    git ls-remote --tags --refs "$1" 2>/dev/null \
        | awk '{print $2}' | sed 's#refs/tags/##' \
        | grep -E '^v[0-9]+\.[0-9]+\.[0-9]+$' | sort -V | tail -1
}

newer() { # newer <current> <candidate>: true if candidate is strictly newer
    [ "$1" != "$2" ] && [ "$(printf '%s\n%s\n' "$1" "$2" | sort -V | tail -1)" = "$2" ]
}

confirm() { # confirm <question> <default y|n>
    local a hint="[y/N]"
    [ "$2" = y ] && hint="[Y/n]"
    printf '%s %s ' "$1" "$hint"
    read -r a
    a=${a:-$2}
    [[ $a =~ ^[Yy] ]]
}

backup() {
    local dest="$BACKUPS/$(date +%Y%m%d-%H%M%S)-v$(cur)"
    cp -a "$DIR" "$dest" || return 1
    # keep the 5 newest backups
    list_backups | tail -n +6 | while read -r old; do rm -rf "$old"; done
    echo "$dest"
}

# swap_in <dir with a full copy of the rice files>
# Builds the new tree next to the live one, carries over the user's files,
# then swaps the directories. If anything fails, the old tree is put back.
swap_in() {
    local src="$1" new="$DIR.new" old="$DIR.old"
    rm -rf "$new" "$old"
    cp -a "$src" "$new" || return 1
    local f
    for f in settings.conf user.lua; do
        [ -e "$DIR/$f" ] && cp -a "$DIR/$f" "$new/$f"
    done
    chmod +x "$new"/*.sh "$new"/scripts/* 2>/dev/null
    if mv "$DIR" "$old" && mv "$new" "$DIR"; then
        rm -rf "$old"
        return 0
    fi
    [ -e "$old" ] && [ ! -e "$DIR" ] && mv "$old" "$DIR"
    return 1
}

reload_ui() {
    command -v hyprctl >/dev/null 2>&1 || return 0
    hyprctl reload </dev/null >/dev/null 2>&1
    setsid -f "$DIR/tvpanel-start.sh" </dev/null >/dev/null 2>&1
    sleep 1
    hyprctl configerrors 2>/dev/null | grep -viE '^[[:space:]]*$|no (config )?errors|^\[\]$' || true
}

cmd_check() { # cmd_check [quiet]
    local quiet="${1:-}" url tag
    if ! url=$(repo_url); then
        [ -z "$quiet" ] && echo "Set your GitHub repo (owner/name) in settings first."
        return 1
    fi
    tag=$(latest_tag "$url")
    if [ -z "$tag" ]; then
        [ -z "$quiet" ] && echo "Couldn't reach the repo, or it has no vX.Y.Z release tags."
        return 1
    fi
    echo "${tag#v}" > "$CACHE_DIR/latest"
    if newer "$(cur)" "${tag#v}"; then
        [ -z "$quiet" ] && echo "Update available: v$(cur) -> $tag"
        return 0
    fi
    [ -z "$quiet" ] && echo "You're up to date (v$(cur))."
    return 2
}

YES=""
cmd_update() {
    local url tag
    url=$(repo_url) || { echo "Set your GitHub repo (owner/name) in settings first."; return 1; }
    tag=$(latest_tag "$url")
    [ -z "$tag" ] && { echo "Couldn't reach the repo, or it has no vX.Y.Z release tags."; return 1; }
    if ! newer "$(cur)" "${tag#v}"; then
        echo "You're up to date (v$(cur))."
        return 0
    fi

    echo "Downloading $tag ..."
    rm -rf "$STAGING"
    if ! git clone -q --depth 1 --branch "$tag" "$url" "$STAGING" 2>/dev/null; then
        echo "Download failed. Nothing was changed."
        return 1
    fi

    # Check the download before touching anything.
    local f bad=""
    [ -f "$STAGING/hypr/hyprland.lua" ] || bad="missing hypr/hyprland.lua"
    [ -f "$STAGING/hypr/tvpanel.sh" ]   || bad="missing hypr/tvpanel.sh"
    [ -f "$STAGING/hypr/VERSION" ]      || bad="missing hypr/VERSION"
    if [ -z "$bad" ]; then
        for f in "$STAGING"/hypr/*.sh "$STAGING"/hypr/scripts/*; do
            [ -f "$f" ] || continue
            head -1 "$f" | grep -q bash || continue
            bash -n "$f" 2>/dev/null || bad="script has a syntax error: ${f##*/}"
        done
    fi
    # Files a release no longer has (still in the repo because a newer zip was unpacked over
    # it) are left out: hypr/FILES lists what belongs.
    if [ -z "$bad" ] && [ -s "$STAGING/hypr/FILES" ]; then
        local rel
        while IFS= read -r rel; do
            rel=${rel#"$STAGING/hypr/"}
            grep -qxF "$rel" "$STAGING/hypr/FILES" || rm -f "$STAGING/hypr/$rel"
        done < <(find "$STAGING/hypr" -type f ! -path '*/.git/*')
    fi
    if [ -z "$bad" ]; then
        local luac
        luac=$(command -v luac || command -v luac5.4 || true)
        if [ -n "$luac" ]; then
            for f in "$STAGING"/hypr/*.lua; do
                "$luac" -p "$f" 2>/dev/null || bad="Lua syntax error: ${f##*/}"
            done
        fi
    fi
    if [ -z "$bad" ] && [ "$(tr -d '[:space:]' < "$STAGING/hypr/VERSION")" != "${tag#v}" ]; then
        bad="tag $tag does not match the VERSION file"
    fi
    if [ -n "$bad" ]; then
        echo "Check failed ($bad). Nothing was changed."
        rm -rf "$STAGING"
        return 1
    fi

    echo
    if [ -f "$STAGING/CHANGELOG.md" ]; then
        echo "What's new:"
        head -n 20 "$STAGING/CHANGELOG.md"
        echo
    fi
    echo "Note: updates run scripts from $url. Only update from a repo you trust."
    if [ -z "$YES" ]; then
        confirm "Install $tag now?" n || { echo "Cancelled."; rm -rf "$STAGING"; return 0; }
    fi

    local bk
    bk=$(backup) || { echo "Backup failed. Nothing was changed."; return 1; }
    echo "Backed up to $bk"

    if ! swap_in "$STAGING/hypr"; then
        echo "Install failed. Your previous version is still in place."
        return 1
    fi
    rm -rf "$STAGING"
    echo "Installed v$(cur). Reloading ..."

    local errs
    errs=$(reload_ui)
    if [ -n "$errs" ]; then
        echo
        echo "Hyprland reported config errors after the update:"
        echo "$errs" | head -n 8
        [ -n "$YES" ] && return 3          # the settings screen offers the roll back
        if confirm "Roll back to the previous version?" y; then
            cmd_rollback --yes
            return 0
        fi
    fi
    echo "Update complete."
}

cmd_backups() {
    local n=0 b
    while read -r b; do
        [ -n "$b" ] || continue
        n=$((n + 1))
        echo "  $n) ${b##*/}"
    done < <(list_backups)
    [ "$n" -eq 0 ] && echo "  (no backups yet)"
    return 0
}

cmd_rollback() {
    local b="" c now
    now=$(cur)
    while read -r c; do
        [ -n "$c" ] || continue
        if [ "$(tr -d '[:space:]' < "$c/VERSION" 2>/dev/null)" != "$now" ]; then b="$c"; break; fi
    done < <(list_backups)
    [ -z "$b" ] && { echo "No older version in the backups to roll back to."; return 1; }
    if [ "${1:-}" != "--yes" ]; then
        confirm "Roll back to ${b##*/}? Your settings are kept." n || { echo "Cancelled."; return 0; }
    fi
    if swap_in "$b"; then
        echo "Rolled back to v$(cur). Reloading ..."
        reload_ui >/dev/null
        echo "Done."
    else
        echo "Rollback failed. Your current version is still in place."
        return 1
    fi
}

cmd_status() {
    local latest="-" checked=0 n=0
    [ -r "$CACHE_DIR/latest" ] && { latest=$(tr -d '[:space:]' < "$CACHE_DIR/latest"); checked=$(stat -c %Y "$CACHE_DIR/latest" 2>/dev/null || echo 0); }
    n=$(list_backups | grep -c .)
    printf '%s|%s|%s|%s\n' "$(cur)" "${latest:--}" "$checked" "$n"
}

cmd_menu() {
    local k
    while true; do
        clear
        printf '%s▌ Updates%s   %scurrent v%s   repo: %s%s\n\n' "$O" "$X" "$M" "$(cur)" "$(get repo)" "$X"
        printf '  %sc%s  check for updates\n' "$O" "$X"
        printf '  %su%s  install the latest update\n' "$O" "$X"
        printf '  %sr%s  roll back to the previous version\n' "$O" "$X"
        printf '  %sb%s  list backups\n' "$O" "$X"
        printf '  %sq%s  back\n\n' "$O" "$X"
        k=""
        read -rsn1 k || return 0
        case "$k" in
            c) echo; cmd_check; ;;
            u) echo; cmd_update; ;;
            r) echo; cmd_rollback; ;;
            b) echo; cmd_backups; ;;
            q) return 0 ;;
            *) continue ;;
        esac
        printf '\n%sPress any key...%s' "$M" "$X"
        read -rsn1 || return 0
    done
}

case "${1:-menu}" in
    menu)     cmd_menu ;;
    check)    cmd_check "${2:-}" ;;
    update)   [ "${2:-}" = --yes ] && YES=1; cmd_update ;;
    rollback) cmd_rollback "${2:-}" ;;
    status)   cmd_status ;;
    backups)  cmd_backups ;;
    *) echo "Usage: $0 [menu|check|update|rollback|backups]"; exit 2 ;;
esac
