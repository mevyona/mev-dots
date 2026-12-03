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
        anchors.horizontalCenter: parent.horizontalCenter
        y: 457 * root.s
        spacing: 0

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: Qt.formatTime(root.now, "hh:mm")
            color: config.colText
            font.family: root.fontMain
            font.pixelSize: 90 * root.s
            font.variableAxes: ({ "wght": 350, "wdth": 100, "ROND": 0 })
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

    // --- Barre du bas : trois pastilles ---------------------------------------------------
    component Pill: Rectangle {
        height: 56 * root.s
        radius: height / 2
        color: config.colPill
        layer.enabled: true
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
            color: config.colField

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
                onTextEdited: root.failed = false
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

    // Gauche : utilisateur + disposition clavier
    Pill {
        anchors.right: centerPill.left
        anchors.rightMargin: 12 * root.s
        anchors.bottom: centerPill.bottom
        width: leftRow.implicitWidth + 36 * root.s

        Row {
            id: leftRow
            anchors.centerIn: parent
            spacing: 6 * root.s
            Icon { text: "account_circle"; height: 56 * root.s }
            Label { text: root.userName; height: 56 * root.s }
            Item { width: 12 * root.s; height: 1 }
            Icon { text: "keyboard_alt"; height: 56 * root.s }
            Label {
                height: 56 * root.s
                text: {
                    const l = keyboard.layouts[keyboard.currentLayout];
                    return l ? l.shortName : "us";
                }
            }
        }
    }

    // Droite : veille, arrêt, redémarrage
    Pill {
        anchors.left: centerPill.right
        anchors.leftMargin: 12 * root.s
        anchors.bottom: centerPill.bottom
        width: rightRow.implicitWidth + 16 * root.s

        Row {
            id: rightRow
            anchors.centerIn: parent
            spacing: 2 * root.s
            Row {
                visible: root.batteryLevel >= 0
                height: 56 * root.s
                spacing: 4 * root.s
                rightPadding: 8 * root.s
                Icon {
                    height: parent.height
                    text: root.batteryCharging ? "bolt" : "battery_android_full"
                    color: root.batteryLow ? config.colError : config.colPillText
                }
                Label {
                    height: parent.height
                    text: root.batteryLevel
                    color: root.batteryLow ? config.colError : config.colPillText
                }
            }
            IconButton { icon: "dark_mode"; visible: sddm.canSuspend; onClicked: sddm.suspend() }
            IconButton { icon: "power_settings_new"; visible: sddm.canPowerOff; onClicked: sddm.powerOff() }
            IconButton { icon: "restart_alt"; visible: sddm.canReboot; onClicked: sddm.reboot() }
        }
    }

    // Batterie lue dans /sys (nécessite QML_XHR_ALLOW_FILE_READ=1, réglé dans sddm.conf)
    property int batteryLevel: -1
    property bool batteryCharging: false
    readonly property bool batteryLow: batteryLevel >= 0 && batteryLevel <= 20 && !batteryCharging

    function readSys(path) {
        try {
            const xhr = new XMLHttpRequest();
            xhr.open("GET", "file://" + path, false);
            xhr.send();
            return xhr.responseText ? xhr.responseText.trim() : "";
        } catch (e) {
            return "";
        }
    }
    function updateBattery() {
        for (const name of ["BAT0", "BAT1", "BAT2", "BATT"]) {
            const cap = readSys("/sys/class/power_supply/" + name + "/capacity");
            if (cap !== "" && !isNaN(parseInt(cap))) {
                root.batteryLevel = parseInt(cap);
                root.batteryCharging = readSys("/sys/class/power_supply/" + name + "/status") === "Charging";
                return;
            }
        }
        root.batteryLevel = -1;
    }
    Timer {
        interval: 30000; running: true; repeat: true; triggeredOnStart: true
        onTriggered: root.updateBattery()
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
