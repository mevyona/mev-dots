#!/usr/bin/env bash
# ArchRice : dotfiles end-4 (Hyprland + Quickshell) + config perso + logiciels au choix

set -uo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$REPO_DIR"

info() { printf '\n\e[1;35m==> %s\e[0m\n' "$*"; }
ok()   { printf '\e[32m✔ %s\e[0m\n' "$*"; }
warn() { printf '\e[33m⚠ %s\e[0m\n' "$*"; }

if [[ $EUID -eq 0 ]]; then
    echo "Lance ce script avec ton utilisateur normal, pas en root (sudo sera demandé quand il faut)."
    exit 1
fi

# ---------------------------------------------------------------------------
# 1. Système à jour
# ---------------------------------------------------------------------------
info "Mise à jour du système"
sudo pacman -Syu --noconfirm

# ---------------------------------------------------------------------------
# 2. Helper AUR (paru)
# ---------------------------------------------------------------------------
if ! command -v paru &>/dev/null; then
    info "Installation de paru"
    sudo pacman -S --needed --noconfirm base-devel git
    tmp="$(mktemp -d)"
    git clone https://aur.archlinux.org/paru-bin.git "$tmp/paru-bin"
    (cd "$tmp/paru-bin" && makepkg -si --noconfirm)
    rm -rf "$tmp"
fi

# ---------------------------------------------------------------------------
# 3. Dotfiles end-4 (illogical-impulse : Hyprland + Quickshell)
# ---------------------------------------------------------------------------
info "Installation des dotfiles end-4 (script interactif)"
bash <(curl -fsSL https://ii.clsty.link/get)

# ---------------------------------------------------------------------------
# 4. Paquets de base de la rice
# ---------------------------------------------------------------------------
info "Paquets de base"
sudo pacman -S --needed --noconfirm \
    nvidia-open nvidia-utils \
    wofi rofi rofi-emoji nautilus kitty fish fastfetch discord python python-pip unzip \
    rog-control-center papirus-icon-theme noto-fonts-emoji ttf-jetbrains-mono ttf-jetbrains-mono-nerd

for pkg in code dunst; do
    if pacman -Qq "$pkg" &>/dev/null; then
        sudo pacman -Rns --noconfirm "$pkg"
    fi
done

paru -S --needed --noconfirm visual-studio-code-bin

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
if is_selected "Steam" && ! grep -q '^\[multilib\]' /etc/pacman.conf; then
    info "Activation du dépôt multilib (pour Steam)"
    if grep -q '^#\[multilib\]' /etc/pacman.conf; then
        sudo sed -i '/^#\[multilib\]/{s/^#//;n;s/^#//}' /etc/pacman.conf
    else
        printf '\n[multilib]\nInclude = /etc/pacman.d/mirrorlist\n' | sudo tee -a /etc/pacman.conf >/dev/null
    fi
    sudo pacman -Sy
fi

pacman_pkgs=()
aur_pkgs=()
cmds=()
for entry in "${selected[@]}"; do
    IFS='|' read -r _ source pkgs <<<"$entry"
    case "$source" in
        pacman) read -ra list <<<"$pkgs"; pacman_pkgs+=("${list[@]}") ;;
        aur)    read -ra list <<<"$pkgs"; aur_pkgs+=("${list[@]}") ;;
        cmd)    cmds+=("$pkgs") ;;
    esac
done

if ((${#pacman_pkgs[@]})); then
    info "pacman : ${pacman_pkgs[*]}"
    sudo pacman -S --needed --noconfirm "${pacman_pkgs[@]}"
fi
if ((${#aur_pkgs[@]})); then
    info "AUR : ${aur_pkgs[*]}"
    paru -S --needed --noconfirm "${aur_pkgs[@]}"
fi
for c in "${cmds[@]}"; do
    info "$c"
    bash -c "$c"
done

# Réglages après installation
if is_selected "Rust (rustup)"; then
    rustup default stable
fi
if is_selected "Docker"; then
    sudo systemctl enable --now docker
    sudo usermod -aG docker "$USER"
    ok "Docker activé (reconnecte-toi pour utiliser docker sans sudo)"
fi
if is_selected "PostgreSQL" && [[ ! -d /var/lib/postgres/data/base ]]; then
    sudo -iu postgres initdb -D /var/lib/postgres/data
    sudo systemctl enable --now postgresql
    ok "PostgreSQL initialisé et démarré"
fi
if is_selected "Helium"; then
    xdg-settings set default-web-browser helium.desktop
    ok "Helium défini comme navigateur par défaut"
fi
if is_selected "Google Drive (rclone)"; then
    warn "Google Drive : lance 'rclone config', crée un remote nommé « gdrive » (type « drive »). Il sera monté dans ~/GoogleDrive."
fi

# ---------------------------------------------------------------------------
# 6. Config perso (par-dessus end-4, sans écraser ses fichiers)
# ---------------------------------------------------------------------------
info "Config Hyprland perso"
mkdir -p ~/.config/hypr/custom ~/.config/hypr/scripts
cp ./config/hypr/custom/*.lua ~/.config/hypr/custom/
cp -r ./config/hypr/scripts/. ~/.config/hypr/scripts/
chmod +x ~/.config/hypr/scripts/*.sh
cp ./config/hypr/hyprlock.conf ~/.config/hypr/hyprlock.conf

info "Police Alfa Slab One"
mkdir -p ~/.local/share/fonts
unzip -o -j ./fonts/Alfa_Slab_One.zip AlfaSlabOne-Regular.ttf -d ~/.local/share/fonts
fc-cache -f

info "Config rofi"
rm -rf ~/.config/rofi
mkdir -p ~/.config/rofi
cp -r ./config/rofi/. ~/.config/rofi/

info "Config fish"
rm -rf ~/.config/fish
cp -r ./config/fish ~/.config/

# ---------------------------------------------------------------------------
# 7. Thème SDDM
# ---------------------------------------------------------------------------
info "Thème SDDM astronaut"
sh -c "$(curl -fsSL https://raw.githubusercontent.com/keyitdev/sddm-astronaut-theme/master/setup.sh)"

# ---------------------------------------------------------------------------
# 8. Spotify + Spicetify
# ---------------------------------------------------------------------------
info "Spotify + Spicetify"
paru -S --needed --noconfirm spotify spotify-adblock spicetify-cli

sudo chmod a+wr /opt/spotify
sudo chmod a+wr /opt/spotify/Apps -R

# Spicetify a besoin que Spotify ait été lancé une fois pour créer ses préférences
if [[ ! -f ~/.config/spotify/prefs ]]; then
    warn "Spotify n'a jamais été lancé : ouvre-le une fois, ferme-le, puis lance 'spicetify backup apply'."
else
    spicetify backup apply
    curl -fsSL https://raw.githubusercontent.com/spicetify/spicetify-marketplace/main/resources/install.sh | sh
    spicetify config custom_apps marketplace
    spicetify config inject_css 1 replace_colors 1 disable_sentry 1
    if ! spicetify config extensions | grep -q "marketplace.js"; then
        current_ext=$(spicetify config extensions)
        spicetify config extensions "${current_ext:+$current_ext|}marketplace.js"
    fi
    spicetify apply
fi

echo
ok "Installation terminée ! Redémarre la session Hyprland pour tout appliquer."
