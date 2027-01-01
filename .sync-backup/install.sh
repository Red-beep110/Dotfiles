#!/usr/bin/env bash
# Install the portable Hyprland rice for the current user.
set -euo pipefail

SOURCE_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
TARGET_HOME="$HOME"
DRY_RUN=0
WITH_AUDIO=0
WITH_TRAY=0
WITH_PALETTE=0
BACKUP_DIR=""

usage() {
    cat <<'EOF'
Usage: ./install.sh [OPTIONS]

Install the rice into the current user's home. No root access is used.

Options:
  --dry-run          Show planned files and checks; do not write or reload anything.
  --with-audio       Also enable PipeWire audio user units (packages must exist).
  --with-tray        Also enable nm-applet at Hyprland startup (package must exist).
  --with-palette     Also install the matugen palette generator and templates.
  --backup-dir DIR   Store backups here instead of ~/.local/share/rice-backups.
  -h, --help         Show this help.

Core packages: hyprland mako swaybg fuzzel waybar xdg-desktop-portal
               xdg-desktop-portal-hyprland xdg-desktop-portal-gtk luciole kitty lua
Audio packages (only with --with-audio): pipewire pipewire-audio pipewire-pulse wireplumber
Tray package (only with --with-tray): network-manager-applet
Palette package (only with --with-palette): matugen
EOF
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        --dry-run) DRY_RUN=1; shift ;;
        --with-audio) WITH_AUDIO=1; shift ;;
        --with-tray) WITH_TRAY=1; shift ;;
        --with-palette) WITH_PALETTE=1; shift ;;
        --backup-dir)
            [[ $# -ge 2 ]] || { echo 'error: --backup-dir requires a path' >&2; exit 2; }
            BACKUP_DIR="$2"; shift 2 ;;
        -h|--help) usage; exit 0 ;;
        *) echo "error: unknown option: $1" >&2; usage >&2; exit 2 ;;
    esac
done

