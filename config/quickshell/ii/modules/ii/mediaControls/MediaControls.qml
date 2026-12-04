pragma ComponentBehavior: Bound
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Services.Mpris
import Quickshell.Wayland
import Quickshell.Widgets // ArchRice
import Qt5Compat.GraphicalEffects // ArchRice
import Quickshell.Hyprland

Scope {
    id: root
    property bool visible: false
    readonly property MprisPlayer activePlayer: MprisController.activePlayer
    readonly property var realPlayers: MprisController.players
    readonly property var meaningfulPlayers: filterDuplicatePlayers(realPlayers)
    readonly property real osdWidth: Appearance.sizes.osdWidth
    readonly property real widgetWidth: Appearance.sizes.mediaControlsWidth
    readonly property real widgetHeight: Appearance.sizes.mediaControlsHeight
    property real popupRounding: Appearance.rounding.screenRounding - Appearance.sizes.hyprlandGapsOut + 1
    property list<real> visualizerPoints: []

    function filterDuplicatePlayers(players) {
        let filtered = [];
        let used = new Set();

        for (let i = 0; i < players.length; ++i) {
            if (used.has(i))
                continue;
            let p1 = players[i];
            let group = [i];

            // Find duplicates by trackTitle prefix
            for (let j = i + 1; j < players.length; ++j) {
                let p2 = players[j];
                if (p1.trackTitle && p2.trackTitle && (p1.trackTitle.includes(p2.trackTitle) || p2.trackTitle.includes(p1.trackTitle)) || (p1.position - p2.position <= 2 && p1.length - p2.length <= 2)) {
                    group.push(j);
                }
            }

            // Pick the one with non-empty trackArtUrl, or fallback to the first
            let chosenIdx = group.find(idx => players[idx].trackArtUrl && players[idx].trackArtUrl.length > 0);
            if (chosenIdx === undefined)
                chosenIdx = group[0];

            filtered.push(players[chosenIdx]);
            group.forEach(idx => used.add(idx));
        }
        return filtered;
    }

    Process {
        id: cavaProc
        running: mediaControlsLoader.active
        onRunningChanged: {
            if (!cavaProc.running) {
                root.visualizerPoints = [];
            }
        }
        command: ["cava", "-p", `${FileUtils.trimFileProtocol(Directories.scriptPath)}/cava/raw_output_config.txt`]
        stdout: SplitParser {
            onRead: data => {
                // Parse `;`-separated values into the visualizerPoints array
                let points = data.split(";").map(p => parseFloat(p.trim())).filter(p => !isNaN(p));
                root.visualizerPoints = points;
            }
        }
    }

    Loader {
        id: mediaControlsLoader
        active: GlobalStates.mediaControlsOpen || root.archriceClosing // ArchRice
        onActiveChanged: {
            if (!mediaControlsLoader.active && root.realPlayers.length === 0) {
                GlobalStates.mediaControlsOpen = false;
            }
        }

        sourceComponent: PanelWindow {
            id: panelWindow
            visible: true

            exclusionMode: ExclusionMode.Ignore
            exclusiveZone: 0
            implicitWidth: root.widgetWidth
            implicitHeight: playerColumnLayout.implicitHeight
            color: "transparent"
            WlrLayershell.namespace: "quickshell:mediaControls"

            anchors {
                top: !Config.options.bar.bottom || Config.options.bar.vertical
                bottom: Config.options.bar.bottom && !Config.options.bar.vertical
                left: !(Config.options.bar.vertical && Config.options.bar.bottom)
                right: Config.options.bar.vertical && Config.options.bar.bottom
            }
            margins {
                top: Config.options.bar.vertical ? ((panelWindow.screen.height / 2) - widgetHeight * 1.5) : Appearance.sizes.barHeight
                bottom: Appearance.sizes.barHeight
                left: Config.options.bar.vertical ? Appearance.sizes.barHeight
                    : GlobalStates.archriceMediaCenterX > 0 ? Math.max(0, GlobalStates.archriceMediaCenterX - widgetWidth / 2) // ArchRice
                    : ((panelWindow.screen.width / 2) - (osdWidth / 2) - widgetWidth)
                right: Appearance.sizes.barHeight
            }

            // ArchRice : pas de masque (l'animation le figeait à sa taille de départ)

            Component.onCompleted: {
                // ArchRice : ouvert au survol, il se ferme quand la souris s'en va
                GlobalFocusGrab.addPersistent(panelWindow); // ArchRice : survolable barre latérale ouverte
            }
            Component.onDestruction: {
                GlobalFocusGrab.removeDismissable(panelWindow);
                GlobalFocusGrab.removePersistent(panelWindow); // ArchRice
            }
            Connections {
                target: GlobalFocusGrab
                function onDismissed() {
                    GlobalStates.mediaControlsOpen = false;
                }
            }

            ColumnLayout {
                id: playerColumnLayout
                anchors.fill: parent
                spacing: -Appearance.sizes.elevationMargin // Shadow overlap okay
                // ArchRice : animation façon Dynamic Island
                property real reveal: 0
                Component.onCompleted: reveal = Qt.binding(() => GlobalStates.mediaControlsOpen ? 1 : 0)
                onRevealChanged: if (reveal <= 0 && !GlobalStates.mediaControlsOpen) root.archriceClosing = false
                Behavior on reveal {
                    NumberAnimation {
                        duration: GlobalStates.mediaControlsOpen ? 480 : 240
                        easing.type: GlobalStates.mediaControlsOpen ? Easing.OutBack : Easing.InCubic
                        easing.overshoot: 1.4
                    }
                }
                opacity: Math.min(1, reveal * 1.6)
                transform: Scale {
                    origin.x: playerColumnLayout.width / 2
                    origin.y: 0
                    xScale: 0.35 + 0.65 * playerColumnLayout.reveal
                    yScale: 0.08 + 0.92 * playerColumnLayout.reveal
                }
                HoverHandler { onHoveredChanged: GlobalStates.archricePopupHovered = hovered }

                Repeater {
                    model: ScriptModel {
                        // ArchRice : un seul lecteur, celui choisi par MprisController
                        values: MprisController.activePlayer ? [MprisController.activePlayer] : root.realPlayers.slice(0, 1)
                    }
                    delegate: PlayerControl {
                        required property MprisPlayer modelData
                        player: modelData
                        visualizerPoints: root.visualizerPoints
                        implicitWidth: root.widgetWidth
                        implicitHeight: root.widgetHeight
                        radius: root.popupRounding
                    }
                }

                Item {
                    // No player placeholder
                    Layout.alignment: {
                        if (panelWindow.anchors.left)
                            return Qt.AlignLeft;
                        if (panelWindow.anchors.right)
                            return Qt.AlignRight;
                        return Qt.AlignHCenter;
                    }
                    Layout.leftMargin: Appearance.sizes.hyprlandGapsOut
                    Layout.rightMargin: Appearance.sizes.hyprlandGapsOut
                    visible: root.meaningfulPlayers.length === 0
                    implicitWidth: placeholderBackground.implicitWidth + Appearance.sizes.elevationMargin
                    implicitHeight: placeholderBackground.implicitHeight + Appearance.sizes.elevationMargin

                    StyledRectangularShadow {
                        target: placeholderBackground
                    }

                    Rectangle {
                        id: placeholderBackground
                        anchors.centerIn: parent
                        color: Appearance.colors.colLayer0
                        radius: root.popupRounding
                        property real padding: 20
                        implicitWidth: placeholderLayout.implicitWidth + padding * 2
                        implicitHeight: placeholderLayout.implicitHeight + padding * 2

                        ColumnLayout {
                            id: placeholderLayout
                            anchors.centerIn: parent

                            StyledText {
                                text: Translation.tr("No active player")
                                font.pixelSize: Appearance.font.pixelSize.large
                            }
                            StyledText {
                                color: Appearance.colors.colSubtext
                                text: Translation.tr("Make sure your player has MPRIS support\nor try turning off duplicate player filtering")
                                font.pixelSize: Appearance.font.pixelSize.small
                            }
                        }
                    }
                }
            }
        }
    }

    IpcHandler {
        target: "mediaControls"

        function toggle(): void {
            mediaControlsLoader.active = !mediaControlsLoader.active;
            if (mediaControlsLoader.active)
                Notifications.timeoutAll();
        }

        function close(): void {
            mediaControlsLoader.active = false;
        }

        function open(): void {
            mediaControlsLoader.active = true;
            Notifications.timeoutAll();
        }
    }

    // ArchRice : ouverture au survol du lecteur de la barre, fermeture quand la souris s'en va
    property bool archriceClosing: false
    Connections {
        target: GlobalStates
        function onArchriceMediaHoveredChanged() {
            if (GlobalStates.archriceMediaHovered && MprisController.activePlayer && !GlobalStates.archriceNotifSwiping) {
                archriceHoverClose.stop();
                GlobalStates.mediaControlsOpen = true;
            } else archriceHoverClose.restart();
        }
        // fin du glissement d'une notification (+ 1 s) : la souris est peut-être déjà sur le lecteur
        function onArchriceNotifSwipingChanged() {
            if (!GlobalStates.archriceNotifSwiping && GlobalStates.archriceMediaHovered && MprisController.activePlayer) {
                archriceHoverClose.stop();
                GlobalStates.mediaControlsOpen = true;
            }
        }
        function onArchricePopupHoveredChanged() {
            if (GlobalStates.archricePopupHovered) archriceHoverClose.stop(); else archriceHoverClose.restart();
        }
        function onMediaControlsOpenChanged() {
            if (GlobalStates.mediaControlsOpen) root.archriceClosing = true; // garde le panneau jusqu'à la fin de l'animation de fermeture
        }
    }
    Timer {
        id: archriceHoverClose
        interval: 350
        onTriggered: if (!GlobalStates.archriceMediaHovered && !GlobalStates.archricePopupHovered) GlobalStates.mediaControlsOpen = false
    }
    GlobalShortcut {
        name: "mediaControlsToggle"
        description: "Toggles media controls on press"

        onPressed: {
            GlobalStates.mediaControlsOpen = !GlobalStates.mediaControlsOpen;
        }
    }
    // ArchRice : « Up next » à 10 s de la fin d'un morceau Spotify : petite carte en haut à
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
    // ArchRice : petite carte comme « Up next » quand on branche / débranche le chargeur :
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
        // état stabilisé : une seule carte par branchement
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
    GlobalShortcut {
        name: "mediaControlsOpen"
        description: "Opens media controls on press"

        onPressed: {
            GlobalStates.mediaControlsOpen = true;
        }
    }
    GlobalShortcut {
        name: "mediaControlsClose"
        description: "Closes media controls on press"

        onPressed: {
            GlobalStates.mediaControlsOpen = false;
        }
    }
}
