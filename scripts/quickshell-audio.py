#!/usr/bin/env python3
# ArchRice : son normal et son des notifications séparés (comme sur un téléphone), côté Quickshell.
# - services/Audio.qml : le volume (barre, OSD, curseurs) suit le canal « Média » de WirePlumber
#   (config/wireplumber/wireplumber.conf.d/archrice-audio-roles.conf) ; les canaux virtuels
#   sont retirés des listes de périphériques ; « Notifications » apparaît dans le mélangeur.
#   Le volume « Média » est mémorisé par sortie (écouteurs, haut-parleurs).
# - modules/ii/sidebarRight/QuickSliders.qml : curseurs « Média » et « Notifications » à droite
# - services/Notifications.qml : un son à chaque notification, joué avec le rôle Notification
#   (donc sur le canal « Notifications »), sauf en Ne pas déranger.
# Usage : python3 scripts/quickshell-audio.py [~/.config/quickshell/ii]
# Code de sortie 1 si end-4 a changé et qu'un emplacement n'est pas trouvé (rien n'est écrit).
import os
import sys

root = os.path.expanduser(sys.argv[1] if len(sys.argv) > 1 else "~/.config/quickshell/ii")
MARK = "// ArchRice"

AUDIO = [
    # « prêt » suit le canal réellement réglé (sinon l'indicateur de volume ne s'affiche plus)
    ("    property bool ready: Pipewire.defaultAudioSink?.ready ?? false\n",
     "    property bool ready: sink?.ready ?? false // ArchRice\n"),
    ("    property PwNode sink: Pipewire.defaultAudioSink\n",
     "    // ArchRice : canaux « Média » et « Notifications » (WirePlumber), s'ils existent\n"
     "    readonly property PwNode mediaSink: Pipewire.nodes.values.find(n => n.name === \"archrice.media\") ?? null\n"
     "    readonly property PwNode notificationSink: Pipewire.nodes.values.find(n => n.name === \"archrice.notifications\") ?? null\n"
     "    property PwNode sink: mediaSink ?? Pipewire.defaultAudioSink // ArchRice\n"),
    ("        objects: [sink, source]\n",
     "        objects: [sink, source, notificationSink, Pipewire.defaultAudioSink] // ArchRice\n"),
    ("            return root.correctType(node, isSink) && node.isStream\n",
     "            return root.correctType(node, isSink) && node.isStream && !(node.name ?? \"\").startsWith(\"archrice.\") // ArchRice\n"),
    ("            return root.correctType(node, isSink) && !node.isStream\n",
     "            return root.correctType(node, isSink) && !node.isStream && !(node.name ?? \"\").startsWith(\"archrice.\") // ArchRice\n"),
    # Icône selon la sortie réelle : haut-parleurs du PC, écouteurs/casque Bluetooth, enceinte Bluetooth
    ("    readonly property real hardMaxValue",
     # (le type « casque » est porté par l'appareil, que Quickshell ne voit pas : il est écrit
     # par config/hypr/scripts/audio-devices.py dans ~/.local/state/archrice/audio-output.json)
     "    property string outputKind: \"speakers\" // ArchRice\n"
     "    FileView { // ArchRice\n"
     "        path: Quickshell.env(\"HOME\") + \"/.local/state/archrice/audio-output.json\"\n"
     "        watchChanges: true\n"
     "        onFileChanged: reload()\n"
     "        onLoaded: { try { root.outputKind = JSON.parse(text()).kind ?? \"speakers\"; } catch (e) {} }\n"
     "    }\n"
     "    function volumeIcon(muted) { // ArchRice\n"
     "        if (outputKind === \"headphones\") return muted ? \"headset_off\" : \"headphones\";\n"
     "        if (outputKind === \"bluetooth\") return muted ? \"volume_off\" : \"speaker\";\n"
     "        return muted ? \"volume_off\" : \"volume_up\";\n"
     "    }\n"
     "    readonly property real hardMaxValue"),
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


# Barre de droite : curseur « Notifications » sous le curseur de volume (qui règle « Média ») ;
# en relâchant un curseur, un petit son d'aperçu est joué sur le canal réglé
SLIDERS = [
    ("""                    Audio.sink.audio.volume = value
                }
            }
        }
""", """                    Audio.sink.audio.volume = value
                }
                StyledToolTip { text: Translation.tr("Media volume") } // ArchRice
                onPressedChanged: if (!pressed) Quickshell.execDetached(["pw-play", "/usr/share/sounds/freedesktop/stereo/audio-volume-change.oga"]) // ArchRice : aperçu
            }
        }

        // ArchRice : volume des notifications, indépendant du son normal
        Loader {
            anchors {
                left: parent.left
                right: parent.right
            }
            visible: active
            active: Config.options.sidebar.quickSliders.showVolume && Audio.notificationSink !== null
            sourceComponent: QuickSlider {
                materialSymbol: Audio.notificationSink?.audio.muted ? "notifications_off" : "notifications_active"
                value: Audio.notificationSink?.audio.volume ?? 0
                onMoved: {
                    Audio.notificationSink.audio.volume = value
                    Audio.notificationSink.audio.muted = false
                }
                StyledToolTip { text: Translation.tr("Notification volume") }
                onPressedChanged: if (!pressed) Quickshell.execDetached(["pw-play", "--properties", "{ media.role = Notification }", "/usr/share/sounds/freedesktop/stereo/message.oga"]) // ArchRice : aperçu
            }
        }
"""),
]

SLIDERS.append(("                materialSymbol: \"volume_up\"\n                value: Audio.sink.audio.volume\n",
                "                materialSymbol: Audio.volumeIcon(Audio.sink?.audio.muted ?? false) // ArchRice\n"
                "                value: Audio.sink.audio.volume\n"))
ICONS = {
    "modules/ii/onScreenDisplay/indicators/VolumeIndicator.qml": [(
        '    icon: Audio.sink?.audio.muted ? "volume_off" : "volume_up"\n',
        '    icon: Audio.volumeIcon(Audio.sink?.audio.muted ?? false) // ArchRice\n')],
    "modules/common/models/quickToggles/AudioToggle.qml": [(
        '    icon: Audio.sink?.audio?.muted ? "volume_off" : "volume_up"\n',
        '    icon: Audio.volumeIcon(Audio.sink?.audio?.muted ?? false) // ArchRice\n')],
    "modules/ii/bar/BarContent.qml": [(
        '                        MaterialSymbol {\n                            text: "volume_off"\n',
        '                        MaterialSymbol {\n                            text: Audio.volumeIcon(true) // ArchRice\n')],
}

AUDIO.append(("import Quickshell\n", "import Quickshell\nimport Quickshell.Io // ArchRice\n"))

# Protection d'end-4 contre les hausses brusques : un changement de sortie n'en est pas une
AUDIO.append(("    Connections { // Protection against sudden volume changes\n        target: sink?.audio ?? null\n",
              "    Connections { // Protection against sudden volume changes\n        target: sink?.audio ?? null\n"
              "        id: archriceProtection // ArchRice\n"
              "        onTargetChanged: lastReady = false // ArchRice : nouvelle sortie, pas une hausse\n"))

# Volume « Média » mémorisé par sortie : les écouteurs retrouvent leur volume au lieu de garder
# celui des haut-parleurs (le curseur règle le canal virtuel, commun à toutes les sorties)
AUDIO.append(("    property real value: sink?.audio.volume ?? 0\n", """    property real value: sink?.audio.volume ?? 0
    // ArchRice : volume « Média » mémorisé par sortie (~/.local/state/archrice/volumes.json)
    property var archriceVolumes: ({})
    property string archriceOutput: ""
    FileView {
        id: archriceVolumesFile
        path: Quickshell.env("HOME") + "/.local/state/archrice/volumes.json"
        onLoaded: { try { root.archriceVolumes = JSON.parse(text()); } catch (e) {} }
    }
    onValueChanged: if (root.archriceOutput && root.mediaSink) {
        root.archriceVolumes[root.archriceOutput] = root.value;
        archriceVolumesSave.restart();
    }
    Timer { id: archriceVolumesSave; interval: 1500; onTriggered: archriceVolumesFile.setText(JSON.stringify(root.archriceVolumes)) }
    Timer { running: true; interval: 3000; onTriggered: if (!root.archriceOutput) root.archriceOutput = Pipewire.defaultAudioSink?.name ?? "" }
    Connections {
        target: Pipewire
        function onDefaultAudioSinkChanged() {
            const out = Pipewire.defaultAudioSink?.name ?? "";
            if (!out || out === root.archriceOutput || !root.mediaSink?.audio) return;
            root.archriceOutput = out;
            const saved = root.archriceVolumes[out];
            if (saved !== undefined) {
                archriceProtection.lastVolume = saved; // pas un « Illegal increment »
                root.mediaSink.audio.volume = saved;
            }
        }
    }
"""))

results = [patch("services/Audio.qml", AUDIO), patch("services/Notifications.qml", NOTIF),
           patch("modules/ii/sidebarRight/QuickSliders.qml", SLIDERS)]
results += [patch(rel, edits) for rel, edits in ICONS.items()]
for path, text in results:
    with open(path, "w", encoding="utf-8") as f:
        f.write(text)
print("Son séparé : Quickshell à jour")
