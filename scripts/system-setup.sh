#!/usr/bin/env bash
# ArchRice : réglages système (root)
#   1. GPU hybride : l'Intel affiche tout, la RTX s'endort quand elle ne sert pas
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

info() { printf '\n\e[1;35m==> %s\e[0m\n' "$*"; }
ok()   { printf '\e[32m✔ %s\e[0m\n' "$*"; }

backup() {
    [[ -f "$1" && ! -f "$1.archrice.bak" ]] && cp -a "$1" "$1.archrice.bak"
    return 0
}

# ---------------------------------------------------------------------------
# 1. GPU hybride
# ---------------------------------------------------------------------------
info "GPU hybride (Intel + RTX en veille)"
pacman -S --needed --noconfirm vulkan-intel intel-media-driver nvidia-prime

install -Dm644 "$CFG/system/nvidia-pm.conf" /etc/modprobe.d/nvidia-pm.conf
install -Dm644 "$CFG/system/80-nvidia-pm.rules" /etc/udev/rules.d/80-nvidia-pm.rules
# nvidia-persistenced garderait la RTX réveillée
systemctl disable --now nvidia-persistenced.service 2>/dev/null || true

# MUX : 0 = NVIDIA seule, 1 = hybride. Pris en compte au prochain démarrage.
if command -v asusctl >/dev/null; then
    asusctl armoury set gpu_mux_mode 1
    ok "MUX réglé sur hybride (actif après redémarrage)"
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

# Hook plymouth juste après udev dans l'initramfs
backup /etc/mkinitcpio.conf
if ! grep -Eq '^HOOKS=\(.*\bplymouth\b' /etc/mkinitcpio.conf; then
    sed -i -E '/^HOOKS=\(/ s/\budev\b/udev plymouth/' /etc/mkinitcpio.conf
fi
grep -Eq '^HOOKS=\(.*\bplymouth\b' /etc/mkinitcpio.conf || { echo "Hook plymouth non ajouté"; exit 1; }

# Démarrage silencieux : plus de lignes « OK », seulement l'animation
backup /etc/kernel/cmdline
params=(quiet splash loglevel=3 rd.udev.log_level=3 systemd.show_status=auto rd.systemd.show_status=auto vt.global_cursor_default=0)
cmdline="$(tr -d '\n' < /etc/kernel/cmdline)"
for p in "${params[@]}"; do
    [[ " $cmdline " == *" $p "* ]] || cmdline+=" $p"
done
printf '%s\n' "$cmdline" > /etc/kernel/cmdline

# Image affichée par systemd-boot avant Plymouth : le même logo, sans le texte « arch linux »
backup /etc/mkinitcpio.d/linux.preset
sed -i -E 's|--splash [^"]+|--splash /usr/share/plymouth/themes/archrice/splash.bmp|' /etc/mkinitcpio.d/linux.preset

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

info "Reconstruction de l'image de démarrage (UKI)"
mkinitcpio -P

echo
ok "Terminé. Redémarre pour appliquer le GPU hybride, l'animation et le nouvel écran de connexion."
echo "Fichiers d'origine sauvegardés en *.archrice.bak (mkinitcpio.conf, kernel/cmdline, linux.preset, sddm.conf)."
