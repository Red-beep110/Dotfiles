#!/usr/bin/env bash
# Validate package structure and perform isolated installations with mocked
# pacman/systemctl/sudo so validation never installs packages or touches services.
set -euo pipefail

PKG="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
TEST_ROOT="$(mktemp -d "${TMPDIR:-/tmp}/rice-portability-validation.XXXXXX")"
trap 'rm -rf "$TEST_ROOT"' EXIT

fail() { echo "FAIL: $*" >&2; exit 1; }
pass() { echo "PASS: $*"; }

EXPECTED_PACKAGES=(
    hyprland hyprpolkitagent mako swaybg fuzzel waybar wireplumber pipewire
    pipewire-audio pipewire-pulse xdg-desktop-portal xdg-desktop-portal-hyprland
    xdg-desktop-portal-gtk matugen network-manager-applet luciole kitty lua
    playerctl lm_sensors
)

EXPECTED_SECTIONS=(
    autostart defaults env_variables input keybinds layers look-and-feel
    misc monitors permissions tray windowsWorkspaces
)

EXPECTED_AUDIO_UNITS=(
    pipewire.socket pipewire.service wireplumber.service
    pipewire-pulse.socket pipewire-pulse.service
)

# Construct legacy strings by concatenation so this script contains none of the
# literal strings it forbids elsewhere in the package.
LEGACY_OPT_STR='--wi''th-'
LEGACY_AUDIO_VAR='WITH''_AUDIO'
LEGACY_TRAY_VAR='WITH''_TRAY'
LEGACY_PALETTE_VAR='WITH''_PALETTE'
ORIG_HOME_STR='/home/''arch'
OPT_WORD='opt''ional'

for cmd in bash python3 luac lua fuzzel matugen sha256sum; do
    command -v "$cmd" >/dev/null 2>&1 || fail "required validation tool missing: $cmd"
done

# ---------------------------------------------------------------------------
# 1. Source files, required components, syntax, and static policy checks.
# ---------------------------------------------------------------------------
[[ -d "$PKG/hypr/config" ]] || fail 'missing hypr/config'
[[ -f "$PKG/hypr/hyprland.lua" ]] || fail 'missing main Lua'
for section in "${EXPECTED_SECTIONS[@]}"; do
    [[ -f "$PKG/hypr/config/$section.lua" ]] || fail "missing hypr section: $section.lua"
done
[[ -f "$PKG/hypr/theme.lua" ]] || fail 'missing theme.lua'
[[ -f "$PKG/hypr/scripts/notification-center" ]] || fail 'missing notification-center'
[[ -f "$PKG/waybar/config.jsonc" ]] || fail 'missing waybar config'
[[ -f "$PKG/waybar/style.css" ]] || fail 'missing waybar style'
[[ -f "$PKG/mako/config" ]] || fail 'missing mako config'
[[ -f "$PKG/fuzzel/fuzzel.ini" ]] || fail 'missing fuzzel config'
[[ -f "$PKG/xdg-desktop-portal/hyprland-portals.conf" ]] || fail 'missing portal config'
[[ -f "$PKG/wallpaper/default.png" ]] || fail 'missing wallpaper'
[[ -f "$PKG/palette/config.toml" ]] || fail 'missing palette config'
[[ -f "$PKG/palette/apply-wallpaper.sh" ]] || fail 'missing palette updater'
for tpl in theme.lua.tpl waybar-style.css.tpl mako.conf.tpl fuzzel.ini.tpl; do
    [[ -f "$PKG/palette/templates/$tpl" ]] || fail "missing palette template: $tpl"
done

