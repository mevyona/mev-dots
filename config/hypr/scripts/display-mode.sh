#!/usr/bin/env bash
# ArchRice : affichage avec un écran externe / projecteur (SUPER + P), comme Windows + P.
# Usage : display-mode.sh [extend|mirror|internal|external]   (sans argument : menu rofi)
# Le choix dure jusqu'au prochain rechargement de la config Hyprland (par défaut : étendre).
# Écran « principal » : l'écran interne (eDP, LVDS, DSI), sinon le premier écran (PC de bureau)
read -r internal external < <(hyprctl monitors all -j | python3 -I -c '
import json, sys
names = [m["name"] for m in json.load(sys.stdin)]
main = next((n for n in names if n.startswith(("eDP", "LVDS", "DSI"))), names[0] if names else "")
print(main, next((n for n in names if n != main), ""))')

if [ -z "$external" ]; then
    notify-send -a ArchRice "Affichage" "Aucun écran externe branché."
    exit 1
fi

choice=$1
if [ -z "$choice" ]; then
    picked=$(printf '%s\n' \
        "󰍺  Étendre" \
        "󰍹  Dupliquer" \
        "󰌢  Écran du PC seul" \
        "󰐯  Écran externe seul" |
        rofi -dmenu -i -p "Affichage" -no-custom) || exit 0
    case "$picked" in
        *Étendre*) choice=extend ;;
        *Dupliquer*) choice=mirror ;;
        *"PC seul"*) choice=internal ;;
        *"externe seul"*) choice=external ;;
    esac
fi

monitor() { hyprctl dispatch "function() hl.monitor({ $1 }) end" >/dev/null; }
# disabled / mirror toujours précisés : sinon Hyprland garde l'état précédent (éteint, miroir)
reset='disabled = false, mirror = ""'
pc_on='output = "'$internal'", mode = "highrr", position = "0x0", scale = "auto", '"$reset"

case "$choice" in
    extend)
        monitor "$pc_on"
        monitor 'output = "'$external'", mode = "preferred", position = "auto-right", scale = "auto", '"$reset"
        label="Étendu : $external à droite de l'écran du PC" ;;
    mirror)
        monitor "$pc_on"
        monitor 'output = "'$external'", mode = "preferred", position = "auto-right", scale = "auto", disabled = false, mirror = "'$internal'"'
        label="Dupliqué : $external affiche l'écran du PC" ;;
    internal)
        monitor "$pc_on"
        monitor 'output = "'$external'", disabled = true'
        label="Écran du PC seul" ;;
    external)
        monitor 'output = "'$external'", mode = "preferred", position = "0x0", scale = "auto", '"$reset"
        monitor 'output = "'$internal'", disabled = true'
        label="$external seul (SUPER + P pour revenir)" ;;
    *) echo "usage : $0 [extend|mirror|internal|external]"; exit 1 ;;
esac
# 60 Hz si le mode économiseur d'énergie est actif
python3 -I "$(dirname "$0")/power-refresh.py" apply
notify-send -a ArchRice "Affichage" "$label"
