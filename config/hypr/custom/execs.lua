-- Programmes lancés au démarrage de Hyprland (en plus de ceux d'end-4)

hl.on("hyprland.start", function()
    hl.exec_cmd("rog-control-center")
    hl.exec_cmd("$HOME/.config/hypr/scripts/onedrive.sh")
    hl.exec_cmd("$HOME/.config/hypr/scripts/start_bot.sh")
end)
