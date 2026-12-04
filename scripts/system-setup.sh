#!/usr/bin/env bash
# ArchRice : réglages système (root)
#   1. GPU (selon le matériel détecté) : sur un portable hybride, la carte intégrée affiche tout
#      et la NVIDIA s'endort quand elle ne sert pas ; rien à faire sans NVIDIA
#   2. Démarrage et arrêt animés (Plymouth, logo Arch seul), sans les lignes « OK »
#   3. Écran de connexion SDDM identique à l'écran de verrouillage Quickshell
#   4. Batterie : charge limitée à 80 % (scripts/battery-limit.sh, « off » pour la retirer)
# Usage : sudo ./scripts/system-setup.sh
# Chaque fichier système modifié est d'abord sauvegardé en <fichier>.archrice.bak.
# Le script peut être relancé sans risque. Un redémarrage est nécessaire ensuite.

set -euo pipefail

if [[ $EUID -ne 0 ]]; then
    echo "Lance ce script avec sudo : sudo $0"
    exit 1
fi

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CFG="$REPO_DIR/config"
source "$REPO_DIR/scripts/hardware.sh"

info() { printf '\n\e[1;35m==> %s\e[0m\n' "$*"; }
ok()   { printf '\e[32m✔ %s\e[0m\n' "$*"; }

backup() {
    [[ -f "$1" && ! -f "$1.archrice.bak" ]] && cp -a "$1" "$1.archrice.bak"
    return 0
}

# ---------------------------------------------------------------------------
# 1. GPU
# ---------------------------------------------------------------------------
info "GPU — $(hardware_summary)"
if (( gpu_hybrid )); then
    # Pilotes de la carte intégrée + prime-run, gestion d'énergie automatique de la NVIDIA
    pkgs=(nvidia-prime)
    (( gpu_intel )) && pkgs+=(vulkan-intel intel-media-driver)
    (( gpu_amd )) && pkgs+=(vulkan-radeon)
    pacman -S --needed --noconfirm "${pkgs[@]}"
    install -Dm644 "$CFG/system/nvidia-pm.conf" /etc/modprobe.d/nvidia-pm.conf
    install -Dm644 "$CFG/system/80-nvidia-pm.rules" /etc/udev/rules.d/80-nvidia-pm.rules
    # nvidia-persistenced garderait la NVIDIA réveillée
    systemctl disable --now nvidia-persistenced.service 2>/dev/null || true
    # MUX des portables ASUS : 0 = NVIDIA seule, 1 = hybride. Pris en compte au prochain démarrage.
    if command -v asusctl >/dev/null; then
        asusctl armoury set gpu_mux_mode 1 && ok "MUX réglé sur hybride (actif après redémarrage)" \
            || echo "MUX non réglable sur ce PC"
    fi
    ok "GPU hybride configuré"
else
    ok "Pas de GPU hybride : rien à régler"
fi

# ---------------------------------------------------------------------------
# 2. Plymouth : logo Arch animé au démarrage et à l'arrêt
# ---------------------------------------------------------------------------
info "Plymouth (thème ArchRice)"
pacman -S --needed --noconfirm plymouth

install -d /usr/share/plymouth/themes/archrice
install -m644 "$CFG/plymouth/archrice/"{archrice.plymouth,archrice.script,logo.png,splash.bmp} \
    /usr/share/plymouth/themes/archrice/
plymouth-set-default-theme archrice

# Hook plymouth juste après udev (ou systemd, l'initramfs par défaut des installations récentes)
backup /etc/mkinitcpio.conf
if ! grep -Eq '^HOOKS=\(.*\bplymouth\b' /etc/mkinitcpio.conf; then
    if grep -Eq '^HOOKS=\(.*\budev\b' /etc/mkinitcpio.conf; then
        sed -i -E '/^HOOKS=\(/ s/\budev\b/udev plymouth/' /etc/mkinitcpio.conf
    else
        sed -i -E '/^HOOKS=\(/ s/\bsystemd\b/systemd plymouth/' /etc/mkinitcpio.conf
    fi
fi
grep -Eq '^HOOKS=\(.*\bplymouth\b' /etc/mkinitcpio.conf || { echo "Hook plymouth non ajouté"; exit 1; }

