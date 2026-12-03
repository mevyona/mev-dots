#!/usr/bin/env bash
# ArchRice : thème SDDM « archrice », copie de l'écran de verrouillage Quickshell (end-4)
# Usage : sudo ./scripts/sddm-theme.sh [utilisateur] [home]
#   (sans argument : utilisateur = $SUDO_USER)
# Copie le thème, la police Google Sans Flex, le fond d'écran et la palette Quickshell de
# l'utilisateur, puis active le thème dans /etc/sddm.conf (sauvegardé en .archrice.bak).
# Peut être relancé sans risque, par exemple après un changement de fond d'écran.
# Pour les tests : SDDM_THEME_DIR et SDDM_CONF remplacent les chemins système.

set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SRC="$REPO_DIR/config/sddm/archrice"
DEST="${SDDM_THEME_DIR:-/usr/share/sddm/themes/archrice}"
SDDM_CONF="${SDDM_CONF:-/etc/sddm.conf}"

if [[ $EUID -ne 0 && -z "${SDDM_THEME_DIR:-}" ]]; then
    echo "Lance ce script avec sudo : sudo $0"
    exit 1
fi

USER_NAME="${1:-${SUDO_USER:-}}"
if [[ -z "$USER_NAME" ]]; then
    echo "Utilisateur inconnu : sudo $0 <utilisateur>"
    exit 1
fi
USER_HOME="${2:-$(getent passwd "$USER_NAME" | cut -d: -f6)}"
[[ -d "$USER_HOME" ]] || { echo "Dossier personnel introuvable : $USER_HOME"; exit 1; }

warn() { printf '\e[33m⚠ %s\e[0m\n' "$*"; }
ok()   { printf '\e[32m✔ %s\e[0m\n' "$*"; }

install -d -m755 "$DEST"
install -m644 "$SRC/Main.qml" "$SRC/PasswordShapes.qml" "$SRC/metadata.desktop" "$DEST/"

# --- Formes Material du mot de passe : bibliothèque d'end-4 (Apache 2.0, licence copiée avec) --
shapes="$USER_HOME/.config/quickshell/ii/modules/common/widgets/shapes"
rm -rf "$DEST/shapes"
if [[ -f "$shapes/ShapeCanvas.qml" && -f "$shapes/material-shapes.js" ]]; then
    install -d -m755 "$DEST/shapes"
    cp -r "$shapes/." "$DEST/shapes/"
    rm -rf "$DEST/shapes/.git" "$DEST/shapes/.gitignore" "$DEST/shapes/"example*.qml
    chmod -R a+rX,go-w "$DEST/shapes"
else
    warn "Bibliothèque de formes d'end-4 introuvable : mot de passe affiché en points"
fi

# --- Police Google Sans Flex (SDDM ne peut pas lire ~/.local/share/fonts) ---------------
font="$(find "$USER_HOME/.local/share/fonts/illogical-impulse-google-sans-flex" -maxdepth 1 -iname 'GoogleSansFlex*.ttf' 2>/dev/null | head -n1 || true)"
if [[ -n "$font" ]]; then
    install -m644 "$font" "$DEST/GoogleSansFlex.ttf"
else
    warn "Google Sans Flex introuvable : SDDM utilisera la police par défaut"
fi

# --- Fond d'écran actuel d'end-4 ---------------------------------------------------------
wall="$(python3 -I - "$USER_HOME" <<'PY'
import json, os, sys
home = sys.argv[1]
path = ""
try:
    with open(os.path.join(home, ".config/illogical-impulse/config.json"), encoding="utf-8") as f:
        path = json.load(f).get("background", {}).get("wallpaperPath", "") or ""
except Exception:
    pass
path = path.replace("$HOME", home)
if path.startswith("~"):
    path = home + path[1:]
if not path or not os.path.isfile(path):
    path = os.path.join(home, ".config/quickshell/ii/assets/images/default_wallpaper.png")
print(path if os.path.isfile(path) else "")
PY
)"
rm -f "$DEST"/background.*
background="background.png"
if [[ -z "$wall" ]]; then
    warn "Aucun fond d'écran trouvé : fond uni"
    background=""
