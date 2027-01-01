# Package manifest

Package: Minimal Hyprland Rice (unified full installation)
Format: Portable directory and `.tar.gz` archive
Installer: `install.sh` (installs all packages, all configuration, and audio user units for `$HOME`)

## Unified installation

A single `./install.sh` installs every component and package below. There are no feature-selection flags; `--dry-run`, `--backup-dir DIR`, and `-h`/`--help` are the only supported options.

Complete direct package installation command:

```bash
pacman -S --needed hyprland hyprpolkitagent mako swaybg fuzzel waybar wireplumber pipewire pipewire-audio pipewire-pulse xdg-desktop-portal xdg-desktop-portal-hyprland xdg-desktop-portal-gtk matugen network-manager-applet luciole kitty lua playerctl lm_sensors
```

`install.sh` uses `sudo` only for that `pacman` command when `sudo` is available. It then unconditionally enables `pipewire.socket`, `pipewire.service`, `wireplumber.service`, `pipewire-pulse.socket`, and `pipewire-pulse.service` via `systemctl --user`.

## Hyprland configuration files

- `hypr/hyprland.lua` — section loader; passes shared program values from `defaults.lua` into `keybinds.lua` and loads `require("config/tray")` before `windowsWorkspaces` (which loads the theme).
- `hypr/config/autostart.lua` — startup services (polkit agent, mako, swaybg, Waybar, portal units) and persistent workspaces 1–5; contains `@WALLPAPER@` placeholder.
- `hypr/config/defaults.lua` — program defaults loader (`kitty`, `luciole`, `fuzzel`).
- `hypr/config/env_variables.lua` — cursor environment variables.
- `hypr/config/permissions.lua` — permission configuration examples.
- `hypr/config/look-and-feel.lua` — gaps, borders, decoration, curves, animations, and layout defaults.
- `hypr/config/layers.lua` — layer rules.
- `hypr/config/monitors.lua` — monitor output defaults.
- `hypr/config/input.lua` — keyboard, mouse, touchpad, and gesture settings.
- `hypr/config/keybinds.lua` — keybindings loader (including `wpctl` and `playerctl` multimedia binds).
- `hypr/config/tray.lua` — starts `nm-applet --indicator` on `hyprland.start`.
- `hypr/config/windowsWorkspaces.lua` — window rules and final `require("theme")`.
- `hypr/config/misc.lua` — misc Hyprland settings (logo/splash disabled).
- `hypr/theme.lua` — current generated Hyprland palette.
- `hypr/scripts/notification-center` — read-only mako history/current notification browser using fuzzel.

## Desktop component files

- `waybar/config.jsonc` — workspaces, clock, `wireplumber` volume, `tray`, CPU usage, and RAM modules (no temperature module).
- `waybar/style.css` — generated bar theme including volume, muted, and tray styling.
- `mako/config` — generated notification daemon config.
- `fuzzel/fuzzel.ini` — generated launcher config.
- `xdg-desktop-portal/hyprland-portals.conf` — portal routing (`hyprland` for ScreenCast/Screenshot, `gtk` for FileChooser).
- `wallpaper/default.png` — bundled default wallpaper.

## Palette generator files

Installed unconditionally by `install.sh` into `~/.local/share/palette/`:

- `palette/config.toml` — matugen configuration with `@HOME@` placeholders for target-home output paths.
- `palette/apply-wallpaper.sh` — manual wallpaper/palette updater with preflight, backups, validation, and targeted reloads.
- `palette/templates/theme.lua.tpl` — Hyprland palette Lua template.
- `palette/templates/waybar-style.css.tpl` — Waybar CSS template.
- `palette/templates/mako.conf.tpl` — mako config template.
- `palette/templates/fuzzel.ini.tpl` — fuzzel config template.

## Installer, validation, and documentation

- `install.sh` — unified full installer: package install (`pacman -S --needed`), all configuration components, backups, `--dry-run`, audio user unit enablement, and full rendered-file validation.
- `validate.sh` — static checks and isolated fake-HOME tests with mocked `pacman`, `systemctl`, and `sudo`.
- `README.md` — complete component map, unified installation guide, package list, usage, rollback, and limitations.
- `MANIFEST.md` — this file inventory and package summary.
- `SHA256SUMS` — file integrity hashes for package contents.
- `docs/cpu-temperature.md` — hardware-dependent CPU temperature notes (hardware-blocked on sensorless hosts; not enabled by the installer).

## Excluded

Machine-specific backups, shell history, caches, logs, credentials, running process state, old configuration revisions, and prebuilt archives are not included.

CPU temperature is documented as hardware-blocked and is not enabled: `lm_sensors` provides the `sensors` tooling, while no Waybar `temperature` module is added without real sensor hardware.