# Démarrage silencieux : plus de lignes « OK », seulement l'animation.
# Les paramètres du noyau sont à un endroit différent selon le chargeur de démarrage.
params=(quiet splash loglevel=3 rd.udev.log_level=3 systemd.show_status=auto rd.systemd.show_status=auto vt.global_cursor_default=0)
add_params() {  # ajoute les paramètres manquants à une ligne de commande, l'affiche
    local line="$1" p
    for p in "${params[@]}"; do
        [[ " $line " == *" $p "* ]] || line+=" $p"
    done
    printf '%s' "${line# }"
}
grub_update=0
if [[ -f /etc/kernel/cmdline ]]; then
    # Image noyau unifiée (UKI, systemd-boot) : reconstruite par mkinitcpio plus bas
    backup /etc/kernel/cmdline
    printf '%s\n' "$(add_params "$(tr -d '\n' < /etc/kernel/cmdline)")" > /etc/kernel/cmdline
    ok "Paramètres ajoutés à /etc/kernel/cmdline"
elif [[ -f /etc/default/grub ]]; then
    backup /etc/default/grub
    current=$(sed -n -E 's/^GRUB_CMDLINE_LINUX_DEFAULT="(.*)"/\1/p' /etc/default/grub)
    new=$(add_params "$current")
    if grep -q '^GRUB_CMDLINE_LINUX_DEFAULT=' /etc/default/grub; then
        sed -i -E "s|^GRUB_CMDLINE_LINUX_DEFAULT=.*|GRUB_CMDLINE_LINUX_DEFAULT=\"$new\"|" /etc/default/grub
    else
        echo "GRUB_CMDLINE_LINUX_DEFAULT=\"$new\"" >> /etc/default/grub
    fi
    grub_update=1
    ok "Paramètres ajoutés à /etc/default/grub"
elif compgen -G "/boot/loader/entries/*.conf" >/dev/null || compgen -G "/efi/loader/entries/*.conf" >/dev/null; then
    # systemd-boot classique : une ligne « options » par entrée
    for entry in /boot/loader/entries/*.conf /efi/loader/entries/*.conf; do
        [[ -f "$entry" ]] || continue
        backup "$entry"
        opts=$(sed -n -E 's/^options[[:space:]]+//p' "$entry" | head -1)
        sed -i -E "s|^options[[:space:]].*|options $(add_params "$opts")|" "$entry"
    done
    ok "Paramètres ajoutés aux entrées systemd-boot"
else
    echo "⚠ Chargeur de démarrage non reconnu : ajoute toi-même « ${params[*]} » aux paramètres du noyau"
fi

# Image affichée avant Plymouth dans une image noyau unifiée : le même logo, sans le texte
# « arch linux » (seulement si le preset en définit une)
for preset in /etc/mkinitcpio.d/*.preset; do
    grep -q -- '--splash' "$preset" || continue
    backup "$preset"
    sed -i -E 's|--splash [^"]+|--splash /usr/share/plymouth/themes/archrice/splash.bmp|' "$preset"
done

# ---------------------------------------------------------------------------
# 3. Écran de connexion SDDM (thème archrice)
# ---------------------------------------------------------------------------
info "Thème SDDM archrice"
if [[ -n "${SUDO_USER:-}" && "$SUDO_USER" != root ]]; then
    # Non bloquant : un échec ici ne doit pas empêcher la reconstruction de l'UKI
    "$REPO_DIR/scripts/sddm-theme.sh" "$SUDO_USER" || echo "⚠ Thème SDDM non installé (relance scripts/sddm-theme.sh)"
else
    echo "Utilisateur inconnu (lance ce script avec sudo depuis ta session) : thème SDDM ignoré"
fi

info "Batterie : charge limitée à 80 %"
"$REPO_DIR/scripts/battery-limit.sh" || echo "⚠ Limite de charge non disponible sur ce PC"

info "Reconstruction de l'image de démarrage"
mkinitcpio -P
if (( grub_update )); then
    grub-mkconfig -o /boot/grub/grub.cfg
fi

echo
ok "Terminé. Redémarre pour appliquer les réglages GPU, l'animation et le nouvel écran de connexion."
echo "Fichiers d'origine sauvegardés en *.archrice.bak (mkinitcpio.conf, paramètres du noyau, presets, sddm.conf)."
