#!/usr/bin/env python3
# ArchRice : ajoute l'onglet « Phone » (KDE Connect : état du téléphone et SMS) en premier
# dans la barre de gauche de Quickshell (end-4, SUPER + A).
# Le contenu de config/quickshell/ii/modules/ii/sidebarLeft/PhoneTab.qml est inséré dans
# SidebarLeftContent.qml entre deux marqueurs (relancer le script met l'onglet à jour).
# Usage : python3 scripts/quickshell-phone.py [~/.config/quickshell/ii]
# Code de sortie 1 si end-4 a changé et qu'un emplacement n'est pas trouvé (rien n'est écrit).
import os
import re
import sys

repo = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
root = os.path.expanduser(sys.argv[1] if len(sys.argv) > 1 else "~/.config/quickshell/ii")
path = os.path.join(root, "modules/ii/sidebarLeft/SidebarLeftContent.qml")
BEGIN = "        // >>> ArchRice : onglet Phone (scripts/quickshell-phone.py)\n"
END = "        // <<< ArchRice : onglet Phone\n"
IND = " " * 12


def fail(what):
    print(f"Onglet Phone : {what} introuvable dans SidebarLeftContent.qml (end-4 a changé ?)")
    sys.exit(1)


with open(os.path.join(repo, "config/quickshell/ii/modules/ii/sidebarLeft/PhoneTab.qml"), encoding="utf-8") as f:
    source = f.read()
item = source[re.search(r"^Item \{", source, re.M).start():].rstrip("\n")
body = "".join(IND + line if line.strip() else line for line in item.splitlines(keepends=True))
block = BEGIN + "        Component {\n            id: phoneTabComponent\n" + body + "\n        }\n" + END
# Ancienne version : composants déclarés au premier niveau (refusé par Quickshell), à retirer
COMP_RE = r"\n?    // >>> ArchRice : composants de l'onglet Phone\n.*?    // <<< ArchRice : composants de l'onglet Phone\n"

with open(path, encoding="utf-8") as f:
    text = f.read()

for imp in ("import qs\n", "import qs.services\n", "import Quickshell\n", "import Quickshell.Io\n",
            "import Quickshell.Wayland\n"):
    if imp not in text:
        text = imp + text

if BEGIN in text:
    text = re.sub(re.escape(BEGIN) + r".*?" + re.escape(END), lambda _: block, text, flags=re.S)
    text = re.sub(COMP_RE, "", text, flags=re.S)
    action = "mis à jour"
else:
    tab_old = "    property var tabButtonList: [\n"
    tab_new = tab_old + '        {"icon": "smartphone", "name": Translation.tr("Phone")}, // ArchRice\n'
    content_old = "                contentChildren: [\n"
    content_new = content_old + "                    phoneTabComponent.createObject(), // ArchRice\n"
    anchor = "        Component {\n            id: aiChat\n"
    for needle, what in ((tab_old, "tabButtonList"), (content_old, "contentChildren"), (anchor, "Component aiChat")):
        if text.count(needle) != 1:
            fail(what)
    text = text.replace(tab_old, tab_new).replace(content_old, content_new).replace(anchor, block + "\n" + anchor)
    action = "ajouté à la barre de gauche"

# Un seul onglet (Phone) : la barre d'onglets du haut ne sert à rien, on la masque
TABS_OLD = "            visible: tabButtonList.length > 0\n"
TABS_NEW = "            visible: tabButtonList.length > 1 // ArchRice : masquée s'il n'y a qu'un onglet\n"
if TABS_NEW not in text:
    if text.count(TABS_OLD) != 1:
        fail("barre d'onglets")
    text = text.replace(TABS_OLD, TABS_NEW)

with open(path, "w", encoding="utf-8") as f:
    f.write(text)
print("Onglet Phone :", action)
