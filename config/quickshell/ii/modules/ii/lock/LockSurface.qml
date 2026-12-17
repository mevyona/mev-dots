import QtQuick
import QtQuick.Layouts
import Qt5Compat.GraphicalEffects
import Quickshell.Services.UPower
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import qs.modules.common.panels.lock
import qs.modules.ii.bar as Bar
import qs.modules.ii.mediaControls as Media // mev-dots
import qs.modules.ii.onScreenDisplay.indicators as Osd // mev-dots
import Quickshell
import Quickshell.Hyprland // mev-dots: hide the cursor
import Quickshell.Services.SystemTray

MouseArea {
    id: root
    required property LockContext context
    property bool active: false
    property bool showInputField: active || context.currentText.length > 0
    readonly property bool requirePasswordToPower: Config.options.lock.security.requirePasswordToPower

    // Force focus on entry
    function forceFieldFocus() {
        passwordBox.forceActiveFocus();
    }
    Connections {
        target: context
        function onShouldReFocus() {
            forceFieldFocus();
        }
    }
    hoverEnabled: true
    acceptedButtons: Qt.LeftButton
    onPressed: mouse => {
        root.archriceActivity(); // mev-dots
        forceFieldFocus();
    }
    onPositionChanged: mouse => {
        root.archriceActivity(); // mev-dots
        forceFieldFocus();
    }

    // Toolbar appearing animation
    property real toolbarScale: 0.9
    property real toolbarOpacity: 0
    Behavior on toolbarScale {
        NumberAnimation {
            duration: Appearance.animation.elementMove.duration
            easing.type: Appearance.animation.elementMove.type
            easing.bezierCurve: Appearance.animationCurves.expressiveFastSpatial
        }
    }
    Behavior on toolbarOpacity {
        animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
    }

    // Init
    Component.onCompleted: {
        forceFieldFocus();
        toolbarScale = 1;
        toolbarOpacity = 1;
    }

    // mev-dots: 3 s without mouse or keyboard → the bar (password, power) slides down;
    // with the Spotify player, the time dims, the background cover art turns sharp and the
    // player switches to its minimal mode (Background.qml, ArchriceCoverBackground.qml, PlayerControl.qml);
    // everything comes back on the slightest movement or key press.
    readonly property bool archriceIdle: GlobalStates.archriceLockIdle
    function archriceActivity() {
        GlobalStates.archriceLockIdle = false;
        archriceIdleTimer.restart();
    }
    Timer {
        id: archriceIdleTimer
        interval: 3000
        running: true
        onTriggered: GlobalStates.archriceLockIdle = true
    }
    // the cursor disappears with the rest: Hyprland hides it as soon as it stops moving
    // (near-zero delay) while idle, and shows it again on the first movement
    function archriceCursorHidden(hidden) {
        Hyprland.dispatch(`function() hl.config({cursor = {inactive_timeout = ${hidden ? 0.1 : 0}}}) end`);
    }
    onArchriceIdleChanged: archriceCursorHidden(archriceIdle)
    Component.onDestruction: {
        GlobalStates.archriceLockIdle = false;
        archriceCursorHidden(false);
    }

    // Key presses
    property bool ctrlHeld: false
    Keys.onPressed: event => {
        root.archriceActivity(); // mev-dots
        root.context.resetClearTimer();
        if (event.key === Qt.Key_Control) {
            root.ctrlHeld = true;
        }
        if (event.key === Qt.Key_Escape) { // Esc to clear
            root.context.currentText = "";
        } 
        forceFieldFocus();
    }
    Keys.onReleased: event => {
        if (event.key === Qt.Key_Control) {
            root.ctrlHeld = false;
        }
        forceFieldFocus();
    }

    // RippleButton {
    //     anchors {
    //         top: parent.top
    //         left: parent.left
    //         leftMargin: 10
    //         topMargin: 10
    //     }
    //     implicitHeight: 40
    //     colBackground: Appearance.colors.colLayer2
    //     onClicked: {
    //         context.unlocked(LockContext.ActionEnum.Unlock);
    //         GlobalStates.screenLocked = false;
    //     }
    //     contentItem: StyledText {
    //         text: "[[ DEBUG BYPASS ]]"
    //     }
    // }

    // mev-dots: volume indicator on the lock screen (the keys stay active); the usual volume
    // OSD is hidden while locked (OnScreenDisplay.qml): only one is shown
    property bool archriceVolumeShown: false
    Timer {
        id: archriceVolumeTimer
        interval: Config.options.osd.timeout
        onTriggered: root.archriceVolumeShown = false
    }
    function archriceShowVolume() {
        if (!Audio.ready) return;
        root.archriceVolumeShown = true;
        archriceVolumeTimer.restart();
    }
    Connections {
        target: Audio.sink?.audio ?? null
        function onVolumeChanged() { root.archriceShowVolume(); }
        function onMutedChanged() { root.archriceShowVolume(); }
    }
    Osd.VolumeIndicator {
        anchors {
            horizontalCenter: parent.horizontalCenter
            top: parent.top
            topMargin: root.archriceVolumeShown ? 16 : 0
        }
        opacity: root.archriceVolumeShown ? 1 : 0
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
        Behavior on anchors.topMargin { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
    }

    // mev-dots: Spotify player (like on the Windows lock screen), above the password
    // field; Spotify only, and only when it is open
    readonly property var archriceSpotify: MprisController.players.find(p => MprisController.isSpotify(p)) ?? null
    Loader {
        id: archricePlayer
        active: root.archriceSpotify !== null
        anchors {
            horizontalCenter: parent.horizontalCenter
            bottom: mainIsland.top
            bottomMargin: 12
        }
        scale: root.toolbarScale
        opacity: root.toolbarOpacity
        // mev-dots: when the bar hides, the player moves down to take its place
        transform: Translate {
            y: root.archriceIdle ? mainIsland.height + 12 : 0
            Behavior on y { NumberAnimation { duration: 650; easing.type: Easing.OutCubic } }
        }
        sourceComponent: Media.PlayerControl {
            player: root.archriceSpotify
            implicitWidth: Appearance.sizes.mediaControlsWidth
            implicitHeight: Appearance.sizes.mediaControlsHeight
            radius: Appearance.rounding.normal
            archriceClickToFocus: false
            archriceGlass: true
            archriceMinimal: root.archriceIdle
        }
    }

    // Main toolbar: password box
    Toolbar {
        id: mainIsland
        archriceGlass: true // mev-dots : verre
        anchors {
            horizontalCenter: parent.horizontalCenter
            bottom: parent.bottom
            bottomMargin: 20
        }
        Behavior on anchors.bottomMargin {
            animation: Appearance.animation.elementMove.numberAnimation.createObject(this)
        }

        scale: root.toolbarScale
        opacity: root.toolbarOpacity * (root.archriceIdle ? 0 : 1)
        Behavior on opacity { NumberAnimation { duration: 450; easing.type: Easing.OutCubic } }
        // mev-dots: slides down when idle
        transform: Translate {
            y: root.archriceIdle ? mainIsland.height + 40 : 0
            Behavior on y { NumberAnimation { duration: 550; easing.type: Easing.OutCubic } }
        }

        // Fingerprint
        Loader {
            Layout.leftMargin: 10
            Layout.rightMargin: 6
            Layout.alignment: Qt.AlignVCenter
            active: root.context.fingerprintsConfigured
            visible: active

            sourceComponent: MaterialSymbol {
                id: fingerprintIcon
                fill: 1
                text: "fingerprint"
                iconSize: Appearance.font.pixelSize.hugeass
                color: Appearance.colors.colOnSurfaceVariant
            }
        }

        ToolbarTextField {
            id: passwordBox
            Layout.rightMargin: -Layout.leftMargin
            colBackground: Qt.rgba(1, 1, 1, 0.08) // mev-dots : verre
            placeholderText: GlobalStates.screenUnlockFailed ? Translation.tr("Incorrect password") : Translation.tr("Enter password")

            // Style
            clip: true
            font.pixelSize: Appearance.font.pixelSize.small
            selectedTextColor: materialShapeChars ? "transparent" : Appearance.colors.colOnSecondaryContainer
            selectionColor: materialShapeChars ? "transparent" : Appearance.colors.colSecondaryContainer

            // Password
            enabled: !root.context.unlockInProgress
            echoMode: TextInput.Password
            inputMethodHints: Qt.ImhSensitiveData

            // Synchronizing (across monitors) and unlocking
            onTextChanged: { root.context.currentText = this.text; root.archriceActivity(); } // mev-dots: activity
            onAccepted: {
                root.context.tryUnlock(ctrlHeld);
            }
            Connections {
                target: root.context
                function onCurrentTextChanged() {
                    passwordBox.text = root.context.currentText;
                }
            }

            Keys.onPressed: event => {
                root.context.resetClearTimer();
            }
            
            layer.enabled: true
            layer.effect: OpacityMask {
                maskSource: Rectangle {
                    width: passwordBox.width - 8
                    height: passwordBox.height
                    radius: height / 2
                }
            }

            // Shake when wrong password
            ErrorShakeAnimation {
                id: wrongPasswordShakeAnim
                target: passwordBox
            }
            Connections {
                target: GlobalStates
                function onScreenUnlockFailedChanged() {
                    if (GlobalStates.screenUnlockFailed) wrongPasswordShakeAnim.restart();
                }
            }

            // We're drawing dots manually
            property bool materialShapeChars: Config.options.lock.materialShapeChars
            color: ColorUtils.transparentize(Appearance.colors.colOnLayer1, materialShapeChars ? 1 : 0)
            Loader {
                active: passwordBox.materialShapeChars
                anchors {
                    fill: parent
                    leftMargin: passwordBox.padding
                    rightMargin: passwordBox.padding
                }
                sourceComponent: PasswordChars {
                    length: root.context.currentText.length
                    selectionStart: passwordBox.selectionStart
                    selectionEnd: passwordBox.selectionEnd
                    cursorPosition: passwordBox.cursorPosition
                }
            }
        }

        ToolbarButton {
            id: confirmButton
            implicitWidth: height
            toggled: true
            enabled: !root.context.unlockInProgress
            colBackgroundToggled: Appearance.colors.colPrimary

            onClicked: root.context.tryUnlock()

            contentItem: MaterialSymbol {
                anchors.centerIn: parent
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                iconSize: 24
                text: {
                    if (root.context.targetAction === LockContext.ActionEnum.Unlock) {
                        return root.ctrlHeld ? "coffee" : "arrow_right_alt";
                    } else if (root.context.targetAction === LockContext.ActionEnum.Poweroff) {
                        return "power_settings_new";
                    } else if (root.context.targetAction === LockContext.ActionEnum.Reboot) {
                        return "restart_alt";
                    }
                }
                color: confirmButton.enabled ? Appearance.colors.colOnPrimary : Appearance.colors.colSubtext
            }
        }
    }

    // Right toolbar
    Toolbar {
        id: rightIsland
        archriceGlass: true // mev-dots : verre
        anchors {
            left: mainIsland.right
            top: mainIsland.top
            bottom: mainIsland.bottom
            leftMargin: 10
        }

        scale: root.toolbarScale
        opacity: root.toolbarOpacity * (root.archriceIdle ? 0 : 1)
        Behavior on opacity { NumberAnimation { duration: 450; easing.type: Easing.OutCubic } }
        transform: Translate { // mev-dots: slides down with the bar
            y: root.archriceIdle ? mainIsland.height + 40 : 0
            Behavior on y { NumberAnimation { duration: 550; easing.type: Easing.OutCubic } }
        }



        PasswordGuardedIconToolbarButton {
            id: powerButton
            text: "power_settings_new"
            targetAction: LockContext.ActionEnum.Poweroff
        }

    }

    component PasswordGuardedIconToolbarButton: IconToolbarButton {
        id: guardedBtn
        required property var targetAction

        toggled: root.context.targetAction === guardedBtn.targetAction

        onClicked: {
            if (!root.requirePasswordToPower) {
                root.context.unlocked(guardedBtn.targetAction);
                return;
            }
            if (root.context.targetAction === guardedBtn.targetAction) {
                root.context.resetTargetAction();
            } else {
                root.context.targetAction = guardedBtn.targetAction;
                root.context.shouldReFocus();
            }
        }
    }

    component IconAndTextPair: Row {
        id: pair
        required property string icon
        required property string text
        property color color: Appearance.colors.colOnSurfaceVariant

        spacing: 4
        Layout.fillHeight: true
        Layout.leftMargin: 10
        Layout.rightMargin: 10
        

        MaterialSymbol {
            anchors.verticalCenter: parent.verticalCenter
            fill: 1
            text: pair.icon
            iconSize: Appearance.font.pixelSize.huge
            animateChange: true
            color: pair.color
        }
        StyledText {
            anchors.verticalCenter: parent.verticalCenter
            text: pair.text
            color: pair.color
        }
    }
}
