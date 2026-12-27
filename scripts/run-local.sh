#!/usr/bin/env bash
# Restart Waywallen with the locally built binaries and apply the auto-replay defaults:
#   - mute wallpaper when another app plays audio
#   - focused window                -> none (video behaves the same as other types)
#   - maximized window              -> pause every wallpaper type
#   - fullscreen window             -> pause every wallpaper type on all displays
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CFG="${XDG_CONFIG_HOME:-$HOME/.config}/waywallen/config.toml"

pkill -x waywallen || true
sleep 1

if [[ -f "$CFG" ]]; then
    cp -n "$CFG" "$CFG.bak-before-autoreplay" || true
    sed -i \
        -e '/^\[global\]/,/^\[/ s/^mute_when_other_audio = .*/mute_when_other_audio = true/' \
        -e '/^\[global\.auto_replay\]/,/^\[/ s/^focused = .*/focused = "none"/' \
        -e '/^\[global\.auto_replay\]/,/^\[/ s/^maximized = .*/maximized = "pause"/' \
        -e '/^\[global\.auto_replay\]/,/^\[/ s/^fullscreen = .*/fullscreen = "pause"/' \
        -e '/^\[global\.auto_replay\]/,/^\[/ s/^fullscreen_scope = .*/fullscreen_scope = "all_displays"/' \
        "$CFG"
fi

# Ensure helper/renderer symlinks match any recent system dnf upgrades.
bash "$REPO_DIR/scripts/sync-system-links.sh"

exec "$REPO_DIR/install/bin/waywallen" --ui "$REPO_DIR/install/bin/waywallen-ui"
