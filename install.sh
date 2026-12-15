#!/usr/bin/env bash
# ArchRice : Hyprland + Quickshell + config perso + logiciels au choix.
# Autonome : la config de base vient d'end-4/dots-hyprland (GPL-3.0, voir LICENSES/), mais elle
# est figée dans ce dépôt telle qu'elle tourne ; rien n'est téléchargé chez end-4.
#
# Toute la sortie est journalisée dans ~/.cache/archrice/install-<date>.log.
# Reprenable : si l'installation est coupée (redémarrage, Ctrl+C, coupure…), elle reprend là où
# elle en était au prochain lancement, et le terminal propose de la relancer à l'ouverture de
# session. « ./install.sh --restart » repart de zéro. À la fin, les fichiers temporaires sont
# supprimés.
# Les étapes critiques (mise à jour, paru, paquets de base) arrêtent le script ;
# les autres sont notées et récapitulées à la fin.

set -uo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$REPO_DIR"

info() { printf '\n\e[1;35m==> %s\e[0m\n' "$*"; }
ok()   { printf '\e[32m✔ %s\e[0m\n' "$*"; }
warn() { printf '\e[33m⚠ %s\e[0m\n' "$*"; }
err()  { printf '\e[1;31m✖ %s\e[0m\n' "$*"; }

if [[ $EUID -eq 0 ]]; then
    echo "Lance ce script avec ton utilisateur normal, pas en root (sudo sera demandé quand il faut)."
    exit 1
fi

# ---------------------------------------------------------------------------
# Journal, suivi des échecs et résumé final
# ---------------------------------------------------------------------------
LOG_DIR="$HOME/.cache/archrice"
mkdir -p "$LOG_DIR"
LOG="$LOG_DIR/install-$(date +%Y%m%d-%H%M%S).log"
exec > >(tee -a "$LOG") 2>&1
echo "Journal : $LOG"

FAILED=()   # étapes en échec
TODO=()     # actions manuelles restantes
TMPS=()     # dossiers temporaires, supprimés à la sortie
FINISHED=0  # mis à 1 à la toute fin du script

# Reprise : étapes réussies notées dans DONE ; RESUME existe tant que l'installation n'est pas
# allée jusqu'au bout (le terminal propose alors de la reprendre, voir fish/conf.d)
STATE_DIR="$HOME/.local/state/archrice"
DONE="$STATE_DIR/install-done"
RESUME="$STATE_DIR/install-resume"
CHOICES="$STATE_DIR/install-software"
mkdir -p "$STATE_DIR"
if [[ "${1:-}" == "--restart" ]]; then
    rm -f "$DONE" "$RESUME" "$CHOICES"
fi
if [[ -f "$RESUME" ]]; then
    info "Reprise de l'installation interrompue ($(wc -l < "$DONE" 2>/dev/null || echo 0) étape(s) déjà faites)"
else
    rm -f "$DONE" "$CHOICES"
fi
echo "$REPO_DIR" > "$RESUME"
touch "$DONE"
export ARCHRICE_INSTALLING=1   # pas de proposition de reprise dans les shells lancés par le script
# Shell bash (TTY, avant que fish soit le shell par défaut) : proposer la reprise à la connexion
if ! grep -q 'archrice/install-resume' ~/.bashrc 2>/dev/null; then
    cat >> ~/.bashrc <<'BASHRC'
# ArchRice : installation interrompue -> proposer de la reprendre
if [[ $- == *i* && -f ~/.local/state/archrice/install-resume && -z "${ARCHRICE_INSTALLING:-}" ]]; then
    read -rp "L'installation ArchRice a été interrompue. La reprendre ? [O/n] " _ar
    [[ "${_ar,,}" == n* ]] || bash "$(cat ~/.local/state/archrice/install-resume)/install.sh"
fi
BASHRC
fi

# Dossier temporaire supprimé automatiquement à la sortie du script
tmpdir() {
    local d
    d="$(mktemp -d -t archrice.XXXXXX)" && TMPS+=("$d") && echo "$d"
}

