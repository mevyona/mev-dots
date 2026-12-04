import QtQuick
import QtQuick.Layouts
import qs.modules.common
import qs.modules.common.widgets

/**
 * Material 3 expressive style toolbar.
 * https://m3.material.io/components/toolbars
 */
Item {
    id: root

    property bool enableShadow: true
    property bool archriceGlass: false // ArchRice : effet verre (fond translucide + liseré clair)
    property real padding: 8
    property alias colBackground: background.color
    property alias spacing: toolbarLayout.spacing
    default property alias toolbarData: toolbarLayout.data
    implicitWidth: background.implicitWidth
    implicitHeight: background.implicitHeight
    property alias radius: background.radius

    Loader {
        active: root.enableShadow && !root.archriceGlass
        anchors.fill: background
        sourceComponent: StyledRectangularShadow {
            target: background
            anchors.fill: undefined
        }
    }

    Rectangle {
        id: background
        anchors.fill: parent
        color: root.archriceGlass ? Qt.rgba(1, 1, 1, 0.12) : Appearance.m3colors.m3surfaceContainer
        border.width: 1
        border.color: root.archriceGlass ? Qt.rgba(1, 1, 1, 0.28) : "transparent"
        Behavior on color { ColorAnimation { duration: 500; easing.type: Easing.InOutQuad } }
        Behavior on border.color { ColorAnimation { duration: 500; easing.type: Easing.InOutQuad } }
        implicitHeight: 56
        implicitWidth: toolbarLayout.implicitWidth + root.padding * 2
        radius: height / 2

        RowLayout {
            id: toolbarLayout
            spacing: 4
            anchors {
                fill: parent
                margins: root.padding
            }
        }
    }
}
