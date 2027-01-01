-------------------
---- AUTOSTART ----
-------------------

-- See https://wiki.hypr.land/configuring/core/autostart/

-- Autostart necessary processes (like notifications daemons, status bars, etc.)
-- Or execute your favorite apps at launch like this:

-- Polkit authentication agent.
-- Started from inside the session on purpose: as a systemd --user service it
-- registers for logind's "display" session, which is not necessarily this one
-- (e.g. it can be an ssh session), and then polkit prompts from apps in this
-- session never reach it. As a child of Hyprland it is in this logind session.
hl.on("hyprland.start", function ()
    hl.exec_cmd("/usr/lib/hyprpolkitagent/hyprpolkitagent")
end)

-- Minimal desktop services.
hl.on("hyprland.start", function ()
    hl.exec_cmd("mako")
    hl.exec_cmd("swaybg -m fill -i @WALLPAPER@")
    hl.exec_cmd("waybar")
    -- Idempotent explicit start; D-Bus can also activate these portal units.
    hl.exec_cmd("systemctl --user start xdg-desktop-portal.service xdg-desktop-portal-hyprland.service")
end)

-- Keep the five workspace indicators available on every monitor.
for i = 1, 5 do
    hl.workspace_rule({
        workspace = tostring(i),
        persistent = true,
    })
end
