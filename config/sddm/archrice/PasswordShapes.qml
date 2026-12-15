// mev-dots : caractères du mot de passe dessinés en formes Material, comme sur l'écran de
// verrouillage Quickshell (modules/ii/lock/PasswordChars.qml d'end-4).
// Utilise la bibliothèque de formes d'end-4 (licence Apache 2.0), copiée dans shapes/ par
// scripts/sddm-theme.sh. Chargé par un Loader : si elle manque, Main.qml garde des points.
import QtQuick
import "shapes"
import "shapes/material-shapes.js" as MaterialShapes

Flickable {
    id: root

    property int length: 0
    property int cursorPosition: 0
    property color color: "#d1c2d2"      // couleur à l'apparition (colPrimary)
    property color settledColor: "#e7e1e3" // couleur ensuite (colText)
    property real charSize: 20

    // Une entrée par caractère, ajoutée ou retirée une à une : avec « model: length »,
    // le Repeater recréait toutes les formes à chaque frappe (elles rejouaient leur
    // animation en même temps, d'où un scintillement)
    ListModel { id: charsModel }
    onLengthChanged: {
        while (charsModel.count < length) charsModel.append({});
        while (charsModel.count > length) charsModel.remove(charsModel.count - 1);
    }

    interactive: false
    clip: true
    contentWidth: dotsRow.implicitWidth
    contentHeight: height
    contentX: Math.max(contentWidth - width, 0)
    Behavior on contentX { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }

    readonly property var shapeGetters: [
        MaterialShapes.getClover4Leaf, MaterialShapes.getArrow, MaterialShapes.getPill,
        MaterialShapes.getSoftBurst, MaterialShapes.getDiamond, MaterialShapes.getClamShell,
        MaterialShapes.getPentagon,
    ]

    Rectangle {
        id: cursor
        anchors.verticalCenter: parent.verticalCenter
        x: root.charSize * root.cursorPosition
        width: 2
        height: root.charSize
        color: root.color
        Behavior on x { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
    }

    Row {
        id: dotsRow
        anchors.verticalCenter: parent.verticalCenter
        x: -1 // l'espacement est simulé par la largeur de chaque case

        Repeater {
            model: charsModel

            delegate: Item {
                id: charItem
                required property int index
                width: root.charSize
                height: root.charSize

                ShapeCanvas {
                    id: shape
                    anchors.centerIn: parent
                    property real size: 0
                    width: size
                    height: size
                    polygonIsNormalized: true
                    roundedPolygon: root.shapeGetters[Math.max(0, charItem.index) % root.shapeGetters.length]() // index -1 pendant la suppression
                    color: root.color
                    opacity: 0
                    scale: 0.5

                    Component.onCompleted: appear.start()
                    onSizeChanged: requestPaint()

                    ParallelAnimation {
                        id: appear
                        NumberAnimation { target: shape; property: "opacity"; to: 1; duration: 50 }
                        NumberAnimation {
                            target: shape; property: "scale"; to: 1; duration: 200
                            easing.type: Easing.BezierSpline
                            easing.bezierCurve: [0.42, 1.67, 0.21, 0.90, 1, 1]
                        }
                        NumberAnimation {
                            target: shape; property: "size"; to: 18; duration: 250
                            easing.type: Easing.BezierSpline
                            easing.bezierCurve: [0.42, 1.67, 0.21, 0.90, 1, 1]
                        }
                        ColorAnimation {
                            target: shape; property: "color"
                            from: root.color; to: root.settledColor; duration: 1000
                        }
                    }
                }
            }
        }
    }
}
