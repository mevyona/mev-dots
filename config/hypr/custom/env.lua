-- Variables d'environnement perso (chargées par ~/.config/hypr/hyprland.lua d'end-4)

-- GPU : on regarde quelle carte pilote l'écran interne (eDP) à chaque démarrage.
--  * MUX en hybride : l'écran est sur l'Intel. Hyprland n'ouvre que l'Intel pour que
--    la RTX puisse s'endormir (lancer un jeu dessus : prime-run).
--  * MUX en « NVIDIA seule » : l'écran est sur la RTX, on garde les réglages NVIDIA.
local function read_line(path)
    local f = io.open(path, "r")
    if not f then return nil end
    local line = f:read("*l")
    f:close()
    return line
end

local edp_card, edp_vendor
for n = 0, 7 do
    for _, connector in ipairs({ "eDP-1", "eDP-2" }) do
        if read_line("/sys/class/drm/card" .. n .. "-" .. connector .. "/status") == "connected" then
            edp_card = n
            edp_vendor = read_line("/sys/class/drm/card" .. n .. "/device/vendor")
        end
    end
end

-- Écran externe (HDMI, DisplayPort) branché sur une autre carte que l'écran interne ?
local external_card
for n = 0, 7 do
    if n ~= edp_card then
        for _, connector in ipairs({ "HDMI-A-1", "HDMI-A-2", "DP-1", "DP-2", "DP-3", "DP-4" }) do
            if read_line("/sys/class/drm/card" .. n .. "-" .. connector .. "/status") == "connected" then
                external_card = n
            end
        end
    end
end

if edp_vendor == "0x8086" then
    -- Hybride : seulement l'iGPU Intel, pour que la RTX dorme. La prise HDMI est câblée sur la RTX :
    -- si un écran externe y est branché au démarrage de la session, la RTX est ajoutée
    -- (brancher l'écran puis se reconnecter).
    local devices = "/dev/dri/card" .. edp_card
    if external_card then
        devices = devices .. ":/dev/dri/card" .. external_card
    end
    hl.env("AQ_DRM_DEVICES", devices)
else
    -- NVIDIA seule
    hl.env("LIBVA_DRIVER_NAME", "nvidia")
    hl.env("__GLX_VENDOR_LIBRARY_NAME", "nvidia")
end

hl.env("__GL_VRR_ALLOWED", "1")
