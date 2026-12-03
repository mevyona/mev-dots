#!/usr/bin/env python3
# ArchRice : son normal et son des notifications séparés (comme sur un téléphone), côté Quickshell.
# - services/Audio.qml : le volume (barre, OSD, curseurs) suit le canal « Média » de WirePlumber
#   (config/wireplumber/wireplumber.conf.d/archrice-audio-roles.conf) ; les canaux virtuels
#   sont retirés des listes de périphériques ; « Notifications » apparaît dans le mélangeur.
# - services/Notifications.qml : un son à chaque notification, joué avec le rôle Notification
#   (donc sur le canal « Notifications »), sauf en Ne pas déranger.
# Usage : python3 scripts/quickshell-audio.py [~/.config/quickshell/ii]
# Code de sortie 1 si end-4 a changé et qu'un emplacement n'est pas trouvé (rien n'est écrit).
import os
import sys

root = os.path.expanduser(sys.argv[1] if len(sys.argv) > 1 else "~/.config/quickshell/ii")
MARK = "// ArchRice"

AUDIO = [
    ("    property PwNode sink: Pipewire.defaultAudioSink\n",
     "    // ArchRice : canaux « Média » et « Notifications » (WirePlumber), s'ils existent\n"
     "    readonly property PwNode mediaSink: Pipewire.nodes.values.find(n => n.name === \"archrice.media\") ?? null\n"
     "    readonly property PwNode notificationSink: Pipewire.nodes.values.find(n => n.name === \"archrice.notifications\") ?? null\n"
     "    property PwNode sink: mediaSink ?? Pipewire.defaultAudioSink // ArchRice\n"),
    ("        objects: [sink, source]\n",
     "        objects: [sink, source, notificationSink] // ArchRice\n"),
    ("            return root.correctType(node, isSink) && node.isStream\n",
     "            return root.correctType(node, isSink) && node.isStream && !(node.name ?? \"\").startsWith(\"archrice.\") // ArchRice\n"),
    ("            return root.correctType(node, isSink) && !node.isStream\n",
     "            return root.correctType(node, isSink) && !node.isStream && !(node.name ?? \"\").startsWith(\"archrice.\") // ArchRice\n"),
    ("    readonly property list<var> outputAppNodes: root.appNodes(true)\n",
     "    readonly property list<var> outputAppNodes: (root.notificationSink ? [root.notificationSink] : []).concat(root.appNodes(true)) // ArchRice\n"),
]

NOTIF = [
    ("            root.notify(newNotifObject);\n",
     "            root.notify(newNotifObject);\n"
     "            // ArchRice : son de notification, sur le canal « Notifications » (rôle Notification)\n"
     "            if (!root.silent && !(notification.hints?.[\"suppress-sound\"] ?? false)\n"
     "                    && Date.now() - root.archriceLastSound > 400) {\n"
     "                root.archriceLastSound = Date.now();\n"
     "                Quickshell.execDetached([\"pw-play\", \"--properties\", \"{ media.role = Notification }\",\n"
     "                    \"/usr/share/sounds/freedesktop/stereo/message.oga\"]);\n"
     "            }\n"),
    ("    property bool silent: false\n",
     "    property bool silent: false\n"
     "    property real archriceLastSound: 0 // ArchRice\n"),
]


def patch(rel, edits):
    path = os.path.join(root, rel)
    with open(path, encoding="utf-8") as f:
        text = f.read()
    for old, new in edits:
        if new in text:
            continue
        if text.count(old) != 1:
            print(f"Son séparé : emplacement introuvable dans {rel} (end-4 a changé ?)")
            sys.exit(1)
        text = text.replace(old, new)
    return path, text


results = [patch("services/Audio.qml", AUDIO), patch("services/Notifications.qml", NOTIF)]
for path, text in results:
    with open(path, "w", encoding="utf-8") as f:
        f.write(text)
print("Son séparé : Quickshell à jour")
