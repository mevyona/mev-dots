#!/usr/bin/env bash
# mev-dots : limite de charge de la batterie (préserve la batterie quand le PC reste branché)
# Usage : sudo ./scripts/battery-limit.sh        → limite à 80 %, gardée après redémarrage
#         sudo ./scripts/battery-limit.sh off    → charge complète (100 %), limite retirée
set -euo pipefail
if [[ $EUID -ne 0 ]]; then
    echo "Lance ce script avec sudo : sudo $0 $*"
    exit 1
fi
REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
RULE=/etc/udev/rules.d/90-archrice-battery.rules
shopt -s nullglob
bats=(/sys/class/power_supply/BAT*/charge_control_end_threshold)
if (( ${#bats[@]} == 0 )); then
    echo "Ce PC ne permet pas de limiter la charge de la batterie."
    exit 1
fi
if [[ "${1:-}" == off ]]; then
    rm -f "$RULE"
    for f in "${bats[@]}"; do echo 100 > "$f"; done
    echo "Limite retirée : la batterie charge jusqu'à 100 %."
else
    install -Dm644 "$REPO_DIR/config/system/90-archrice-battery.rules" "$RULE"
    for f in "${bats[@]}"; do echo 80 > "$f"; done
    echo "Limite active : la batterie s'arrête de charger à 80 % (gardée après redémarrage)."
fi
