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

if edp_vendor == "0x8086" then
    -- Hybride : seulement l'iGPU Intel. Les sorties câblées sur la RTX (HDMI) ne marchent pas dans ce mode.
    hl.env("AQ_DRM_DEVICES", "/dev/dri/card" .. edp_card)
else
    -- NVIDIA seule
    hl.env("LIBVA_DRIVER_NAME", "nvidia")
    hl.env("__GLX_VENDOR_LIBRARY_NAME", "nvidia")
end

hl.env("__GL_VRR_ALLOWED", "1")
