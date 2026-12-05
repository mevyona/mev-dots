// ArchRice : une pochette « liquide » (fond animé façon Apple Music), utilisée par
// ArchriceCoverBackground : la pochette immobile + des copies géantes qui tournent.
import QtQuick

Item {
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
                running: fc.visible && fc.opacity > 0
                from: modelData.a
                to: modelData.a + 360 * modelData.dir
                duration: modelData.d * 1500 // un peu plus lent que la liste
                loops: Animation.Infinite
            }
        }
    }
}
