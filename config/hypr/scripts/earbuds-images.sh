#!/usr/bin/env bash
# ArchRice : photos des écouteurs QCY MeloBuds Pro pour l'onglet Earbuds (façon macOS).
# Téléchargées depuis le site officiel de QCY et découpées ici, sur la machine : elles
# restent la propriété de QCY et ne sont pas dans le dépôt. Résultat dans
# ~/.local/share/archrice/earbuds : bud-right.png, bud-left.png (miroir), case.png.
set -euo pipefail
out=~/.local/share/archrice/earbuds
[ -f "$out/bud-left.png" ] && [ "${1:-}" != "--force" ] && exit 0
command -v magick >/dev/null || exit 0
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
curl -fsSL -m 30 -A "Mozilla/5.0" -o "$tmp/full.png" \
    https://support.qcy.com/wp-content/uploads/2026/09/MeloBuds_pro-1024x1024.png
mkdir -p "$out"
cd "$tmp"
# L'écouteur qui flotte au-dessus du boîtier : tête arrondie + tige, sans le couvercle derrière
magick full.png -crop 380x460+220+80 +repage crop.png
magick -size 380x460 xc:black -fill white -draw "ellipse 140,113 106,100 0,360" -fill black \
    -draw "rectangle 219,158 380,460" -draw "rectangle 0,206 140,460" -fill white \
    -draw "roundrectangle 139,58 219,379 38,38" -blur 0x0.8 mask.png
magick crop.png -alpha extract alpha.png
magick alpha.png mask.png -compose multiply -composite alpha2.png
magick crop.png alpha2.png -alpha off -compose CopyOpacity -composite -trim +repage -resize x220 "$out/bud-right.png"
magick "$out/bud-right.png" -flop "$out/bud-left.png"
magick full.png -trim +repage -resize 260x260 "$out/case.png"
