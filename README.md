Opinionated & vibecoded dotfiles, very early version.
The dotfiles are now in a working state. Needless to say, they're very bare-bones.
Everything in this repo is a subject to change.

### Basic information
- No animations. You could call this "performance" focused dots.
- These dots offer status bar, application launcher, intuitive workspace switching, notification bar (EXPERIMENTAL!) and an adaptive wallpaper pallete (matugen script to change the dots color scheme based on your wallpaper. It is located in: palette/apply-wallpaper.sh - ALSO VERY EXPERIMENTAL!)
- Things like monitors, additional keybinds, autostart and more entries in defaults.lua must be added or changed manually of course.

### Status bar
- Left side: Workspaces
- Center: Clock - format: :%H:%M
- Right side: Tray, volume, CPU usage + temps and ram usage

### Main components
- mako: notifications
- fuzzel: application launcher
- waybar: status bar
- swaybg: wallpapers
- kitty: terminal

### Keybinds
Refer to [Keybinds.md](Keybinds.md)

# Installation

```bash
./install.sh
```

If you wish to test the dotfiles first, you can using:

```bash
./install.sh --dry-run
```

Backup your old dots if you wish to do so:

```bash
./install.sh --backup-dir path/to/backup/
```