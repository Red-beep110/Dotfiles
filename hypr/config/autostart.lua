-------------------
---- AUTOSTART ----
-------------------

-- Minimal desktop services.
hl.on("hyprland.start", function ()
    hl.exec_cmd("mako")
    hl.exec_cmd("swaybg -m fill -i @WALLPAPER@")
    hl.exec_cmd("waybar")
    -- Idempotent explicit start; D-Bus can also activate these portal units.
    hl.exec_cmd("systemctl --user start xdg-desktop-portal.service xdg-desktop-portal-hyprland.service")
    hl.exec_cmd("systemctl --user start hyprpolkitagent.service")
end)
