#!/usr/bin/env python3
# ArchRice : notifications plus visibles dans Quickshell (end-4) : bulles opaques, un peu plus
# claires, avec un contour de couleur d'accent, et un peu plus larges (440 px au lieu de 410).
# (la durée d'affichage, 10 s, est réglée dans config.json par install.sh)
# Usage : python3 scripts/quickshell-notifications.py [~/.config/quickshell/ii]
# Code de sortie 1 si end-4 a changé et qu'un emplacement n'est pas trouvé (rien n'est écrit).
import os
import sys

root = os.path.expanduser(sys.argv[1] if len(sys.argv) > 1 else "~/.config/quickshell/ii")

EDITS = {
    "modules/common/widgets/NotificationGroup.qml": [(
        "        color: popup ? Appearance.colors.colBackgroundSurfaceContainer : Appearance.colors.colLayer2\n"
        "        radius: Appearance.rounding.normal\n",
        "        // ArchRice : bulle opaque et contour d'accent, pour bien la voir sur n'importe quel fond\n"
        "        color: popup ? Appearance.m3colors.m3surfaceContainerHigh : Appearance.colors.colLayer2\n"
        "        border.width: popup ? 2 : 0\n"
        "        border.color: Appearance.colors.colPrimary\n"
        "        radius: Appearance.rounding.normal\n",
    )],
    "modules/common/Appearance.qml": [(
        "        property real notificationPopupWidth: 410\n",
        "        property real notificationPopupWidth: 440 // ArchRice\n",
    )],
}

out = []
for rel, edits in EDITS.items():
    path = os.path.join(root, rel)
    with open(path, encoding="utf-8") as f:
        text = f.read()
    for old, new in edits:
        if new in text:
            continue
        if text.count(old) != 1:
            print(f"Notifications : emplacement introuvable dans {rel} (end-4 a changé ?)")
            sys.exit(1)
        text = text.replace(old, new)
    out.append((path, text))
for path, text in out:
    with open(path, "w", encoding="utf-8") as f:
        f.write(text)
print("Notifications : bulles plus visibles")
