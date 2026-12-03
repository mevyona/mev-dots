#!/usr/bin/env python3
# ArchRice : lecteur multimédia de Quickshell (end-4) : un seul lecteur affiché, et Spotify
# en priorité quand plusieurs sources jouent en même temps (navigateur, Discord…).
# - services/MprisController.qml : le lecteur actif (barre, contrôles) préfère Spotify s'il joue
# - modules/ii/mediaControls/MediaControls.qml : n'affiche que ce lecteur actif
# - modules/ii/bar/BarContent.qml : lecteur à droite des espaces de travail, masqué si rien ne joue,
#   apparition façon Dynamic Island, survol = panneau du lecteur
# - modules/ii/mediaControls/MediaControls.qml : panneau centré sous le lecteur, ouvert au survol, animé
# - GlobalStates.qml : position et survol du lecteur
# Usage : python3 scripts/quickshell-media.py [~/.config/quickshell/ii]
# Code de sortie 1 si end-4 a changé et qu'un emplacement n'est pas trouvé (rien n'est écrit).
import os
import sys

root = os.path.expanduser(sys.argv[1] if len(sys.argv) > 1 else "~/.config/quickshell/ii")

EDITS = {
    "services/MprisController.qml": [(
        "\tproperty MprisPlayer activePlayer: trackedPlayer ?? Mpris.players.values[0] ?? null;\n",
        "\t// ArchRice : Spotify en priorité quand il joue, sinon le dernier lecteur actif\n"
        "\tfunction isSpotify(player) {\n"
        "\t\treturn `${player?.identity ?? \"\"} ${player?.dbusName ?? \"\"}`.toLowerCase().includes(\"spotify\");\n"
        "\t}\n"
        "\tproperty MprisPlayer activePlayer: root.players.find(p => p.isPlaying && root.isSpotify(p))"
        " ?? trackedPlayer ?? Mpris.players.values[0] ?? null; // ArchRice\n",
    )],
    "modules/ii/mediaControls/MediaControls.qml": [(
        "                        values: root.meaningfulPlayers\n",
        "                        // ArchRice : un seul lecteur, celui choisi par MprisController\n"
        # (sans passer par filterDuplicatePlayers d'end-4, qui compare des écarts signés et
        # prend un lecteur arrêté à 0:00 pour un doublon de celui qui joue)
        "                        values: MprisController.activePlayer ? [MprisController.activePlayer]"
        " : root.realPlayers.slice(0, 1)\n",
    )],
    # Barre du haut : le lecteur quitte le groupe de gauche et s'affiche juste à droite des
    # espaces de travail, seulement quand quelque chose joue
    "modules/ii/bar/BarContent.qml": [
        ("""            Media {
                visible: root.useShortenedForm < 2
                Layout.fillWidth: true
            }
        }
""", """            // ArchRice : le lecteur est affiché à droite des espaces de travail
        }
"""),
        ("""        VerticalBarSeparator {
            visible: Config.options?.bar.borderless
        }

        MouseArea {
            id: rightCenterGroup
""", """        // ArchRice : lecteur multimédia à droite des espaces de travail, masqué si rien ne joue.
        // Apparition/disparition façon Dynamic Island (la pastille s'élargit avec un rebond),
        // survol = panneau du lecteur, position transmise au panneau (GlobalStates).
        BarGroup {
            id: archriceMediaGroup
            property bool playing: MprisController.activePlayer?.isPlaying ?? false
            property bool shown: playing
            onPlayingChanged: if (playing) shown = true; else archriceMediaHide.restart()
            property real reveal: shown && root.useShortenedForm < 2 ? 1 : 0
            Behavior on reveal {
                NumberAnimation {
                    duration: archriceMediaGroup.shown ? 520 : 300
                    easing.type: archriceMediaGroup.shown ? Easing.OutBack : Easing.InCubic
                    easing.overshoot: 1.6
                }
            }
            visible: reveal > 0.01
            opacity: Math.min(1, reveal * 1.4)
            clip: true
            anchors.verticalCenter: parent.verticalCenter
            implicitWidth: root.centerSideModuleWidth * Math.max(0, reveal)
            // centre du lecteur, en coordonnées de la barre (pour placer le panneau dessous)
            readonly property real centerX: middleSection.x + x + root.centerSideModuleWidth / 2
            onCenterXChanged: GlobalStates.archriceMediaCenterX = centerX
            Component.onCompleted: GlobalStates.archriceMediaCenterX = centerX
            Media {
                Layout.fillWidth: true
                // (BarGroup n'accepte que des éléments visuels : minuteur et survol vivent ici)
                Timer { id: archriceMediaHide; interval: 3000; onTriggered: archriceMediaGroup.shown = archriceMediaGroup.playing }
                HoverHandler { onHoveredChanged: GlobalStates.archriceMediaHovered = hovered }
            }
        }

        VerticalBarSeparator {
            visible: Config.options?.bar.borderless
        }

        MouseArea {
            id: rightCenterGroup
"""),
    ],
}

EDITS["GlobalStates.qml"] = [(
    "    property bool mediaControlsOpen: false\n",
    "    property bool mediaControlsOpen: false\n"
    "    // ArchRice : lecteur de la barre (position du centre, survol de la pastille et du panneau)\n"
    "    property real archriceMediaCenterX: 0\n"
    "    property bool archriceMediaHovered: false\n"
    "    property bool archricePopupHovered: false\n",
)]

