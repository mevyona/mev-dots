-- Programmes lancés au démarrage de Hyprland (en plus de ceux d'end-4)

hl.on("hyprland.start", function()
    -- ROG Control Center (portables ASUS seulement) en arrière-plan, sans fenêtre, et sans les notifications
    -- « dGPU status changed » (la carte NVIDIA se réveille et se rendort plusieurs fois par minute) ; les
    -- options sont remises à chaque démarrage, le programme réécrit sa config en quittant
    hl.exec_cmd("command -v rog-control-center >/dev/null && { sed -i -e 's/startup_in_background: false/startup_in_background: true/'"
        .. " -e 's/receive_notify_gfx_status: true/receive_notify_gfx_status: false/' $HOME/.config/rog/rog-control-center.cfg; rog-control-center; }")
    hl.exec_cmd("$HOME/.config/hypr/scripts/gdrive.sh")
    hl.exec_cmd("$HOME/.config/hypr/scripts/start_bot.sh")
    hl.exec_cmd("python3 -I $HOME/.config/hypr/scripts/phone.py codes") -- codes de vérification du téléphone
    hl.exec_cmd("python3 -I $HOME/.config/hypr/scripts/audio-devices.py") -- volume mémorisé par sortie audio
    hl.exec_cmd("python3 -I $HOME/.config/hypr/scripts/earbuds.py autofix") -- écouteurs : qualité musique après connexion
    -- Services de fichiers de Nautilus (liste des disques, métadonnées) démarrés dès la session : au premier
    -- lancement, Nautilus les attendait (jusqu'à 20 s pour la liste des disques)
    hl.exec_cmd("systemctl --user start gvfs-udisks2-volume-monitor gvfs-metadata")
end)
