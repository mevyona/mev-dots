hl.bind("CTRL+SUPER+ALT+Slash", hl.dsp.exec_cmd("xdg-open ~/.config/hypr/custom/keybinds.lua"), {description = "Edit user keybinds"} )

-- Raccourcis perso. Ceux qui existent déjà chez end-4 sont retirés avant d'être redéfinis.
local function rebind(key, action, opts)
    hl.unbind(key)
    hl.bind(key, action, opts)
end

rebind("SUPER + B", hl.dsp.exec_cmd(browser), { description = "App: Browser" })
rebind("SUPER + C", hl.dsp.exec_cmd("idea"), { description = "App: IntelliJ IDEA" })
rebind("SUPER + D", hl.dsp.exec_cmd("$HOME/.config/hypr/scripts/discord-phoenix.sh"), { description = "App: Discord Phoenix" })
rebind("SUPER + S", hl.dsp.exec_cmd("spotify"), { description = "App: Spotify" })
rebind("SUPER + SHIFT + W", hl.dsp.window.float({ action = "toggle" }), { description = "Window: Toggle floating" })
-- SUPER + W : OCR, sélection d'une zone de l'écran → texte copié (celui de Quickshell ; tesseract si Quickshell
-- ne répond pas). Déplacé depuis SUPER + SHIFT + X.
local qsCall = "qs -c $qsConfig ipc call"
hl.unbind("SUPER + SHIFT + X")
rebind("SUPER + W", hl.dsp.global("quickshell:regionOcr"), { description = "Utilities: Character recognition >> clipboard" })
hl.bind("SUPER + W", hl.dsp.exec_cmd(qsCall .. " TEST_ALIVE || pidof slurp || { f=$(mktemp --suffix .png) && grim -g \"$(slurp)\" \"$f\""
    .. " && tesseract \"$f\" stdout -l $(tesseract --list-langs | awk 'NR>1{print $1}' | paste -sd+) | wl-copy; rm -f \"$f\"; }"))
-- SUPER + X : pipette de couleur (#RRGGBB copié), déplacée depuis SUPER + SHIFT + C ; remplace l'éditeur de texte
hl.unbind("SUPER + SHIFT + C")
rebind("SUPER + X", hl.dsp.exec_cmd("hyprpicker -a"), { description = "Utilities: Pick color #RRGGBB >> clipboard" })
rebind("SUPER + period", hl.dsp.exec_cmd("rofi -show emoji"), { description = "App: Emoji picker" })
rebind("SUPER + Space", hl.dsp.exec_cmd("rofi -show drun"), { description = "App: Launcher" })

-- Flèches inversées par rapport à end-4 : SUPER + flèche déplace la fenêtre,
-- SUPER + SHIFT + flèche change le focus
for i, key in ipairs({ "Left", "Right", "Up", "Down" }) do
    local dir = ({ "l", "r", "u", "d" })[i]
    rebind("SUPER + " .. key, hl.dsp.window.move({ direction = dir }), { description = "Window: Move " .. key })
    rebind("SUPER + SHIFT + " .. key, hl.dsp.focus({ direction = dir }), { description = "Window: Focus " .. key })
end

-- SUPER + ALT + flèche : redimensionner la fenêtre active (touche maintenue = continu)
-- ← / → : plus étroite / plus large, ↑ / ↓ : moins haute / plus haute
local resizeStep = { Left = { -40, 0 }, Right = { 40, 0 }, Up = { 0, -40 }, Down = { 0, 40 } }
for _, key in ipairs({ "Left", "Right", "Up", "Down" }) do
    local d = resizeStep[key]
    rebind("SUPER + ALT + " .. key, hl.dsp.window.resize({ x = d[1], y = d[2], relative = true }),
        { repeating = true, description = "Window: Resize " .. key })
end

-- SUPER + CTRL + ↑/↓ : envoyer la fenêtre active vers l'espace suivant / précédent (end-4 : saut de 5 espaces)
rebind("CTRL + SUPER + Up", hl.dsp.window.move({ workspace = "r+1" }), { description = "Window: Send to next workspace" })
rebind("CTRL + SUPER + Down", hl.dsp.window.move({ workspace = "r-1" }), { description = "Window: Send to previous workspace" })

-- SUPER seul ne fait plus rien : la recherche Quickshell (ancien menu de SUPER) passe sur SUPER + Tab
hl.unbind("SUPER + SUPER_L")
hl.unbind("SUPER + SUPER_R")
rebind("SUPER + Tab", hl.dsp.exec_cmd("qs -c $qsConfig ipc call search toggle || pkill fuzzel || fuzzel"), { description = "Shell: Toggle search" })

-- ALT + Tab façon Windows, mais sur les espaces : ALT maintenu ouvre la vue d'ensemble (même menu
-- que SUPER + Tab), chaque Tab déplace la sélection vers l'espace occupé suivant (SHIFT + Tab :
-- précédent) sans changer d'espace ; relâcher ALT va sur l'espace sélectionné, Échap annule.
-- Tout est géré par scripts/alttab.py (Hyprland ne voit pas le relâchement d'ALT).
local altTab = "python3 -I $HOME/.config/hypr/scripts/alttab.py"
rebind("ALT + Tab", hl.dsp.exec_cmd(altTab .. " next"), { description = "Workspace: Switcher (next)" })
rebind("ALT + SHIFT + Tab", hl.dsp.exec_cmd(altTab .. " prev"), { description = "Workspace: Switcher (previous)" })

-- Volume : les touches règlent le canal « Média » (son normal) ; les notifications gardent
-- leur propre volume (config/wireplumber/…/archrice-audio-roles.conf, scripts/volume.sh)
local volume = "$HOME/.config/hypr/scripts/volume.sh"
rebind("XF86AudioRaiseVolume", hl.dsp.exec_cmd(volume .. " up"), { locked = true, repeating = true })
rebind("XF86AudioLowerVolume", hl.dsp.exec_cmd(volume .. " down"), { locked = true, repeating = true })
rebind("XF86AudioMute", hl.dsp.exec_cmd(volume .. " mute"), { locked = true })

-- ALT + chiffre : envoyer la fenêtre active sur l'espace correspondant (sans la suivre)
for i = 1, 10 do
    rebind("ALT + " .. (i % 10), function()
        hl.dispatch(hl.dsp.window.move({ workspace = workspace_in_group(i), follow = false }))
    end, { description = "Window: Send to workspace " .. i })
end

-- SUPER + \ : côte à côte ↔ l'une au-dessus de l'autre (fenêtre active et sa voisine)
rebind("SUPER + backslash", hl.dsp.layout("togglesplit"), { description = "Window: Toggle split direction" })

-- SUPER + = : insérer un espace vide juste après l'espace actuel (les suivants sont décalés)
rebind("SUPER + equal", hl.dsp.exec_cmd("python3 -I $HOME/.config/hypr/scripts/insert-workspace.py"),
    { description = "Workspace: Insert empty workspace after current" })

-- SUPER + - : supprimer l'espace actuel (ferme ses fenêtres, les espaces suivants reculent d'un cran)
rebind("SUPER + minus", hl.dsp.exec_cmd("python3 -I $HOME/.config/hypr/scripts/remove-workspace.py"),
    { description = "Workspace: Remove current workspace (closes its windows)" })

-- SUPER + P (comme Windows) : écran externe / projecteur : étendre, dupliquer, PC seul, externe seul
rebind("SUPER + P", hl.dsp.exec_cmd("$HOME/.config/hypr/scripts/display-mode.sh"),
    { description = "Display: Extend / mirror / single screen" })
