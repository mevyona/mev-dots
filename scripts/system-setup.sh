#!/usr/bin/env bash
# mev-dots : réglages système (root)
#   1. GPU (selon le matériel détecté) : sur un portable hybride, la carte intégrée affiche tout
#      et la NVIDIA s'endort quand elle ne sert pas ; rien à faire sans NVIDIA
#   2. Démarrage : logo Arch et barre de chargement ; arrêt animé (Lagtrain) ; sans les lignes « OK »,
#      en haute résolution dès le chargeur
#   3. Écran de connexion SDDM identique à l'écran de verrouillage Quickshell
#   4. Batterie : charge limitée à 80 % (scripts/battery-limit.sh, « off » pour la retirer)
#   5. Extinction : 10 s maximum pour fermer les programmes (au lieu de 90 s)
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
# 2. Plymouth : logo Arch et barre blanche qui suit le démarrage (thème archrice)
# ---------------------------------------------------------------------------
info "Plymouth (thème archrice : logo et barre de démarrage)"
pacman -S --needed --noconfirm plymouth
install -d /usr/share/plymouth/themes/archrice
rm -f /usr/share/plymouth/themes/archrice/*
install -m644 "$CFG/plymouth/archrice/"{archrice.plymouth,archrice.script,*.png} /usr/share/plymouth/themes/archrice/
plymouth-set-default-theme archrice
# Ancien thème animé (Miku) et ses fichiers, remplacés par celui-ci
rm -rf /usr/share/plymouth/themes/MikuPlymouth /usr/share/archrice/miku-splash.json
ok "Démarrage : logo Arch et barre de chargement"

# Arrêt et redémarrage : Lagtrain (Osage-chan, fond noir) au lieu du logo.
# Au démarrage, Plymouth lit la config copiée dans l'initramfs (archrice) ; à l'arrêt, celle du disque.
# On donne aux services d'arrêt, et à eux seuls, une config qui choisit Lagtrain.
install -d /usr/share/plymouth/themes/lagtrain
rm -f /usr/share/plymouth/themes/lagtrain/*.png
install -m644 "$CFG/plymouth/lagtrain/"{lagtrain.plymouth,lagtrain.script,LICENSE} "$CFG/plymouth/lagtrain/"*.png \
    /usr/share/plymouth/themes/lagtrain/
install -Dm644 /dev/stdin /etc/archrice/plymouthd-shutdown.conf <<'CONF'
[Daemon]
Theme=lagtrain
ShowDelay=0
CONF
for unit in plymouth-poweroff plymouth-reboot plymouth-halt plymouth-kexec; do
    systemctl unmask "$unit.service" >/dev/null 2>&1 || true
    install -Dm644 /dev/stdin "/etc/systemd/system/$unit.service.d/archrice-theme.conf" <<'CONF'
# mev-dots : thème d'arrêt (Lagtrain) différent de celui du démarrage (archrice)
[Service]
BindReadOnlyPaths=/etc/archrice/plymouthd-shutdown.conf:/etc/plymouth/plymouthd.conf
CONF
done
systemctl daemon-reload
ok "Arrêt et redémarrage : Lagtrain sur fond noir"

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

# systemd-boot : écran dans sa résolution maximale dès le chargeur (sinon le firmware reste en
# basse résolution, ~480p, jusqu'à ce que le pilote graphique prenne la main)
if command -v bootctl >/dev/null && bootctl is-installed >/dev/null 2>&1; then
    loader="$(bootctl --print-esp-path 2>/dev/null)/loader/loader.conf"
    if [[ -f "$loader" ]]; then
        backup "$loader"
        if grep -q '^console-mode' "$loader"; then
            sed -i -E 's/^console-mode.*/console-mode max/' "$loader"
        else
            echo "console-mode max" >> "$loader"
        fi
        ok "systemd-boot : résolution maximale dès le démarrage"
    fi
fi

# Image affichée avant Plymouth dans une image noyau unifiée : un écran noir, pour enchaîner
# proprement avec le logo (seulement si le preset en définit une)
install -Dm644 "$CFG/plymouth/splash-black.bmp" /usr/share/archrice/splash-black.bmp
for preset in /etc/mkinitcpio.d/*.preset; do
    grep -q -- '--splash' "$preset" || continue
    backup "$preset"
    sed -i -E 's|--splash [^"]+|--splash /usr/share/archrice/splash-black.bmp|' "$preset"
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

# Anciens réglages retirés : ouverture de session automatique et image de Plymouth gardée
# jusqu'à la session (avec eux, l'écran restait noir au démarrage : Xorg de SDDM bloqué)
rm -f /etc/sddm.conf.d/archrice-autologin.conf /etc/systemd/system/plymouth-quit.service.d/archrice-retain.conf
rmdir /etc/systemd/system/plymouth-quit.service.d 2>/dev/null || true
systemctl daemon-reload

info "Batterie : charge limitée à 80 %"
"$REPO_DIR/scripts/battery-limit.sh" || echo "⚠ Limite de charge non disponible sur ce PC"

info "Extinction : 10 s maximum pour fermer les programmes"
# Par défaut systemd attend 90 s qu'un programme récalcitrant se ferme, pendant que l'animation
# d'arrêt tourne : on dirait que le PC est bloqué. Au-delà de 10 s, les programmes sont tués.
for d in system user; do
    install -Dm644 /dev/stdin "/etc/systemd/$d.conf.d/archrice-timeout.conf" <<'CONF'
# mev-dots : extinction rapide même si un programme ne se ferme pas
[Manager]
DefaultTimeoutStopSec=10s
CONF
done
systemctl daemon-reload
ok "Délai de fermeture : 10 s"

info "Reconstruction de l'image de démarrage"
mkinitcpio -P
if (( grub_update )); then
    grub-mkconfig -o /boot/grub/grub.cfg
fi

echo
ok "Terminé. Redémarre pour appliquer les réglages GPU, l'animation et le nouvel écran de connexion."
echo "Fichiers d'origine sauvegardés en *.archrice.bak (mkinitcpio.conf, paramètres du noyau, presets, sddm.conf)."
