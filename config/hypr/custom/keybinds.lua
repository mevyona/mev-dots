hl.bind("CTRL+SUPER+ALT+Slash", hl.dsp.exec_cmd("xdg-open ~/.config/hypr/custom/keybinds.lua"), {description = "Edit user keybinds"} )

-- Raccourcis perso. Ceux qui existent déjà chez end-4 sont retirés avant d'être redéfinis.
local function rebind(key, action, opts)
    hl.unbind(key)
    hl.bind(key, action, opts)
end

rebind("SUPER + B", hl.dsp.exec_cmd(browser), { description = "App: Browser" })
rebind("SUPER + C", hl.dsp.exec_cmd("idea"), { description = "App: IntelliJ IDEA" })
rebind("SUPER + D", hl.dsp.exec_cmd("equibop"), { description = "App: Discord (Equibop)" })
rebind("SUPER + S", hl.dsp.exec_cmd("spotify"), { description = "App: Spotify" })
rebind("SUPER + W", hl.dsp.window.float({ action = "toggle" }), { description = "Window: Toggle floating" })
rebind("SUPER + P", hl.dsp.exec_cmd("rofi -show emoji"), { description = "App: Emoji picker" })
rebind("SUPER + Space", hl.dsp.exec_cmd("rofi -show drun"), { description = "App: Launcher" })

-- Flèches inversées par rapport à end-4 : SUPER + flèche déplace la fenêtre,
-- SUPER + SHIFT + flèche change le focus
for i, key in ipairs({ "Left", "Right", "Up", "Down" }) do
    local dir = ({ "l", "r", "u", "d" })[i]
    rebind("SUPER + " .. key, hl.dsp.window.move({ direction = dir }), { description = "Window: Move " .. key })
    rebind("SUPER + SHIFT + " .. key, hl.dsp.focus({ direction = dir }), { description = "Window: Focus " .. key })
end

-- SUPER + CTRL + ↑/↓ : envoyer la fenêtre active vers l'espace suivant / précédent (end-4 : saut de 5 espaces)
rebind("CTRL + SUPER + Up", hl.dsp.window.move({ workspace = "r+1" }), { description = "Window: Send to next workspace" })
rebind("CTRL + SUPER + Down", hl.dsp.window.move({ workspace = "r-1" }), { description = "Window: Send to previous workspace" })

-- SUPER seul ne fait plus rien : la recherche Quickshell (ancien menu de SUPER) passe sur SUPER + Tab
hl.unbind("SUPER + SUPER_L")
hl.unbind("SUPER + SUPER_R")
rebind("SUPER + Tab", hl.dsp.exec_cmd("qs -c $qsConfig ipc call search toggle || pkill fuzzel || fuzzel"), { description = "Shell: Toggle search" })

-- ALT + Tab façon Windows, mais sur les espaces : ALT maintenu ouvre la vue d'ensemble (même menu
-- que SUPER + Tab), chaque Tab passe à l'espace occupé suivant (SHIFT + Tab : précédent), et relâcher
-- ALT ferme la vue sur l'espace choisi. Échap quitte aussi, pour ne jamais rester bloqué dans le sous-mode.
local overviewOpen = hl.dsp.exec_cmd("qs -c $qsConfig ipc call search open")
local overviewClose = hl.dsp.exec_cmd("qs -c $qsConfig ipc call search close")

local function altTabStep(direction)
    return function()
        hl.dispatch(hl.dsp.focus({ workspace = direction }))
    end
end

local function altTabEnd()
    hl.dispatch(overviewClose)
    hl.dispatch(hl.dsp.submap("reset"))
end

local function altTabStart(direction)
    return function()
        hl.dispatch(overviewOpen)
        hl.dispatch(hl.dsp.focus({ workspace = direction }))
        hl.dispatch(hl.dsp.submap("alttab"))
    end
end

rebind("ALT + Tab", altTabStart("e+1"), { description = "Workspace: Switcher (next)" })
rebind("ALT + SHIFT + Tab", altTabStart("e-1"), { description = "Workspace: Switcher (previous)" })

-- Défini après les rebind : hl.unbind("ALT + Tab") retirerait aussi le bind du sous-mode
hl.define_submap("alttab", function()
    hl.bind("ALT + Tab", altTabStep("e+1"))
    hl.bind("ALT + SHIFT + Tab", altTabStep("e-1"))
    hl.bind("ALT + ALT_L", altTabEnd, { release = true })
    hl.bind("ALT + ALT_R", altTabEnd, { release = true })
    hl.bind("Escape", altTabEnd)
end)
