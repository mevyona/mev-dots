# mev-dots : fastfetch avec une image au hasard de ~/Pictures/fastfetch (PNG détourés).
# Hauteur fixe, largeur calculée pour garder les proportions, selon la vraie forme d'une case du terminal.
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
    # rapport hauteur / largeur d'une case (pixels de la fenêtre ÷ colonnes et lignes), ~2.2 par défaut
    set -l ratio 2.2
    set -l win (kitten icat --print-window-size 2>/dev/null | string split x)
    if test (count $win) -eq 2; and test "$COLUMNS" -gt 0; and test "$LINES" -gt 0
        set ratio (math "($win[2] / $LINES) / ($win[1] / $COLUMNS)")
    end
    set -l width 16
    if test (count $size) -eq 2
        set width (math --scale 0 "round($height * $ratio * $size[1] / $size[2])")
    end
    fastfetch --logo $image --logo-type kitty-direct --logo-width $width --logo-height $height $argv
end
