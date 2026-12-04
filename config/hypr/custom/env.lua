-- Variables d'environnement perso (chargées par ~/.config/hypr/hyprland.lua d'end-4)

-- GPU, détecté à chaque démarrage (marche sur n'importe quel PC) :
--  * l'écran est sur une carte NVIDIA (PC de bureau NVIDIA, portable en MUX « NVIDIA seule ») :
--    réglages NVIDIA ;
--  * l'écran est sur l'Intel/AMD et il y a aussi une NVIDIA (portable hybride) : l'iGPU affiche
--    tout, la NVIDIA est ouverte en second car la prise HDMI est souvent câblée dessus
--    (lancer un jeu dessus : prime-run) ;
--  * pas de NVIDIA : rien à régler.
local function read_line(path)
    local f = io.open(path, "r")
    if not f then return nil end
    local line = f:read("*l")
    f:close()
    return line
end

local cards = {}        -- numéro → vendeur (0x8086 Intel, 0x1002 AMD, 0x10de NVIDIA)
local display_card      -- carte qui pilote l'écran : l'écran interne d'abord, sinon un écran branché
local p = io.popen("ls /sys/class/drm 2>/dev/null")
if p then
    for entry in p:lines() do
        local n = entry:match("^card(%d+)$")
        if n then
            cards[tonumber(n)] = read_line("/sys/class/drm/" .. entry .. "/device/vendor")
        end
        local cn, connector = entry:match("^card(%d+)%-(.+)$")
        if cn and read_line("/sys/class/drm/" .. entry .. "/status") == "connected" then
            local internal = connector:match("^eDP") or connector:match("^LVDS") or connector:match("^DSI")
            if internal or not display_card then
                display_card = tonumber(cn)
            end
        end
    end
    p:close()
end

local nvidia_card
for n, vendor in pairs(cards) do
    if vendor == "0x10de" then nvidia_card = n end
end

if display_card and cards[display_card] == "0x10de" then
    -- L'écran est sur la NVIDIA
    hl.env("LIBVA_DRIVER_NAME", "nvidia")
    hl.env("__GLX_VENDOR_LIBRARY_NAME", "nvidia")
elseif display_card and nvidia_card then
    -- Hybride : l'iGPU affiche tout (carte principale, en premier), la NVIDIA est ouverte aussi
    -- pour la prise HDMI. (Coût : elle dort moins profondément, un peu plus de consommation.)
    hl.env("AQ_DRM_DEVICES", "/dev/dri/card" .. display_card .. ":/dev/dri/card" .. nvidia_card)
end

hl.env("__GL_VRR_ALLOWED", "1")
