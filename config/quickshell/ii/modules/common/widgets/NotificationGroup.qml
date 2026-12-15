import qs // ArchRice
import qs.services
import qs.modules.common
import qs.modules.common.functions
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.Notifications

/**
 * A group of notifications from the same app.
 * Similar to Android's notifications
 */
MouseArea { // Notification group area
    id: root
    property var notificationGroup
    property var notifications: notificationGroup?.notifications ?? []
    property int notificationCount: notifications.length
    property bool multipleNotifications: notificationCount > 1
    property bool expanded: false
    property bool popup: false
    property real padding: 10
    implicitHeight: background.implicitHeight

    property real dragConfirmThreshold: 70 // Drag further to discard notification
    property real dismissOvershoot: 20 // Account for gaps and bouncy animations
    property var qmlParent: root?.parent?.parent // There's something between this and the parent ListView
    property var parentDragIndex: qmlParent?.dragIndex
    property var parentDragDistance: qmlParent?.dragDistance
    property var dragIndexDiff: Math.abs(parentDragIndex - index)
    property real xOffset: dragIndexDiff == 0 ? parentDragDistance : 
        Math.abs(parentDragDistance) > dragConfirmThreshold ? 0 :
        dragIndexDiff == 1 ? (parentDragDistance * 0.3) :
        dragIndexDiff == 2 ? (parentDragDistance * 0.1) : 0

    function destroyWithAnimation(left = false) {
        root.qmlParent.resetDrag()
        background.anchors.leftMargin = background.anchors.leftMargin; // Break binding
        destroyAnimation.left = left;
        destroyAnimation.running = true;
    }

    hoverEnabled: true
    // ArchRice : toute la notification est cliquable. Dépliée (au survol), sa zone de glissement laisse passer
    // les clics : ceux hors du contenu (en-tête, icône, marges) arrivent ici et ouvrent aussi l'appli ;
    // un glissement (plus de 10 px) n'ouvre rien.
    cursorShape: Qt.PointingHandCursor
    property point archricePressPos
    onPressed: mouse => root.archricePressPos = Qt.point(mouse.x, mouse.y)
    onClicked: mouse => {
        if (Math.abs(mouse.x - root.archricePressPos.x) > 10 || Math.abs(mouse.y - root.archricePressPos.y) > 10) return;
        if (root.notificationCount > 0) Notifications.archriceOpen(root.notifications[root.notificationCount - 1]);
    }
    // ArchRice : se déplie au survol (plus de flèche), se replie peu après la sortie de la souris
    Timer {
        id: archriceCollapse
        interval: 350
        onTriggered: if (!root.containsMouse && root.expanded) root.toggleExpanded()
    }
    onContainsMouseChanged: {
        if (root.containsMouse) {
            archriceCollapse.stop();
            if (!root.expanded) root.toggleExpanded();
        } else archriceCollapse.restart();
        if (!root.popup) return;
        if (root.containsMouse) root.notifications.forEach(notif => {
            Notifications.cancelTimeout(notif.notificationId);
        });
        else root.notifications.forEach(notif => { // ArchRice : encore 3 s après le survol
            if (notif.timer) { notif.timer.interval = 3000; notif.timer.restart(); }
            else Notifications.timeoutNotification(notif.notificationId);
        });
    }

    SequentialAnimation { // Drag finish animation
        id: destroyAnimation
        property bool left: true
        running: false

        NumberAnimation {
            target: background.anchors
            property: "leftMargin"
            to: (root.width + root.dismissOvershoot) * (destroyAnimation.left ? -1 : 1)
            duration: Appearance.animation.elementMove.duration
            easing.type: Appearance.animation.elementMove.type
            easing.bezierCurve: Appearance.animation.elementMove.bezierCurve
        }
        onFinished: () => {
            root.notifications.forEach((notif) => {
                Qt.callLater(() => {
                    root.archriceDismiss(notif.notificationId);
                });
            });
        }
    }

    // ArchRice : disparition vers le haut
    property real archriceUpForced: 0
    property bool archriceLeaving: false
    property real archriceWheelAcc: 0
    // suit le doigt : clic maintenu, ou deux doigts sur le pavé tactile
    readonly property real archriceUpY: archriceLeaving ? archriceUpForced
        : (root.popup && dragManager.dragging && Math.abs(dragManager.dragDiffY) > Math.abs(dragManager.dragDiffX))
            ? Math.min(0, dragManager.dragDiffY) : Math.min(0, archriceWheelAcc)
    // ArchRice : fermer une notification en haut de l'écran la cache seulement (elle reste dans
    // l'historique de la barre latérale) ; dans la barre latérale, ça la supprime
    function archriceDismiss(id) {
        if (root.popup) Notifications.timeoutNotification(id);
        else Notifications.discardNotification(id);
    }
    function archriceSwipeUp() {
        if (archriceLeaving) return;
        // part de là où on l'a lâchée (au relâchement, la position revenait à 0 un instant)
        archriceUpForced = Math.min(archriceUpY, dragManager.dragDiffY, archriceWheelAcc, 0);
        archriceLeaving = true;
        archriceUpAnim.from = archriceUpForced;
        archriceUpAnim.to = -(root.height + 30);
        archriceUpAnim.duration = Math.max(90, 220 * (1 + archriceUpForced / (root.height + 30)));
        archriceUpAnim.start();
    }
    NumberAnimation {
        id: archriceUpAnim
        target: root
        property: "archriceUpForced"
        duration: 220
        easing.type: Easing.InCubic
        onFinished: root.notifications.forEach(notif => Qt.callLater(() => root.archriceDismiss(notif.notificationId)))
    }
    WheelHandler {
        enabled: root.popup
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        onWheel: event => {
            if (event.pixelDelta.y === 0) return; // molette classique : ignorée
            root.archriceWheelAcc += event.pixelDelta.y;
            archriceWheelReset.restart();
            // au-delà de la hauteur de la bulle : elle part tout de suite
            if (root.archriceWheelAcc < -root.height * 0.9) root.archriceSwipeUp();
        }
    }
    // fin du geste : la bulle part si on l'a assez poussée, sinon elle revient
    Timer {
        id: archriceWheelReset
        interval: 160
        onTriggered: {
            if (root.archriceWheelAcc < -40) root.archriceSwipeUp();
            else root.archriceWheelAcc = 0;
        }
    }
    Connections {
        target: dragManager
        function onDraggingChanged() {
            if (!root.popup) return;
            if (dragManager.dragging) { archriceSwipeCooldown.stop(); GlobalStates.archriceNotifSwiping = true; }
            else archriceSwipeCooldown.restart();
        }
    }
    // la barre (lecteur, infobulles) reste muette 1 s après le glissement
    Timer { id: archriceSwipeCooldown; interval: 1000; onTriggered: GlobalStates.archriceNotifSwiping = false }

    function toggleExpanded() {
        if (expanded) implicitHeightAnim.enabled = true;
        else implicitHeightAnim.enabled = false;
        root.expanded = !root.expanded;
    }

    DragManager { // Drag manager
        id: dragManager
        anchors.fill: parent
        interactive: !expanded
        automaticallyReset: false
        preventStealing: root.popup // ArchRice : la liste ne vole plus le glissement vertical
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
        cursorShape: Qt.PointingHandCursor // ArchRice : un clic ouvre l'appli

        onPressed: (mouse) => {
            if (mouse.button === Qt.RightButton) 
                root.toggleExpanded();
        }

        onClicked: (mouse) => {
            if (mouse.button === Qt.MiddleButton) 
                root.destroyWithAnimation();
            else if (mouse.button === Qt.LeftButton) // ArchRice : ouvre l'appli (notification la plus récente)
                Notifications.archriceOpen(root.notifications[root.notificationCount - 1]);
        }

        onDraggingChanged: () => {
            if (dragging) {
                root.qmlParent.dragIndex = root.index ?? root.parent.children.indexOf(root);
            }
        }

        onDragDiffXChanged: () => {
            root.qmlParent.dragDistance = dragDiffX;
        }

        onDragReleased: (diffX, diffY) => {
            if (Math.abs(diffX) > root.dragConfirmThreshold)
                root.destroyWithAnimation(diffX < 0);
            else if (root.popup && diffY < -40 && Math.abs(diffY) > Math.abs(diffX)) // ArchRice
                root.archriceSwipeUp();
            else 
                dragManager.resetDrag();
        }
    }

    StyledRectangularShadow {
        target: background
        visible: popup
    }
    Rectangle { // Background of the notification
        id: background
        anchors.left: parent.left
        width: parent.width
        // ArchRice : bulle opaque et plus claire, pour bien la voir sur n'importe quel fond
        color: popup ? Appearance.m3colors.m3surfaceContainerHighest : Appearance.colors.colLayer2
        radius: Appearance.rounding.normal
        anchors.leftMargin: root.xOffset
        // ArchRice : suit le doigt vers le haut et s'efface
        transform: Translate {
            y: root.archriceUpY
            Behavior on y { enabled: !dragManager.dragging && !root.archriceLeaving && !archriceWheelReset.running; NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
        }
        opacity: 1 + Math.min(0, root.archriceUpY) / Math.max(1, root.height + 30)

        Behavior on anchors.leftMargin {
            enabled: !dragManager.dragging
            NumberAnimation {
                duration: Appearance.animation.elementMove.duration
                easing.type: Appearance.animation.elementMove.type
                easing.bezierCurve: Appearance.animationCurves.expressiveFastSpatial
            }
        }
        
        clip: true
        implicitHeight: root.expanded ? 
            row.implicitHeight + padding * 2 :
            Math.min(80, row.implicitHeight + padding * 2)

        Behavior on implicitHeight {
            id: implicitHeightAnim
            animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
        }

        RowLayout { // Left column for icon, right column for content
            id: row
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.margins: root.padding
            spacing: 10

            NotificationAppIcon { // Icons
                Layout.alignment: Qt.AlignTop
                Layout.fillWidth: false
                image: root?.multipleNotifications ? "" : notificationGroup?.notifications[0]?.image ?? ""
                appIcon: root.notificationGroup?.appIcon
                summary: root.notificationGroup?.notifications[root.notificationCount - 1]?.summary
                urgency: root.notifications.some(n => n.urgency === NotificationUrgency.Critical.toString()) ? 
                    NotificationUrgency.Critical : NotificationUrgency.Normal
            }

            ColumnLayout { // Content
                Layout.fillWidth: true
                spacing: expanded ? (root.multipleNotifications ? 
                    (notificationGroup?.notifications[root.notificationCount - 1].image != "") ? 35 : 
                    5 : 0) : 0
                // spacing: 00
                Behavior on spacing {
                    animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
                }

                Item { // App name (or summary when there's only 1 notif) and time
                    id: topRow
                    // spacing: 0
                    Layout.fillWidth: true
                    property real fontSize: Appearance.font.pixelSize.smaller
                    property bool showAppName: root.multipleNotifications
                    implicitHeight: topTextRow.implicitHeight

                    // ArchRice : notification seule, sans autre bouton → croix à droite de l'heure
                    // (hors de la mise en page : ne change pas la hauteur de la ligne)
                    NotificationActionButton {
                        id: archriceHeaderClose
                        readonly property var notif: root.notifications[0]
                        readonly property bool shown: root.expanded && root.notificationCount === 1 && Notifications.archriceOnlyClose(notif)
                        // apparition douce : léger fondu et grossissement
                        opacity: shown ? 1 : 0
                        scale: shown ? 1 : 0.7
                        visible: opacity > 0
                        Behavior on opacity { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
                        Behavior on scale { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        implicitWidth: 26
                        implicitHeight: 26
                        padding: 0 // icône centrée (les marges de 15 px ne laissaient pas de place)
                        leftPadding: 0
                        rightPadding: 0
                        urgency: notif?.urgency ?? NotificationUrgency.Normal
                        onClicked: root.destroyWithAnimation()
                        contentItem: MaterialSymbol {
                            iconSize: Appearance.font.pixelSize.normal
                            horizontalAlignment: Text.AlignHCenter
                            verticalAlignment: Text.AlignVCenter
                            color: Appearance.m3colors.m3onSurface
                            text: "close"
                        }
                    }

                    RowLayout {
                        id: topTextRow
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 5
                        StyledText {
                            id: appName
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                            text: (topRow.showAppName ?
                                notificationGroup?.appName :
                                notificationGroup?.notifications[0]?.summary) || ""
                            font.pixelSize: topRow.showAppName ?
                                topRow.fontSize :
                                Appearance.font.pixelSize.small
                            color: topRow.showAppName ?
                                Appearance.colors.colSubtext :
                                Appearance.colors.colOnLayer2
                        }
                        StyledText {
                            id: timeText
                            // Layout.fillWidth: true
                            Layout.rightMargin: archriceHeaderClose.shown ? archriceHeaderClose.width + 4 : 10 // ArchRice
                            Behavior on Layout.rightMargin { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
                            horizontalAlignment: Text.AlignLeft
                            text: NotificationUtils.getFriendlyNotifTimeString(notificationGroup?.time)
                            font.pixelSize: topRow.fontSize
                            color: Appearance.colors.colSubtext
                        }
                    }
                }

                StyledListView { // Notification body (expanded)
                    id: notificationsColumn
                    implicitHeight: contentHeight
                    Layout.fillWidth: true
                    spacing: expanded ? 5 : 3
                    // clip: true
                    interactive: false
                    Behavior on spacing {
                        animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
                    }
                    model: ScriptModel {
                        values: root.expanded ? root.notifications.slice().reverse() : 
                            root.notifications.slice().reverse().slice(0, 2)
                    }
                    delegate: NotificationItem {
                        required property int index
                        required property var modelData
                        notificationObject: modelData
                        popup: root.popup // ArchRice
                        expanded: root.expanded
                        onlyNotification: (root.notificationCount === 1)
                        opacity: (!root.expanded && index == 1 && root.notificationCount > 2) ? 0.5 : 1
                        visible: root.expanded || (index < 2)
                        anchors.left: parent?.left
                        anchors.right: parent?.right
                    }
                }

            }
        }
    }
}
