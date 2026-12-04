-- Réglages perso, appliqués après ceux d'end-4

-- Écran du portable en 144 Hz
hl.monitor({
    output = "eDP-1",
    mode = "1920x1080@144",
    position = "0x0",
    scale = 1,
})

-- Écrans externes, projecteurs : leur meilleur mode accepté (le 144 Hz forcé
-- donnait un écran noir sur un projecteur limité à 60 Hz), à droite de l'écran du portable
hl.monitor({
    output = "",
    mode = "preferred",
    position = "auto-right",
    scale = 1,
})

hl.config({
    input = {
        kb_layout = "us",
        kb_variant = "intl", -- US international : ' + e = é, ` + a = à, etc.
        numlock_by_default = true,
        repeat_delay = 250,
        repeat_rate = 35,
        touchpad = {
            natural_scroll = true,
            -- Verrouillage du glisser : pendant un tap-glisser, lever le doigt au bord du pavé ne lâche
            -- pas l'objet ; on le repose et on continue. 1 = lâché après un court délai, 2 = jusqu'au tap
            drag_lock = 1,
        },
    },
    general = {
        gaps_in = 3,
        gaps_out = 8,
        border_size = 2,
        col = {
            active_border = "rgba(e2c0fcff)",
            inactive_border = "rgba(9f6bc1cc)",
        },
    },
    decoration = {
        rounding = 10,
    },
    misc = {
        vrr = 1,
        disable_hyprland_logo = true,
        force_default_wallpaper = 0,
    },
    cursor = {
        no_hardware_cursors = true, -- NVIDIA
    },
})

-- Transparence et flou des fenêtres : réglables dans Settings > Quick > Windows (Quickshell),
-- qui les applique en direct et les enregistre dans look.json, relu ici au démarrage.
-- L'opacité multiplie celle des règles par application (rules.lua).
local look = { activeOpacity = 1.0, inactiveOpacity = 1.0, blur = true, blurSize = 12, blurPasses = 3 }
local lookFile = io.open(os.getenv("HOME") .. "/.config/hypr/custom/look.json", "r")
if lookFile then
    local text = lookFile:read("a")
    lookFile:close()
    for key, value in text:gmatch('"(%w+)"%s*:%s*([%w%.%-]+)') do
        if type(look[key]) == "boolean" then
            look[key] = (value == "true")
        elseif look[key] ~= nil then
            look[key] = tonumber(value) or look[key]
        end
    end
end
hl.config({
    decoration = {
        active_opacity = look.activeOpacity,
        inactive_opacity = look.inactiveOpacity,
        blur = { enabled = look.blur, size = look.blurSize, passes = look.blurPasses },
    },
})
