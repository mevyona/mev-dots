#!/usr/bin/env bash
# mev-dots : photos des écouteurs QCY MeloBuds Pro pour l'onglet Earbuds (façon macOS).
# Téléchargées depuis le site officiel de QCY et découpées ici, sur la machine : elles
# restent la propriété de QCY et ne sont pas dans le dépôt. Résultat dans
# ~/.local/share/archrice/earbuds : bud-left.png, bud-right.png (miroir), case.png, en blanc.
# Relancer avec --force après une modification.
set -euo pipefail
out=~/.local/share/archrice/earbuds
[ -f "$out/bud-left.png" ] && [ "${1:-}" != "--force" ] && exit 0
command -v magick >/dev/null || exit 0
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
curl -fsSL -m 30 -A "Mozilla/5.0" -o "$tmp/full.png" \
    https://support.qcy.com/wp-content/uploads/2026/09/MeloBuds_pro-1024x1024.png
mkdir -p "$out"
cd "$tmp"
# L'écouteur qui flotte au-dessus du boîtier, entier (embout compris) : on retire seulement le
# couvercle et l'intérieur du boîtier derrière lui, en suivant la tige arrondie
magick full.png -crop 420x480+190+60 +repage crop.png
magick -size 420x480 xc:white -fill black -draw "rectangle 244,172 420,480" -draw "rectangle 290,0 420,480" \
    -draw "rectangle 136,246 290,480" -draw "rectangle 0,425 420,480" \
    -fill white -draw "roundrectangle 171,80 243,397 34,34" -blur 0x0.6 mask.png
magick crop.png -alpha extract alpha.png
magick alpha.png mask.png -compose multiply -composite alpha2.png
magick crop.png alpha2.png -alpha off -compose CopyOpacity -composite -trim +repage bud.png
# Centré dans un carré (marge 4 %), puis en blanc : désaturé et éclairci en gardant les reflets
size=$(magick identify -format '%[fx:round(max(w,h)*1.08)]' bud.png)
magick bud.png -background none -gravity center -extent "${size}x${size}" +repage \
    -modulate 100,0 -channel RGB +level 52%,100% +channel -resize 240x240 "PNG32:$out/bud-left.png"
magick "$out/bud-left.png" -flop "PNG32:$out/bud-right.png"
magick full.png -trim +repage -modulate 100,0 -channel RGB +level 52%,100% +channel -resize 260x260 "PNG32:$out/case.png"