if [[ "$TARGET_HOME" != /* ]]; then
    echo "error: HOME must be an absolute path: $TARGET_HOME" >&2
    exit 1
fi

BACKUP_DIR="${BACKUP_DIR:-$TARGET_HOME/.local/share/rice-backups/$(date +%Y%m%d-%H%M%S)-$$}"
WALLPAPER="$TARGET_HOME/.local/share/rice-portability/wallpaper/default.png"

log() { printf '%s\n' "$*"; }

run() {
    if (( DRY_RUN )); then
        printf 'DRY-RUN: %s\n' "$*"
    else
        "$@"
    fi
}

install_file() {
    local source="$1" destination="$2" mode="${3:-600}"
    if [[ ! -f "$source" ]]; then
        echo "error: missing package file: $source" >&2
        exit 1
    fi
    log "$( (( DRY_RUN )) && printf 'DRY-RUN: ' )install $source -> $destination (mode $mode)"
    if (( ! DRY_RUN )); then
        install -D -m "$mode" "$source" "$destination"
    fi
}

backup_file() {
    local destination="$1"
    if [[ -f "$destination" ]]; then
        log "Back up $destination"
        if (( ! DRY_RUN )); then
            install -D -m 600 "$destination" "$BACKUP_DIR/${destination#/}"
        fi
    fi
}

render_file() {
    local source="$1" destination="$2" mode="${3:-600}"
    backup_file "$destination"
    log "$( (( DRY_RUN )) && printf 'DRY-RUN: ' )render $source -> $destination"
    if (( ! DRY_RUN )); then
        install -D -m "$mode" /dev/null "$destination"
        sed -e "s|@WALLPAPER@|$WALLPAPER|g" -e "s|@HOME@|$TARGET_HOME|g" "$source" > "$destination"
        chmod "$mode" "$destination"
    fi
}

log "Rice source: $SOURCE_DIR"
log "Target home: $TARGET_HOME"
log "Wallpaper:   $WALLPAPER"
log "Backup:      $BACKUP_DIR"
log "Mode:        $([[ $DRY_RUN -eq 1 ]] && echo dry-run || echo apply)"

# Core configuration files.
render_file "$SOURCE_DIR/hypr/hyprland.lua" "$TARGET_HOME/.config/hypr/hyprland.lua"
render_file "$SOURCE_DIR/hypr/config/defaults.lua" "$TARGET_HOME/.config/hypr/config/defaults.lua"
render_file "$SOURCE_DIR/hypr/config/autostart.lua" "$TARGET_HOME/.config/hypr/config/autostart.lua"
install_file "$SOURCE_DIR/hypr/theme.lua" "$TARGET_HOME/.config/hypr/theme.lua"
install_file "$SOURCE_DIR/hypr/scripts/notification-center" "$TARGET_HOME/.config/hypr/scripts/notification-center" 755
install_file "$SOURCE_DIR/waybar/config.jsonc" "$TARGET_HOME/.config/waybar/config.jsonc"
install_file "$SOURCE_DIR/waybar/style.css" "$TARGET_HOME/.config/waybar/style.css"
install_file "$SOURCE_DIR/mako/config" "$TARGET_HOME/.config/mako/config"
install_file "$SOURCE_DIR/fuzzel/fuzzel.ini" "$TARGET_HOME/.config/fuzzel/fuzzel.ini"
install_file "$SOURCE_DIR/xdg-desktop-portal/hyprland-portals.conf" "$TARGET_HOME/.config/xdg-desktop-portal/hyprland-portals.conf"
install_file "$SOURCE_DIR/wallpaper/default.png" "$WALLPAPER"

# Optional tray autostart is inserted as a separate block, preserving the core file.
if (( WITH_TRAY )); then
    TRAY_FILE="$TARGET_HOME/.config/hypr/config/tray.lua"
    cat > "$SOURCE_DIR/.tray.tmp" <<'EOF'
-- Optional NetworkManager tray applet.
hl.on("hyprland.start", function ()
    hl.exec_cmd("nm-applet --indicator")
end)
EOF
    render_file "$SOURCE_DIR/.tray.tmp" "$TRAY_FILE"
    rm -f "$SOURCE_DIR/.tray.tmp"
    if grep -q 'require("config/' "$TARGET_HOME/.config/hypr/hyprland.lua"; then
        TRAY_REQUIRE='require("config/tray")'
    else
        TRAY_REQUIRE='require("config.tray")'
    fi
    if grep -q '^require("config/windowsWorkspaces")$' "$TARGET_HOME/.config/hypr/hyprland.lua"; then
        INSERT_BEFORE='require("config/windowsWorkspaces")'
    else
        INSERT_BEFORE='require("theme")'
    fi
    if (( DRY_RUN )); then
        log "DRY-RUN: add $TRAY_REQUIRE to $TARGET_HOME/.config/hypr/hyprland.lua before $INSERT_BEFORE"
    else
        python3 - "$TARGET_HOME/.config/hypr/hyprland.lua" "$INSERT_BEFORE" "$TRAY_REQUIRE" <<'PY'
from pathlib import Path
import sys
path, before, requirement = Path(sys.argv[1]), sys.argv[2], sys.argv[3]
lines = path.read_text().splitlines(keepends=True)
for index, line in enumerate(lines):
    if line.strip() == before:
        lines.insert(index, requirement + "\n")
        break
else:
    raise SystemExit(f"insertion point not found: {before}")
path.write_text("".join(lines))
PY
    fi
fi

# Optional palette generator. Paths are rendered for the target user.
if (( WITH_PALETTE )); then
    install_file "$SOURCE_DIR/palette/apply-wallpaper.sh" "$TARGET_HOME/.local/share/palette/apply-wallpaper.sh" 700
    render_file "$SOURCE_DIR/palette/config.toml" "$TARGET_HOME/.local/share/palette/config.toml"
    for template in "$SOURCE_DIR"/palette/templates/*; do
        install_file "$template" "$TARGET_HOME/.local/share/palette/templates/$(basename "$template")"
    done
fi

# Optional audio units. Packages are never installed by this script.
if (( WITH_AUDIO )); then
    log "$( (( DRY_RUN )) && printf 'DRY-RUN: ' )enable --now pipewire.socket pipewire.service wireplumber.service pipewire-pulse.socket pipewire-pulse.service"
    if (( ! DRY_RUN )); then
        systemctl --user daemon-reload
        systemctl --user enable --now pipewire.socket pipewire.service wireplumber.service pipewire-pulse.socket pipewire-pulse.service
    fi
fi

# Validate rendered files before any optional reload.
if (( ! DRY_RUN )); then
    luac -p "$TARGET_HOME/.config/hypr/hyprland.lua" \
        "$TARGET_HOME/.config/hypr/config/defaults.lua" \
        "$TARGET_HOME/.config/hypr/config/autostart.lua" \
        "$TARGET_HOME/.config/hypr/theme.lua"
    python3 -m json.tool "$TARGET_HOME/.config/waybar/config.jsonc" >/dev/null
    python3 -m py_compile "$TARGET_HOME/.config/hypr/scripts/notification-center"
    rm -rf "$TARGET_HOME/.config/hypr/scripts/__pycache__"
    fuzzel --check-config --config="$TARGET_HOME/.config/fuzzel/fuzzel.ini"
    if (( WITH_PALETTE )); then
        bash -n "$TARGET_HOME/.local/share/palette/apply-wallpaper.sh"
    fi
fi

log "Installation complete. Review the configuration, then reload Hyprland or log in again."
log "No packages were installed and no services were reloaded by the core installer."
