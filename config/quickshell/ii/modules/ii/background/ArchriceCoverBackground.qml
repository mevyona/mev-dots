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
    property var front: coverA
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

    // ArchRice : mouvement « à la Apple » (fond animé d'Apple Music) : la pochette en fond, plus
    // plusieurs copies géantes qui tournent lentement, chacune à sa vitesse et dans son sens ;
    // sous le flou, les couleurs se mélangent et ondulent comme un liquide.
    component FluidCover: Item {
        id: fc
        anchors.fill: parent
        property alias source: base.source
        readonly property alias status: base.status
        signal archriceReady
        opacity: 0
        readonly property real big: Math.max(width, height)
        Image {
            id: base
            width: 200; height: 200
            sourceSize: Qt.size(200, 200) // petite : agrandie puis floutée
            asynchronous: true
            cache: false
            onStatusChanged: if (status === Image.Ready) fc.archriceReady()
        }
        // la pochette entière, immobile, pour qu'il n'y ait jamais de trou
        ShaderEffectSource { sourceItem: base; hideSource: true; anchors.fill: parent; smooth: true }
        Repeater {
            // x, y : centre (fraction de l'écran) ; s : taille ; d : durée d'un tour (s) ; sens
            model: [
                { x: 0.25, y: 0.30, s: 1.15, d: 46, dir: 1, o: 1.0, a: 0 },
                { x: 0.78, y: 0.72, s: 1.00, d: 62, dir: -1, o: 1.0, a: 120 },
                { x: 0.55, y: 0.45, s: 0.75, d: 34, dir: 1, o: 0.85, a: 240 },
                { x: 0.18, y: 0.82, s: 0.65, d: 54, dir: -1, o: 0.8, a: 60 }
            ]
            delegate: ShaderEffectSource {
                required property var modelData
                sourceItem: base
                smooth: true
                width: fc.big * modelData.s
                height: width
                x: fc.width * modelData.x - width / 2
                y: fc.height * modelData.y - height / 2
                opacity: modelData.o
                RotationAnimation on rotation {
                    running: archriceCoverBg.visible
                    from: modelData.a
                    to: modelData.a + 360 * modelData.dir
                    duration: modelData.d * 1500 // un peu plus lent que la liste
                    loops: Animation.Infinite
                }
            }
        }
    }

    Item {
        id: covers
        anchors.fill: parent
        layer.enabled: true
        layer.textureSize: Qt.size(240, 135) // rendu réduit puis agrandi : couleurs fondues
        layer.smooth: true
        layer.effect: MultiEffect {
            blurEnabled: true
            blurMax: 64
            blur: 0.6
            saturation: 0.35
            brightness: -0.12
        }
        FluidCover {
            id: coverA
            onArchriceReady: archriceCoverBg.swapTo(coverA)
        }
        FluidCover {
            id: coverB
            onArchriceReady: archriceCoverBg.swapTo(coverB)
        }
    }
    Rectangle { // voile sombre pour la lisibilité
        anchors.fill: parent
        color: Qt.rgba(0, 0, 0, 0.28)
    }
}

