# ArchRice : fastfetch avec une image au hasard de ~/Pictures/fastfetch (PNG détourés).
# Hauteur fixe, largeur calculée pour garder les proportions (une case kitty ≈ 2× plus haute que large).
# Dossier vide ou absent : fastfetch normal (logo Arch).
function ff --wraps fastfetch --description 'fastfetch avec une anime girl au hasard'
    set -l images ~/Pictures/fastfetch/*.{png,webp,jpg,jpeg}
    if test (count $images) -eq 0
        fastfetch $argv
        return
    end
    set -l image (random choice $images)
    set -l height 18
    set -l size (magick identify -format '%w %h' $image[1] 2>/dev/null | string split ' ')
    set -l width 16
    if test (count $size) -eq 2
        set width (math --scale 0 "round($height * 2 * $size[1] / $size[2])")
    end
    fastfetch --logo $image --logo-type kitty-direct --logo-width $width --logo-height $height $argv
end