else
    ext="${wall##*.}"; ext="${ext,,}"
    case "$ext" in
        png|jpg|jpeg)
            background="background.$ext"
            if command -v magick >/dev/null; then
                # Inutile de flouter une image 8K : on la réduit à la taille d'un écran 1440p
                magick "$wall" -resize '2560x1440^' "$DEST/$background"
            else
                install -m644 "$wall" "$DEST/$background"
            fi ;;
        *)
            if command -v magick >/dev/null; then
                magick "$wall[0]" "$DEST/background.png"
            else
                warn "Format $ext non converti (ImageMagick absent) : fond uni"
                background=""
            fi ;;
    esac
    [[ -n "$background" ]] && chmod 644 "$DEST/$background"
fi

# --- Couleurs : palette Quickshell générée depuis le fond d'écran ------------------------
python3 -I - "$USER_HOME/.local/state/quickshell/user/generated/colors.json" "$DEST/theme.conf" "$background" <<'PY'
import json, sys
colors_path, out_path, background = sys.argv[1:4]
defaults = {
    "background": "#141314", "on_background": "#e7e1e3", "surface_container": "#211f20",
    "surface_container_high": "#2b292b", "on_surface_variant": "#cac5c7", "outline": "#949091",
    "primary": "#d1c2d2", "on_primary": "#372d3a", "error": "#ffb4ab",
}
c = dict(defaults)
try:
    with open(colors_path, encoding="utf-8") as f:
        c.update({k: v for k, v in json.load(f).items() if isinstance(v, str) and v.startswith("#")})
except Exception:
    print("Palette Quickshell introuvable : couleurs par défaut")

def mix(a, b):
    a, b = a.lstrip("#"), b.lstrip("#")
    return "#" + "".join(f"{(int(a[i:i+2], 16) + int(b[i:i+2], 16)) // 2:02x}" for i in (0, 2, 4))

# Fond du champ : Quickshell superpose deux couches (colLayer1), ~ moyenne de ces deux couleurs
field = mix(c["surface_container"], c["surface_container_high"])
text = c.get("on_background") or c.get("on_surface")
lines = [
    "[General]",
    "# Généré par scripts/sddm-theme.sh depuis le fond d'écran et la palette Quickshell",
    f"background={background}",
    f"colBackground={c['background']}",
    f"colText={text}",
    f"colPill={c['surface_container']}",
    f"colField={field}",
    f"colPillText={c['on_surface_variant']}",
    f"colSubtext={c['outline']}",
    f"colPrimary={c['primary']}",
    f"colOnPrimary={c['on_primary']}",
    f"colError={c['error']}",
]
with open(out_path, "w", encoding="utf-8") as f:
    f.write("\n".join(lines) + "\n")
PY
chmod 644 "$DEST/theme.conf"

# --- Activation dans sddm.conf -----------------------------------------------------------
[[ -f "$SDDM_CONF" && ! -f "$SDDM_CONF.archrice.bak" ]] && cp -a "$SDDM_CONF" "$SDDM_CONF.archrice.bak"
touch "$SDDM_CONF"
python3 -I - "$SDDM_CONF" <<'PY'
import re, sys
path = sys.argv[1]
with open(path, encoding="utf-8") as f:
    lines = f.read().splitlines()

def set_key(section, key, value):
    sec_idx, cur = None, None
    for i, line in enumerate(lines):
        s = line.strip()
        m = re.fullmatch(r"\[(.+)\]", s)
        if m:
            cur = m.group(1)
            if cur == section:
                sec_idx = i
            continue
        if cur == section and re.match(rf"{re.escape(key)}\s*=", s):
            lines[i] = f"{key}={value}"
            return
    if sec_idx is None:
        if lines and lines[-1].strip():
            lines.append("")
        lines.extend([f"[{section}]", f"{key}={value}"])
    else:
        lines.insert(sec_idx + 1, f"{key}={value}")

set_key("Theme", "Current", "archrice")
# Le thème lit la batterie dans /sys ; pas de clavier virtuel (le thème n'en affiche pas)
set_key("General", "GreeterEnvironment", "QML_XHR_ALLOW_FILE_READ=1")
set_key("General", "InputMethod", "")
with open(path, "w", encoding="utf-8") as f:
    f.write("\n".join(lines) + "\n")
PY

ok "Thème SDDM archrice installé dans $DEST et activé dans $SDDM_CONF"
