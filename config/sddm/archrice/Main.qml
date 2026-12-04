// ArchRice : écran de connexion SDDM identique à l'écran de verrouillage Quickshell d'end-4
// (lock.blur + horloge numérique + barre du bas). Valeurs reprises de modules/ii/lock et
// modules/ii/background ; positions pour du 1080p, mises à l'échelle avec `s`.
import QtQuick
import QtQuick.Controls
import QtQuick.Effects

Rectangle {
    id: root
    width: 1920
    height: 1080
    color: config.colBackground

    readonly property real s: height / 1080
    property string userName: userModel.lastUser
    property int sessionIndex: sessionModel.lastIndex
    property date now: new Date()
    property bool failed: false

    readonly property string fontMain: googleSans.status === FontLoader.Ready ? googleSans.name : "sans-serif"
    readonly property string fontIcons: "Material Symbols Rounded"

    FontLoader { id: googleSans; source: "GoogleSansFlex.ttf" }

    Timer {
        interval: 1000; running: true; repeat: true; triggeredOnStart: true
        onTriggered: root.now = new Date()
    }

    // Comme l'écran de verrouillage : 3 s sans souris ni clavier → barre en verre, horloge cachée
    property bool idle: false
    function activity() {
        root.idle = false;
        idleTimer.restart();
    }
    Timer { id: idleTimer; interval: 3000; running: true; onTriggered: root.idle = true }
    MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.NoButton
        onPositionChanged: root.activity()
    }

    // Utilisateur par défaut si SDDM n'en a pas mémorisé : le premier de la liste
    Repeater {
        model: userModel
        delegate: Item {
            required property int index
            required property string name
            Component.onCompleted: if (index === 0 && root.userName === "") root.userName = name
        }
    }

    // --- Fond : flou rayon 100, zoom 1.1, voile colLayer0 à 30 % --------------------------
    Image {
        id: wallpaper
        anchors.fill: parent
        source: config.background
        fillMode: Image.PreserveAspectCrop
        visible: false
    }
    MultiEffect {
        anchors.fill: parent
        source: wallpaper
        scale: 1.1
        blurEnabled: true
        blur: 1.0
        blurMax: 64
        blurMultiplier: 2.5
        autoPaddingEnabled: false
    }
    Rectangle {
        anchors.fill: parent
        color: config.colBackground
        opacity: 0.3
    }

    // --- Horloge numérique (style "digital" d'end-4) ---------------------------------------
    Column {
        id: clock
        opacity: root.idle ? 0 : 1
        Behavior on opacity { NumberAnimation { duration: 500; easing.type: Easing.InOutQuad } }
        anchors.horizontalCenter: parent.horizontalCenter
        y: 457 * root.s
        spacing: 0

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: Qt.formatTime(root.now, "h:mm AP") // même format que l'écran de verrouillage (time.format)
            color: config.colText
            font.family: root.fontMain
            font.pixelSize: 90 * root.s
            font.variableAxes: ({ "wght": 700, "wdth": 100, "ROND": 0 })
            style: Text.Raised
            styleColor: "#40000000"
        }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            topPadding: -17 * root.s
            text: Qt.formatDate(root.now, "ddd, dd/MM")
            color: config.colText
            font.family: "Space Grotesk"
            font.pixelSize: 20 * root.s
            style: Text.Raised
            styleColor: "#40000000"
        }
        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            topPadding: 25 * root.s
            spacing: 4 * root.s
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "lock"
                color: config.colText
                font.family: root.fontIcons
                font.pixelSize: 22 * root.s
                style: Text.Raised
                styleColor: "#40000000"
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "Locked"
                color: config.colText
                font.family: "Space Grotesk"
                font.pixelSize: 17 * root.s
                style: Text.Raised
                styleColor: "#40000000"
            }
        }
    }

    // --- Barre du bas : mot de passe et arrêt (comme l'écran de verrouillage) ---------------
    component Pill: Rectangle {
        height: 56 * root.s
        radius: height / 2
        color: root.idle ? Qt.rgba(1, 1, 1, 0.12) : config.colPill
        border.width: 1
        border.color: root.idle ? Qt.rgba(1, 1, 1, 0.28) : "transparent"
        Behavior on color { ColorAnimation { duration: 500; easing.type: Easing.InOutQuad } }
        Behavior on border.color { ColorAnimation { duration: 500; easing.type: Easing.InOutQuad } }
        layer.enabled: !root.idle
        layer.effect: MultiEffect {
            shadowEnabled: true
            shadowColor: "#80000000"
            shadowBlur: 0.5
            shadowVerticalOffset: 2 * root.s
        }
    }
    component Icon: Text {
        font.family: root.fontIcons
        font.pixelSize: 22 * root.s
        color: config.colPillText
        verticalAlignment: Text.AlignVCenter
    }
    component Label: Text {
        font.family: root.fontMain
        font.pixelSize: 15 * root.s
        color: config.colPillText
        verticalAlignment: Text.AlignVCenter
    }
    component IconButton: Rectangle {
        id: btn
        property alias icon: btnIcon.text
        signal clicked()
        width: 40 * root.s
        height: width
        y: (56 * root.s - height) / 2
        radius: width / 2
        color: btnArea.containsMouse ? Qt.rgba(1, 1, 1, 0.08) : "transparent"
        Icon { id: btnIcon; anchors.centerIn: parent }
        MouseArea {
            id: btnArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: btn.clicked()
        }
    }

    // Centre : champ de mot de passe + bouton flèche
    Pill {
        id: centerPill
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 20 * root.s
        width: 264 * root.s

        Rectangle {
            id: fieldBg
            anchors.left: parent.left
            anchors.leftMargin: 8 * root.s
            anchors.verticalCenter: parent.verticalCenter
            width: 200 * root.s
            height: 40 * root.s
            radius: height / 2
            color: root.idle ? Qt.rgba(1, 1, 1, 0.08) : config.colField
            Behavior on color { ColorAnimation { duration: 500; easing.type: Easing.InOutQuad } }

            TextField {
                id: password
                anchors.fill: parent
                leftPadding: 10 * root.s
                rightPadding: 10 * root.s
                focus: true
                echoMode: TextInput.Password
                passwordCharacter: "●"
                verticalAlignment: TextInput.AlignVCenter
                font.family: root.fontMain
                font.pixelSize: 15 * root.s
                // Texte invisible quand les formes Material sont disponibles (elles le remplacent)
                color: shapesLoader.status === Loader.Ready ? "transparent" : config.colText
                selectedTextColor: shapesLoader.status === Loader.Ready ? "transparent" : config.colOnPrimary
                selectionColor: shapesLoader.status === Loader.Ready ? "transparent" : config.colPrimary
                placeholderText: root.failed ? "Incorrect password" : "Enter password"
                placeholderTextColor: root.failed ? config.colError : config.colSubtext
                background: Item {}
                onTextEdited: { root.failed = false; root.activity(); }
                Keys.onPressed: root.activity()
                onAccepted: root.tryLogin()
                Component.onCompleted: forceActiveFocus()
            }

            // Formes Material à la place des points (PasswordShapes.qml + shapes/ d'end-4)
            Loader {
                id: shapesLoader
                anchors.fill: parent
                anchors.leftMargin: password.leftPadding
                anchors.rightMargin: password.rightPadding
                source: "PasswordShapes.qml"
                onLoaded: {
                    item.color = Qt.binding(() => config.colPrimary);
                    item.settledColor = Qt.binding(() => config.colText);
                    item.length = Qt.binding(() => password.text.length);
                    item.cursorPosition = Qt.binding(() => password.cursorPosition);
                    item.charSize = Qt.binding(() => 20 * root.s);
                }
            }
        }

        Rectangle {
            anchors.right: parent.right
            anchors.rightMargin: 8 * root.s
            anchors.verticalCenter: parent.verticalCenter
            width: 40 * root.s
            height: width
            radius: width / 2
            color: config.colPrimary
            Icon {
                anchors.centerIn: parent
                text: "arrow_forward"
                font.pixelSize: 24 * root.s
                color: config.colOnPrimary
            }
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: root.tryLogin()
            }
        }
    }

    // Droite : arrêt
    Pill {
        anchors.left: centerPill.right
        anchors.leftMargin: 12 * root.s
        anchors.bottom: centerPill.bottom
        width: rightRow.implicitWidth + 16 * root.s

        Row {
            id: rightRow
            anchors.centerIn: parent
            spacing: 2 * root.s
            IconButton { icon: "power_settings_new"; visible: sddm.canPowerOff; onClicked: sddm.powerOff() }
        }
    }

    function tryLogin() {
        if (password.text !== "")
            sddm.login(root.userName, password.text, root.sessionIndex)
    }

    Connections {
        target: sddm
        function onLoginFailed() {
            password.text = ""
            root.failed = true
            password.forceActiveFocus()
        }
    }
}
