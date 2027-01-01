#!/usr/bin/env bash
# Install the complete portable Hyprland rice for the current user.
set -euo pipefail

SOURCE_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
TARGET_HOME="${HOME:-}"
DRY_RUN=0
BACKUP_DIR=""

# Complete direct Arch package set required by the rice configuration.
PACKAGES=(
    hyprland
    hyprpolkitagent
    mako
    swaybg
    fuzzel
    waybar
    wireplumber
    pipewire
    pipewire-audio
    pipewire-pulse
    xdg-desktop-portal
    xdg-desktop-portal-hyprland
    xdg-desktop-portal-gtk
    matugen
    network-manager-applet
    luciole
    kitty
    lua
    playerctl
    lm_sensors
    python
    brightnessctl
)

AUDIO_UNITS=(
    pipewire.socket
    pipewire.service
    wireplumber.service
    pipewire-pulse.socket
    pipewire-pulse.service
)

usage() {
    cat <<'EOF'
Usage: ./install.sh [OPTIONS]

Install all required Arch packages, all rice configuration components, and
enable the PipeWire/WirePlumber audio user units for the current user's $HOME.

Options:
  --dry-run          Print planned commands and files; do not run pacman or
                     systemctl, write files, create backups, or touch services.
  --backup-dir DIR   Store backups here instead of ~/.local/share/rice-backups/<timestamp>-<pid>.
  -h, --help         Show this help.

Packages installed (single pacman -S --needed transaction; sudo used when available):
  pacman -S --needed hyprland hyprpolkitagent mako swaybg fuzzel waybar wireplumber pipewire pipewire-audio pipewire-pulse xdg-desktop-portal xdg-desktop-portal-hyprland xdg-desktop-portal-gtk matugen network-manager-applet luciole kitty lua playerctl lm_sensors python brightnessctl

CPU temperature uses Waybar's temperature module with a sensor auto-detected at
install time (k10temp on AMD, coretemp on Intel; @CPU_HWMON@ in waybar/config.jsonc).
EOF
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        --dry-run) DRY_RUN=1; shift ;;
        --backup-dir)
            [[ $# -ge 2 ]] || { echo 'error: --backup-dir requires a path' >&2; exit 2; }
            BACKUP_DIR="$2"
            shift 2
            ;;
        -h|--help) usage; exit 0 ;;
        *) echo "error: unknown option: $1" >&2; usage >&2; exit 2 ;;
    esac
done

if [[ -z "$TARGET_HOME" || "$TARGET_HOME" != /* ]]; then
    echo "error: HOME must be a non-empty absolute path: ${TARGET_HOME:-<unset>}" >&2
    exit 1
fi
while [[ "$TARGET_HOME" != "/" && "$TARGET_HOME" == */ ]]; do
    TARGET_HOME="${TARGET_HOME%/}"
done

BACKUP_DIR="${BACKUP_DIR:-$TARGET_HOME/.local/share/rice-backups/$(date +%Y%m%d-%H%M%S)-$$}"
WALLPAPER="$TARGET_HOME/.local/share/rice-portability/wallpaper/default.png"

# Fail before running pacman if any source file is missing from the package.
REQUIRED_SOURCES=(
    hypr/hyprland.lua
    hypr/config/defaults.lua
    hypr/config/autostart.lua
    hypr/config/env_variables.lua
    hypr/config/permissions.lua
    hypr/config/look-and-feel.lua
    hypr/config/layers.lua
    hypr/config/monitors.lua
    hypr/config/input.lua
    hypr/config/keybinds.lua
    hypr/config/windowsWorkspaces.lua
    hypr/config/misc.lua
    hypr/theme.lua
    hypr/scripts/notification-center
    waybar/config.jsonc
    waybar/style.css
    mako/config
    fuzzel/fuzzel.ini
    xdg-desktop-portal/hyprland-portals.conf
    wallpaper/default.png
    palette/apply-wallpaper.sh
    palette/config.toml
    palette/templates/theme.lua.tpl
    palette/templates/waybar-style.css.tpl
    palette/templates/mako.conf.tpl
    palette/templates/fuzzel.ini.tpl
)
for relative in "${REQUIRED_SOURCES[@]}"; do
    if [[ ! -f "$SOURCE_DIR/$relative" ]]; then
        echo "error: missing package file: $SOURCE_DIR/$relative" >&2
        exit 1
    fi
