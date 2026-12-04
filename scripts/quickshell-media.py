#!/usr/bin/env python3
# ArchRice : lecteur multimédia de Quickshell (end-4) : un seul lecteur affiché, et Spotify
# en priorité quand plusieurs sources jouent en même temps (navigateur, Discord…).
# - services/MprisController.qml : le lecteur actif (barre, contrôles) préfère Spotify s'il joue
# - modules/ii/mediaControls/MediaControls.qml : n'affiche que ce lecteur actif
# - modules/ii/bar/BarContent.qml : lecteur à droite des espaces de travail, masqué si rien ne joue,
#   apparition façon Dynamic Island, survol = panneau du lecteur
# - modules/ii/mediaControls/MediaControls.qml : panneau centré sous le lecteur, ouvert au survol, animé
# - GlobalStates.qml : position et survol du lecteur
# - « Up next » : carte à 10 s de la fin d'un morceau Spotify (config/hypr/scripts/spotify-next.py)
# - carte du même style quand on branche / débranche le chargeur
# Usage : python3 scripts/quickshell-media.py [~/.config/quickshell/ii]
# Code de sortie 1 si end-4 a changé et qu'un emplacement n'est pas trouvé (rien n'est écrit).
import os
import sys

root = os.path.expanduser(sys.argv[1] if len(sys.argv) > 1 else "~/.config/quickshell/ii")

