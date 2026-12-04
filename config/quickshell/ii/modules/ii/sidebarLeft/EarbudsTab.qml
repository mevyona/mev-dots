// ArchRice : onglet « Earbuds » de la barre de gauche (SUPER + A), affiché seulement
// quand les écouteurs sont connectés ; textes en anglais passés par Translation.tr (langue du système) : réduction de bruit,
// transparence, mode jeu et batterie par côté des écouteurs QCY, comme l'appli Android.
// Même style que la barre de droite (tuiles des réglages rapides, curseur, puces).
// Inséré dans SidebarLeftContent.qml par scripts/quickshell-earbuds.py.
// Les données passent par ~/.config/hypr/scripts/earbuds.py (Bluetooth basse consommation).
// Seul le contenu à partir de la ligne « Item { » est inséré (pas de « component » interne).
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets

Item {
    id: budsTab

    readonly property string script: Quickshell.env("HOME") + "/.config/hypr/scripts/earbuds.py"
    property var st: ({})
    readonly property bool linked: st.connected === true
    readonly property var anc: st.anc ?? ({ mode: "off" })
    readonly property var sceneList: [
        { id: "indoor", name: Translation.tr("Indoor"), levels: true },
        { id: "commute", name: Translation.tr("Commute"), levels: true },
        { id: "noisy", name: Translation.tr("Noisy"), levels: true },
        { id: "wind", name: Translation.tr("Wind"), levels: false },
        { id: "adaptive", name: Translation.tr("Adaptive"), levels: false }
    ]
    readonly property var currentScene: sceneList.find(s => s.id === anc.scene) ?? sceneList[2]
    property string refused: ""
    readonly property string imgDir: "file://" + Quickshell.env("HOME") + "/.local/share/archrice/earbuds/"
    // Photos absentes : téléchargement (une seule fois) au premier affichage de l'onglet
    Process {
        running: budsTab.visible
        command: [Quickshell.env("HOME") + "/.config/hypr/scripts/earbuds-images.sh"]
    }

    // Le lien n'est ouvert que barre ouverte ; une ligne JSON par changement d'état
    Process {
        running: GlobalStates.sidebarLeftOpen && budsTab.visible
        command: [budsTab.script, "watch"]
        stdout: SplitParser {
            onRead: data => {
                try {
                    const d = JSON.parse(data);
                    if (budsTab.pending && d.anc && JSON.stringify(d.anc) !== budsTab.pending) {
                        budsTab.refused = "";
                    }
                    budsTab.st = d;
                } catch (e) {}
            }
        }
    }

    // Commande envoyée : si l'état ne bouge pas, les écouteurs l'ont refusée
    property string pending: ""
    Timer {
        id: refuseCheck
        interval: 2500
        onTriggered: {
            if (budsTab.pending && JSON.stringify(budsTab.anc) === budsTab.pending)
                budsTab.refused = Translation.tr("The earbuds refused: wear both of them");
            budsTab.pending = "";
        }
    }
    Timer { running: budsTab.refused !== ""; interval: 6000; onTriggered: budsTab.refused = "" }

    function send(args) {
        if (args[0] === "anc") {
            pending = JSON.stringify(anc);
            refuseCheck.restart();
        }
        Quickshell.execDetached([script, ...args]);
    }

    function sideText(b) {
        return (b && b.level > 0) ? `${b.level} %` : "—";
    }

    Flickable {
        anchors.fill: parent
        anchors.margins: 12
        contentHeight: col.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        ColumnLayout {
            id: col
            width: parent.width
            spacing: 10

            // En-tête : nom et état, comme la ligne du haut de la barre de droite
            RowLayout {
                Layout.fillWidth: true
                Layout.leftMargin: 4
                spacing: 10
                MaterialSymbol {
                    text: "earbuds"
                    iconSize: 26
                    fill: budsTab.linked ? 1 : 0
                    color: Appearance.colors.colOnLayer1
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: -2
                    StyledText {
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        text: budsTab.st.name ?? Translation.tr("Earbuds")
                        font.pixelSize: Appearance.font.pixelSize.large
                        color: Appearance.colors.colOnLayer1
                    }
                    StyledText {
                        text: budsTab.linked ? (budsTab.st.profile === "call" ? Translation.tr("Connected · call quality") : Translation.tr("Connected")) : Translation.tr("Connecting…")
                        font.pixelSize: Appearance.font.pixelSize.smaller
                        color: Appearance.colors.colSubtext
                    }
                }
            }

            // Batterie façon macOS : photo de chaque écouteur, pourcentage et niveau dessous
            // (photos téléchargées depuis le site QCY par earbuds-images.sh, pas dans le dépôt)
            Rectangle {
                visible: budsTab.linked
                Layout.fillWidth: true
                implicitHeight: 178
                radius: Appearance.rounding.normal
                color: Appearance.colors.colLayer1
                RowLayout {
                    anchors.fill: parent
                    anchors.margins: 12
                    spacing: 8
                    Repeater {
                        model: [
                            { k: "left", label: Translation.tr("Left"), img: "bud-left.png" },
                            { k: "right", label: Translation.tr("Right"), img: "bud-right.png" },
                            // boîtier : jamais transmis par le firmware 2.0.6 (QCYKit), affiché s'il l'est un jour
                            ...((budsTab.st.battery?.case?.level ?? 0) > 0 ? [{ k: "case", label: Translation.tr("Case"), img: "case.png" }] : [])
                        ]
                        // colonnes de même largeur (conteneur sans largeur minimale), contenu centré
                        delegate: Item {
                            id: side
                            required property var modelData
                            readonly property var b: budsTab.st.battery?.[modelData.k]
                            readonly property bool active: (b?.level ?? 0) > 0
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            Layout.preferredWidth: 1
                          ColumnLayout {
                            anchors.centerIn: parent
                            spacing: 4
                            Image {
                                Layout.alignment: Qt.AlignHCenter
                                Layout.preferredHeight: 100
                                Layout.preferredWidth: 100
                                fillMode: Image.PreserveAspectFit
                                mipmap: true
                                cache: false // photos régénérées par earbuds-images.sh --force
                                source: budsTab.imgDir + side.modelData.img
                                opacity: side.active ? 1 : 0.35
                                MaterialSymbol { // si les photos ne sont pas (encore) là
                                    anchors.centerIn: parent
                                    visible: parent.status !== Image.Ready
                                    text: "earbuds"
                                    iconSize: 48
                                    color: Appearance.colors.colSubtext
                                }
                            }
                            RowLayout {
                                Layout.alignment: Qt.AlignHCenter
                                spacing: 2
                                MaterialSymbol {
                                    visible: side.b?.charging ?? false
                                    text: "bolt"
                                    iconSize: 16
                                    fill: 1
                                    color: Appearance.colors.colPrimary
                                }
                                StyledText {
                                    text: side.active ? `${side.b.level} %` : "—"
                                    font.pixelSize: Appearance.font.pixelSize.large
                                    font.weight: Font.Medium
                                    color: Appearance.colors.colOnLayer1
                                }
                            }
                            Rectangle { // niveau
                                Layout.alignment: Qt.AlignHCenter
                                Layout.preferredWidth: 70
                                Layout.preferredHeight: 4
                                radius: 2
                                color: Appearance.colors.colSecondaryContainer
                                Rectangle {
                                    width: parent.width * Math.min(1, (side.b?.level ?? 0) / 100)
                                    height: parent.height
                                    radius: 2
                                    color: (side.b?.level ?? 0) <= 20 ? Appearance.colors.colError : Appearance.colors.colPrimary
                                }
                            }
                            StyledText {
                                Layout.alignment: Qt.AlignHCenter
                                text: side.active ? side.modelData.label : Translation.tr("%1 · not in use").arg(side.modelData.label)
                                font.pixelSize: Appearance.font.pixelSize.smaller
                                color: Appearance.colors.colSubtext
                            }
                        }
                          }
                    }
                }
            }

            // Mode sonore : panneau comme les réglages rapides de droite (tuiles colLayer2 sur colLayer1)
            Rectangle {
                visible: budsTab.linked
                Layout.fillWidth: true
                implicitHeight: modeCol.implicitHeight + 20
                radius: Appearance.rounding.normal
                color: Appearance.colors.colLayer1
                ColumnLayout {
                    id: modeCol
                    anchors { fill: parent; margins: 10 }
                    spacing: 8
                // Mode sonore : tuiles comme les réglages rapides de droite
                StyledText {
                    visible: budsTab.linked
                    Layout.leftMargin: 4
                    Layout.topMargin: 4
                    text: Translation.tr("Sound mode")
                    font.pixelSize: Appearance.font.pixelSize.small
                    color: Appearance.colors.colSubtext
                }
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6
                    Repeater {
                        model: [
                            { id: "anc", name: Translation.tr("ANC"), icon: "noise_control_on", args: ["anc", "noisy", "3"] },
                            { id: "transparency", name: Translation.tr("Transparency"), icon: "hearing", args: ["anc", "transparency", "3"] },
                            { id: "off", name: Translation.tr("Off"), icon: "noise_control_off", args: ["anc", "off"] }
                        ]
                        delegate: GroupButton {
                            id: tile
                            required property var modelData
                            Layout.fillWidth: true
                            Layout.preferredWidth: 1 // tuiles de même largeur
                            baseHeight: 72
                            bounce: false
                            toggled: budsTab.anc.mode === modelData.id
                            colBackground: Appearance.colors.colLayer2
                            colBackgroundHover: Appearance.colors.colLayer2Hover
                            colBackgroundActive: Appearance.colors.colLayer2Active
                            buttonRadius: toggled ? Appearance.rounding.large : Appearance.rounding.full
                            buttonRadiusPressed: Appearance.rounding.normal
                            onClicked: if (!toggled) budsTab.send(modelData.args)
                            contentItem: ColumnLayout {
                                spacing: 2
                                MaterialSymbol {
                                    Layout.alignment: Qt.AlignHCenter
                                    text: tile.modelData.icon
                                    iconSize: 24
                                    fill: tile.toggled ? 1 : 0
                                    color: tile.toggled ? Appearance.colors.colOnPrimary : Appearance.colors.colOnLayer2
                                }
                                StyledText {
                                    Layout.alignment: Qt.AlignHCenter
                                    text: tile.modelData.name
                                    font.pixelSize: Appearance.font.pixelSize.smaller
                                    font.weight: 600
                                    color: tile.toggled ? Appearance.colors.colOnPrimary : Appearance.colors.colOnLayer2
                                }
                            }
                        }
                    }
                }

                // Réduction : scène et niveau
                Flow {
                    visible: budsTab.anc.mode === "anc"
                    Layout.fillWidth: true
                    spacing: 6
                    Repeater {
                        model: budsTab.sceneList
                        delegate: GroupButton {
                            id: chip
                            required property var modelData
                            bounce: false
                            horizontalPadding: 14
                            baseHeight: 34
                            toggled: budsTab.anc.scene === modelData.id
                            colBackground: Appearance.colors.colLayer2
                            colBackgroundHover: Appearance.colors.colLayer2Hover
                            colBackgroundActive: Appearance.colors.colLayer2Active
                            buttonRadius: Appearance.rounding.full
                            onClicked: budsTab.send(["anc", modelData.id, String(Math.max(1, budsTab.anc.level || 3))])
                            contentItem: StyledText {
                                text: chip.modelData.name
                                horizontalAlignment: Text.AlignHCenter
                                font.pixelSize: Appearance.font.pixelSize.small
                                color: chip.toggled ? Appearance.colors.colOnPrimary : Appearance.colors.colOnLayer2
                            }
                        }
                    }
                }
                RowLayout {
                    visible: budsTab.anc.mode === "anc" && budsTab.currentScene.levels
                    Layout.fillWidth: true
                    spacing: 6
                    StyledText {
                        Layout.leftMargin: 4
                        text: Translation.tr("Strength")
                        font.pixelSize: Appearance.font.pixelSize.small
                        color: Appearance.colors.colSubtext
                    }
                    Repeater {
                        model: [1, 2, 3]
                        delegate: GroupButton {
                            id: lvl
                            required property int modelData
                            Layout.fillWidth: true
                            bounce: false
                            baseHeight: 34
                            toggled: budsTab.anc.level === modelData
                            colBackground: Appearance.colors.colLayer2
                            colBackgroundHover: Appearance.colors.colLayer2Hover
                            colBackgroundActive: Appearance.colors.colLayer2Active
                            buttonRadius: Appearance.rounding.full
                            onClicked: budsTab.send(["anc", budsTab.currentScene.id, String(modelData)])
                            contentItem: StyledText {
                                text: lvl.modelData
                                horizontalAlignment: Text.AlignHCenter
                                color: lvl.toggled ? Appearance.colors.colOnPrimary : Appearance.colors.colOnLayer2
                            }
                        }
                    }
                }

                // Transparence : intensité 1 à 6 (curseur de la barre de droite) et voix
                Rectangle {
                    visible: budsTab.anc.mode === "transparency"
                    Layout.fillWidth: true
                    implicitHeight: transCol.implicitHeight + 8
                    radius: Appearance.rounding.normal
                    color: Appearance.colors.colLayer2
                    ColumnLayout {
                        id: transCol
                        anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter }
                        anchors.leftMargin: 12
                        anchors.rightMargin: 8
                        spacing: 0
                        StyledSlider {
                            id: transSlider
                            Layout.fillWidth: true
                            enabled: !budsTab.anc.voice
                            opacity: enabled ? 1 : 0.4
                            configuration: StyledSlider.Configuration.M
                            from: 1
                            to: 6
                            stepSize: 1
                            snapMode: Slider.SnapAlways
                            usePercentTooltip: false
                            stopIndicatorValues: []
                            value: budsTab.anc.voice ? 3 : Math.max(1, budsTab.anc.level ?? 3)
                            onPressedChanged: if (!pressed) budsTab.send(["anc", "transparency", String(Math.round(value))])
                            MaterialSymbol {
                                anchors { verticalCenter: parent.verticalCenter; right: parent.right; rightMargin: 8 }
                                text: "hearing"
                                iconSize: 20
                                color: transSlider.value >= 5.5 ? Appearance.colors.colOnPrimary : Appearance.colors.colOnSecondaryContainer
                            }
                        }
                    }
                }
                GroupButton {
                    id: voiceTile
                    visible: budsTab.anc.mode === "transparency"
                    Layout.fillWidth: true
                    bounce: false
                    baseHeight: 52
                    toggled: budsTab.anc.voice === true
                    colBackground: Appearance.colors.colLayer2
                    colBackgroundHover: Appearance.colors.colLayer2Hover
                    colBackgroundActive: Appearance.colors.colLayer2Active
                    buttonRadius: toggled ? Appearance.rounding.large : Appearance.rounding.full
                    onClicked: budsTab.send(toggled ? ["anc", "transparency", "3"] : ["anc", "voice"])
                    contentItem: RowLayout {
                        spacing: 10
                        MaterialSymbol {
                            Layout.leftMargin: 8
                            text: "record_voice_over"
                            iconSize: 22
                            fill: voiceTile.toggled ? 1 : 0
                            color: voiceTile.toggled ? Appearance.colors.colOnPrimary : Appearance.colors.colOnLayer2
                        }
                        StyledText {
                            Layout.fillWidth: true
                            text: Translation.tr("Voice enhancement")
                            font.weight: 600
                            font.pixelSize: Appearance.font.pixelSize.small
                            color: voiceTile.toggled ? Appearance.colors.colOnPrimary : Appearance.colors.colOnLayer2
                        }
                    }
                }

                }
            }

            // Mode jeu (latence réduite)
            GroupButton {
                id: gameTile
                visible: budsTab.linked
                Layout.fillWidth: true
                Layout.topMargin: 4
                bounce: false
                baseHeight: 56
                toggled: budsTab.st.game === true
                colBackground: Appearance.colors.colLayer1
                colBackgroundHover: Appearance.colors.colLayer1Hover
                colBackgroundActive: Appearance.colors.colLayer1Active
                buttonRadius: toggled ? Appearance.rounding.large : Appearance.rounding.full
                onClicked: {
                    budsTab.st = Object.assign({}, budsTab.st, { game: !toggled });
                    budsTab.send(["game", toggled ? "on" : "off"]);
                }
                contentItem: RowLayout {
                    spacing: 10
                    MaterialSymbol {
                        Layout.leftMargin: 8
                        text: "sports_esports"
                        iconSize: 22
                        fill: gameTile.toggled ? 1 : 0
                        color: gameTile.toggled ? Appearance.colors.colOnPrimary : Appearance.colors.colOnLayer1
                    }
                    ColumnLayout {
                        spacing: -2
                        StyledText {
                            text: Translation.tr("Game mode")
                            font.weight: 600
                            font.pixelSize: Appearance.font.pixelSize.small
                            color: gameTile.toggled ? Appearance.colors.colOnPrimary : Appearance.colors.colOnLayer1
                        }
                        StyledText {
                            text: gameTile.toggled ? Translation.tr("Low latency") : Translation.tr("Off")
                            font.pixelSize: Appearance.font.pixelSize.smaller
                            color: gameTile.toggled ? Appearance.colors.colOnPrimary : Appearance.colors.colSubtext
                        }
                    }
                    Item { Layout.fillWidth: true }
                }
            }

            // Son en qualité « appel » (profil mains libres) : proposer de repasser en musique
            RippleButton {
                visible: budsTab.linked && budsTab.st.profile === "call"
                Layout.fillWidth: true
                implicitHeight: 52
                buttonRadius: Appearance.rounding.normal
                colBackground: Appearance.colors.colErrorContainer
                colBackgroundHover: Appearance.colors.colErrorContainerHover ?? Appearance.colors.colErrorContainer
                onClicked: budsTab.send(["audio-fix"])
                contentItem: RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 14
                    anchors.rightMargin: 14
                    spacing: 10
                    MaterialSymbol { text: "call_quality"; iconSize: 22; color: Appearance.colors.colOnErrorContainer }
                    StyledText {
                        Layout.fillWidth: true
                        wrapMode: Text.WordWrap
                        text: Translation.tr("Call-quality audio. Click to switch back to music quality")
                        font.pixelSize: Appearance.font.pixelSize.small
                        color: Appearance.colors.colOnErrorContainer
                    }
                }
            }

            StyledText {
                visible: budsTab.refused !== ""
                Layout.fillWidth: true
                Layout.leftMargin: 4
                wrapMode: Text.WordWrap
                text: budsTab.refused
                font.pixelSize: Appearance.font.pixelSize.smaller
                color: Appearance.colors.colError
            }

            // Écouteurs absents
            ColumnLayout {
                visible: !budsTab.linked
                Layout.fillWidth: true
                Layout.topMargin: 60
                spacing: 8
                MaterialSymbol {
                    Layout.alignment: Qt.AlignHCenter
                    text: "earbuds"
                    iconSize: 56
                    color: Appearance.colors.colSubtext
                }
                StyledText {
                    Layout.alignment: Qt.AlignHCenter
                    horizontalAlignment: Text.AlignHCenter
                    text: Translation.tr("Connecting to the earbuds…")
                    color: Appearance.colors.colSubtext
                }
            }
        }
    }
}