done

log() { printf '%s\n' "$*"; }

print_command() {
    printf 'DRY-RUN:'
    printf ' %q' "$@"
    printf '\n'
}

run() {
    if (( DRY_RUN )); then
        print_command "$@"
    else
        "$@"
    fi
}

install_file() {
    local source="$1" destination="$2" mode="${3:-600}"
    backup_file "$destination"
    log "$( (( DRY_RUN )) && printf 'DRY-RUN: ' )install $source -> $destination (mode $mode)"
    if (( ! DRY_RUN )); then
        install -D -m "$mode" "$source" "$destination"
    fi
}

backup_file() {
    local destination="$1"
    if [[ -f "$destination" ]]; then
        log "$( (( DRY_RUN )) && printf 'DRY-RUN: ' )back up $destination -> $BACKUP_DIR/${destination#/}"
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
        # Literal string replacement handles '&', '|', and spaces in paths safely.
        python3 - "$source" "$destination" "$mode" "$TARGET_HOME" "$WALLPAPER" "$CPU_HWMON" <<'PY'
from pathlib import Path
import sys

source, destination, mode, home, wallpaper, cpu_hwmon = sys.argv[1:7]
text = Path(source).read_text(encoding="utf-8")
text = (
    text.replace("@WALLPAPER@", wallpaper)
    .replace("@HOME@", home)
    .replace("@CPU_HWMON@", cpu_hwmon)
)
dest = Path(destination)
dest.parent.mkdir(parents=True, exist_ok=True)
dest.write_text(text, encoding="utf-8")
dest.chmod(int(mode, 8))
PY
    fi
}

detect_cpu_hwmon() {
    # Prefer a CPU sensor driver that is already present in sysfs.
    local name_file name
    for name_file in /sys/class/hwmon/hwmon*/name; do
        [[ -r "$name_file" ]] || continue
        name="$(cat "$name_file" 2>/dev/null || true)"
        case "$name" in
            k10temp*) printf 'k10temp\n'; return 0 ;;
        esac
    done
    for name_file in /sys/class/hwmon/hwmon*/name; do
        [[ -r "$name_file" ]] || continue
        name="$(cat "$name_file" 2>/dev/null || true)"
        case "$name" in
            coretemp*) printf 'coretemp\n'; return 0 ;;
        esac
    done

    # Fall back to CPU vendor if sensor modules are not loaded yet (e.g. chroot/ISO).
    local vendor
    vendor="$(awk -F: '/^vendor_id/ {gsub(/[[:space:]]/, "", $2); print $2; exit}' /proc/cpuinfo 2>/dev/null || true)"
    case "$vendor" in
        AuthenticAMD) printf 'k10temp\n' ;;
        GenuineIntel) printf 'coretemp\n' ;;
        *)
            printf 'k10temp\n'
            printf 'warning: could not detect k10temp or coretemp; defaulting to k10temp. Edit hwmon-by-name in waybar/config.jsonc if needed.\n' >&2
            ;;
    esac
}

CPU_HWMON="$(detect_cpu_hwmon)"

# 1. Packages: single unified pacman transaction (sudo only for pacman, if available).
PACMAN_CMD=(pacman -S --needed "${PACKAGES[@]}")
if command -v sudo >/dev/null 2>&1; then
    PACMAN_CMD=(sudo "${PACMAN_CMD[@]}")
fi
log "Installing required Arch packages..."
run "${PACMAN_CMD[@]}"

