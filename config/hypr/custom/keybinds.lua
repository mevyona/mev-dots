hl.bind("CTRL+SUPER+ALT+Slash", hl.dsp.exec_cmd("xdg-open ~/.config/hypr/custom/keybinds.lua"), {description = "Edit user keybinds"} )

-- Raccourcis perso. Ceux qui existent déjà chez end-4 sont retirés avant d'être redéfinis.
local function rebind(key, action, opts)
    hl.unbind(key)
    hl.bind(key, action, opts)
end

rebind("SUPER + B", hl.dsp.exec_cmd(browser), { description = "App: Browser" })
rebind("SUPER + C", hl.dsp.exec_cmd("idea"), { description = "App: IntelliJ IDEA" })
rebind("SUPER + D", hl.dsp.exec_cmd("discord-phoenix"), { description = "App: Discord Phoenix" })
rebind("SUPER + S", hl.dsp.exec_cmd("spotify"), { description = "App: Spotify" })
rebind("SUPER + W", hl.dsp.window.float({ action = "toggle" }), { description = "Window: Toggle floating" })
rebind("SUPER + P", hl.dsp.exec_cmd("rofi -show emoji"), { description = "App: Emoji picker" })
rebind("SUPER + Space", hl.dsp.exec_cmd("rofi -show drun"), { description = "App: Launcher" })

-- SUPER + CTRL + ↑/↓ : envoyer la fenêtre active vers l'espace précédent / suivant (end-4 : saut de 5 espaces)
rebind("CTRL + SUPER + Up", hl.dsp.window.move({ workspace = "r-1" }), { description = "Window: Send to previous workspace" })
rebind("CTRL + SUPER + Down", hl.dsp.window.move({ workspace = "r+1" }), { description = "Window: Send to next workspace" })
