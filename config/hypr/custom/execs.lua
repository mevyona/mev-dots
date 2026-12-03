-- Programmes lancés au démarrage de Hyprland (en plus de ceux d'end-4)

hl.on("hyprland.start", function()
    hl.exec_cmd("rog-control-center")
    hl.exec_cmd("$HOME/.config/hypr/scripts/gdrive.sh")
    hl.exec_cmd("$HOME/.config/hypr/scripts/start_bot.sh")
    hl.exec_cmd("python3 -I $HOME/.config/hypr/scripts/phone.py codes") -- codes de vérification du téléphone
    hl.exec_cmd("python3 -I $HOME/.config/hypr/scripts/audio-devices.py") -- volume mémorisé par sortie audio
end)