# run "description" commande args... : exécute (sauf si déjà fait lors d'un lancement
# précédent), note l'étape réussie, ou la note en échec
run() {
    local desc="$1"; shift
    if grep -qxF "$desc" "$DONE"; then
        ok "Déjà fait : $desc"
        return 0
    fi
    "$@"
    local rc=$?
    if ((rc != 0)); then
        err "Échec (code $rc) : $desc"
        FAILED+=("$desc")
    else
        echo "$desc" >> "$DONE"
    fi
    return "$rc"
}

# Fin normale : plus de reprise à proposer, fichiers inutiles supprimés
cleanup_end() {
    rm -f "$RESUME" "$CHOICES"
    # étapes réussies gardées seulement s'il reste des échecs (relancer ne refait que ceux-là)
    ((${#FAILED[@]})) || rm -f "$DONE"
    rm -rf ~/.cache/paru/clone           # sources compilées des paquets AUR
    rm -rf ~/.cache/dots-hyprland        # ancien installateur end-4 (plus utilisé)
    rm -rf /tmp/archrice.* 2>/dev/null   # temporaires d'un lancement interrompu
    # anciens journaux : seul celui de cette installation est gardé
    find "$LOG_DIR" -name 'install-*.log' ! -path "$LOG" -delete 2>/dev/null
}

die() {
    err "$*"
    err "Arrêt de l'installation : cette étape est nécessaire à la suite."
    exit 1
}

summary() {
    local rc=$?
    ((${#TMPS[@]})) && rm -rf "${TMPS[@]}"
    if ((FINISHED)); then
        cleanup_end
    else
        warn "Installation pas terminée : elle reprendra là où elle en est au prochain lancement."
    fi
    echo
    info "Résumé"
    if ((${#FAILED[@]})); then
        err "${#FAILED[@]} étape(s) en échec :"
        printf '   - %s\n' "${FAILED[@]}"
    elif ((rc == 0)); then
        ok "Toutes les étapes ont réussi."
    fi
    if ((${#TODO[@]})); then
        warn "À faire à la main :"
        printf '   - %s\n' "${TODO[@]}"
    fi
    echo "Journal complet : $LOG"
    ((${#FAILED[@]})) && exit 1
    exit "$rc"
}
trap summary EXIT
trap 'echo; err "Interrompu."; exit 130' INT

# ---------------------------------------------------------------------------
# 1. Système à jour
# ---------------------------------------------------------------------------
info "Mise à jour du système"
run "Mise à jour du système (pacman -Syu)" sudo pacman -Syu --noconfirm \
    || die "La mise à jour du système a échoué."

# ---------------------------------------------------------------------------
# 2. Helper AUR (paru)
# ---------------------------------------------------------------------------
install_paru() {
    local tmp
    tmp="$(tmpdir)"
    sudo pacman -S --needed --noconfirm base-devel git \
        && git clone https://aur.archlinux.org/paru-bin.git "$tmp/paru-bin" \
        && (cd "$tmp/paru-bin" && makepkg -si --noconfirm)
    local rc=$?
    rm -rf "$tmp"
    return "$rc"
}
if ! command -v paru &>/dev/null; then
    info "Installation de paru"
    run "Installation de paru" install_paru || die "paru est nécessaire pour les paquets AUR."
fi

# ---------------------------------------------------------------------------
# 3. Base Hyprland + Quickshell : paquets « illogical-impulse » figés dans packages/
# (listes de dépendances d'end-4 ; Quickshell compilé à un commit précis), réglages système
# ---------------------------------------------------------------------------
install_meta() {
    local tmp
    tmp="$(tmpdir)"
    cp -r "$1" "$tmp/" || return 1
    (
        cd "$tmp/$(basename "$1")" || exit 1
        # shellcheck disable=SC1091
        source ./PKGBUILD
        if (( ${#depends[@]} )); then
            paru -S --needed --noconfirm --asdeps "${depends[@]}" || exit 1
        fi
        makepkg -Afsi --noconfirm --needed
    )
    local rc=$?
    rm -rf "$tmp"
    return "$rc"
}
info "Base Hyprland + Quickshell"
for pkg in ./packages/illogical-impulse-*; do
    run "Paquet $(basename "$pkg")" install_meta "$pkg"
done

base_setup() {
    getent group i2c >/dev/null || sudo groupadd i2c
    sudo usermod -aG video,i2c,input "$USER" \
        && echo i2c-dev | sudo tee /etc/modules-load.d/i2c-dev.conf >/dev/null \
        && systemctl --user enable --now ydotool \
        && sudo systemctl enable --now bluetooth
}
run "Groupes, i2c, ydotool, Bluetooth" base_setup

# Python de Quickshell (couleurs, etc.) : ~/.local/state/quickshell/.venv (voir hypr/hyprland/env.lua)
python_venv() {
    local venv=~/.local/state/quickshell/.venv
    mkdir -p "$venv" \
        && UV_NO_MODIFY_PATH=1 uv venv --prompt .venv "$venv" -p 3.12 \
        && VIRTUAL_ENV="$venv" uv pip install -r ./packages/python/requirements.txt
}
run "Environnement Python de Quickshell" python_venv

# ---------------------------------------------------------------------------
# 4. Paquets de base de la rice
# ---------------------------------------------------------------------------
info "Paquets de base"
run "Paquets de base (pacman)" sudo pacman -S --needed --noconfirm \
    rsync wofi rofi rofi-emoji nautilus xdg-desktop-portal-gnome kitty fish fastfetch discord python python-pip unzip \
    papirus-icon-theme noto-fonts-emoji ttf-jetbrains-mono ttf-jetbrains-mono-nerd power-profiles-daemon \
    || die "Les paquets de base n'ont pas pu être installés."

# Pilotes et outils selon le matériel détecté (scripts/hardware.sh)
source "$REPO_DIR/scripts/hardware.sh"
info "Matériel : $(hardware_summary)"
hw_pkgs=()
lib32_gpu=()   # pour Steam (jeux 32 bits)
(( gpu_intel )) && { hw_pkgs+=(vulkan-intel intel-media-driver); lib32_gpu+=(lib32-vulkan-intel); }
(( gpu_amd )) && { hw_pkgs+=(vulkan-radeon); lib32_gpu+=(lib32-vulkan-radeon); }
# nvidia-open : cartes GTX 16xx / RTX et plus récentes (les plus anciennes demandent un autre pilote)
(( gpu_nvidia )) && { hw_pkgs+=(nvidia-open nvidia-utils); lib32_gpu+=(lib32-nvidia-utils); }
(( gpu_hybrid )) && hw_pkgs+=(nvidia-prime)
(( is_asus )) && hw_pkgs+=(asusctl rog-control-center)
if (( ${#hw_pkgs[@]} )); then
    run "Pilotes et outils du matériel (${hw_pkgs[*]})" sudo pacman -S --needed --noconfirm "${hw_pkgs[@]}"
fi

for pkg in code dunst; do
    if pacman -Qq "$pkg" &>/dev/null; then
        run "Suppression de $pkg" sudo pacman -Rns --noconfirm "$pkg"
    fi
done

run "Visual Studio Code (AUR)" paru -S --needed --noconfirm visual-studio-code-bin

# ---------------------------------------------------------------------------
# 5. Logiciels au choix
#    Format : "Nom|source|paquets"   (source = pacman, aur, ou cmd pour une commande)
# ---------------------------------------------------------------------------
SOFTWARE=(
    "IntelliJ IDEA Ultimate|aur|intellij-idea-ultimate-edition"
    "StarUML|aur|staruml"
    "Equibop (Discord + Equicord)|aur|equibop-bin"
    "KDE Connect (SMS et téléphone dans SUPER + A)|pacman|kdeconnect"
    "Termius|aur|termius"
    "Node.js + npm|pacman|nodejs npm"
    "Rust (rustup)|pacman|rustup"
    "Java 21 + Java 25|pacman|jdk21-openjdk jdk-openjdk"
    "PHP + Composer|pacman|php composer"
    "Docker|pacman|docker docker-compose"
    "PostgreSQL|pacman|postgresql"
    "Google Chrome|aur|google-chrome"
    "Helium|aur|helium-browser-bin"
    "Steam|pacman|steam ${lib32_gpu[*]}"
    "OBS Studio|pacman|obs-studio"
    "VLC|pacman|vlc vlc-plugins-all"
    "Proton Authenticator|aur|proton-authenticator-bin"
    "Google Drive (rclone)|pacman|rclone fuse3"
    "Claude Code|cmd|curl -fsSL https://claude.ai/install.sh | bash"
    "rtk|cmd|curl -fsSL https://raw.githubusercontent.com/rtk-ai/rtk/refs/heads/master/install.sh | sh"
)

info "Logiciels supplémentaires (${#SOFTWARE[@]} disponibles)"
for entry in "${SOFTWARE[@]}"; do
    printf '  • %s\n' "${entry%%|*}"
done
echo
echo "  [t] Tout installer"
echo "  [u] Choisir un par un"
echo "  [r] Rien installer"
selected=()
if [[ -f "$CHOICES" ]]; then
    # reprise : mêmes choix que lors du lancement interrompu
    mapfile -t selected < "$CHOICES"
    ok "Choix repris : ${#selected[@]} logiciel(s)"
    mode=reprise
else
    read -rp "Ton choix [t/u/r] : " mode
fi

case "${mode,,}" in
    reprise) ;;
    t) selected=("${SOFTWARE[@]}") ;;
    u)
        for entry in "${SOFTWARE[@]}"; do
            read -rp "Installer ${entry%%|*} ? [O/n] " answer
            [[ "${answer,,}" == n* ]] || selected+=("$entry")
        done
        ;;
    *) warn "Aucun logiciel supplémentaire installé." ;;
esac
# choix gardés pour une éventuelle reprise (pas de nouvelle question)
printf '%s\n' "${selected[@]}" > "$CHOICES"

is_selected() {
    local name
    for entry in "${selected[@]}"; do
        name="${entry%%|*}"
        [[ "$name" == "$1" ]] && return 0
    done
    return 1
}

# Steam a besoin du dépôt multilib
enable_multilib() {
    if grep -q '^#\[multilib\]' /etc/pacman.conf; then
        sudo sed -i '/^#\[multilib\]/{s/^#//;n;s/^#//}' /etc/pacman.conf
    else
        printf '\n[multilib]\nInclude = /etc/pacman.d/mirrorlist\n' | sudo tee -a /etc/pacman.conf >/dev/null
    fi && sudo pacman -Sy
}
if is_selected "Steam" && ! grep -q '^\[multilib\]' /etc/pacman.conf; then
    info "Activation du dépôt multilib (pour Steam)"
    run "Activation de multilib" enable_multilib
fi

pacman_pkgs=()
aur_pkgs=()
cmds=()
for entry in "${selected[@]}"; do
    IFS='|' read -r _ source pkgs <<<"$entry"
    case "$source" in
        pacman) read -ra list <<<"$pkgs"; pacman_pkgs+=("${list[@]}") ;;
        aur)    read -ra list <<<"$pkgs"; aur_pkgs+=("${list[@]}") ;;
        cmd)    cmds+=("${entry%%|*}|$pkgs") ;;
    esac
done

if ((${#pacman_pkgs[@]})); then
    info "pacman : ${pacman_pkgs[*]}"
    run "Logiciels pacman (${pacman_pkgs[*]})" sudo pacman -S --needed --noconfirm "${pacman_pkgs[@]}"
fi
# Un paquet AUR à la fois : un échec n'empêche pas les autres
for pkg in "${aur_pkgs[@]}"; do
    info "AUR : $pkg"
    run "AUR : $pkg" paru -S --needed --noconfirm "$pkg"
done
for c in "${cmds[@]}"; do
    info "${c%%|*}"
    run "${c%%|*}" bash -c "${c#*|}"
done

# Réglages après installation
if is_selected "Rust (rustup)"; then
    run "rustup default stable" rustup default stable
fi
if is_selected "Docker"; then
    run "Activation de docker" sudo systemctl enable --now docker \
        && run "Ajout au groupe docker" sudo usermod -aG docker "$USER" \
        && ok "Docker activé (reconnecte-toi pour utiliser docker sans sudo)"
fi
if is_selected "PostgreSQL" && ! sudo test -d /var/lib/postgres/data/base; then
    run "Initialisation de PostgreSQL" sudo -iu postgres initdb -D /var/lib/postgres/data \
        && run "Activation de postgresql" sudo systemctl enable --now postgresql \
        && ok "PostgreSQL initialisé et démarré"
fi
if is_selected "Helium"; then
    run "Helium navigateur par défaut" xdg-settings set default-web-browser helium.desktop \
        && ok "Helium défini comme navigateur par défaut"
fi
# Le paquet AUR crée /usr/bin/staruml vers /opt/staruml (minuscules) alors que l'appli est dans /opt/StarUML
if is_selected "StarUML" && [[ -x /opt/StarUML/staruml ]]; then
    run "Lien ~/.local/bin/staruml" bash -c 'mkdir -p ~/.local/bin && ln -sfn /opt/StarUML/staruml ~/.local/bin/staruml'
fi
if is_selected "Google Drive (rclone)"; then
    TODO+=("Google Drive : 'rclone config', remote « gdrive » (type « drive »), monté dans ~/GoogleDrive")
fi

# ---------------------------------------------------------------------------
# 6. Config : copie exacte du dépôt (Hyprland, Quickshell et le reste)
# ---------------------------------------------------------------------------
install_config() {
    local d f
    # Dossiers gérés en entier (les fichiers en trop sont retirés, comme le faisait end-4)
    for d in quickshell/ii hypr/hyprland hypr/hyprlock fontconfig foot fuzzel kde-material-you-colors \
             kitty Kvantum matugen mpv wlogout xkb zshrc.d; do
        mkdir -p ~/.config/"$d" && rsync -a --delete ./config/"$d"/ ~/.config/"$d"/ || return 1
    done
    for f in chrome-flags.conf code-flags.conf darklyrc dolphinrc kdeglobals konsolerc starship.toml \
             thorium-flags.conf; do
        cp ./config/"$f" ~/.config/"$f" || return 1
    done
    # Ancienne config Hyprland (.conf) écartée : c'est hyprland.lua qui est chargé
    [[ -f ~/.config/hypr/hyprland.conf ]] && mv ~/.config/hypr/hyprland.conf ~/.config/hypr/hyprland.conf.old
    mkdir -p ~/.config/hypr/custom ~/.config/hypr/scripts ~/.config/illogical-impulse \
        && cp ./config/hypr/{hyprland.lua,hypridle.conf,hyprlock.conf} ~/.config/hypr/ \
        && cp -r ./config/hypr/custom/. ~/.config/hypr/custom/ \
        && cp -r ./config/hypr/scripts/. ~/.config/hypr/scripts/ \
        && chmod +x ~/.config/hypr/scripts/*.sh \
        && cp ./config/illogical-impulse/config.json ~/.config/illogical-impulse/ \
        && mkdir -p ~/.local/share/icons ~/.local/share/konsole \
        && cp ./local/share/icons/illogical-impulse.svg ~/.local/share/icons/ \
        && cp -r ./local/share/konsole/. ~/.local/share/konsole/ \
        && mkdir -p ~/.local/share/fonts/illogical-impulse-google-sans-flex \
        && cp ./fonts/google-sans-flex/* ~/.local/share/fonts/illogical-impulse-google-sans-flex/ \
        && fc-cache -f >/dev/null
}
info "Config (Hyprland, Quickshell, terminal, thèmes…)"
run "Config" install_config

# Dossiers ouverts avec Nautilus (« Ouvrir le dossier » des navigateurs passe par xdg-open ;
# sans ça, kitty-open.desktop de kitty les prenait)
xdg-mime default org.gnome.Nautilus.desktop inode/directory

# Son normal et son des notifications séparés (canaux « Média » et « Notifications »)
info "Config WirePlumber"
run "Config WirePlumber" bash -c 'mkdir -p ~/.config/wireplumber/wireplumber.conf.d \
    && cp ./config/wireplumber/wireplumber.conf.d/*.conf ~/.config/wireplumber/wireplumber.conf.d/'

# Images du Drive gardées en local : ~/Pictures <-> gdrive:Images toutes les 2 minutes
info "Synchro des images (Drive)"
run "Synchro des images (Drive)" bash -c 'mkdir -p ~/.config/systemd/user \
    && cp ./config/systemd/user/archrice-pictures-sync.* ~/.config/systemd/user/ \
    && systemctl --user daemon-reload \
    && systemctl --user enable --now archrice-pictures-sync.timer'

# KDE Connect toujours actif, dès l'ouverture de session (relancé s'il s'arrête)
info "KDE Connect en arrière-plan"
run "KDE Connect en arrière-plan" bash -c 'mkdir -p ~/.config/systemd/user \
    && cp ./config/systemd/user/archrice-kdeconnect.service ~/.config/systemd/user/ \
    && systemctl --user daemon-reload \
    && systemctl --user enable archrice-kdeconnect.service'
# Commandes du PC lançables depuis le téléphone (verrouiller, veille, musique, son)
python3 -I ~/.config/hypr/scripts/phone.py setup-commands >/dev/null || true

# Appli « Messages (RCS) » : Google Messages pour le Web dans sa propre fenêtre
mkdir -p ~/.local/share/applications && cp ./config/applications/*.desktop ~/.local/share/applications/

info "Police Alfa Slab One"
run "Police Alfa Slab One" bash -c 'mkdir -p ~/.local/share/fonts \
    && unzip -o -j ./fonts/Alfa_Slab_One.zip AlfaSlabOne-Regular.ttf -d ~/.local/share/fonts \
    && fc-cache -f'

info "Config rofi"
run "Config rofi" bash -c 'rm -rf ~/.config/rofi && mkdir -p ~/.config/rofi && cp -r ./config/rofi/. ~/.config/rofi/'

info "Config fish"
run "Config fish" bash -c 'rm -rf ~/.config/fish && cp -r ./config/fish ~/.config/'

# Sons ArchRice (branchement / débranchement du chargeur)
mkdir -p ~/.local/share/sounds/archrice && cp ./config/sounds/*.oga ~/.local/share/sounds/archrice/

# Portails : « Ouvrir un fichier » avec le sélecteur de Nautilus
mkdir -p ~/.config/xdg-desktop-portal && cp ./config/xdg-desktop-portal/hyprland-portals.conf ~/.config/xdg-desktop-portal/

# fastfetch ; « ff » (fonction fish) affiche une image au hasard de ~/Pictures/fastfetch
mkdir -p ~/.config/fastfetch ~/Pictures/fastfetch && cp ./config/fastfetch/config.jsonc ~/.config/fastfetch/
cp -n ./config/fastfetch/images/* ~/Pictures/fastfetch/   # nouvelles images : scripts/fastfetch-image.sh

if [[ "$(getent passwd "$USER" | cut -d: -f7)" != */fish ]]; then
    info "Shell de connexion : fish"
    run "chsh vers fish" chsh -s /usr/bin/fish
fi

# Fond d'écran (bureau + écran de verrouillage) : image gardée sur Google Drive, pas dans le dépôt
WALLPAPER="$HOME/Pictures/wallpaper.jpg"
WALLPAPER_DRIVE="gdrive:Images/jenna-ortega-amoled-7680x4320-13165.jpg"
set_wallpaper() {
    if [[ ! -f "$WALLPAPER" ]] && rclone listremotes 2>/dev/null | grep -qx 'gdrive:'; then
        mkdir -p "$(dirname "$WALLPAPER")"
        rclone copyto "$WALLPAPER_DRIVE" "$WALLPAPER" || return 1
    fi
    if [[ ! -f "$WALLPAPER" ]]; then
        TODO+=("Fond d'écran : rclone copyto '$WALLPAPER_DRIVE' $WALLPAPER puis ~/.config/quickshell/ii/scripts/colors/switchwall.sh --image $WALLPAPER")
        return 0
    fi
    ~/.config/quickshell/ii/scripts/colors/switchwall.sh --image "$WALLPAPER"
}
info "Fond d'écran"
run "Fond d'écran" set_wallpaper

# ---------------------------------------------------------------------------
# 7. Système : GPU hybride, démarrage animé (Plymouth) et écran de connexion SDDM
#    (le thème SDDM archrice reprend l'écran de verrouillage Quickshell)
# ---------------------------------------------------------------------------
info "Réglages système : GPU hybride, Plymouth, thème SDDM archrice"
run "Réglages système (scripts/system-setup.sh)" sudo "$REPO_DIR/scripts/system-setup.sh"
cd "$REPO_DIR" || die "Le dépôt $REPO_DIR a disparu pendant l'installation."

# ---------------------------------------------------------------------------
# 8. Spotify
# ---------------------------------------------------------------------------
info "Spotify"
run "Spotify (AUR)" paru -S --needed --noconfirm spotify

echo
ok "Installation terminée ! Redémarre la session Hyprland pour tout appliquer."

FINISHED=1   # tout le script est passé : summary nettoie et retire la reprise