# --- Panneau : sous le lecteur, ouverture au survol, animation façon Dynamic Island ---
EDITS["modules/ii/mediaControls/MediaControls.qml"] += [
    # la zone sensible à la souris suivait le panneau animé (minuscule au début) et n'était
    # plus recalculée : la souris « sortait » du panneau. Toute la fenêtre est sensible.
    ("            mask: Region {\n                item: playerColumnLayout\n            }\n",
     "            // ArchRice : pas de masque (l'animation le figeait à sa taille de départ)\n"),
    # garde le panneau chargé le temps de l'animation de fermeture
    ("        active: GlobalStates.mediaControlsOpen\n",
     "        active: GlobalStates.mediaControlsOpen || root.archriceClosing // ArchRice\n"),
    # centré sous le lecteur de la barre
    ("                left: Config.options.bar.vertical ? Appearance.sizes.barHeight : ((panelWindow.screen.width / 2) - (osdWidth / 2) - widgetWidth)\n",
     "                left: Config.options.bar.vertical ? Appearance.sizes.barHeight\n"
     "                    : GlobalStates.archriceMediaCenterX > 0 ? Math.max(0, GlobalStates.archriceMediaCenterX - widgetWidth / 2) // ArchRice\n"
     "                    : ((panelWindow.screen.width / 2) - (osdWidth / 2) - widgetWidth)\n"),
    # ouvert au survol : pas de capture du clavier/souris (le premier clic ailleurs ne sert pas à fermer)
    ("                GlobalFocusGrab.addDismissable(panelWindow);\n",
     "                // ArchRice : ouvert au survol, il se ferme quand la souris s'en va\n"),
    # animation : jaillit de la barre (étiré depuis le haut, rebond), se rétracte en fermant
    ("                spacing: -Appearance.sizes.elevationMargin // Shadow overlap okay\n",
     "                spacing: -Appearance.sizes.elevationMargin // Shadow overlap okay\n"
     "                // ArchRice : animation façon Dynamic Island\n"
     "                property real reveal: 0\n"
     "                Component.onCompleted: reveal = Qt.binding(() => GlobalStates.mediaControlsOpen ? 1 : 0)\n"
     "                onRevealChanged: if (reveal <= 0 && !GlobalStates.mediaControlsOpen) root.archriceClosing = false\n"
     "                Behavior on reveal {\n"
     "                    NumberAnimation {\n"
     "                        duration: GlobalStates.mediaControlsOpen ? 480 : 240\n"
     "                        easing.type: GlobalStates.mediaControlsOpen ? Easing.OutBack : Easing.InCubic\n"
     "                        easing.overshoot: 1.4\n"
     "                    }\n"
     "                }\n"
     "                opacity: Math.min(1, reveal * 1.6)\n"
     "                transform: Scale {\n"
     "                    origin.x: playerColumnLayout.width / 2\n"
     "                    origin.y: 0\n"
     "                    xScale: 0.35 + 0.65 * playerColumnLayout.reveal\n"
     "                    yScale: 0.08 + 0.92 * playerColumnLayout.reveal\n"
     "                }\n"
     "                HoverHandler { onHoveredChanged: GlobalStates.archricePopupHovered = hovered }\n"),
    # survol de la pastille : ouvre ; plus rien de survolé : ferme après un court délai
    ("    GlobalShortcut {\n        name: \"mediaControlsToggle\"\n",
     "    // ArchRice : ouverture au survol du lecteur de la barre, fermeture quand la souris s'en va\n"
     "    property bool archriceClosing: false\n"
     "    Connections {\n"
     "        target: GlobalStates\n"
     "        function onArchriceMediaHoveredChanged() {\n"
     "            if (GlobalStates.archriceMediaHovered && MprisController.activePlayer) {\n"
     "                archriceHoverClose.stop();\n"
     "                GlobalStates.mediaControlsOpen = true;\n"
     "            } else archriceHoverClose.restart();\n"
     "        }\n"
     "        function onArchricePopupHoveredChanged() {\n"
     "            if (GlobalStates.archricePopupHovered) archriceHoverClose.stop(); else archriceHoverClose.restart();\n"
     "        }\n"
     "        function onMediaControlsOpenChanged() {\n"
     # (activé dès l'ouverture : s'il l'était à la fermeture, le chargeur aurait déjà déchargé
     # puis rechargé le panneau, resté invisible et ouvert)
     "            if (GlobalStates.mediaControlsOpen) root.archriceClosing = true; // garde le panneau jusqu'à la fin de l'animation de fermeture\n"
     "        }\n"
     "    }\n"
     "    Timer {\n"
     "        id: archriceHoverClose\n"
     "        interval: 350\n"
     "        onTriggered: if (!GlobalStates.archriceMediaHovered && !GlobalStates.archricePopupHovered) GlobalStates.mediaControlsOpen = false\n"
     "    }\n"
     "    GlobalShortcut {\n        name: \"mediaControlsToggle\"\n"),
]

out = []
for rel, edits in EDITS.items():
    path = os.path.join(root, rel)
    with open(path, encoding="utf-8") as f:
        text = f.read()
    for old, new in edits:
        if new in text:
            continue
        if text.count(old) != 1:
            print(f"Lecteur multimédia : emplacement introuvable dans {rel} (end-4 a changé ?)")
            sys.exit(1)
        text = text.replace(old, new)
    out.append((path, text))
for path, text in out:
    with open(path, "w", encoding="utf-8") as f:
        f.write(text)
print("Lecteur multimédia : Spotify en priorité, un seul lecteur, à droite des espaces de travail")
