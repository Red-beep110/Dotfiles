# Minimal Hyprland Rice — Component Map and Unified Portable Installer

A restrained Hyprland desktop using Lua, Waybar, mako, fuzzel, swaybg, matugen, and NetworkManager's tray applet. This package is a **unified full installation**: a single `./install.sh` installs every required Arch package with `pacman -S --needed`, writes every configuration component, enables the audio user services, and validates the rendered files.

## 1. Component map

Every component in the table is installed on every run. Nothing is gated behind feature flags.

| Part | Responsibility | Package source | Installed location |
|---|---|---|---|
| Hyprland main | Loads every `config/` section and shares program values between `defaults` and `keybinds` | `hypr/hyprland.lua` | `~/.config/hypr/hyprland.lua` |
| Autostart | In-session polkit agent, mako, swaybg, Waybar, portal units, persistent workspaces 1–5 | `hypr/config/autostart.lua` | `~/.config/hypr/config/autostart.lua` |
| Program defaults | Loader function supplying `terminal` (kitty), `fileManager` (luciole), and `menu` (fuzzel) | `hypr/config/defaults.lua` | `~/.config/hypr/config/defaults.lua` |
| Environment | Cursor sizes (`XCURSOR_SIZE`, `HYPRCURSOR_SIZE`) | `hypr/config/env_variables.lua` | `~/.config/hypr/config/env_variables.lua` |
| Permissions | Commented Hyprland permission examples | `hypr/config/permissions.lua` | `~/.config/hypr/config/permissions.lua` |
| Look and feel | Borders, gaps, decoration, curves, animations, dwindle/master/scrolling defaults | `hypr/config/look-and-feel.lua` | `~/.config/hypr/config/look-and-feel.lua` |
| Layers | Fullscreen layer behavior | `hypr/config/layers.lua` | `~/.config/hypr/config/layers.lua` |
| Monitors | Preferred output mode, automatic position, automatic scale | `hypr/config/monitors.lua` | `~/.config/hypr/config/monitors.lua` |
| Input | Keyboard layout, mouse focus/sensitivity, touchpad, gestures, device example | `hypr/config/input.lua` | `~/.config/hypr/config/input.lua` |
| Keybinds | Application, window, workspace, mouse, volume, brightness, and `playerctl` media bindings | `hypr/config/keybinds.lua` | `~/.config/hypr/config/keybinds.lua` |
| Tray applet autostart | Starts `nm-applet --indicator` inside the Hyprland session | `hypr/config/tray.lua` | `~/.config/hypr/config/tray.lua` (loaded by `require("config/tray")`) |
| Windows/workspaces | Window rules and final `require("theme")` so palette colors win | `hypr/config/windowsWorkspaces.lua` | `~/.config/hypr/config/windowsWorkspaces.lua` |
| Misc | Disables default wallpaper, logo, splash; sets fallback background color | `hypr/config/misc.lua` | `~/.config/hypr/config/misc.lua` |
| Generated Hyprland theme | Wallpaper-derived active/inactive borders and background color | `hypr/theme.lua` | `~/.config/hypr/theme.lua` |
| Notification center | Read-only current/history browser and detail popup using mako + fuzzel | `hypr/scripts/notification-center` | `~/.config/hypr/scripts/notification-center` |
| Waybar layout | Workspaces, clock, `wireplumber` volume, tray, CPU usage, RAM (no temperature module) | `waybar/config.jsonc` | `~/.config/waybar/config.jsonc` |
| Waybar theme | Flat colors, spacing, workspace, volume/muted, and tray icon styling | `waybar/style.css` | `~/.config/waybar/style.css` |
| Notifications daemon | Icon-free popups and five-entry history | `mako/config` | `~/.config/mako/config` |
| Application launcher | Icon-free searchable app launcher and dmenu frontend | `fuzzel/fuzzel.ini` | `~/.config/fuzzel/fuzzel.ini` |
| Desktop portals | Hyprland screencast/screenshot and GTK file chooser routing | `xdg-desktop-portal/hyprland-portals.conf` | `~/.config/xdg-desktop-portal/hyprland-portals.conf` |
| Wallpaper | Default image displayed by swaybg | `wallpaper/default.png` | `~/.local/share/rice-portability/wallpaper/default.png` |
| Palette config | Matugen 4.2 config writing to target-home theme paths | `palette/config.toml` | `~/.local/share/palette/config.toml` |
| Palette updater | Manual wallpaper-to-palette pipeline with preflight, backups, validation, and targeted reloads | `palette/apply-wallpaper.sh` | `~/.local/share/palette/apply-wallpaper.sh` |
| Palette templates | Templates for Hyprland Lua, Waybar CSS, mako, and fuzzel | `palette/templates/*.tpl` | `~/.local/share/palette/templates/` |
| Installer | Package install, target-home rendering, backups, audio unit enablement, validation | `install.sh` | Run from the extracted package |
| Hardware temperature notes | Real-hardware sensor guidance (not enabled by installer) | `docs/cpu-temperature.md` | Reference documentation only |

