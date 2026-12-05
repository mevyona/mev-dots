// ArchRice : fond de l'écran de verrouillage = pochette Spotify floutée (comme sur Mac).
// Placé dans le fond (Background.qml), sous l'horloge et les widgets, pour ne pas les cacher.
// comme sur Mac, quand Spotify est là, le fond est sa pochette floutée ; au changement de
// morceau, la nouvelle arrive en fondu enchaîné avec un léger zoom. Pochette téléchargée par le lecteur.
import QtQuick
import QtQuick.Effects
import qs
import qs.services
import qs.modules.common

Item {
    id: archriceCoverBg
    clip: true // la dérive ne déborde pas
    // pochette téléchargée par le lecteur (PlayerControl) : même nom de fichier
    readonly property var spotify: MprisController.players.find(p => MprisController.isSpotify(p)) ?? null
    readonly property string artUrl: spotify?.trackArtUrl ?? ""
    readonly property string art: (GlobalStates.screenLocked && artUrl !== "") ? Qt.resolvedUrl(`${Directories.coverArt}/${Qt.md5(artUrl)}`) : ""
    // le fichier peut ne pas être encore téléchargé : on réessaie
    Timer {
        interval: 700
        repeat: true
        running: archriceCoverBg.art !== "" && archriceCoverBg.front.source.toString() !== archriceCoverBg.art
        onTriggered: {
            const next = archriceCoverBg.front === coverA ? coverB : coverA;
            next.source = "";
            next.source = archriceCoverBg.art;
        }
    }
    property Image front: coverA
    opacity: art !== "" && front.status === Image.Ready ? 1 : 0
    visible: opacity > 0
    Behavior on opacity { NumberAnimation { duration: 600; easing.type: Easing.OutCubic } }
    onArtChanged: show()
    Component.onCompleted: show()
    function show() {
        if (art === "" || front.source.toString() === art) return;
        const next = front === coverA ? coverB : coverA;
        next.source = art;
    }
    function swapTo(next) {
        if (next.source.toString() !== art) return;
        const prev = front;
        front = next;
        next.z = 1; prev.z = 0;
        next.opacity = 0; next.scale = 1.12;
        coverIn.target = next; coverZoom.target = next; coverOut.target = prev;
        coverSwap.restart();
    }
    ParallelAnimation {
        id: coverSwap
        NumberAnimation { id: coverIn; property: "opacity"; to: 1; duration: 900; easing.type: Easing.InOutQuad }
        NumberAnimation { id: coverZoom; property: "scale"; to: 1.04; duration: 1400; easing.type: Easing.OutCubic }
        NumberAnimation { id: coverOut; property: "opacity"; to: 0; duration: 900; easing.type: Easing.InOutQuad }
    }

    Item {
        id: covers
        // ArchRice : très légère dérive permanente (agrandi pour que les bords ne se voient pas)
        anchors.centerIn: parent
        width: parent.width * 1.12
        height: parent.height * 1.12
        property real t: 0
        NumberAnimation on t {
            running: archriceCoverBg.visible
            from: 0; to: 2 * Math.PI
            duration: 40000
            loops: Animation.Infinite
        }
        transform: [
            Translate {
                x: Math.sin(covers.t) * archriceCoverBg.width * 0.025
                y: Math.sin(covers.t * 2) * archriceCoverBg.height * 0.02
            },
            Rotation {
                origin.x: covers.width / 2; origin.y: covers.height / 2
                angle: Math.sin(covers.t) * 1.2
            }
        ]
        layer.enabled: true
        layer.textureSize: Qt.size(240, 135) // rendu réduit puis agrandi : couleurs fondues
        layer.smooth: true
        layer.effect: MultiEffect {
            blurEnabled: true
            blurMax: 64
            blur: 0.6 // flou modéré : on devine encore la pochette
            saturation: 0.25
            brightness: -0.12
        }
        Image {
            id: coverA
            anchors.fill: parent
            fillMode: Image.PreserveAspectCrop
            sourceSize: Qt.size(200, 200) // petite : agrandie puis floutée
            asynchronous: true
            cache: false
            opacity: 0
            onStatusChanged: if (status === Image.Ready) archriceCoverBg.swapTo(coverA)
        }
        Image {
            id: coverB
            anchors.fill: parent
            fillMode: Image.PreserveAspectCrop
            sourceSize: Qt.size(200, 200)
            asynchronous: true
            cache: false
            opacity: 0
            onStatusChanged: if (status === Image.Ready) archriceCoverBg.swapTo(coverB)
        }
    }
    Rectangle { // voile sombre pour la lisibilité
        anchors.fill: parent
        color: Qt.rgba(0, 0, 0, 0.28)
    }
}

