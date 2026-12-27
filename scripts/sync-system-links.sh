#!/usr/bin/env bash
# Sync symlinks in install/ against system-installed Waywallen plugins and renderer/helper binaries.
# Needed because waywallen and plugin.toml resolve helper paths relative to <exec>/../
# and system dnf upgrades may rename or add renderer binaries (e.g. open-wallpaper-engine 0.4.x
# moved waywallen-wescene-renderer/waywallen-weweb-renderer to owe-scene and weweb/owe-web).
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
INSTALL_DIR="$REPO_DIR/install"

mkdir -p "$INSTALL_DIR/bin"

if [[ -d /usr/share/waywallen/plugins ]]; then
    mkdir -p "$INSTALL_DIR/share/waywallen"
    ln -sfn /usr/share/waywallen/plugins "$INSTALL_DIR/share/waywallen/plugins"
fi

if [[ -d /usr/share/icons ]]; then
    rm -f "$INSTALL_DIR/share/icons/icons"
    if [[ -f /usr/share/icons/hicolor/index.theme ]]; then
        mkdir -p "$INSTALL_DIR/share/icons/hicolor"
        ln -sfn /usr/share/icons/hicolor/index.theme "$INSTALL_DIR/share/icons/hicolor/index.theme"
    fi
fi

# Remove dangling symlinks left behind by upstream package renames
if [[ -d "$INSTALL_DIR/bin" ]]; then
    find "$INSTALL_DIR/bin" -maxdepth 2 -type l ! -exec test -e {} \; -delete
fi
if [[ -d "$INSTALL_DIR/lib" ]]; then
    find "$INSTALL_DIR/lib" -maxdepth 3 -type l ! -exec test -e {} \; -delete
    find "$INSTALL_DIR/lib" -depth -type d -empty -delete 2>/dev/null || true
fi

# Link system Waywallen & open-wallpaper-engine helpers (never replacing local waywallen / waywallen-ui)
for helper in /usr/bin/waywallen-* /usr/bin/owe-*; do
    [[ -e "$helper" ]] || continue
    base="$(basename "$helper")"
    [[ "$base" == "waywallen" || "$base" == "waywallen-ui" ]] && continue
    ln -sfn "$helper" "$INSTALL_DIR/bin/$base"
done

if [[ -d /usr/bin/weweb ]]; then
    if [[ ! -d "$INSTALL_DIR/bin/weweb" || -L "$INSTALL_DIR/bin/weweb" ]]; then
        ln -sfn /usr/bin/weweb "$INSTALL_DIR/bin/weweb"
    fi
fi

# Also inspect every installed plugin.toml for relative ../../../../<path> binaries
# so future upstream renames are discovered automatically.
if [[ -d /usr/share/waywallen/plugins ]]; then
    while IFS= read -r rel; do
        [[ -n "$rel" ]] || continue
        case "$rel" in
            bin/waywallen|bin/waywallen-ui) continue ;;
        esac
        sys_path="/usr/$rel"
        [[ -e "$sys_path" ]] || continue

        # If target lives in a subdirectory directly under /usr/bin/<subdir>/...,
        # link the whole /usr/bin/<subdir> directory so sibling runtime files resolve too.
        if [[ "$rel" == bin/*/* ]]; then
            subdir="${rel#bin/}"
            subdir="${subdir%%/*}"
            if [[ -d "/usr/bin/$subdir" && ( ! -d "$INSTALL_DIR/bin/$subdir" || -L "$INSTALL_DIR/bin/$subdir" ) ]]; then
                ln -sfn "/usr/bin/$subdir" "$INSTALL_DIR/bin/$subdir"
                continue
            fi
        fi

        dst="$INSTALL_DIR/$rel"
        mkdir -p "$(dirname "$dst")"
        ln -sfn "$sys_path" "$dst"
    done < <(
        grep -rhE '^[[:space:]]*bin[[:space:]]*=[[:space:]]*"\.\./\.\./\.\./\.\./' \
            /usr/share/waywallen/plugins/*/plugin.toml 2>/dev/null \
            | sed -E 's/^[^"]*"\.\.\/\.\.\/\.\.\/\.\.\/([^"]+)".*$/\1/' \
            | sort -u
    )
fi

if [[ -x /usr/lib/weweb/waywallen-weweb-renderer ]]; then
    mkdir -p "$INSTALL_DIR/lib/weweb"
    ln -sfn /usr/lib/weweb/waywallen-weweb-renderer "$INSTALL_DIR/lib/weweb/waywallen-weweb-renderer"
fi