# 2. Configuration: install every component unconditionally.
log "Installing rice configuration..."
log "CPU temperature sensor (hwmon-by-name): $CPU_HWMON"
render_file "$SOURCE_DIR/hypr/hyprland.lua" "$TARGET_HOME/.config/hypr/hyprland.lua"
for section in \
    defaults \
    autostart \
    env_variables \
    permissions \
    look-and-feel \
    layers \
    monitors \
    input \
    keybinds \
    windowsWorkspaces \
    misc
do
    render_file "$SOURCE_DIR/hypr/config/$section.lua" "$TARGET_HOME/.config/hypr/config/$section.lua"
done
install_file "$SOURCE_DIR/hypr/theme.lua" "$TARGET_HOME/.config/hypr/theme.lua"
install_file "$SOURCE_DIR/hypr/scripts/notification-center" "$TARGET_HOME/.config/hypr/scripts/notification-center" 755
render_file "$SOURCE_DIR/waybar/config.jsonc" "$TARGET_HOME/.config/waybar/config.jsonc"
install_file "$SOURCE_DIR/waybar/style.css" "$TARGET_HOME/.config/waybar/style.css"
install_file "$SOURCE_DIR/mako/config" "$TARGET_HOME/.config/mako/config"
install_file "$SOURCE_DIR/fuzzel/fuzzel.ini" "$TARGET_HOME/.config/fuzzel/fuzzel.ini"
install_file "$SOURCE_DIR/xdg-desktop-portal/hyprland-portals.conf" "$TARGET_HOME/.config/xdg-desktop-portal/hyprland-portals.conf"
install_file "$SOURCE_DIR/wallpaper/default.png" "$WALLPAPER"

# Palette generator config, templates, and manual updater (always installed).
install_file "$SOURCE_DIR/palette/apply-wallpaper.sh" "$TARGET_HOME/.local/share/palette/apply-wallpaper.sh" 700
render_file "$SOURCE_DIR/palette/config.toml" "$TARGET_HOME/.local/share/palette/config.toml"
for template in theme.lua.tpl waybar-style.css.tpl mako.conf.tpl fuzzel.ini.tpl; do
    install_file "$SOURCE_DIR/palette/templates/$template" "$TARGET_HOME/.local/share/palette/templates/$template"
done

# 3. Audio user units: enabled unconditionally after packages and configuration.
log "Enabling PipeWire/WirePlumber user units..."
if (( DRY_RUN )); then
    print_command systemctl --user daemon-reload
    print_command systemctl --user enable --now "${AUDIO_UNITS[@]}"
else
    systemctl --user daemon-reload
    systemctl --user enable --now "${AUDIO_UNITS[@]}"
fi

# 4. Validate rendered files on a real apply (never touch live services here).
if (( ! DRY_RUN )); then
    log "Validating rendered configuration files..."
    mapfile -t LUA_FILES < <(
        printf '%s\n' "$TARGET_HOME/.config/hypr/hyprland.lua" "$TARGET_HOME/.config/hypr/theme.lua"
        find "$TARGET_HOME/.config/hypr/config" -maxdepth 1 -type f -name '*.lua' -print | LC_ALL=C sort
    )
    luac -p "${LUA_FILES[@]}"
    python3 -m json.tool "$TARGET_HOME/.config/waybar/config.jsonc" >/dev/null
    python3 -m py_compile "$TARGET_HOME/.config/hypr/scripts/notification-center"
    rm -rf "$TARGET_HOME/.config/hypr/scripts/__pycache__"
    fuzzel --check-config --config="$TARGET_HOME/.config/fuzzel/fuzzel.ini"
    bash -n "$TARGET_HOME/.local/share/palette/apply-wallpaper.sh"
    log "Validation passed."
fi

if (( DRY_RUN )); then
    log "Dry run complete. No packages were installed, no files were written, and no services were changed."
else
    log "Installation complete. Review the configuration, then reload Hyprland or log in again."
fi
