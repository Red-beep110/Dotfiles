#!/usr/bin/env bash
# Manual wallpaper -> palette pipeline (matugen 4.2.0).
#
# Modes:
#   apply-wallpaper.sh IMAGE
#       Live apply: preflight dry-run, backup current targets, render templates
#       to live ~/.config paths, reload Hyprland/mako/Waybar, restart only swaybg.
#   apply-wallpaper.sh --dry-run IMAGE
#       Read-only preflight: prints matugen's JSON palette. Writes NO templates,
#       touches NO running app and NO wallpaper. Cache stays in draft dir.
#   apply-wallpaper.sh --stage STAGE_DIR IMAGE
#       Offline render test: renders templates under STAGE_DIR (must be inside
#       this script's directory) via matugen --prefix, validates them, and
#       performs NO live reloads and NO wallpaper/process changes.
#
# Deliberately NO inotify/watcher daemon and NO post_hooks in config.toml.

set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
CONFIG_TOML="$SCRIPT_DIR/config.toml"
MATUGEN_CACHE="$SCRIPT_DIR/.cache/matugen"

MODE="apply"
STAGE_DIR=""
while [[ $# -gt 0 ]]; do
    case "$1" in
        --dry-run)
            MODE="dry-run"
            shift
            ;;
        --stage)
            if [[ $# -lt 2 ]]; then
                echo "error: --stage requires a directory argument" >&2
                exit 2
            fi
            MODE="stage"
            STAGE_DIR="$2"
            shift 2
            ;;
        -h|--help)
            sed -n '2,17p' "${BASH_SOURCE[0]}"
            exit 0
            ;;
        --)
            shift
            break
            ;;
        -*)
            echo "error: unknown option: $1" >&2
            exit 2
            ;;
        *)
            break
            ;;
    esac
done

