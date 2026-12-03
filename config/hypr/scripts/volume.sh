#!/usr/bin/env bash
# ArchRice : touches volume et muet. Règlent le canal « Média » (son normal) s'il existe
# (config/wireplumber/…/archrice-audio-roles.conf) : les notifications gardent leur volume.
# Usage : volume.sh up|down|mute
# Pas de 1 % par appui ; touche maintenue : le pas grandit avec la durée, jusqu'à 5 %.
sink=archrice.media
pactl list short sinks 2>/dev/null | cut -f2 | grep -qx "$sink" || sink=@DEFAULT_SINK@

if [ "$1" = mute ]; then
    pactl set-sink-mute "$sink" toggle
    exit
fi

# Appui maintenu : Hyprland relance le script à chaque répétition (après 250 ms, puis ~35/s).
# Moins de 300 ms depuis le dernier appel = même appui.
state="${XDG_RUNTIME_DIR:-/tmp}/archrice-volume"
now=$(date +%s%3N)
{ read -r start last dir < "$state"; } 2>/dev/null
if [ -z "$last" ] || [ "$dir" != "$1" ] || [ $((now - last)) -gt 300 ]; then
    start=$now
elif [ $((now - last)) -lt 50 ]; then
    exit  # au plus 20 changements par seconde
fi
echo "$start $now $1" > "$state"

held=$((now - start))
if   [ $held -lt 1000 ]; then step=1
elif [ $held -lt 1500 ]; then step=2
elif [ $held -lt 2000 ]; then step=3
elif [ $held -lt 2500 ]; then step=4
else step=5
fi

cur=$(pactl get-sink-volume "$sink" | grep -o '[0-9]*%' | head -1 | tr -d %)
cur=${cur:-0}
case "$1" in
    up)   new=$((cur + step)); [ $new -gt 150 ] && new=150  # plafond à 150 %, comme end-4
          pactl set-sink-mute "$sink" 0 ;;
    down) new=$((cur - step)); [ $new -lt 0 ] && new=0 ;;
    *)    exit 1 ;;
esac
pactl set-sink-volume "$sink" "$new%"
