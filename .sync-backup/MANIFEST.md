# Package manifest

Package: Minimal Hyprland Rice
Format: Portable directory and `.tar.gz` archive
Installer: `install.sh` (current user, no root)

## Core files

- `README.md` — complete component map, installation, usage, rollback, and limitations.
- `install.sh` — dry-run capable installer with backups and optional components.
- `hypr/hyprland.lua` — main monitor/program setup, module requires, keybinds, window rules, final theme require.
- `hypr/config/defaults.lua` — environment and desktop defaults.
- `hypr/config/autostart.lua` — startup services and persistent workspaces; wallpaper placeholder.
- `hypr/theme.lua` — current generated Hyprland palette.
- `hypr/scripts/notification-center` — read-only notification browser.
- `waybar/config.jsonc` — bar modules and behavior.
- `waybar/style.css` — current generated bar theme.
- `mako/config` — current generated notification theme.
- `fuzzel/fuzzel.ini` — current generated launcher theme.
- `xdg-desktop-portal/hyprland-portals.conf` — portal routing.
- `wallpaper/default.png` — bundled default wallpaper.

## Optional palette files

- `palette/config.toml` — matugen configuration with target-home placeholders.
- `palette/apply-wallpaper.sh` — manual wallpaper/palette updater.
- `palette/templates/theme.lua.tpl`
- `palette/templates/waybar-style.css.tpl`
- `palette/templates/mako.conf.tpl`
- `palette/templates/fuzzel.ini.tpl`

## Validation

- `validate.sh` — package syntax, placeholder, and isolated-install checks.
- `SHA256SUMS` — file integrity hashes for package contents.
- `hypr-*.tar.gz.sha256` — archive integrity hash, generated alongside the archive.

## Excluded

Machine-specific backups, shell history, caches, logs, credentials, running process state, and old configuration revisions are not included.
