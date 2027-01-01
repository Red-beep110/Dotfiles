# Minimal Hyprland Rice — Component Map and Portable Package

A restrained Hyprland desktop using Lua, Waybar, mako, fuzzel, and swaybg. The package contains configuration and a default wallpaper; it does not install packages or replace an existing desktop shell.

## 1. Component map

| Part | Responsibility | Package source | Installed location |
|---|---|---|---|
| Hyprland main | Section loader and shared program table | `hypr/hyprland.lua` | `~/.config/hypr/hyprland.lua` |
| Program defaults | Returns `terminal`, `fileManager`, and `menu` through a loader function | `hypr/config/defaults.lua` | `~/.config/hypr/config/defaults.lua` |
| Monitors | Preferred output mode, position, and scale | `hypr/config/monitors.lua` | `~/.config/hypr/config/monitors.lua` |
| Environment | Cursor sizes | `hypr/config/env_variables.lua` | `~/.config/hypr/config/env_variables.lua` |
| Permissions | Commented permission examples | `hypr/config/permissions.lua` | `~/.config/hypr/config/permissions.lua` |
| Look and feel | Borders, gaps, decoration, curves, animations, layouts | `hypr/config/look-and-feel.lua` | `~/.config/hypr/config/look-and-feel.lua` |
| Layers | Fullscreen layer behavior | `hypr/config/layers.lua` | `~/.config/hypr/config/layers.lua` |
| Input | Keyboard, mouse, touchpad, gestures, device example | `hypr/config/input.lua` | `~/.config/hypr/config/input.lua` |
| Keybinds | All application, window, workspace, mouse, and multimedia bindings | `hypr/config/keybinds.lua` | `~/.config/hypr/config/keybinds.lua` |
| Windows/workspaces | Window rules and final generated theme require | `hypr/config/windowsWorkspaces.lua` | `~/.config/hypr/config/windowsWorkspaces.lua` |
| Misc | Wallpaper/logo/splash and background defaults | `hypr/config/misc.lua` | `~/.config/hypr/config/misc.lua` |
| Hyprland autostart | Polkit agent, mako, swaybg, Waybar, portal units, persistent workspaces 1–5 | `hypr/config/autostart.lua` | `~/.config/hypr/config/autostart.lua` |
| Generated Hyprland theme | Wallpaper-derived active/inactive borders and background | `hypr/theme.lua` | `~/.config/hypr/theme.lua` |
| Notification center | Read-only current/history browser and detail popup | `hypr/scripts/notification-center` | `~/.config/hypr/scripts/notification-center` |
| Waybar layout | Workspaces, clock, volume, tray, CPU, RAM; native module settings | `waybar/config.jsonc` | `~/.config/waybar/config.jsonc` |
| Waybar theme | Flat colors, spacing, workspace states, volume states, tray icon size | `waybar/style.css` | `~/.config/waybar/style.css` |
| Notifications daemon | Lightweight popups and five-entry history | `mako/config` | `~/.config/mako/config` |
| Application launcher | Searchable app launcher and dmenu frontend | `fuzzel/fuzzel.ini` | `~/.config/fuzzel/fuzzel.ini` |
| Wallpaper | Default image displayed by swaybg | `wallpaper/default.png` | `~/.local/share/rice-portability/wallpaper/default.png` |
| Desktop portals | Hyprland screencast/screenshot and GTK file chooser routing | `xdg-desktop-portal/hyprland-portals.conf` | `~/.config/xdg-desktop-portal/hyprland-portals.conf` |
| Palette generator | Matugen config and four templates | `palette/` | `~/.local/share/palette/` (optional) |
| Installer | Target-home rendering, backups, validation, optional components | `install.sh` | Run from the extracted package |

## 2. Runtime behavior

### Hyprland

- `hyprland.lua` loads each section in order. `defaults.lua` returns a loader function that supplies `terminal`, `fileManager`, and `menu`; `keybinds.lua` receives those values explicitly, avoiding Lua file-local scope errors. `windowsWorkspaces.lua` loads `theme.lua` last so generated colors win.
- `Super+Space`: fuzzel.
- `Super+N`: notification center.
- `Super+W`: close window.
- `Super+E`: Luciole.
- `Super+J`: toggle dwindle split.
- `Super+F`: maximized toggle (mode 1).
- `Super+Shift+F`: complete fullscreen toggle (mode 2).
- Workspaces 1–5 are persistent.

