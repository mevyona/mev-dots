#!/usr/bin/env python3
# ArchRice : ajoute la section « Windows » (transparence et flou des fenêtres Hyprland) à
# Settings > Quick de Quickshell (end-4).
# Le contenu de config/quickshell/ii/modules/settings/WindowLook.qml est inséré dans
# QuickConfig.qml, juste avant l'encadré d'information, entre deux marqueurs : Quickshell ne
# charge pas un fichier voisin comme type, et relancer le script met la section à jour.
# Usage : python3 scripts/quickshell-look.py [~/.config/quickshell/ii]
# Code de sortie 1 si end-4 a changé et que l'emplacement n'est pas trouvé.
import os
import re
import sys

repo = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
root = os.path.expanduser(sys.argv[1] if len(sys.argv) > 1 else "~/.config/quickshell/ii")
BEGIN = "    // >>> ArchRice : section Windows (scripts/quickshell-look.py)\n"
END = "    // <<< ArchRice : section Windows\n"

with open(os.path.join(repo, "config/quickshell/ii/modules/settings/WindowLook.qml"), encoding="utf-8") as f:
    source = f.read()
# Seul le ContentSection est inséré : les imports nécessaires sont déjà dans QuickConfig.qml
section = source[source.index("ContentSection {"):].rstrip("\n")
block = BEGIN + "".join("    " + line if line.strip() else line
                        for line in section.splitlines(keepends=True)) + "\n" + END + "\n"

path = os.path.join(root, "modules/settings/QuickConfig.qml")
with open(path, encoding="utf-8") as f:
    text = f.read()

for imp in ("import Quickshell\n", "import Quickshell.Io\n"):
    if imp not in text:
        text = imp + text

if BEGIN in text:
    text = re.sub(re.escape(BEGIN) + r".*?" + re.escape(END) + r"\n?", lambda _: block, text, flags=re.S)
    action = "mise à jour"
else:
    anchor = "    NoticeBox {\n"
    if text.count(anchor) != 1:
        print("Section Windows : encadré NoticeBox introuvable dans QuickConfig.qml (end-4 a changé ?)")
        sys.exit(1)
    text = text.replace(anchor, block + anchor)
    action = "ajoutée à Settings > Quick"

with open(path, "w", encoding="utf-8") as f:
    f.write(text)
print("Section Windows :", action)