if [[ $# -ne 1 ]]; then
    echo "usage: $0 [--dry-run | --stage DIR] IMAGE_PATH" >&2
    exit 2
fi

IMAGE_ARG="$1"

for cmd in matugen realpath; do
    if ! command -v "$cmd" >/dev/null 2>&1; then
        echo "error: required command not found: $cmd" >&2
        exit 1
    fi
done

# Validate image path: must exist, be a regular file, be non-empty and readable.
if [[ -z "$IMAGE_ARG" ]]; then
    echo "error: image path is empty" >&2
    exit 1
fi
if [[ ! -e "$IMAGE_ARG" ]]; then
    echo "error: image does not exist: $IMAGE_ARG" >&2
    exit 1
fi
if [[ ! -f "$IMAGE_ARG" ]]; then
    echo "error: image is not a regular file: $IMAGE_ARG" >&2
    exit 1
fi
if [[ ! -r "$IMAGE_ARG" ]]; then
    echo "error: image is not readable: $IMAGE_ARG" >&2
    exit 1
fi
if [[ ! -s "$IMAGE_ARG" ]]; then
    echo "error: image file is empty: $IMAGE_ARG" >&2
    exit 1
fi

IMAGE="$(realpath -- "$IMAGE_ARG")"
mkdir -p -- "$MATUGEN_CACHE"
chmod 700 -- "$MATUGEN_CACHE" 2>/dev/null || true

# Common matugen arguments. Explicit flags match config.toml so there is never
# an interactive source-color prompt in a non-terminal shell.
MATUGEN_ARGS=(
    image "$IMAGE"
    --config "$CONFIG_TOML"
    --mode dark
    --type scheme-tonal-spot
    --source-color-index 2
)

# Preflight decode + palette generation BEFORE touching any output file.
# (Corrupt images can panic matugen's decoder with exit 101; catching that here
# avoids overwriting only a subset of live configs.)
echo "==> Preflighting palette for: $IMAGE" >&2
PREFLIGHT_JSON="$(XDG_CACHE_HOME="$MATUGEN_CACHE" matugen "${MATUGEN_ARGS[@]}" --dry-run --json hex </dev/null)"
if [[ -z "$PREFLIGHT_JSON" ]]; then
    echo "error: matugen preflight returned empty output" >&2
    exit 1
fi

if [[ "$MODE" == "dry-run" ]]; then
    printf '%s\n' "$PREFLIGHT_JSON"
    exit 0
fi

validate_theme_lua() {
    local lua_file="$1"
    if command -v luac >/dev/null 2>&1; then
        luac -p "$lua_file"
    fi
}

validate_fuzzel() {
    local ini_file="$1"
    if command -v fuzzel >/dev/null 2>&1; then
        fuzzel --check-config --config="$ini_file"
    fi
}

if [[ "$MODE" == "stage" ]]; then
    # Resolve parent without creating anything outside SCRIPT_DIR.
    STAGE_PARENT="$(dirname -- "$STAGE_DIR")"
    STAGE_BASE="$(basename -- "$STAGE_DIR")"
    if [[ ! -d "$STAGE_PARENT" ]]; then
        echo "error: parent of --stage directory does not exist: $STAGE_PARENT" >&2
        exit 1
    fi
    STAGE_ABS="$(realpath -- "$STAGE_PARENT")/$STAGE_BASE"
    case "$STAGE_ABS/" in
        "$SCRIPT_DIR/"*) ;;
        *)
            echo "error: --stage directory must be inside $SCRIPT_DIR (got $STAGE_ABS)" >&2
            exit 1
            ;;
    esac
    if [[ "$STAGE_ABS" == "$SCRIPT_DIR" ]]; then
        echo "error: --stage directory must not be the draft root itself" >&2
        exit 1
    fi
    mkdir -p -- "$STAGE_ABS"

    STAGE_CACHE="$STAGE_ABS/.xdg-cache"
    mkdir -p -- "$STAGE_CACHE"
    echo "==> Rendering templates under $STAGE_ABS (no live reloads, no wallpaper change)"
    XDG_CACHE_HOME="$STAGE_CACHE" matugen "${MATUGEN_ARGS[@]}" --prefix "$STAGE_ABS" </dev/null

    STAGE_HYPR="$STAGE_ABS/$HOME/.config/hypr"
    STAGE_WAYBAR="$STAGE_ABS/$HOME/.config/waybar"
    STAGE_MAKO="$STAGE_ABS/$HOME/.config/mako"
    STAGE_FUZZEL="$STAGE_ABS/$HOME/.config/fuzzel"

    # (matugen prints a warning line for each new --prefix subdir it creates;
    # harmless and expected on first render into a fresh stage dir.)
    for f in \
        "$STAGE_HYPR/theme.lua" \
        "$STAGE_WAYBAR/style.css" \
        "$STAGE_MAKO/config" \
        "$STAGE_FUZZEL/fuzzel.ini"; do
        if [[ ! -s "$f" ]]; then
            echo "error: expected staged output missing or empty: $f" >&2
            exit 1
        fi
    done

    validate_theme_lua "$STAGE_HYPR/theme.lua"
    validate_fuzzel "$STAGE_FUZZEL/fuzzel.ini"
    echo "==> Staged render validated OK under $STAGE_ABS"
    exit 0
fi

# ---- Live apply mode (orchestrator runs this only after installing files) ----

# Back up existing target files before matugen overwrites them.
BACKUP_DIR="$SCRIPT_DIR/backups/$(date +%Y%m%d-%H%M%S)-$$"
mkdir -p -m 700 -- "$BACKUP_DIR"
MANIFEST="$BACKUP_DIR/manifest.txt"
: > "$MANIFEST"

LIVE_TARGETS=(
    "$HOME/.config/hypr/theme.lua"
    "$HOME/.config/waybar/style.css"
    "$HOME/.config/mako/config"
    "$HOME/.config/fuzzel/fuzzel.ini"
)

for target in "${LIVE_TARGETS[@]}"; do
    if [[ -f "$target" ]]; then
        cp -p -- "$target" "$BACKUP_DIR/$(basename "$target").$(echo "$target" | tr '/' '_')"
        printf 'present %s\n' "$target" >> "$MANIFEST"
    else
        printf 'absent %s\n' "$target" >> "$MANIFEST"
    fi
done
chmod -R go-rwx "$BACKUP_DIR" 2>/dev/null || true
echo "==> Backed up previous targets to $BACKUP_DIR"

