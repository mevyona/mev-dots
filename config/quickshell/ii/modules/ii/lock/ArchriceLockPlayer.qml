// ArchRice : lecteur de l'écran de verrouillage, style moderne (carte en verre façon Apple) :
// grande pochette arrondie, titre et artiste, fine barre de progression, commandes centrées.
// Le lecteur du reste de l'interface (mediaControls/PlayerControl.qml) ne change pas.
import QtQuick
import QtQuick.Layouts
import Qt5Compat.GraphicalEffects
import Quickshell.Services.Mpris
import qs.modules.common
import qs.modules.common.functions

Rectangle {
    id: root
    required property MprisPlayer player

    implicitWidth: 440
    implicitHeight: content.implicitHeight + 36
    radius: 28
    color: Qt.rgba(1, 1, 1, 0.12)
    border.width: 1
    border.color: Qt.rgba(1, 1, 1, 0.26)

    readonly property real length: player?.length ?? 0
    readonly property real position: player?.position ?? 0

    // La position MPRIS ne se met pas à jour toute seule
    Timer {
        interval: 1000
        repeat: true
        running: root.player?.isPlaying ?? false
        onTriggered: root.player.positionChanged()
    }

    component ControlButton: Rectangle {
        id: btn
        property string icon
        property real size: 40
        property bool primary: false
        signal clicked()
        implicitWidth: size
        implicitHeight: size
        radius: size / 2
        color: primary ? Qt.rgba(1, 1, 1, area.pressed ? 0.75 : 0.92)
                       : Qt.rgba(1, 1, 1, area.pressed ? 0.22 : area.containsMouse ? 0.12 : 0)
        Behavior on color { ColorAnimation { duration: 120 } }
        scale: area.pressed ? 0.92 : 1
        Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
        Text {
            anchors.centerIn: parent
            text: btn.icon
            font.family: "Material Symbols Rounded"
            font.pixelSize: btn.size * (btn.primary ? 0.55 : 0.6)
            font.variableAxes: ({ "FILL": 1 })
            color: btn.primary ? "#1a1a1a" : "white"
        }
        MouseArea {
            id: area
            anchors.fill: parent
            hoverEnabled: true
            onClicked: btn.clicked()
        }
    }

    ColumnLayout {
        id: content
        anchors.fill: parent
        anchors.margins: 18
        spacing: 14

        RowLayout {
            Layout.fillWidth: true
            spacing: 16

            Item { // pochette arrondie, avec une ombre douce
                implicitWidth: 76
                implicitHeight: 76
                Rectangle {
                    id: artMask
                    anchors.fill: parent
                    radius: 14
                    visible: false
                }
                Image {
                    id: art
                    anchors.fill: parent
                    source: root.player?.trackArtUrl ?? ""
                    fillMode: Image.PreserveAspectCrop
                    sourceSize: Qt.size(160, 160)
                    asynchronous: true
                    visible: false
                }
                OpacityMask {
                    anchors.fill: parent
                    source: art
                    maskSource: artMask
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2
                Text {
                    Layout.fillWidth: true
                    text: StringUtils.cleanMusicTitle(root.player?.trackTitle) || "Untitled"
                    color: "white"
                    font.family: Appearance.font.family.main
                    font.pixelSize: 18
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                }
                Text {
                    Layout.fillWidth: true
                    text: root.player?.trackArtist ?? ""
                    color: Qt.rgba(1, 1, 1, 0.65)
                    font.family: Appearance.font.family.main
                    font.pixelSize: 14
                    elide: Text.ElideRight
                }
            }
        }

        ColumnLayout { // progression
            Layout.fillWidth: true
            spacing: 4
            Item {
                Layout.fillWidth: true
                implicitHeight: 14
                Rectangle {
                    id: track
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width
                    height: seek.containsMouse || seek.pressed ? 6 : 4
                    radius: height / 2
                    color: Qt.rgba(1, 1, 1, 0.22)
                    Behavior on height { NumberAnimation { duration: 150 } }
                    Rectangle {
                        height: parent.height
                        radius: parent.radius
                        color: "white"
                        width: root.length > 0 ? parent.width * Math.min(1, root.position / root.length) : 0
                    }
                }
                MouseArea {
                    id: seek
                    anchors.fill: parent
                    hoverEnabled: true
                    enabled: root.player?.canSeek ?? false
                    onClicked: mouse => {
                        if (root.length > 0) root.player.position = root.length * Math.max(0, Math.min(1, mouse.x / width));
                    }
                }
            }
            RowLayout {
                Layout.fillWidth: true
                Text {
                    text: StringUtils.friendlyTimeForSeconds(root.position)
                    color: Qt.rgba(1, 1, 1, 0.6)
                    font.family: Appearance.font.family.main
                    font.pixelSize: 12
                }
                Item { Layout.fillWidth: true }
                Text {
                    text: "-" + StringUtils.friendlyTimeForSeconds(Math.max(0, root.length - root.position))
                    color: Qt.rgba(1, 1, 1, 0.6)
                    font.family: Appearance.font.family.main
                    font.pixelSize: 12
                }
            }
        }

        RowLayout { // commandes
            Layout.alignment: Qt.AlignHCenter
            spacing: 22
            ControlButton {
                icon: "skip_previous"
                enabled: root.player?.canGoPrevious ?? false
                opacity: enabled ? 1 : 0.4
                onClicked: root.player.previous()
            }
            ControlButton {
                icon: (root.player?.isPlaying ?? false) ? "pause" : "play_arrow"
                primary: true
                size: 50
                onClicked: root.player.togglePlaying()
            }
            ControlButton {
                icon: "skip_next"
                enabled: root.player?.canGoNext ?? false
                opacity: enabled ? 1 : 0.4
                onClicked: root.player.next()
            }
        }
    }
}
