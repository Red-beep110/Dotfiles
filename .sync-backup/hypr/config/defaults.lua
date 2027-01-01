---------------------
---- MY PROGRAMS ----
---------------------

-- Set programs that you use
return function (hl)
    local terminal    = "kitty"
    local fileManager = "luciole"
    local menu = "fuzzel"

    return {
        terminal = terminal,
        fileManager = fileManager,
        menu = menu,
    }
end