# Render all four templates directly to their absolute output_path values.
# config.toml sets [config.wallpaper] set = false and has NO post_hooks, so
# matugen only writes these four files and runs no shell commands.
echo "==> Generating palette files with matugen"
if ! XDG_CACHE_HOME="$MATUGEN_CACHE" matugen "${MATUGEN_ARGS[@]}" </dev/null; then
    echo "error: matugen failed; restoring live targets from $BACKUP_DIR" >&2
    while read -r state path; do
        [[ -z "${state:-}" ]] && continue
        if [[ "$state" == "present" ]]; then
            cp -p -- "$BACKUP_DIR/$(basename "$path").$(echo "$path" | tr '/' '_')" "$path"
        else
            rm -f -- "$path"
        fi
    done < "$MANIFEST"
    exit 1
fi

# Validate generated Lua before reloading Hyprland.
validate_theme_lua "$HOME/.config/hypr/theme.lua"
validate_fuzzel "$HOME/.config/fuzzel/fuzzel.ini"

warn() { echo "warning: $*" >&2; }

# ---------------------------------------------------------------------------
# Session environment discovery (read-only).
# When run from an SSH/non-graphical shell, WAYLAND_DISPLAY and
# HYPRLAND_INSTANCE_SIGNATURE may be missing even though Hyprland/swaybg/waybar
# are running in a graphical session. Read them from a running desktop
# client's /proc/<pid>/environ (which Hyprland exported at spawn time) so
# hyprctl/makoctl/new swaybg all target the live session.
# ---------------------------------------------------------------------------
read_proc_env() {
    local pid="$1" key="$2"
    if [[ -r "/proc/$pid/environ" ]]; then
        { tr '\0' '\n' < "/proc/$pid/environ" 2>/dev/null | sed -n "s/^${key}=//p" | head -n 1; } || true
    fi
}

REF_PID=""
if command -v pgrep >/dev/null 2>&1; then
    REF_PID="$(pgrep -x swaybg 2>/dev/null | head -n 1 || true)"
    if [[ -z "$REF_PID" ]]; then
        REF_PID="$(pgrep -x waybar 2>/dev/null | head -n 1 || true)"
    fi
fi

if [[ -n "$REF_PID" ]]; then
    if [[ -z "${WAYLAND_DISPLAY:-}" ]]; then
        WAYLAND_DISPLAY="$(read_proc_env "$REF_PID" WAYLAND_DISPLAY || true)"
        [[ -n "$WAYLAND_DISPLAY" ]] && export WAYLAND_DISPLAY
    fi
    if [[ -z "${XDG_RUNTIME_DIR:-}" ]]; then
        XDG_RUNTIME_DIR="$(read_proc_env "$REF_PID" XDG_RUNTIME_DIR || true)"
        [[ -n "$XDG_RUNTIME_DIR" ]] && export XDG_RUNTIME_DIR
    fi
    if [[ -z "${DBUS_SESSION_BUS_ADDRESS:-}" ]]; then
        DBUS_SESSION_BUS_ADDRESS="$(read_proc_env "$REF_PID" DBUS_SESSION_BUS_ADDRESS || true)"
        [[ -n "$DBUS_SESSION_BUS_ADDRESS" ]] && export DBUS_SESSION_BUS_ADDRESS
    fi
fi

HIS="${HYPRLAND_INSTANCE_SIGNATURE:-}"
if [[ -z "$HIS" && -n "$REF_PID" ]]; then
    HIS="$(read_proc_env "$REF_PID" HYPRLAND_INSTANCE_SIGNATURE || true)"
fi
if [[ -z "$HIS" ]] && command -v hyprctl >/dev/null 2>&1; then
    # Read-only listing of running Hyprland instances (no socket connection).
    HIS="$(hyprctl instances 2>/dev/null | sed -n 's/^instance \(.*\):$/\1/p' | tail -n 1 || true)"
fi

