#!/usr/bin/env bash
# ArchRice : ~/Pictures <-> Drive « Images », synchronisé dans les deux sens (rclone bisync),
# sous-dossiers compris. Les images du Drive sont gardées en local (plus d'attente au
# chargement) et ce qui est ajouté dans ~/Pictures part sur le Drive au même chemin.
# Lancé toutes les 2 minutes par archrice-pictures-sync.timer (systemd --user).
# - wallpaper.jpg est exclu (copie d'une image du Drive, voir install.sh)
# - modifié des deux côtés : la version la plus récente gagne, l'autre est gardée (« .conflict1 »)
# - plus de 25 % de suppressions d'un coup : rien n'est fait (sécurité)
set -u
LOCAL="$HOME/Pictures"
REMOTE="gdrive:Images"
WORKDIR="$HOME/.cache/rclone/bisync"
mkdir -p "$LOCAL"

exec 9>"${XDG_RUNTIME_DIR:-/tmp}/archrice-pictures-sync.lock"
flock -n 9 || exit 0  # une synchro est déjà en cours
# Le verrou ci-dessus garantit qu'aucune autre synchro ne tourne : un verrou rclone restant
# vient d'une synchro interrompue (arrêt du PC, coupure réseau…), on peut le retirer
rm -f "$WORKDIR"/*Pictures*gdrive_Images.lck

args=(bisync "$LOCAL" "$REMOTE"
      --workdir "$WORKDIR"
      --create-empty-src-dirs --compare size,modtime --fast-list
      --resilient --recover --max-lock 15m
      --conflict-resolve newer --conflict-loser num
      --max-delete 25
      --exclude "/wallpaper.jpg" --exclude ".*" --exclude "*.part" --exclude "*.crdownload"
      --drive-skip-gdocs --log-level NOTICE)

[ "${1:-}" = --force ] && args+=(--force)

# Première fois (ou historique perdu) : fusion des deux côtés, sans rien supprimer
if ! ls "$WORKDIR"/*Pictures*.path1.lst >/dev/null 2>&1; then
    args+=(--resync --resync-mode newer)
fi

if ! out=$(rclone "${args[@]}" 2>&1); then
    echo "$out" >&2
    if grep -q "too many deletes\|max-delete" <<<"$out"; then
        notify-send -a "Drive" -i dialog-warning "Synchro des images en pause" \
            "Beaucoup de fichiers supprimés d'un coup : rien n'a été synchronisé. Vérifie ~/Pictures, puis lance « pictures-sync.sh --force »."
    fi
    exit 1
fi