### Waybar

Left: numeric workspaces 1–5. Center: `HH:MM`. Right, in order:

1. Volume (`VOL n%` / `MUTED`; click toggles mute, scroll changes 5%).
2. Application tray icons.
3. CPU usage, refreshed every second.
4. RAM usage, refreshed every second.

### Notifications

- mako displays icon-free popups and stores up to five expired notifications.
- `Super+N` opens current notifications followed by history.
- Selecting an entry opens a read-only detail view; nothing is deleted, restored, or invoked.

### Wallpaper and palette

- swaybg displays the selected wallpaper with `fill` mode.
- Optional matugen integration generates Hyprland, Waybar, mako, and fuzzel colors.
- Palette updates are manual; there is no watcher daemon.

## 3. Install

Extract the package, then inspect the dry run:

```bash
./install.sh --dry-run
```

Install the core rice for the current user:

```bash
./install.sh
```

Optional components:

```bash
./install.sh --with-audio --with-tray --with-palette
```

The installer uses `$HOME`, creates backups under `~/.local/share/rice-backups/` by default, and validates Lua, JSON, Python, fuzzel, and shell syntax. It never uses sudo and never installs packages. Install dependencies separately with your distribution's package manager.

### Core packages (Arch names)

```bash
sudo pacman -S --needed hyprland mako swaybg fuzzel waybar \
  xdg-desktop-portal xdg-desktop-portal-hyprland xdg-desktop-portal-gtk \
  luciole kitty lua
```

### Optional packages

```bash
# Audio
sudo pacman -S --needed pipewire pipewire-audio pipewire-pulse wireplumber

# Network tray applet
sudo pacman -S --needed network-manager-applet

# Wallpaper palette generation
sudo pacman -S --needed matugen
```

`hyprpolkitagent` is started by the config and is normally supplied by Hyprland. `playerctl` is optional and only used by the existing media-key bindings. CPU temperature is intentionally not included because it requires a real hardware sensor.

## 4. After installation

Review the rendered files, then reload Hyprland from inside the session:

```bash
hyprctl reload
```

For audio, if installed and desired:

```bash
systemctl --user enable --now pipewire.socket pipewire.service wireplumber.service \
  pipewire-pulse.socket pipewire-pulse.service
```

For a new wallpaper and matching palette, when matugen support is installed:

```bash
~/.local/share/palette/apply-wallpaper.sh /absolute/path/to/image.jpg
```

The updater backs up generated files, reloads Hyprland/mako/Waybar, and restarts only swaybg. Fuzzel reads its config on each invocation.

## 5. Portability notes

- `@WALLPAPER@` in `hypr/config/autostart.lua` and `@HOME@` in `palette/config.toml` are rendered by `install.sh` for the target user.
- The notification center uses `$HOME` only in the Hyprland binding; the executable itself has no machine-specific paths.
- The default wallpaper is bundled so a new installation is self-contained. Replace it or pass another image to the palette updater.
- Generated files are overwritten by subsequent palette runs. Edit `palette/templates/` for permanent non-color changes, not the generated outputs.
- `hyprland.lua` and `waybar/config.jsonc` remain user-owned and are not regenerated by matugen.
- Section files use `require("config/section")` without a `.lua` suffix. Shared program values are passed explicitly from `defaults.lua` to `keybinds.lua`; do not move them back into file-local variables.
- Backups and caches from the original machine are intentionally excluded.
- A fresh Hyprland login uses the wallpaper path rendered by the installer. Changing wallpaper later does not rewrite that autostart file; use the same path or update it deliberately.

## 6. Rollback

The installer backs up every existing destination before replacing it. Restore files from the printed backup directory, remove newly added files that did not previously exist, then reload Hyprland. The package also preserves `theme.lua` separately so the generated palette can be removed without touching keybinds.

## 7. Scope and limitations

- CPU temperature is excluded until real sensor hardware is available.
- Terminal/editor color schemes are not modified.
- No display manager, greeter, lock screen, clipboard manager, or unrelated shell is included.
- Audio output and tray icons depend on host hardware and installed applets; configuration alone cannot guarantee a working device.