EDITS = {
    "services/MprisController.qml": [(
        "\tproperty MprisPlayer activePlayer: trackedPlayer ?? Mpris.players.values[0] ?? null;\n",
        "\t// ArchRice : Spotify s'il joue, sinon un lecteur qui joue, sinon Spotify même en pause,\n"
        "\t// sinon le dernier lecteur actif\n"
        "\tfunction isSpotify(player) {\n"
        "\t\treturn `${player?.identity ?? \"\"} ${player?.dbusName ?? \"\"}`.toLowerCase().includes(\"spotify\");\n"
        "\t}\n"
        "\tproperty MprisPlayer activePlayer: root.players.find(p => p.isPlaying && root.isSpotify(p))"
        " ?? root.players.find(p => p.isPlaying) ?? root.players.find(p => root.isSpotify(p))"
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
            // affiché si quelque chose joue, ou tant que Spotify est ouvert (même en pause)
            property bool playing: (MprisController.activePlayer?.isPlaying ?? false)
                || MprisController.players.some(p => MprisController.isSpotify(p))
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
            implicitWidth: 280 * Math.max(0, reveal)  // titre coupé avec « … » au-delà
            // centre du lecteur, en coordonnées de la barre (pour placer le panneau dessous)
            readonly property real centerX: middleSection.x + x + 140
            onCenterXChanged: GlobalStates.archriceMediaCenterX = centerX
            Component.onCompleted: GlobalStates.archriceMediaCenterX = centerX
            Media {
                Layout.fillWidth: true
                Layout.maximumWidth: 260
                // (BarGroup n'accepte que des éléments visuels : minuteur et survol vivent ici)
                Timer { id: archriceMediaHide; interval: 3000; onTriggered: archriceMediaGroup.shown = archriceMediaGroup.playing }
                // survol : ouvre le lecteur (pas pendant/juste après le glissement d'une notification)
                HoverHandler { onHoveredChanged: GlobalStates.archriceMediaHovered = hovered }
            }
            // mini visualiseur (cava, 5 barres), seulement pendant la lecture
            Item {
                id: archriceVisualizer
                readonly property bool live: MprisController.activePlayer?.isPlaying ?? false
                property var levels: [0, 0, 0, 0, 0]
                Layout.alignment: Qt.AlignVCenter
                Layout.rightMargin: 6
                implicitWidth: 5 * 3 + 4 * 2
                implicitHeight: 14
                opacity: live ? 1 : 0.4
                Behavior on opacity { NumberAnimation { duration: 300 } }
                Process {
                    running: archriceVisualizer.live
                    command: ["cava", "-p", Quickshell.env("HOME") + "/.config/hypr/scripts/cava-mini.conf"]
                    stdout: SplitParser {
                        onRead: data => {
                            const v = data.split(";").map(x => parseFloat(x)).filter(x => !isNaN(x));
                            if (v.length >= 5) archriceVisualizer.levels = v.slice(0, 5);
                        }
                    }
                    onRunningChanged: if (!running) archriceVisualizer.levels = [0, 0, 0, 0, 0]
                }
                Row {
                    anchors.centerIn: parent
                    spacing: 2
                    Repeater {
                        model: 5
                        Rectangle {
                            required property int index
                            anchors.verticalCenter: parent.verticalCenter
                            width: 3
                            radius: 1.5
                            height: Math.max(3, archriceVisualizer.height * Math.min(1, archriceVisualizer.levels[index] / 100))
                            color: Appearance.colors.colPrimary
                            Behavior on height { NumberAnimation { duration: 60 } }
                        }
                    }
                }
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
    # ouvert au survol : pas de capture du clavier/souris (le premier clic ailleurs ne sert pas à fermer),
    # mais inclus dans la capture d'une barre latérale ouverte, sinon il ne reçoit pas la souris
    ("                GlobalFocusGrab.addDismissable(panelWindow);\n",
     "                // ArchRice : ouvert au survol, il se ferme quand la souris s'en va\n"
     "                GlobalFocusGrab.addPersistent(panelWindow); // ArchRice : survolable barre latérale ouverte\n"),
    ("                GlobalFocusGrab.removeDismissable(panelWindow);\n",
     "                GlobalFocusGrab.removeDismissable(panelWindow);\n"
     "                GlobalFocusGrab.removePersistent(panelWindow); // ArchRice\n"),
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
     "            if (GlobalStates.archriceMediaHovered && MprisController.activePlayer && !GlobalStates.archriceNotifSwiping) {\n"
     "                archriceHoverClose.stop();\n"
     "                GlobalStates.mediaControlsOpen = true;\n"
     "            } else archriceHoverClose.restart();\n"
     "        }\n"
     "        // fin du glissement d'une notification (+ 1 s) : la souris est peut-être déjà sur le lecteur\n"
     "        function onArchriceNotifSwipingChanged() {\n"
     "            if (!GlobalStates.archriceNotifSwiping && GlobalStates.archriceMediaHovered && MprisController.activePlayer) {\n"
     "                archriceHoverClose.stop();\n"
     "                GlobalStates.mediaControlsOpen = true;\n"
     "            }\n"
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

UPNEXT = r'''    // ArchRice : « Up next » à 10 s de la fin d'un morceau Spotify : petite carte en haut à
    // droite, sans son, avec le prochain titre (file Spotify via config/hypr/scripts/spotify-next.py)
    // et un rond qui se vide seconde par seconde
    property real archriceUpNextLeft: 0
    property string archriceUpNextKey: ""
    property var archriceUpNext: ({})
    property bool archriceUpNextShown: false
    property real archriceUpNextReveal: archriceUpNextShown ? 1 : 0
    Behavior on archriceUpNextReveal { NumberAnimation { duration: 320; easing.type: Easing.OutCubic } }
    // Empilement avec la carte « Chargeur » : la plus récente en haut, l'autre glisse dessous
    property real archriceUpNextAt: 0
    onArchriceUpNextShownChanged: if (archriceUpNextShown) archriceUpNextAt = Date.now()
    property real archriceUpNextY: (archriceUpNextShown && archriceBatShown && archriceBatAt > archriceUpNextAt) ? 78 : 0
    Behavior on archriceUpNextY { NumberAnimation { duration: 320; easing.type: Easing.OutCubic } }
    Timer {
        interval: 1000
        repeat: true
        running: (MprisController.activePlayer?.isPlaying ?? false) && MprisController.isSpotify(MprisController.activePlayer)
        onRunningChanged: if (!running) root.archriceUpNextShown = false
        onTriggered: {
            const p = MprisController.activePlayer;
            p.positionChanged();
            const left = p.length - p.position;
            root.archriceUpNextLeft = left;
            const key = `${p.trackTitle}|${p.length}`;
            if (left > 0 && left <= 10.5 && p.length > 30 && root.archriceUpNextKey !== key) {
                root.archriceUpNextKey = key;
                archriceUpNextProc.running = true;
            }
            if (left > 11 || left <= 0.2) root.archriceUpNextShown = false;
        }
    }
    Process {
        id: archriceUpNextProc
        command: ["python3", "-I", Quickshell.env("HOME") + "/.config/hypr/scripts/spotify-next.py", "next"]
        stdout: StdioCollector {
            onStreamFinished: {
                try { root.archriceUpNext = JSON.parse(text); } catch (e) { root.archriceUpNext = {}; }
                root.archriceUpNextShown = !!root.archriceUpNext.title && root.archriceUpNextLeft > 0.5;
            }
        }
    }
    LazyLoader {
        active: root.archriceUpNextReveal > 0
        PanelWindow {
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "quickshell:upNext"
            anchors { top: true; right: true }
            margins { top: Appearance.sizes.barHeight + 8; right: 12 }
            implicitWidth: 330
            implicitHeight: 156 // place pour deux cartes empilées
            mask: Region { item: upNextCard } // seule la carte capte la souris

            ClippingRectangle {
                id: upNextCard
                width: parent.width - 10
                height: 68
                x: 5 + (1 - root.archriceUpNextReveal) * 40
                y: 5 + root.archriceUpNextY
                opacity: root.archriceUpNextReveal
                radius: Appearance.rounding.normal
                color: Appearance.colors.colBackgroundSurfaceContainer // discret
                // clic : la carte disparaît
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.archriceUpNextShown = false
                }

                // pochette entière et nette à gauche
                Image {
                    id: upNextArt
                    anchors { left: parent.left; top: parent.top; bottom: parent.bottom }
                    width: height
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    source: root.archriceUpNext.art ?? ""
                }
                RowLayout {
                    anchors.fill: parent
                    anchors.margins: 10
                    anchors.leftMargin: upNextArt.width + 12
                    spacing: 10
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 0
                        StyledText {
                            text: Translation.tr("Up next")
                            font.pixelSize: Appearance.font.pixelSize.smallest
                            color: Appearance.colors.colSubtext
                        }
                        StyledText {
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                            text: root.archriceUpNext.title ?? ""
                            font.weight: Font.Medium
                            color: Appearance.colors.colOnLayer1
                        }
                        StyledText {
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                            text: root.archriceUpNext.artist ?? ""
                            font.pixelSize: Appearance.font.pixelSize.smaller
                            color: Appearance.colors.colSubtext
                        }
                    }
                    Item {
                        implicitWidth: 34
                        implicitHeight: 34
                        CircularProgress {
                            anchors.centerIn: parent
                            implicitSize: 34
                            lineWidth: 3
                            value: Math.max(0, Math.min(1, root.archriceUpNextLeft / 10))
                            animationDuration: 1000
                            easingType: Easing.Linear
                        }
                        StyledText {
                            anchors.centerIn: parent
                            text: Math.max(0, Math.ceil(root.archriceUpNextLeft))
                            font.pixelSize: Appearance.font.pixelSize.smaller
                            color: Appearance.colors.colOnLayer1
                        }
                    }
                }
            }
        }
    }
'''

BATTERY_CARD = r'''    // ArchRice : petite carte comme « Up next » quand on branche / débranche le chargeur :
    // état, pourcentage, temps restant, anneau du niveau. 4 s, ou clic pour la fermer.
    // Avec « Up next » : la plus récente des deux en haut, l'autre glisse dessous.
    property bool archriceBatShown: false
    property bool archriceBatPlugged: Battery.archricePluggedStable
    property real archriceBatReveal: archriceBatShown ? 1 : 0
    Behavior on archriceBatReveal { NumberAnimation { duration: 320; easing.type: Easing.OutCubic } }
    property real archriceBatAt: 0
    onArchriceBatShownChanged: if (archriceBatShown) archriceBatAt = Date.now()
    property real archriceBatY: (archriceBatShown && archriceUpNextShown && archriceUpNextAt > archriceBatAt) ? 78 : 0
    Behavior on archriceBatY { NumberAnimation { duration: 320; easing.type: Easing.OutCubic } }
    function archriceDuration(sec) {
        if (!(sec > 0)) return "";
        const h = Math.floor(sec / 3600), m = Math.round((sec % 3600) / 60);
        return h > 0 ? `${h} h ${String(m).padStart(2, "0")}` : `${m} min`;
    }
    Connections {
        target: Battery
        // état stabilisé (scripts/quickshell-notifications.py) : une seule carte par branchement
        function onArchricePluggedStableChanged() {
            if (!Battery.available) return;
            root.archriceBatPlugged = Battery.archricePluggedStable;
            root.archriceBatShown = true;
            archriceBatHide.restart();
        }
    }
    Timer { id: archriceBatHide; interval: 4000; onTriggered: root.archriceBatShown = false }
    LazyLoader {
        active: root.archriceBatReveal > 0
        PanelWindow {
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "quickshell:batteryCard"
            anchors { top: true; right: true }
            margins { top: Appearance.sizes.barHeight + 8; right: 12 }
            implicitWidth: 330
            implicitHeight: 156 // place pour deux cartes empilées
            mask: Region { item: batCard } // seule la carte capte la souris

            ClippingRectangle {
                id: batCard
                width: parent.width - 10
                height: 68
                x: 5 + (1 - root.archriceBatReveal) * 40
                y: 5 + root.archriceBatY
                opacity: root.archriceBatReveal
                radius: Appearance.rounding.normal
                color: Appearance.colors.colBackgroundSurfaceContainer
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.archriceBatShown = false
                }
                // carré d'icône à gauche, à la place de la pochette
                Rectangle {
                    id: batIconBox
                    anchors { left: parent.left; top: parent.top; bottom: parent.bottom }
                    width: height
                    color: root.archriceBatPlugged ? Appearance.colors.colPrimaryContainer : Appearance.colors.colSecondaryContainer
                    MaterialSymbol {
                        anchors.centerIn: parent
                        text: root.archriceBatPlugged ? "bolt" : "battery_horiz_075"
                        iconSize: 30
                        fill: 1
                        color: root.archriceBatPlugged ? Appearance.colors.colOnPrimaryContainer : Appearance.colors.colOnSecondaryContainer
                    }
                }
                RowLayout {
                    anchors.fill: parent
                    anchors.margins: 10
                    anchors.leftMargin: batIconBox.width + 12
                    spacing: 10
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 0
                        StyledText {
                            text: root.archriceBatPlugged ? "Chargeur" : "Batterie"
                            font.pixelSize: Appearance.font.pixelSize.smallest
                            color: Appearance.colors.colSubtext
                        }
                        StyledText {
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                            text: root.archriceBatPlugged ? "Branché" : "Sur batterie"
                            font.weight: Font.Medium
                            color: Appearance.colors.colOnLayer1
                        }
                        StyledText {
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                            readonly property string batLine: root.archriceBatPlugged
                                ? (Battery.isCharging && root.archriceDuration(Battery.timeToFull) ? `plein dans ${root.archriceDuration(Battery.timeToFull)}`
                                   : (Battery.isCharging ? "en charge" : "charge en pause"))
                                : (root.archriceDuration(Battery.timeToEmpty) ? `environ ${root.archriceDuration(Battery.timeToEmpty)}` : "autonomie en calcul…")
                            text: batLine
                            font.pixelSize: Appearance.font.pixelSize.smaller
                            color: Appearance.colors.colSubtext
                        }
                    }
                    Item {
                        implicitWidth: 38
                        implicitHeight: 38
                        CircularProgress {
                            anchors.centerIn: parent
                            implicitSize: 38
                            lineWidth: 3
                            value: Math.max(0, Math.min(1, Battery.percentage))
                        }
                        StyledText {
                            anchors.centerIn: parent
                            text: Math.round(Battery.percentage * 100)
                            font.pixelSize: Appearance.font.pixelSize.smaller
                            color: Appearance.colors.colOnLayer1
                        }
                    }
                }
            }
        }
    }
'''

EDITS["modules/ii/mediaControls/MediaControls.qml"].append(
    ("import Quickshell.Wayland\n", "import Quickshell.Wayland\nimport Quickshell.Widgets // ArchRice\nimport Qt5Compat.GraphicalEffects // ArchRice\n"))
EDITS["modules/ii/mediaControls/MediaControls.qml"].append((
    "    GlobalShortcut {\n        name: \"mediaControlsOpen\"\n",
    UPNEXT + BATTERY_CARD + "    GlobalShortcut {\n        name: \"mediaControlsOpen\"\n",
))

# Barre : le groupe horloge (heure, boutons, batterie) prend la largeur de son contenu au lieu
# d'une largeur fixe de 360 px, pour laisser la place à la météo à droite.
EDITS["modules/ii/bar/BarContent.qml"].append((
    "            id: rightCenterGroup\n            anchors.verticalCenter: parent.verticalCenter\n"
    "            implicitWidth: root.centerSideModuleWidth\n",
    "            id: rightCenterGroup\n            anchors.verticalCenter: parent.verticalCenter\n"
    "            implicitWidth: rightCenterGroupContent.implicitWidth + 12 // ArchRice : largeur du contenu\n",
))

# Barre : la météo rejoint le bloc central (espaces, lecteur, horloge, météo), centré dans la
# barre ; celle du côté droit est désactivée
EDITS["modules/ii/bar/BarContent.qml"].append((
    "            Loader {\n                Layout.leftMargin: 4\n                active: Config.options.bar.weather.enable\n",
    "            Loader {\n                Layout.leftMargin: 4\n                active: false // ArchRice : météo dans le bloc central\n",
))
EDITS["modules/ii/bar/BarContent.qml"].append((
    "    }\n\n    FocusedScrollMouseArea { // Right side | scroll to change volume\n",
    "        // ArchRice : météo à la fin du bloc central\n"
    "        Loader {\n"
    "            anchors.verticalCenter: parent.verticalCenter\n"
    "            active: Config.options.bar.weather.enable\n"
    "            sourceComponent: BarGroup {\n"
    "                WeatherBar {}\n"
    "            }\n"
    "        }\n"
    "    }\n\n    FocusedScrollMouseArea { // Right side | scroll to change volume\n",
))

EDITS["modules/ii/bar/BarContent.qml"].append(
    ("import Quickshell.Services.UPower\n", "import Quickshell.Services.UPower\nimport Quickshell.Widgets // ArchRice\n"))
EDITS["modules/ii/bar/BarContent.qml"].append(
    ("import Quickshell.Widgets // ArchRice\n", "import Quickshell.Widgets // ArchRice\nimport Quickshell.Io // ArchRice : cava\n"))

# Barre : groupe RAM/CPU retiré (place pour le lecteur et la météo)
EDITS["modules/ii/bar/BarContent.qml"].append((
    "            id: leftCenterGroup\n            anchors.verticalCenter: parent.verticalCenter\n",
    "            id: leftCenterGroup\n            visible: false // ArchRice : RAM/CPU retirés\n            anchors.verticalCenter: parent.verticalCenter\n",
))

# Barre : plus de réglage du volume / de la luminosité à la molette sur les côtés (ni l'indice)
EDITS["modules/ii/bar/BarContent.qml"] += [
    ("        onScrollDown: Brightness.decreaseBrightness()\n        onScrollUp: Brightness.increaseBrightness()\n",
     "        // ArchRice : pas de luminosité à la molette\n"),
    ("        onScrollDown: Audio.decrementVolume();\n        onScrollUp: Audio.incrementVolume();\n",
     "        // ArchRice : pas de volume à la molette\n"),
    ("        ScrollHint {\n            reveal: barLeftSideMouseArea.hovered\n",
     "        ScrollHint {\n            reveal: false // ArchRice\n"),
    ("        ScrollHint {\n            reveal: barRightSideMouseArea.hovered\n            icon: \"volume_up\"\n",
     "        ScrollHint {\n            reveal: false // ArchRice\n            icon: \"volume_up\"\n"),
]

# Lecteur : en déplaçant la barre, la bulle affiche le temps visé (1:23) au lieu d'un pourcentage
EDITS["modules/ii/mediaControls/PlayerControl.qml"] = [(
    "                                    value: root.player?.position / root.player?.length\n"
    "                                    onMoved: {\n",
    "                                    value: root.player?.position / root.player?.length\n"
    "                                    tooltipContent: StringUtils.friendlyTimeForSeconds(value * (root.player?.length ?? 0)) // ArchRice\n"
    "                                    onMoved: {\n")]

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
