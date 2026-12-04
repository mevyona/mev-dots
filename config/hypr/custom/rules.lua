-- Règles de fenêtres perso

local function opacity(class, value)
    hl.window_rule({ match = { class = class }, opacity = value })
end

-- Navigateurs
opacity("^(google-chrome)$", "0.95 0.95")
opacity("^(helium)$", "0.95 0.95")
opacity("^(firefox)$", "0.95 0.95")

-- Dev
opacity("^([Cc]ode)$", "0.87 0.87")
opacity("^(code-url-handler)$", "0.87 0.87")
opacity("^(kitty)$", "0.87 0.87")

-- Applis
opacity("^(discord)$", "0.87 0.87")
opacity("^(equibop)$", "0.87 0.87")
opacity("^([Ss]potify)$", "0.80 0.80")
opacity("^([Ss]team)$", "0.80 0.80")
opacity("^(steamwebhelper)$", "0.80 0.80")
opacity("^(com.obsproject.Studio)$", "0.87 0.87")
hl.window_rule({ match = { initial_title = "^(Spotify( Free| Premium)?)$" }, opacity = "0.80 0.80" })

-- Fenêtres flottantes
hl.window_rule({ match = { class = "^(vlc)$" }, float = true })
hl.window_rule({ match = { class = "^(blueman-manager)$" }, float = true })
hl.window_rule({ match = { class = "^(kitty)$", title = "^(b?top|htop)$" }, float = true })

-- Flou sous rofi
hl.layer_rule({ match = { namespace = "rofi" }, blur = true, ignore_alpha = 0 })

-- end-4 désactive le flou de toutes les fenêtres (hyprland/rules.lua) : on le réactive pour
-- que les réglages de flou (Settings > Quick > Windows) s'appliquent derrière les fenêtres
-- transparentes. Les menus contextuels XWayland restent sans flou, comme chez end-4.
hl.window_rule({ match = { class = ".*" }, no_blur = false })
hl.window_rule({ match = { class = "^()$", title = "^()$" }, no_blur = true })

-- Interrupteur « Transparency » de Settings > Quick (appearance.transparency.enable d'end-4) :
-- désactivé, toutes les fenêtres deviennent opaques (règles ci-dessus et réglages de look.json
-- ignorés). La page Settings recharge Hyprland après un changement (modules/settings/QuickConfig.qml).
local transparencyOn = true
local liquidGlass = false
local shellConfig = io.open(os.getenv("HOME") .. "/.config/illogical-impulse/config.json", "r")
if shellConfig then
    local block = shellConfig:read("a"):match('"transparency"%s*:%s*(%b{})')
    shellConfig:close()
    if block and block:match('"enable"%s*:%s*false') then
        transparencyOn = false
    end
    liquidGlass = block ~= nil and block:match('"archriceGlass"%s*:%s*true') ~= nil
end
-- « Liquid glass » : l'interface est plus translucide ; sans ce seuil plus bas, Hyprland ne
-- floute pas ce qui est derrière (ignore_alpha 0.79 d'end-4) et le texte devient illisible
if liquidGlass then
    hl.layer_rule({ match = { namespace = "quickshell:.*" }, ignore_alpha = 0.4 })
end
if not transparencyOn then
    hl.window_rule({ match = { class = ".*" }, opacity = "1.0 override 1.0 override" })
end