bash -n "$PKG/install.sh" "$PKG/validate.sh" "$PKG/palette/apply-wallpaper.sh"
mapfile -t PKG_LUA_FILES < <(find "$PKG/hypr" -type f -name '*.lua' | LC_ALL=C sort)
(( ${#PKG_LUA_FILES[@]} == 14 )) || fail "expected 14 package Lua files (main, theme, 12 sections), found ${#PKG_LUA_FILES[@]}"
luac -p "${PKG_LUA_FILES[@]}"
python3 -m json.tool "$PKG/waybar/config.jsonc" >/dev/null
PYTHONPYCACHEPREFIX="$TEST_ROOT/pycache" python3 -m py_compile "$PKG/hypr/scripts/notification-center"
fuzzel --check-config --config="$PKG/fuzzel/fuzzel.ini"
python3 -c 'import sys, tomllib; tomllib.load(open(sys.argv[1], "rb"))' "$PKG/palette/config.toml"
pass 'package structure and syntax (Lua, JSON, Python, TOML, fuzzel, shell)'

# Tray module must be wired into hyprland.lua before windowsWorkspaces (which loads theme.lua).
grep -Fxq 'require("config/tray")' "$PKG/hypr/hyprland.lua" || fail 'tray require missing from hyprland.lua'
grep -q 'nm-applet --indicator' "$PKG/hypr/config/tray.lua" || fail 'tray.lua does not start nm-applet'
python3 - "$PKG/hypr/hyprland.lua" <<'PY'
from pathlib import Path
import sys
text = Path(sys.argv[1]).read_text()
tray_pos = text.index('require("config/tray")')
ww_pos = text.index('require("config/windowsWorkspaces")')
assert tray_pos < ww_pos, "tray must load before windowsWorkspaces so theme.lua stays last"
PY
pass 'tray module and require wired before theme override'

# CPU temperature stays disabled in Waybar's module lists.
python3 - "$PKG/waybar/config.jsonc" <<'PY'
import json, sys
cfg = json.load(open(sys.argv[1]))
mods = cfg.get("modules-left", []) + cfg.get("modules-center", []) + cfg.get("modules-right", [])
assert "temperature" not in mods, f"temperature module must not be enabled: {mods}"
assert cfg["modules-right"] == ["wireplumber", "tray", "cpu", "memory"], cfg["modules-right"]
PY
pass 'CPU temperature module remains excluded from Waybar'

# Placeholders and portability checks.
grep -q '@WALLPAPER@' "$PKG/hypr/config/autostart.lua" || fail 'wallpaper placeholder missing'
grep -q '@HOME@' "$PKG/palette/config.toml" || fail 'home placeholder missing'
if grep -R -n -F "$ORIG_HOME_STR" "$PKG" --exclude='default.png' --exclude='SHA256SUMS' --exclude='validate.sh' >/dev/null; then
    fail "machine-specific $ORIG_HOME_STR path remains"
fi
pass 'portable placeholders and no hardcoded original home'

# No legacy feature flags, variables, or component-selection wording in installer/docs.
for f in "$PKG/install.sh" "$PKG/validate.sh" "$PKG/README.md" "$PKG/MANIFEST.md" "$PKG"/docs/*.md; do
    if grep -n -F -- "$LEGACY_OPT_STR" "$f" </dev/null >/dev/null; then
        fail "legacy installer flag remains in $f"
    fi
    if grep -n -E "$LEGACY_AUDIO_VAR|$LEGACY_TRAY_VAR|$LEGACY_PALETTE_VAR" "$f" >/dev/null; then
        fail "legacy feature variable remains in $f"
    fi
done
for f in "$PKG/install.sh" "$PKG/README.md" "$PKG/MANIFEST.md"; do
    if grep -i -n -F "$OPT_WORD" "$f" >/dev/null; then
        fail "feature-selection component wording remains in $f"
    fi
done
pass 'no legacy flags, legacy feature variables, or component-selection wording'

# Full package list must appear in install.sh PACKAGES array, README.md, MANIFEST.md.
python3 - "$PKG" "${EXPECTED_PACKAGES[*]}" <<'PY'
from pathlib import Path
import sys

pkg = Path(sys.argv[1])
expected = sys.argv[2].split()
expected_line = "pacman -S --needed " + " ".join(expected)

text = (pkg / "install.sh").read_text()
start = text.index("PACKAGES=(")
end = text.index(")", start)
body = text[start + len("PACKAGES=("):end]
actual = body.split()
assert actual == expected, f"PACKAGES array mismatch:\nactual={actual}\nexpected={expected}"

for name in ("install.sh", "README.md", "MANIFEST.md"):
    content = (pkg / name).read_text()
    assert expected_line in " ".join(content.split()), (
        f"{name} does not contain the complete pacman -S --needed list"
    )
    for pkg_name in expected:
        assert pkg_name in content.split(), f"{pkg_name} missing as standalone word in {name}"
PY
pass 'complete 20-package list in install.sh, README.md, and MANIFEST.md'

if [[ -f "$PKG/SHA256SUMS" ]]; then
    (cd "$PKG" && sha256sum -c --quiet SHA256SUMS) || fail 'SHA256SUMS mismatch'
    pass 'SHA256SUMS integrity'
fi

# ---------------------------------------------------------------------------
# 2. Mock pacman, systemctl, and sudo in an isolated PATH directory.
# ---------------------------------------------------------------------------
MOCK_BIN="$TEST_ROOT/mock-bin"
MOCK_LOG="$TEST_ROOT/mock-log"
mkdir -p "$MOCK_BIN" "$MOCK_LOG"
export MOCK_LOG

cat > "$MOCK_BIN/pacman" <<'EOF'
#!/usr/bin/env bash
printf 'pacman' >> "$MOCK_LOG/pacman.log"
printf ' <%s>' "$@" >> "$MOCK_LOG/pacman.log"
printf '\n' >> "$MOCK_LOG/pacman.log"
exit 0
EOF

cat > "$MOCK_BIN/systemctl" <<'EOF'
#!/usr/bin/env bash
printf 'systemctl' >> "$MOCK_LOG/systemctl.log"
printf ' <%s>' "$@" >> "$MOCK_LOG/systemctl.log"
printf '\n' >> "$MOCK_LOG/systemctl.log"
exit 0
EOF

cat > "$MOCK_BIN/sudo" <<'EOF'
#!/usr/bin/env bash
printf 'sudo' >> "$MOCK_LOG/sudo.log"
printf ' <%s>' "$@" >> "$MOCK_LOG/sudo.log"
printf '\n' >> "$MOCK_LOG/sudo.log"
exec "$@"
EOF

chmod 755 "$MOCK_BIN/pacman" "$MOCK_BIN/systemctl" "$MOCK_BIN/sudo"

reset_mock_logs() {
    rm -f "$MOCK_LOG/pacman.log" "$MOCK_LOG/systemctl.log" "$MOCK_LOG/sudo.log"
}

expected_pacman_record() {
    printf 'pacman <-S> <--needed>'
    printf ' <%s>' "${EXPECTED_PACKAGES[@]}"
    printf '\n'
}

assert_pacman_exact() {
    local log_file="$MOCK_LOG/pacman.log"
    [[ -f "$log_file" ]] || fail 'mock pacman was not called'
    [[ "$(wc -l < "$log_file")" -eq 1 ]] || fail 'expected exactly one pacman invocation'
    local expected actual
    expected="$(expected_pacman_record)"
    actual="$(cat "$log_file")"
    [[ "$actual" == "$expected" ]] || fail "pacman argv mismatch:\nexpected: $expected\nactual:   $actual"
}

assert_audio_units_enabled() {
    local log_file="$MOCK_LOG/systemctl.log"
    [[ -f "$log_file" ]] || fail 'mock systemctl was not called'
    local line
    line="$(grep -F '<enable> <--now>' "$log_file")" || fail 'systemctl enable --now missing'
    local unit
    for unit in "${EXPECTED_AUDIO_UNITS[@]}"; do
        [[ "$line" == *"<$unit>"* ]] || fail "audio unit not enabled: $unit"
    done
}

# ---------------------------------------------------------------------------
# 3. Dry-run: exact commands printed, zero execution, zero filesystem changes.
# ---------------------------------------------------------------------------
DRY_HOME="$TEST_ROOT/dry-home"
mkdir -p "$DRY_HOME"
mkdir "$TEST_ROOT/dry-marker"
DRY_MARKER="$TEST_ROOT/dry-marker/marker"
touch "$DRY_MARKER"
find "$DRY_HOME" -printf '%P\n' | LC_ALL=C sort > "$TEST_ROOT/dry-before.list"

reset_mock_logs
HOME="$DRY_HOME" PATH="$MOCK_BIN:$PATH" "$PKG/install.sh" \
    --dry-run --backup-dir "$TEST_ROOT/dry-backups" > "$TEST_ROOT/dry-run.log"

find "$DRY_HOME" -printf '%P\n' | LC_ALL=C sort > "$TEST_ROOT/dry-after.list"
cmp -s "$TEST_ROOT/dry-before.list" "$TEST_ROOT/dry-after.list" || fail 'dry-run modified HOME directory tree'
[[ ! -e "$TEST_ROOT/dry-backups" ]] || fail 'dry-run created backup directory'
[[ -z "$(find "$PKG" -newer "$DRY_MARKER" -print -quit)" ]] || fail 'dry-run modified files inside the source package'
[[ ! -e "$MOCK_LOG/pacman.log" ]] || fail 'dry-run executed pacman'
[[ ! -e "$MOCK_LOG/sudo.log" ]] || fail 'dry-run executed sudo'
[[ ! -e "$MOCK_LOG/systemctl.log" ]] || fail 'dry-run executed systemctl'

EXPECTED_DRY_PACMAN="DRY-RUN: sudo pacman -S --needed ${EXPECTED_PACKAGES[*]}"
grep -Fqx "$EXPECTED_DRY_PACMAN" "$TEST_ROOT/dry-run.log" || fail 'dry-run did not print exact pacman command'

DRY_AUDIO_EXPECTED="DRY-RUN: systemctl --user enable --now ${EXPECTED_AUDIO_UNITS[*]}"
grep -Fqx "$DRY_AUDIO_EXPECTED" "$TEST_ROOT/dry-run.log" || fail 'dry-run did not print exact systemctl audio command'
pass 'dry-run prints exact commands and executes/writes nothing'

# Relative or empty HOME is rejected before pacman runs.
reset_mock_logs
if HOME="not/absolute" PATH="$MOCK_BIN:$PATH" "$PKG/install.sh" --dry-run >/dev/null 2>&1; then
    fail 'relative HOME was accepted'
fi
[[ ! -e "$MOCK_LOG/pacman.log" ]] || fail 'pacman called despite invalid HOME'

# Removed legacy feature flags are rejected and run nothing.
for legacy_flag in tray audio palette; do
    if HOME="$DRY_HOME" PATH="$MOCK_BIN:$PATH" "$PKG/install.sh" "${LEGACY_OPT_STR}${legacy_flag}" >/dev/null 2>&1; then
        fail 'removed legacy flag was unexpectedly accepted'
    fi
done
[[ ! -e "$MOCK_LOG/pacman.log" ]] || fail 'pacman called for rejected legacy flag'
pass 'invalid HOME and legacy flags rejected without running pacman'

# ---------------------------------------------------------------------------
# 4. Plain default install (no flags) into an arbitrary absolute HOME.
# ---------------------------------------------------------------------------
HOME_ONE="$TEST_ROOT/arbitrary-home"
mkdir -p "$HOME_ONE"
reset_mock_logs
HOME="$HOME_ONE" PATH="$MOCK_BIN:$PATH" "$PKG/install.sh" > "$TEST_ROOT/install-one.log"

assert_pacman_exact
assert_audio_units_enabled
grep -F '<pacman> <-S>' "$MOCK_LOG/sudo.log" >/dev/null || fail 'sudo mock not used for pacman'
[[ -z "$(grep -v -F '<pacman>' "$MOCK_LOG/sudo.log" || true)" ]] || fail 'sudo used for a non-pacman operation'

[[ -f "$HOME_ONE/.config/hypr/hyprland.lua" ]] || fail 'hyprland.lua missing'
[[ -f "$HOME_ONE/.config/hypr/theme.lua" ]] || fail 'theme.lua missing'
for section in "${EXPECTED_SECTIONS[@]}"; do
    [[ -f "$HOME_ONE/.config/hypr/config/$section.lua" ]] || fail "installed section missing: $section.lua"
done
[[ -x "$HOME_ONE/.config/hypr/scripts/notification-center" ]] || fail 'notification-center missing or not executable'
[[ -f "$HOME_ONE/.config/waybar/config.jsonc" ]] || fail 'waybar config missing'
[[ -f "$HOME_ONE/.config/waybar/style.css" ]] || fail 'waybar css missing'
[[ -f "$HOME_ONE/.config/mako/config" ]] || fail 'mako config missing'
[[ -f "$HOME_ONE/.config/fuzzel/fuzzel.ini" ]] || fail 'fuzzel config missing'
[[ -f "$HOME_ONE/.config/xdg-desktop-portal/hyprland-portals.conf" ]] || fail 'portal config missing'
[[ -f "$HOME_ONE/.local/share/rice-portability/wallpaper/default.png" ]] || fail 'wallpaper missing'
[[ -x "$HOME_ONE/.local/share/palette/apply-wallpaper.sh" ]] || fail 'palette updater missing or not executable'
[[ -f "$HOME_ONE/.local/share/palette/config.toml" ]] || fail 'palette config missing'
for tpl in theme.lua.tpl waybar-style.css.tpl mako.conf.tpl fuzzel.ini.tpl; do
    [[ -f "$HOME_ONE/.local/share/palette/templates/$tpl" ]] || fail "palette template missing: $tpl"
done

grep -Fxq 'require("config/tray")' "$HOME_ONE/.config/hypr/hyprland.lua" || fail 'installed tray require missing'
grep -Fq "$HOME_ONE/.local/share/rice-portability/wallpaper/default.png" "$HOME_ONE/.config/hypr/config/autostart.lua" \
    || fail 'wallpaper not rendered for target home'
grep -Fq "output_path = \"$HOME_ONE/.config/hypr/theme.lua\"" "$HOME_ONE/.local/share/palette/config.toml" \
    || fail 'palette output_path not rendered for target home'
if grep -R -n -E '@WALLPAPER@|@HOME@' "$HOME_ONE/.config" "$HOME_ONE/.local/share/palette" --exclude-dir='.cache' >/dev/null; then
    fail 'unrendered placeholder after install'
fi

mapfile -t RENDERED_LUA < <(find "$HOME_ONE/.config/hypr" -type f -name '*.lua' | LC_ALL=C sort)
(( ${#RENDERED_LUA[@]} == 14 )) || fail "expected 14 rendered Lua files, found ${#RENDERED_LUA[@]}"
luac -p "${RENDERED_LUA[@]}"
python3 -m json.tool "$HOME_ONE/.config/waybar/config.jsonc" >/dev/null
PYTHONPYCACHEPREFIX="$TEST_ROOT/pycache-installed" python3 -m py_compile "$HOME_ONE/.config/hypr/scripts/notification-center"
fuzzel --check-config --config="$HOME_ONE/.config/fuzzel/fuzzel.ini"
bash -n "$HOME_ONE/.local/share/palette/apply-wallpaper.sh"
python3 -c 'import sys, tomllib; tomllib.load(open(sys.argv[1], "rb"))' "$HOME_ONE/.local/share/palette/config.toml"
pass 'plain install.sh installs all packages/config/audio with complete validation'

# Runtime-load rendered hyprland.lua with a mock `hl` API to verify every section,
# shared program values, and tray autostart actually execute.
LUA_PATH="$HOME_ONE/.config/hypr/?.lua;;" lua - "$HOME_ONE/.config/hypr/hyprland.lua" <<'LUA'
local main_file = arg[1]
local callbacks, binds, execs = {}, {}, {}
local function make_dispatcher()
    return setmetatable({}, {
        __index = function() return make_dispatcher() end,
        __call = function() return make_dispatcher() end,
    })
end
hl = {
    dsp = make_dispatcher(),
    on = function(ev, fn)
        callbacks[ev] = callbacks[ev] or {}
        table.insert(callbacks[ev], fn)
    end,
    bind = function(key, fn)
        assert(key and fn, "bad bind")
        table.insert(binds, key)
    end,
    exec_cmd = function(cmd)
        assert(type(cmd) == "string" and #cmd > 0, "bad exec")
        table.insert(execs, cmd)
    end,
}
setmetatable(hl, { __index = function() return function(...) end end })
dofile(main_file)
assert(#binds == 51, "expected 51 binds, got " .. #binds)
assert(callbacks["hyprland.start"] and #callbacks["hyprland.start"] > 0, "no autostart callbacks")
for _, fn in ipairs(callbacks["hyprland.start"]) do fn() end
local joined = table.concat(execs, "\n")
for _, needle in ipairs({ "nm-applet --indicator", "mako", "waybar", "swaybg -m fill -i ", "hyprpolkitagent" }) do
    assert(joined:find(needle, 1, true), "missing autostart command: " .. needle)
end
LUA
pass 'rendered Lua executes against mock hl with all sections and tray autostart'

# ---------------------------------------------------------------------------
# 5. Backup behavior for every existing destination, plus default backup dir.
# ---------------------------------------------------------------------------
SENTINEL='sentinel-original-content-42'
BACKUP_TARGETS=(
    "$HOME_ONE/.config/hypr/hyprland.lua"
    "$HOME_ONE/.config/hypr/config/defaults.lua"
    "$HOME_ONE/.config/hypr/config/tray.lua"
    "$HOME_ONE/.config/hypr/theme.lua"
    "$HOME_ONE/.config/waybar/config.jsonc"
    "$HOME_ONE/.config/mako/config"
    "$HOME_ONE/.config/fuzzel/fuzzel.ini"
    "$HOME_ONE/.local/share/palette/config.toml"
)
for target in "${BACKUP_TARGETS[@]}"; do
    printf '%s\n' "$SENTINEL" > "$target"
done

CUSTOM_BACKUP="$TEST_ROOT/custom-backups"
reset_mock_logs
HOME="$HOME_ONE" PATH="$MOCK_BIN:$PATH" "$PKG/install.sh" --backup-dir "$CUSTOM_BACKUP" >/dev/null
assert_pacman_exact
for target in "${BACKUP_TARGETS[@]}"; do
    saved="$CUSTOM_BACKUP/${target#/}"
    [[ -f "$saved" ]] || fail "backup missing for $target"
    grep -Fq "$SENTINEL" "$saved" || fail "backup content mismatch for $target"
done

reset_mock_logs
HOME="$HOME_ONE" PATH="$MOCK_BIN:$PATH" "$PKG/install.sh" >/dev/null
shopt -s nullglob
default_backups=( "$HOME_ONE"/.local/share/rice-backups/* )
shopt -u nullglob
(( ${#default_backups[@]} >= 1 )) || fail 'default backup directory not created under target HOME'
pass 'existing-file backups (custom --backup-dir and default location)'

# ---------------------------------------------------------------------------
# 6. Fallback without sudo: pacman invoked directly, nothing else privileged.
# ---------------------------------------------------------------------------
NOSUDO_BIN="$TEST_ROOT/nosudo-bin"
mkdir -p "$NOSUDO_BIN"
for tool in bash sh env install cp mv rm mkdir rmdir chmod ln sed grep awk cat head tail sort find dirname basename date pwd \
            python3 luac lua fuzzel realpath; do
    tool_path="$(command -v "$tool" 2>/dev/null || true)"
    [[ -n "$tool_path" ]] && ln -sf "$tool_path" "$NOSUDO_BIN/$tool"
done
cp "$MOCK_BIN/pacman" "$MOCK_BIN/systemctl" "$NOSUDO_BIN/"
chmod 755 "$NOSUDO_BIN/pacman" "$NOSUDO_BIN/systemctl"

HOME_NOSUDO="$TEST_ROOT/nosudo-home"
mkdir -p "$HOME_NOSUDO"
reset_mock_logs
HOME="$HOME_NOSUDO" PATH="$NOSUDO_BIN" "$PKG/install.sh" >/dev/null
assert_pacman_exact
[[ ! -e "$MOCK_LOG/sudo.log" ]] || fail 'sudo invoked even though not on PATH'
[[ -f "$HOME_NOSUDO/.config/hypr/config/tray.lua" ]] || fail 'nosudo install incomplete'
pass 'installer works without sudo on PATH (direct pacman only)'

# ---------------------------------------------------------------------------
# 7. Staged palette generation stays inside the isolated fake HOME.
# ---------------------------------------------------------------------------
STAGE_DIR="$HOME_ONE/.local/share/palette/stage"
HOME="$HOME_ONE" "$HOME_ONE/.local/share/palette/apply-wallpaper.sh" \
    --stage "$STAGE_DIR" \
    "$HOME_ONE/.local/share/rice-portability/wallpaper/default.png" >/dev/null

STAGED_PREFIX="$STAGE_DIR/${HOME_ONE#/}"
[[ -s "$STAGED_PREFIX/.config/hypr/theme.lua" ]] || fail 'staged theme missing'
[[ -s "$STAGED_PREFIX/.config/waybar/style.css" ]] || fail 'staged waybar css missing'
[[ -s "$STAGED_PREFIX/.config/mako/config" ]] || fail 'staged mako config missing'
[[ -s "$STAGED_PREFIX/.config/fuzzel/fuzzel.ini" ]] || fail 'staged fuzzel config missing'
luac -p "$STAGED_PREFIX/.config/hypr/theme.lua"
fuzzel --check-config --config="$STAGED_PREFIX/.config/fuzzel/fuzzel.ini"
pass 'staged palette generation and validation inside fake HOME'

echo 'All package validation checks passed.'
