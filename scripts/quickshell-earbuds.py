#!/usr/bin/env python3
# ArchRice : ajoute l'onglet « Earbuds », visible seulement écouteurs connectés (QCY : réduction de bruit, transparence, mode jeu,
# batterie) après « Phone » dans la barre de gauche, et retire la grande carte qui enveloppait
# les onglets (box dans une box) pour avoir le même style que la barre de droite.
# Contenu : config/quickshell/ii/modules/ii/sidebarLeft/EarbudsTab.qml, entre deux marqueurs.
# Lancer après scripts/quickshell-phone.py. Usage : python3 scripts/quickshell-earbuds.py [~/.config/quickshell/ii]
import os
import re
import sys

repo = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
root = os.path.expanduser(sys.argv[1] if len(sys.argv) > 1 else "~/.config/quickshell/ii")
path = os.path.join(root, "modules/ii/sidebarLeft/SidebarLeftContent.qml")
BEGIN = "        // >>> ArchRice : onglet Écouteurs (scripts/quickshell-earbuds.py)\n"
END = "        // <<< ArchRice : onglet Écouteurs\n"
IND = " " * 12


def fail(what):
    print(f"Onglet Écouteurs : {what} introuvable dans SidebarLeftContent.qml (end-4 a changé ?)")
    sys.exit(1)


with open(os.path.join(repo, "config/quickshell/ii/modules/ii/sidebarLeft/EarbudsTab.qml"), encoding="utf-8") as f:
    source = f.read()
item = source[re.search(r"^Item \{", source, re.M).start():].rstrip("\n")
body = "".join(IND + line if line.strip() else line for line in item.splitlines(keepends=True))
block = BEGIN + "        Component {\n            id: earbudsTabComponent\n" + body + "\n        }\n" + END

with open(path, encoding="utf-8") as f:
    text = f.read()

# L'onglet n'existe que quand des écouteurs QCY jumelés sont connectés (sinon pas de sélecteur)
TAB = '        ...(root.archriceBudsConnected ? [{"icon": "earbuds", "name": Translation.tr("Earbuds")}] : []), // ArchRice\n'
CONTENT = "                    ...(root.archriceBudsConnected ? [earbudsTabComponent.createObject()] : []), // ArchRice\n"
PROP = ("    readonly property bool archriceBudsConnected: BluetoothStatus.connectedDevices"
        ".some(d => d.paired && (d.name ?? \"\").startsWith(\"QCY\")) // ArchRice\n")
OLD_TAB = '        {"icon": "earbuds", "name": "Écouteurs"}, // ArchRice\n'
OLD_CONTENT = "                    earbudsTabComponent.createObject(), // ArchRice\n"
text = text.replace(OLD_TAB, TAB).replace(OLD_CONTENT, CONTENT)

if BEGIN in text:
    text = re.sub(re.escape(BEGIN) + r".*?" + re.escape(END), lambda _: block, text, flags=re.S)
    action = "mis à jour"
else:
    tab_old = '        {"icon": "smartphone", "name": Translation.tr("Phone")}, // ArchRice\n'
    tab_new = tab_old + TAB
    content_old = "                    phoneTabComponent.createObject(), // ArchRice\n"
    content_new = content_old + CONTENT
    anchor = "        Component {\n            id: aiChat\n"
    for needle, what in ((tab_old, "onglet Phone"), (content_old, "contentChildren"), (anchor, "Component aiChat")):
        if text.count(needle) != 1:
            fail(what)
    text = text.replace(tab_old, tab_new).replace(content_old, content_new).replace(anchor, block + "\n" + anchor)
    action = "ajouté à la barre de gauche"

if PROP not in text:
    anchor = "    property int tabCount: swipeView.count\n"
    if text.count(anchor) != 1:
        fail("tabCount")
    text = text.replace(anchor, PROP + anchor)

# Plus de carte autour des onglets : leurs propres cartes reposent sur le fond, comme à droite
WRAP_OLD = "            radius: Appearance.rounding.normal\n            color: Appearance.colors.colLayer1\n\n            SwipeView {"
WRAP_NEW = "            radius: Appearance.rounding.normal\n            color: \"transparent\" // ArchRice : pas de box dans une box\n\n            SwipeView {"
if WRAP_NEW not in text:
    if text.count(WRAP_OLD) != 1:
        fail("carte des onglets")
    text = text.replace(WRAP_OLD, WRAP_NEW)

with open(path, "w", encoding="utf-8") as f:
    f.write(text)
print("Onglet Écouteurs :", action)