## 2. Runtime behavior

### Hyprland sections and module loading

- `hyprland.lua` uses `require("config/<section>")` for configuration modules and `dofile(...)(...)` for the two loaders that pass values: `config/defaults.lua` returns a function accepting `hl` and returning `{ terminal, fileManager, menu }`, which is passed into `config/keybinds.lua` as `(hl, programs)`. This avoids Lua file-local scope errors and avoids relying on Hyprland's guarded `require` return value.
- Load order in `hyprland.lua`: `autostart` → `defaults`/`keybinds` bridge (`env_variables`, `permissions`, `look-and-feel`, `layers`, `monitors`, `input`, then `keybinds`) → `tray` → `windowsWorkspaces` (which calls `require("theme")` last) → `misc`.
- `tray.lua` starts `nm-applet --indicator` on `hyprland.start` as a child of Hyprland, so it uses the graphical session's D-Bus bus and Waybar's StatusNotifierWatcher.

### Keybinds

- `Super+Q`: kitty terminal.
- `Super+Space`: fuzzel launcher.
- `Super+W`: close window.
- `Super+E`: Luciole file manager.
- `Super+J`: toggle dwindle split.
- `Super+F`: toggle maximized (fullscreen mode 1).
- `Super+Shift+F`: toggle complete fullscreen (mode 2).
- `Super+N`: notification center (`~/.config/hypr/scripts/notification-center`).
- Multimedia keys: volume/mic mute via `wpctl`, brightness keys, and media transport keys via `playerctl`.
- Workspaces 1–5 are persistent.

### Waybar

- Left: numeric workspaces 1–5 (`format: "{name}"`, nonnumeric names ignored, taskbar disabled).
- Center: `HH:MM` (`format` and `format-alt` both `HH:MM`).
- Right, in order:
  1. Volume (`wireplumber` module): `VOL n%` or `MUTED`; left-click toggles mute via `wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle`; scroll changes volume in 5% steps; maximum 100%.
  2. Application tray (`tray` module): 16 px icons, 4 px spacing, passive items hidden, tooltips off.
  3. CPU usage (`cpu` module): `CPU {usage}%`, 1-second interval.
  4. RAM usage (`memory` module): `RAM {percentage}%`, 1-second interval.
- **CPU temperature is not in Waybar.** The current VM exposes no hardware thermal sensor, so CPU temperature is hardware-blocked and intentionally unconfigured. `lm_sensors` is still installed as part of the complete package set for hardware monitoring tools (`sensors`). See `docs/cpu-temperature.md` for real-hardware sensor verification.

### Notifications

- mako displays icon-free popups (`default-timeout=5000`) and stores up to five expired notifications.
- `Super+N` opens current notifications followed by history, newest first.
- Selecting an entry opens a read-only detail popup; nothing is deleted, restored, cleared, or invoked.

### Wallpaper and palette

- swaybg displays the configured wallpaper with `fill` mode, using the `@WALLPAPER@` path rendered by `install.sh` into `~/.config/hypr/config/autostart.lua`.
- matugen is installed and configured at `~/.local/share/palette/config.toml` with four templates (`theme.lua.tpl`, `waybar-style.css.tpl`, `mako.conf.tpl`, `fuzzel.ini.tpl`).
- Palette updates are manual via `~/.local/share/palette/apply-wallpaper.sh IMAGE`; there is no watcher daemon.

## 3. Unified installation

A single command installs everything:

```bash
./install.sh
```

Inspect the complete plan first without executing anything:

```bash
./install.sh --dry-run
```

Choose a custom backup directory:

```bash
./install.sh --backup-dir /absolute/path/to/backups
```

Options supported by `install.sh`:

- `--dry-run` — prints the exact `pacman -S --needed ...` command, all planned file installs/renders/backups, and the `systemctl --user` commands, without executing `pacman`, `sudo`, or `systemctl` and without creating, modifying, or deleting any file or directory.
- `--backup-dir DIR` — stores backups of pre-existing destination files under `DIR` (mirroring their absolute path). By default backups go to `$HOME/.local/share/rice-backups/<YYYYmmdd-HHMMSS>-<PID>/`.
- `-h`, `--help` — prints usage and exits.

All configuration components are installed on every run. The only flags accepted are `--dry-run`, `--backup-dir`, and `-h`/`--help`. Any removed legacy feature flag exits with status 2 before `pacman` is called.

### What `./install.sh` does, in order

1. Verifies `HOME` is a non-empty absolute path and all package source files exist. Requires no hardcoded original home: it renders into whatever absolute `$HOME` is set to.
2. Runs one complete package transaction (`sudo` is used only to run `pacman`, and only if `sudo` is available on `PATH`):

```bash
pacman -S --needed hyprland hyprpolkitagent mako swaybg fuzzel waybar wireplumber pipewire pipewire-audio pipewire-pulse xdg-desktop-portal xdg-desktop-portal-hyprland xdg-desktop-portal-gtk matugen network-manager-applet luciole kitty lua playerctl lm_sensors
```

3. Installs every configuration component listed in the component map into `$HOME/.config/...` and `$HOME/.local/share/...`, rendering `@WALLPAPER@` and `@HOME@` for the target home. Every pre-existing destination file is backed up before being replaced.
4. Enables and starts the audio user units unconditionally (never via `sudo`):

```bash
systemctl --user daemon-reload
systemctl --user enable --now pipewire.socket pipewire.service wireplumber.service pipewire-pulse.socket pipewire-pulse.service
```

5. Validates the rendered installation:
   - `luac -p` on `hyprland.lua`, `theme.lua`, and every `~/.config/hypr/config/*.lua` file (all 12 sections, including `tray.lua`).
   - `python3 -m json.tool` on `~/.config/waybar/config.jsonc`.
   - `python3 -m py_compile` on `~/.config/hypr/scripts/notification-center` (removing `__pycache__` afterward).
   - `fuzzel --check-config --config="$HOME/.config/fuzzel/fuzzel.ini"`.
   - `bash -n` on `~/.local/share/palette/apply-wallpaper.sh`.

### Complete direct Arch package set (20 packages)

| Package | Role |
|---|---|
| `hyprland` | Wayland compositor |
| `hyprpolkitagent` | Polkit authentication agent (started inside Hyprland autostart) |
| `mako` | Notification daemon |
| `swaybg` | Wallpaper renderer |
| `fuzzel` | Application launcher and dmenu frontend |
| `waybar` | Status bar |
| `wireplumber` | PipeWire session manager |
| `pipewire` | Audio/video server |
| `pipewire-audio` | PipeWire ALSA/audio support plugins |
| `pipewire-pulse` | PulseAudio-compatible server on PipeWire |
| `xdg-desktop-portal` | Desktop portal frontend |
| `xdg-desktop-portal-hyprland` | Hyprland portal backend (ScreenCast, Screenshot) |
| `xdg-desktop-portal-gtk` | GTK portal backend (FileChooser and GTK fallbacks) |
| `matugen` | Wallpaper-derived color palette generator |
| `network-manager-applet` | `nm-applet --indicator` network tray icon |
| `luciole` | File manager (`Super+E`) |
| `kitty` | Terminal emulator (`Super+Q`) |
| `lua` | Lua interpreter/`luac` for config validation |
| `playerctl` | Media key control (`XF86AudioNext`/`Pause`/`Play`/`Prev`) |
| `lm_sensors` | Hardware sensor monitoring tools (`sensors`); CPU temperature module itself stays disabled without hardware |

Note that `hyprpolkitagent` and `xdg-desktop-portal-gtk` are explicit members of the package list (not assumed to come in transitively). Pacman may pull additional shared-library dependencies automatically; the 20 packages above are the complete direct package set.

## 4. Validation

Run the self-contained validator from the package directory:

```bash
./validate.sh
```

`validate.sh` never installs real packages and never touches real services:

