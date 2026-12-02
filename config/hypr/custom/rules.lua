-- Règles de fenêtres perso

local function opacity(class, value)
    hl.window_rule({ match = { class = class }, opacity = value })
end

-- Navigateurs
opacity("^(google-chrome)$", "0.90 0.90")
opacity("^(helium)$", "0.90 0.90")
opacity("^(firefox)$", "0.90 0.90")

-- Dev
opacity("^([Cc]ode)$", "0.80 0.80")
opacity("^(code-url-handler)$", "0.80 0.80")
opacity("^(kitty)$", "0.80 0.80")

-- Applis
opacity("^(discord)$", "0.80 0.80")
opacity("^([Ss]potify)$", "0.70 0.70")
opacity("^([Ss]team)$", "0.70 0.70")
opacity("^(steamwebhelper)$", "0.70 0.70")
opacity("^(com.obsproject.Studio)$", "0.80 0.80")
hl.window_rule({ match = { initial_title = "^(Spotify( Free| Premium)?)$" }, opacity = "0.70 0.70" })

-- Fenêtres flottantes
hl.window_rule({ match = { class = "^(vlc)$" }, float = true })
hl.window_rule({ match = { class = "^(blueman-manager)$" }, float = true })
hl.window_rule({ match = { class = "^(kitty)$", title = "^(b?top|htop)$" }, float = true })

-- Flou sous rofi
hl.layer_rule({ match = { namespace = "rofi" }, blur = true, ignore_alpha = 0 })
