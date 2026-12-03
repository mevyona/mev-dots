-- Réglages perso, appliqués après ceux d'end-4

hl.monitor({
    output = "",
    mode = "1920x1080@144",
    position = "auto",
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
        blur = {
            size = 12, -- end-4 : 10 ; un peu plus de flou derrière les fenêtres transparentes
        },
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
