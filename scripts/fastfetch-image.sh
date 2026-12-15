#!/usr/bin/env bash
# mev-dots : prépare des images pour « ff » (fastfetch, image au hasard de ~/Pictures/fastfetch).
# Usage : scripts/fastfetch-image.sh IMAGE.png…
# Pour chaque PNG détouré : enlève les marges transparentes, retire le liseré clair laissé par
# un détourage sur fond blanc, réduit à 900 px de haut, puis le range dans ~/Pictures/fastfetch.
# L'original est gardé dans ~/Pictures/fastfetch/originaux (dossier que « ff » ne lit pas).
set -euo pipefail
dest=~/Pictures/fastfetch
mkdir -p "$dest/originaux"
for src in "$@"; do
    name=$(basename "$src")
    [ -e "$dest/originaux/$name" ] || cp "$src" "$dest/originaux/$name"
    # rayon du liseré proportionnel à la taille d'origine (≈ 1 px pour 450 px de haut)
    h=$(magick identify -format %h "$dest/originaux/$name")
    r=$(awk -v h="$h" 'BEGIN { r = h / 450; printf "%.1f", (r < 1.5 ? 1.5 : r) }')
    magick "$dest/originaux/$name" -trim +repage \
        \( +clone -alpha extract -morphology Erode "Disk:$r" -blur 0x0.8 \) \
        -alpha off -compose CopyOpacity -composite -resize 'x900>' "$dest/$name"
    echo "$dest/$name"
done
