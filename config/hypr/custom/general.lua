-- Réglages perso, appliqués après ceux d'end-4

-- Écran interne (portable) : sa fréquence la plus haute (144 Hz ici), échelle selon sa densité.
-- Pas de passage à 60 Hz sur batterie : changer de fréquence fait un écran noir ; la fréquence
-- variable (misc.vrr) la baisse déjà toute seule quand l'image ne bouge pas.
-- Plusieurs noms possibles selon le PC ; une règle pour un écran absent ne fait rien.
for _, output in ipairs({ "eDP-1", "eDP-2", "LVDS-1", "DSI-1" }) do
    hl.monitor({
        output = output,
        mode = "highrr",
        position = "0x0",
        scale = "auto",
    })
end

-- Écrans externes, projecteurs (ou écran d'un PC de bureau) : leur mode préféré (un 144 Hz
-- forcé donnait un écran noir sur un projecteur limité à 60 Hz), à droite de l'écran interne
hl.monitor({
    output = "",
    mode = "preferred",
    position = "auto-right",
    scale = "auto",
})

-- Carte NVIDIA présente ? (curseur matériel buggé avec ses pilotes)
local has_nvidia = false
local vendors = io.popen("cat /sys/class/drm/card*/device/vendor 2>/dev/null")
if vendors then
    has_nvidia = vendors:read("*a"):find("0x10de", 1, true) ~= nil
    vendors:close()
end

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
        no_hardware_cursors = has_nvidia, -- curseur logiciel seulement avec une NVIDIA
    },
})

-- Transparence et flou des fenêtres : réglables dans Settings > Quick > Windows (Quickshell),
-- qui les applique en direct et les enregistre dans look.json, relu ici au démarrage.
-- L'opacité multiplie celle des règles par application (rules.lua).
local look = { activeOpacity = 1.0, inactiveOpacity = 1.0, blur = true, blurSize = 12, blurPasses = 3, glass = false }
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
-- Liquid glass (Settings > Quick > Transparency) : fenêtres translucides et flou forcé
if look.glass then
    look.activeOpacity = math.min(look.activeOpacity, 0.88)
    look.inactiveOpacity = math.min(look.inactiveOpacity, 0.8)
    look.blur = true
    look.blurSize = math.max(look.blurSize, 10)
end
hl.config({
    decoration = {
        active_opacity = look.activeOpacity,
        inactive_opacity = look.inactiveOpacity,
        blur = { enabled = look.blur, size = look.blurSize, passes = look.blurPasses },
    },
})
