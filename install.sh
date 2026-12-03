#!/usr/bin/env bash
# ArchRice : dotfiles end-4 (Hyprland + Quickshell) + config perso + logiciels au choix
#
# Toute la sortie est journalisée dans ~/.cache/archrice/install-<date>.log.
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

# run "description" commande args... : exécute, et note l'étape si elle échoue
run() {
    local desc="$1"; shift
    "$@"
    local rc=$?
    if ((rc != 0)); then
        err "Échec (code $rc) : $desc"
        FAILED+=("$desc")
    fi
    return "$rc"
}

die() {
    err "$*"
    err "Arrêt de l'installation : cette étape est nécessaire à la suite."
    exit 1
}

summary() {
    local rc=$?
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
    tmp="$(mktemp -d)"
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
# 3. Dotfiles end-4 (illogical-impulse : Hyprland + Quickshell)
# ---------------------------------------------------------------------------
install_end4() {
    local script
    script="$(mktemp)"
    curl -fsSL https://ii.clsty.link/get -o "$script" && bash "$script"
    local rc=$?
    rm -f "$script"
    return "$rc"
}
info "Installation des dotfiles end-4 (script interactif)"
run "Dotfiles end-4" install_end4
cd "$REPO_DIR" || die "Le dépôt $REPO_DIR a disparu pendant l'installation."

# ---------------------------------------------------------------------------
# 4. Paquets de base de la rice
# ---------------------------------------------------------------------------
info "Paquets de base"
run "Paquets de base (pacman)" sudo pacman -S --needed --noconfirm \
    nvidia-open nvidia-utils \
    wofi rofi rofi-emoji nautilus kitty fish fastfetch discord python python-pip unzip \
    rog-control-center papirus-icon-theme noto-fonts-emoji ttf-jetbrains-mono ttf-jetbrains-mono-nerd \
    || die "Les paquets de base n'ont pas pu être installés."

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
    "Termius|aur|termius"
    "Node.js + npm|pacman|nodejs npm"
    "Rust (rustup)|pacman|rustup"
    "Java 21 + Java 25|pacman|jdk21-openjdk jdk-openjdk"
    "PHP + Composer|pacman|php composer"
    "Docker|pacman|docker docker-compose"
    "PostgreSQL|pacman|postgresql"
    "Google Chrome|aur|google-chrome"
    "Helium|aur|helium-browser-bin"
    "Steam|pacman|steam lib32-nvidia-utils"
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
read -rp "Ton choix [t/u/r] : " mode

selected=()
case "${mode,,}" in
    t) selected=("${SOFTWARE[@]}") ;;
    u)
        for entry in "${SOFTWARE[@]}"; do
            read -rp "Installer ${entry%%|*} ? [O/n] " answer
            [[ "${answer,,}" == n* ]] || selected+=("$entry")
        done
        ;;
    *) warn "Aucun logiciel supplémentaire installé." ;;
esac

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
if is_selected "Google Drive (rclone)"; then
    TODO+=("Google Drive : 'rclone config', remote « gdrive » (type « drive »), monté dans ~/GoogleDrive")
fi

# ---------------------------------------------------------------------------
# 6. Config perso (par-dessus end-4, sans écraser ses fichiers)
# ---------------------------------------------------------------------------
install_hypr_config() {
    mkdir -p ~/.config/hypr/custom ~/.config/hypr/scripts \
        && cp ./config/hypr/custom/*.lua ~/.config/hypr/custom/ \
        && cp -r ./config/hypr/scripts/. ~/.config/hypr/scripts/ \
        && chmod +x ~/.config/hypr/scripts/*.sh \
        && cp ./config/hypr/hyprlock.conf ~/.config/hypr/hyprlock.conf
}
info "Config Hyprland perso"
run "Config Hyprland perso" install_hypr_config

info "Police Alfa Slab One"
run "Police Alfa Slab One" bash -c 'mkdir -p ~/.local/share/fonts \
    && unzip -o -j ./fonts/Alfa_Slab_One.zip AlfaSlabOne-Regular.ttf -d ~/.local/share/fonts \
    && fc-cache -f'

info "Config rofi"
run "Config rofi" bash -c 'rm -rf ~/.config/rofi && mkdir -p ~/.config/rofi && cp -r ./config/rofi/. ~/.config/rofi/'

info "Config fish"
run "Config fish" bash -c 'rm -rf ~/.config/fish && cp -r ./config/fish ~/.config/'

if [[ "$(getent passwd "$USER" | cut -d: -f7)" != */fish ]]; then
    info "Shell de connexion : fish"
    run "chsh vers fish" chsh -s /usr/bin/fish
fi

# ---------------------------------------------------------------------------
# 7. Thème SDDM
# ---------------------------------------------------------------------------
install_sddm_theme() {
    local script
    script="$(mktemp)"
    curl -fsSL https://raw.githubusercontent.com/keyitdev/sddm-astronaut-theme/master/setup.sh -o "$script" \
        && sh "$script"
    local rc=$?
    rm -f "$script"
    return "$rc"
}
info "Thème SDDM astronaut"
run "Thème SDDM astronaut" install_sddm_theme
cd "$REPO_DIR" || die "Le dépôt $REPO_DIR a disparu pendant l'installation."

# ---------------------------------------------------------------------------
# 8. Spotify + Spicetify
# ---------------------------------------------------------------------------
setup_spicetify() {
    spicetify backup apply \
        && curl -fsSL https://raw.githubusercontent.com/spicetify/spicetify-marketplace/main/resources/install.sh | sh \
        && spicetify config custom_apps marketplace \
        && spicetify config inject_css 1 replace_colors 1 disable_sentry 1 \
        || return 1
    if ! spicetify config extensions | grep -q "marketplace.js"; then
        local current_ext
        current_ext=$(spicetify config extensions)
        spicetify config extensions "${current_ext:+$current_ext|}marketplace.js" || return 1
    fi
    spicetify apply
}

info "Spotify + Spicetify"
if run "Spotify + spicetify-cli (AUR)" paru -S --needed --noconfirm spotify spicetify-cli; then
    # Spicetify doit pouvoir écrire dans le dossier de Spotify
    run "Droits sur /opt/spotify" sudo chmod a+wr /opt/spotify \
        && run "Droits sur /opt/spotify/Apps" sudo chmod -R a+wr /opt/spotify/Apps

    # Spicetify a besoin que Spotify ait été lancé une fois pour créer ses préférences
    if [[ ! -f ~/.config/spotify/prefs ]]; then
        TODO+=("Spicetify : lance Spotify une fois, ferme-le, puis relance la section 8 (ou 'spicetify backup apply')")
    else
        run "Configuration de Spicetify" setup_spicetify
    fi
fi

echo
ok "Installation terminée ! Redémarre la session Hyprland pour tout appliquer."
