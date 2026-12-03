#!/usr/bin/env bash
# Monte Google Drive dans ~/GoogleDrive (remote rclone nommé "gdrive")
#  - cache complet des fichiers (10 Go max) : une image déjà ouverte ou miniaturisée
#    par Nautilus n'est pas retéléchargée
#  - liste des dossiers gardée en cache, tenue à jour par les notifications de
#    changement de Drive (toutes les 15 s)
#  - arborescence préchargée en arrière-plan après le montage
mkdir -p "$HOME/GoogleDrive"
rclone mount gdrive: "$HOME/GoogleDrive" \
    --vfs-cache-mode full \
    --vfs-cache-max-size 10G \
    --vfs-cache-max-age 720h \
    --dir-cache-time 1000h \
    --poll-interval 15s \
    --buffer-size 32M \
    --vfs-read-ahead 64M &

# Préchargement de la liste des dossiers (lecture seule)
(
    for _ in $(seq 30); do
        mountpoint -q "$HOME/GoogleDrive" && break
        sleep 1
    done
    find "$HOME/GoogleDrive" -path "$HOME/GoogleDrive/.Trash-1000" -prune -o -type d -print >/dev/null 2>&1
) &
