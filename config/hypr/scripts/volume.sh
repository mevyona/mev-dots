#!/usr/bin/env bash
# ArchRice : touches volume et muet. Règlent le canal « Média » (son normal) s'il existe
# (config/wireplumber/…/archrice-audio-roles.conf) : les notifications gardent leur volume.
# Usage : volume.sh up|down|mute
sink=archrice.media
pactl list short sinks 2>/dev/null | cut -f2 | grep -qx "$sink" || sink=@DEFAULT_SINK@
case "$1" in
    up)
        # plafond à 150 %, comme end-4
        cur=$(pactl get-sink-volume "$sink" | grep -o '[0-9]*%' | head -1 | tr -d %)
        [ "${cur:-0}" -lt 150 ] && pactl set-sink-volume "$sink" +2% && pactl set-sink-mute "$sink" 0 ;;
    down) pactl set-sink-volume "$sink" -2% ;;
    mute) pactl set-sink-mute "$sink" toggle ;;
esac