# Reload only affected apps. Each reload is best-effort if the app isn't running.
echo "==> Reloading Hyprland (hyprctl reload)"
if command -v hyprctl >/dev/null 2>&1; then
    if [[ -n "$HIS" ]]; then
        hyprctl -i "$HIS" reload || warn "hyprctl reload failed (instance $HIS)"
    else
        hyprctl reload || warn "hyprctl reload failed (is Hyprland running and HYPRLAND_INSTANCE_SIGNATURE set?)"
    fi
else
    warn "hyprctl not found; skipped Hyprland reload"
fi

echo "==> Reloading mako (makoctl reload)"
if command -v makoctl >/dev/null 2>&1; then
    makoctl reload || warn "makoctl reload failed (is mako running / DBUS_SESSION_BUS_ADDRESS reachable?)"
else
    warn "makoctl not found; skipped mako reload"
fi

# Waybar: waybar(5) documents SIGUSR2 as "reloads (resets) the bar" by default,
# and waybar-config.before.jsonc does not override on-sigusr2.
# Use `pkill -USR2 -x waybar` (exact comm name match, NEVER `pkill -f`).
echo "==> Reloading Waybar (SIGUSR2 to exact process name 'waybar')"
if command -v pgrep >/dev/null 2>&1 && pgrep -x waybar >/dev/null 2>&1; then
    pkill -USR2 -x waybar || warn "failed to signal waybar"
else
    warn "no running 'waybar' process found; skipped Waybar signal"
fi

# Fuzzel has no running daemon and no reload signal: each invocation reads
# fuzzel.ini fresh from disk, so nothing needs to be restarted for fuzzel.

# Restart ONLY swaybg. swaybg has no IPC to change wallpaper in place, so the
# minimal reliable way to switch images without leaving duplicates is:
#   1. Signal exact process name `swaybg` with SIGTERM (`pkill -x` matches comm,
#      not full cmdline, so it can NEVER kill this script or its parent shell).
#   2. Briefly wait for existing PIDs to exit (escalate to SIGKILL if stuck).
#   3. Start one detached swaybg in a new session via `setsid --fork`.
echo "==> Restarting swaybg with new wallpaper"
if command -v pgrep >/dev/null 2>&1; then
    if pgrep -x swaybg >/dev/null 2>&1; then
        pkill -TERM -x swaybg || warn "pkill -TERM on swaybg failed"
        for _ in 1 2 3 4 5 6 7 8 9 10; do
            pgrep -x swaybg >/dev/null 2>&1 || break
            sleep 0.1
        done
        if pgrep -x swaybg >/dev/null 2>&1; then
            warn "swaybg did not exit after SIGTERM; sending SIGKILL"
            pkill -KILL -x swaybg || true
            sleep 0.1
        fi
    fi
else
    pkill -TERM -x swaybg 2>/dev/null || true
    sleep 0.3
fi

if ! command -v swaybg >/dev/null 2>&1; then
    warn "swaybg binary not found; wallpaper not restarted"
else
    if [[ -z "${WAYLAND_DISPLAY:-}" ]]; then
        warn "WAYLAND_DISPLAY is unset and could not be inferred from a running client; aborting swaybg start to avoid spawning a broken background process. Restore manually with: WAYLAND_DISPLAY=wayland-1 swaybg -m fill -i '$IMAGE'"
    else
        export WAYLAND_DISPLAY
        if [[ -n "${XDG_RUNTIME_DIR:-}" ]]; then
            export XDG_RUNTIME_DIR
        fi
        setsid --fork swaybg -m fill -i "$IMAGE" </dev/null >/dev/null 2>&1
        sleep 0.2
    fi
    if command -v pgrep >/dev/null 2>&1; then
        SWAYBG_COUNT="$(pgrep -c -x swaybg || true)"
        if [[ "$SWAYBG_COUNT" != "1" ]]; then
            warn "expected exactly 1 swaybg process, found $SWAYBG_COUNT"
        fi
    fi
fi

printf '%s\n' "$IMAGE" > "$SCRIPT_DIR/.last-wallpaper"
chmod 600 "$SCRIPT_DIR/.last-wallpaper" 2>/dev/null || true
echo "==> Done. Applied wallpaper $IMAGE. Backup: $BACKUP_DIR"
