-- require("myColors")
require("config/autostart")
local programs = dofile((debug.getinfo(1, "S").source:sub(2):match("(.*/)") or "") .. "config/defaults.lua")(hl)
require("config/env_variables")
require("config/permissions")
require("config/look-and-feel")
require("config/layers")
require("config/monitors")
require("config/input")
dofile((debug.getinfo(1, "S").source:sub(2):match("(.*/)") or "") .. "config/keybinds.lua")(hl, programs)
require("config/windowsWorkspaces")
require("config/misc")






