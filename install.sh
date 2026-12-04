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
    wofi rofi rofi-emoji nautilus xdg-desktop-portal-gnome kitty fish fastfetch discord python python-pip unzip \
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
# Le paquet AUR crée /usr/bin/staruml vers /opt/staruml (minuscules) alors que l'appli est dans /opt/StarUML
if is_selected "StarUML" && [[ -x /opt/StarUML/staruml ]]; then
    run "Lien ~/.local/bin/staruml" bash -c 'mkdir -p ~/.local/bin && ln -sfn /opt/StarUML/staruml ~/.local/bin/staruml'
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
        && cp -n ./config/hypr/custom/look.json ~/.config/hypr/custom/ \
        && cp -r ./config/hypr/scripts/. ~/.config/hypr/scripts/ \
        && chmod +x ~/.config/hypr/scripts/*.sh \
        && cp ./config/hypr/hyprlock.conf ~/.config/hypr/hyprlock.conf
}
info "Config Hyprland perso"
run "Config Hyprland perso" install_hypr_config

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

# Quickshell (end-4) : barre de gauche sans chat IA ni anime, notifications en haut au centre,
# heure en chiffres sur l'écran de verrouillage
tweak_quickshell() {
    local qs=~/.config/quickshell/ii popup cfg=~/.config/illogical-impulse/config.json
    popup="$qs/modules/ii/notificationPopup/NotificationPopup.qml"
    [[ -f "$popup" ]] || { echo "Quickshell end-4 introuvable"; return 1; }
    # Bug end-4 : le code lit notifications.forceMonitor alors que Config.qml définit notifications.monitor
    sed -i 's/notifications\.forceMonitor\./notifications.monitor./g' \
        "$popup" "$qs/modules/settings/InterfaceConfig.qml" || return 1
    # Popups centrées horizontalement (au lieu d'être collées à droite)
    python - "$popup" <<'PY' || return 1
import sys
p = sys.argv[1]; s = open(p, encoding="utf-8").read()
s = s.replace("            top: true\n            right: true\n            bottom: true\n",
              "            top: true\n            bottom: true\n")
s = s.replace("                right: parent.right\n                rightMargin: 4\n",
              "                horizontalCenter: parent.horizontalCenter\n")
open(p, "w", encoding="utf-8").write(s)
PY
    # ALT + Tab : la vue d'ensemble suit l'espace sélectionné (config/hypr/scripts/alttab.py)
    python3 -I "$REPO_DIR/scripts/quickshell-alttab.py" "$qs" \
        || TODO+=("ALT + Tab : le correctif Quickshell n'a pas pu s'appliquer (python3 scripts/quickshell-alttab.py)")
    # Settings > Quick > Windows : transparence et flou des fenêtres (hypr/custom/look.json)
    python3 -I "$REPO_DIR/scripts/quickshell-look.py" "$qs" \
        || TODO+=("Settings : la section Windows n'a pas pu s'ajouter (python3 scripts/quickshell-look.py)")
    # Barre de gauche (SUPER + A) : onglet Phone, SMS et état du téléphone via KDE Connect
    python3 -I "$REPO_DIR/scripts/quickshell-phone.py" "$qs" \
        || TODO+=("Barre de gauche : l'onglet Phone n'a pas pu s'ajouter (python3 scripts/quickshell-phone.py)")
    python3 -I "$REPO_DIR/scripts/quickshell-earbuds.py" "$qs" \
        || TODO+=("Barre de gauche : l'onglet Écouteurs n'a pas pu s'ajouter (python3 scripts/quickshell-earbuds.py)")
    # Lecteur multimédia : un seul lecteur, Spotify en priorité quand plusieurs jouent
    python3 -I "$REPO_DIR/scripts/quickshell-media.py" "$qs" \
        || TODO+=("Lecteur multimédia : le correctif Quickshell n'a pas pu s'appliquer (python3 scripts/quickshell-media.py)")
    # Notifications plus visibles (bulles opaques avec contour)
    python3 -I "$REPO_DIR/scripts/quickshell-notifications.py" "$qs" \
        || TODO+=("Notifications : le correctif Quickshell n'a pas pu s'appliquer (python3 scripts/quickshell-notifications.py)")
    # Son : le volume suit le canal « Média », un son par notification (canal « Notifications »)
    python3 -I "$REPO_DIR/scripts/quickshell-audio.py" "$qs" \
        || TODO+=("Son séparé : le correctif Quickshell n'a pas pu s'appliquer (python3 scripts/quickshell-audio.py)")
    if [[ -f "$cfg" ]]; then
        python - "$cfg" <<'PY'
import json, sys
p = sys.argv[1]; raw = open(p, encoding="utf-8").read(); c = json.loads(raw)
c.setdefault("policies", {}).update({"ai": 0, "weeb": 0})
c.setdefault("background", {}).setdefault("widgets", {}).setdefault("clock", {})["styleLocked"] = "digital"
# Pas d'horloge sur le bureau : seulement sur l'écran de verrouillage
c["background"]["widgets"]["clock"]["enable"] = True  # sinon plus d'heure non plus sur l'écran de verrouillage
c["background"]["widgets"]["clock"]["showOnlyWhenLocked"] = True
# Barre latérale gauche vide : pas de traducteur non plus (raccourcis retirés dans keybinds.lua)
c.setdefault("sidebar", {}).setdefault("translator", {})["enable"] = False
# Barre de droite : curseurs rapides (volume Média et volume des notifications)
c["sidebar"].setdefault("quickSliders", {}).update(enable=True, showVolume=True)
# Notifications affichées 10 s (au lieu de 7)
c.setdefault("notifications", {})["timeout"] = 10000
# Nombre de notifications non lues sur la cloche de la barre (badge rouge)
c.setdefault("bar", {}).setdefault("indicators", {}).setdefault("notifications", {})["showUnreadCount"] = True
open(p, "w", encoding="utf-8").write(json.dumps(c, indent=2, ensure_ascii=False) + ("\n" if raw.endswith("\n") else ""))
PY
    else
        TODO+=("Quickshell : dans ~/.config/illogical-impulse/config.json, mettre policies.ai et policies.weeb à 0, background.widgets.clock.styleLocked à \"digital\", showOnlyWhenLocked à true et sidebar.translator.enable à false")
    fi
}
info "Réglages Quickshell"
run "Réglages Quickshell (barre gauche, notifications)" tweak_quickshell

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
