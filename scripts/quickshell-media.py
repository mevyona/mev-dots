#!/usr/bin/env python3
# ArchRice : lecteur multimédia de Quickshell (end-4) : un seul lecteur affiché, et Spotify
# en priorité quand plusieurs sources jouent en même temps (navigateur, Discord…).
# - services/MprisController.qml : le lecteur actif (barre, contrôles) préfère Spotify s'il joue
# - modules/ii/mediaControls/MediaControls.qml : n'affiche que ce lecteur actif
# - modules/ii/bar/BarContent.qml : lecteur à droite des espaces de travail, masqué si rien ne joue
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
""", """        // ArchRice : lecteur multimédia à droite des espaces de travail, masqué si rien ne joue
        // (après 3 s sans lecture : pas de clignotement entre deux morceaux)
        BarGroup {
            id: archriceMediaGroup
            property bool playing: MprisController.activePlayer?.isPlaying ?? false
            property bool shown: playing
            onPlayingChanged: if (playing) shown = true; else archriceMediaHide.restart()
            visible: shown && root.useShortenedForm < 2
            anchors.verticalCenter: parent.verticalCenter
            implicitWidth: root.centerSideModuleWidth
            Media {
                Layout.fillWidth: true
                // (BarGroup n'accepte que des éléments visuels : le minuteur vit ici)
                Timer { id: archriceMediaHide; interval: 3000; onTriggered: archriceMediaGroup.shown = archriceMediaGroup.playing }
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
