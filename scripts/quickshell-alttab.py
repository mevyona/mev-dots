#!/usr/bin/env python3
# ArchRice : ajoute à la vue d'ensemble Quickshell (end-4) une « sélection ALT + Tab ».
# Pendant ALT + Tab, le cadre de la vue suit l'espace sélectionné au lieu de l'espace actif ;
# l'espace réel ne change qu'au relâchement d'ALT (config/hypr/scripts/alttab.py).
#   - GlobalStates.altTabWorkspace (0 = pas de sélection), remis à 0 à la fermeture de la vue
#   - IPC : qs -c ii ipc call search altTabSelect <id>
# Usage : python3 scripts/quickshell-alttab.py [~/.config/quickshell/ii]
# Idempotent : sans effet si déjà appliqué. Code de sortie 1 si end-4 a changé et qu'un
# morceau n'a pas été trouvé (rien n'est alors modifié).
import os
import sys

root = os.path.expanduser(sys.argv[1] if len(sys.argv) > 1 else "~/.config/quickshell/ii")

patches = [
    ("GlobalStates.qml",
     "    property bool overviewOpen: false\n",
     "    property bool overviewOpen: false\n"
     "    property int altTabWorkspace: 0 // ArchRice : espace sélectionné par ALT + Tab\n"
     "    onOverviewOpenChanged: if (!overviewOpen) altTabWorkspace = 0\n"),
    ("modules/ii/overview/OverviewWidget.qml",
     "Math.min(100, monitor?.activeWorkspace?.id ?? 1))",
     "Math.min(100, GlobalStates.altTabWorkspace > 0 ? GlobalStates.altTabWorkspace"
     " : (monitor?.activeWorkspace?.id ?? 1)))"),
    ("modules/ii/overview/Overview.qml",
     '        target: "search"\n',
     '        target: "search"\n\n'
     "        function altTabSelect(id: int): void { // ArchRice : ALT + Tab\n"
     "            GlobalStates.altTabWorkspace = id;\n"
     "            GlobalStates.overviewOpen = true;\n"
     "        }\n"),
]

marker = "altTabWorkspace"
pending = []
for rel, old, new in patches:
    path = os.path.join(root, rel)
    with open(path, encoding="utf-8") as f:
        text = f.read()
    if marker in text:
        continue
    if text.count(old) != 1:
        print(f"Correctif ALT + Tab : morceau introuvable dans {rel} (end-4 a changé ?)")
        sys.exit(1)
    pending.append((path, text.replace(old, new)))

for path, text in pending:
    with open(path, "w", encoding="utf-8") as f:
        f.write(text)
print(f"Correctif ALT + Tab : {len(pending)} fichier(s) modifié(s)")
