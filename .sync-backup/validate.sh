#!/usr/bin/env bash
# Validate package structure and perform an isolated installation.
set -euo pipefail

PKG="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
TEST_ROOT="${TMPDIR:-/tmp}/rice-portability-validation-$$"
trap 'rm -rf "$TEST_ROOT"' EXIT

fail() { echo "FAIL: $*" >&2; exit 1; }
pass() { echo "PASS: $*"; }

[[ -d "$PKG/hypr/config" ]] || fail 'missing hypr/config'
[[ -f "$PKG/hypr/hyprland.lua" ]] || fail 'missing main Lua'
[[ -f "$PKG/hypr/config/defaults.lua" ]] || fail 'missing defaults'
[[ -f "$PKG/hypr/config/autostart.lua" ]] || fail 'missing autostart'
[[ -f "$PKG/wallpaper/default.png" ]] || fail 'missing wallpaper'

bash -n "$PKG/install.sh" "$PKG/palette/apply-wallpaper.sh"
luac -p "$PKG/hypr/hyprland.lua" "$PKG/hypr/config/defaults.lua" "$PKG/hypr/theme.lua"
python3 -m json.tool "$PKG/waybar/config.jsonc" >/dev/null
python3 -m py_compile "$PKG/hypr/scripts/notification-center"
rm -rf "$PKG/hypr/scripts/__pycache__"
pass 'package syntax and required files'

# Autostart and matugen config intentionally contain placeholders.
grep -q '@WALLPAPER@' "$PKG/hypr/config/autostart.lua" || fail 'wallpaper placeholder missing'
grep -q '@HOME@' "$PKG/palette/config.toml" || fail 'home placeholder missing'
if grep -R -n '/home/arch' "$PKG" --exclude='default.png' --exclude='SHA256SUMS' --exclude='validate.sh' >/dev/null; then
    fail 'machine-specific /home/arch path remains'
fi
pass 'portable placeholders and no hardcoded original home'

mkdir -p "$TEST_ROOT/home"
HOME="$TEST_ROOT/home" "$PKG/install.sh" --with-tray --with-palette \
    --backup-dir "$TEST_ROOT/backups" > "$TEST_ROOT/install.log"

[[ -f "$TEST_ROOT/home/.config/hypr/config/tray.lua" ]] || fail 'optional tray file missing'
grep -q 'require("config.tray")' "$TEST_ROOT/home/.config/hypr/hyprland.lua" || fail 'tray require missing'
grep -q "$TEST_ROOT/home/.local/share/rice-portability/wallpaper/default.png" \
    "$TEST_ROOT/home/.config/hypr/config/autostart.lua" || fail 'wallpaper was not rendered for target home'
grep -q "$TEST_ROOT/home/.config/hypr/theme.lua" \
    "$TEST_ROOT/home/.local/share/palette/config.toml" || fail 'matugen output was not rendered for target home'
if grep -R -n '@WALLPAPER@\|@HOME@' "$TEST_ROOT/home/.config" "$TEST_ROOT/home/.local/share/palette" >/dev/null; then
    fail 'unrendered placeholder after install'
fi

luac -p "$TEST_ROOT/home/.config/hypr/hyprland.lua" \
    "$TEST_ROOT/home/.config/hypr/config/defaults.lua" \
    "$TEST_ROOT/home/.config/hypr/config/autostart.lua" \
    "$TEST_ROOT/home/.config/hypr/config/tray.lua" \
    "$TEST_ROOT/home/.config/hypr/theme.lua"
python3 -m json.tool "$TEST_ROOT/home/.config/waybar/config.jsonc" >/dev/null
fuzzel --check-config --config="$TEST_ROOT/home/.config/fuzzel/fuzzel.ini"
bash -n "$TEST_ROOT/home/.local/share/palette/apply-wallpaper.sh"
pass 'isolated install, optional components, and target-home rendering'

# Verify an existing destination is backed up before replacement.
printf 'original test content\n' > "$TEST_ROOT/home/.config/hypr/config/defaults.lua"
HOME="$TEST_ROOT/home" "$PKG/install.sh" --backup-dir "$TEST_ROOT/backups-2" >/dev/null
[[ -f "$TEST_ROOT/backups-2/${TEST_ROOT#/}/home/.config/hypr/config/defaults.lua" ]] || fail 'backup missing'
grep -q 'original test content' "$TEST_ROOT/backups-2/${TEST_ROOT#/}/home/.config/hypr/config/defaults.lua" || fail 'backup content mismatch'
pass 'existing-file backup'

# Render palette output only inside the isolated home.
HOME="$TEST_ROOT/home" "$TEST_ROOT/home/.local/share/palette/apply-wallpaper.sh" \
    --stage "$TEST_ROOT/home/.local/share/palette/stage" \
    "$TEST_ROOT/home/.local/share/rice-portability/wallpaper/default.png" >/dev/null
[[ -s "$TEST_ROOT/home/.local/share/palette/stage/${TEST_ROOT#/}/home/.config/hypr/theme.lua" ]] || fail 'staged theme missing'
pass 'staged palette generation'

echo 'All package validation checks passed.'
