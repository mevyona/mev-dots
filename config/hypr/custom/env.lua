-- Variables d'environnement perso (chargées par ~/.config/hypr/hyprland.lua d'end-4)

-- GPU : on regarde quelle carte pilote l'écran interne (eDP) à chaque démarrage.
--  * MUX en hybride : l'écran est sur l'Intel, qui affiche tout ; la RTX est ouverte en
--    second pour la prise HDMI (lancer un jeu dessus : prime-run).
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

-- Autre carte (la RTX en hybride), qui porte la prise HDMI
local other_card
for n = 0, 7 do
    if n ~= edp_card and read_line("/sys/class/drm/card" .. n .. "/device/vendor") then
        other_card = n
    end
end

if edp_vendor == "0x8086" then
    -- Hybride : l'Intel affiche tout (carte principale, en premier). La RTX est ouverte aussi,
    -- car la prise HDMI est câblée dessus : un écran ou projecteur marche dès qu'on le branche.
    -- (Coût : la RTX dort moins profondément, un peu plus de consommation sur batterie.)
    local devices = "/dev/dri/card" .. edp_card
    if other_card then
        devices = devices .. ":/dev/dri/card" .. other_card
    end
    hl.env("AQ_DRM_DEVICES", devices)
else
    -- NVIDIA seule
    hl.env("LIBVA_DRIVER_NAME", "nvidia")
    hl.env("__GLX_VENDOR_LIBRARY_NAME", "nvidia")
end

hl.env("__GL_VRR_ALLOWED", "1")