- It creates mock `pacman`, `systemctl`, and `sudo` executables in a temporary `PATH` directory and logs their exact arguments.
- It checks static structure, Lua/JSON/Python/TOML/fuzzel/shell syntax, tray wiring, `SHA256SUMS`, and that no legacy flags or variables remain.
- It verifies that the complete 20-package `pacman -S --needed ...` list appears in `install.sh`, `README.md`, and `MANIFEST.md`.
- It tests `--dry-run` (asserting zero mock invocations and zero filesystem writes) and plain `./install.sh` into isolated fake home directories, including a run with `sudo` absent from `PATH`.
- It verifies target-home rendering, backups (both `--backup-dir` and the default location), runtime loading of all sections against a mock `hl` API, and staged matugen palette generation.

## 5. After installation

The installer starts/enables the PipeWire audio units, but it does not reload a running Hyprland session. From inside your Hyprland session, review the rendered files and reload:

```bash
hyprctl reload
```

`hyprland.start` hooks (`mako`, `swaybg`, `waybar`, `hyprpolkitagent`, `nm-applet --indicator`, and the portal unit start) run on a fresh Hyprland session start. For a brand-new setup, log in to Hyprland normally.

To apply a new wallpaper and matching palette later:

```bash
~/.local/share/palette/apply-wallpaper.sh /absolute/path/to/image.jpg
```

The updater preflights matugen decoding/palette generation, backs up generated files, renders templates, validates the resulting Lua and fuzzel config, reloads Hyprland/mako/Waybar, and restarts only swaybg. Fuzzel reads its config on each invocation.

## 6. Portability notes

- `@WALLPAPER@` in `hypr/config/autostart.lua` and `@HOME@` in `palette/config.toml` are rendered by `install.sh` for the target user's `$HOME`. Rendering uses literal string replacement (safe for spaces and special characters in paths).
- The installer works for any absolute `HOME` path (for example `/home/alice`, `/Users/bob`, or `/tmp/test-home`), not only the original author's home directory.
- The notification center uses `$HOME` only in the Hyprland binding; the executable itself contains no machine-specific paths.
- The default wallpaper is bundled so a new installation is self-contained. Replace it or pass another image to the palette updater.
- Generated files (`theme.lua`, `waybar/style.css`, `mako/config`, `fuzzel/fuzzel.ini`) are overwritten by subsequent `apply-wallpaper.sh` runs. Edit `palette/templates/` for permanent non-color changes, not the generated outputs.
- `hyprland.lua`, `config/*.lua`, and `waybar/config.jsonc` are not regenerated by matugen.
- Section files use `require("config/section")` without a `.lua` suffix. Shared program values are passed explicitly from `defaults.lua` to `keybinds.lua` via `dofile` in `hyprland.lua`; do not move them back into unshared file-local variables.
- Backups and caches from the original machine are intentionally excluded from the package.
- Changing wallpaper with `apply-wallpaper.sh` updates generated theme files and restarts swaybg, but does not rewrite the `@WALLPAPER@` path rendered into `autostart.lua`. Keep wallpapers at the bundled default path or update `autostart.lua` deliberately if you want a different path after relogin.

## 7. Rollback

`install.sh` backs up every pre-existing destination file before replacing it (including existing configs, `theme.lua`, and `palette/config.toml`), mirroring each file's absolute path under `$BACKUP_DIR`. To roll back:

1. Copy backed-up files from the backup directory back to their original absolute paths.
2. Remove newly added files that did not exist before installation (for example `tray.lua` or `palette/` files if you are reverting from an earlier installation layout).
3. Restore the previous system audio state manually if needed (for example `systemctl --user disable --now` on units you do not want enabled), and reload Hyprland.

Package removal via pacman is not automated by the installer.

## 8. Scope and limitations

- CPU temperature is hardware-blocked on hosts without a sensor and remains disabled in Waybar. No fake value, dummy sensor, or temperature module is configured.
- Terminal and editor color schemes are not modified.
- No display manager, greeter, lock screen, clipboard manager, or alternate desktop shell is included.
- Audio output and tray icons depend on host hardware and running session buses; on the current VM a sink exists, but hardware capabilities vary by machine.
- Full screen sharing requires PipeWire/WirePlumber user units (enabled by the installer) and an active graphical session for portals to connect.
