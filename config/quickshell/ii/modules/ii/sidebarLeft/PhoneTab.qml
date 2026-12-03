// ArchRice : onglet « Phone » de la barre de gauche (SUPER + A) : état du téléphone et SMS
// via KDE Connect. Inséré dans SidebarLeftContent.qml par scripts/quickshell-phone.py.
// Les données passent par ~/.config/hypr/scripts/phone.py (tout reste sur le réseau local).
// Seul le contenu à partir de « Item { » est inséré : les imports sont ceux de SidebarLeftContent.
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs
import qs.modules.common
import qs.modules.common.widgets

Item {
    id: phoneTab

    readonly property string script: Quickshell.env("HOME") + "/.config/hypr/scripts/phone.py"
    property var status: ({})
    property var threads: []
    property var messages: []
    property var openThread: null      // conversation ouverte (dernier message du fil)
    property bool composing: false     // écran « nouveau message »
    property bool loadingThread: false
    readonly property bool online: status.available === true && status.reachable === true
    // La barre peut recréer ses onglets : seul l'onglet réellement affiché, barre ouverte, travaille
    readonly property bool active: SwipeView.view !== null && GlobalStates.sidebarLeftOpen
    onActiveChanged: if (active) { refreshStatus(); refreshThreads(); }

    function phone(args) {
        Quickshell.execDetached(["python3", "-I", phoneTab.script, ...args]);
    }
    function refreshStatus() { if (!statusProc.running) statusProc.running = true; }
    function refreshThreads() { if (!threadsProc.running) threadsProc.running = true; }
    function loadThread() {
        if (!phoneTab.openThread) return;
        threadProc.command = ["python3", "-I", phoneTab.script, "thread", String(phoneTab.openThread.thread), "40"];
        phoneTab.loadingThread = true;
        threadProc.running = true;
    }
    function open(conv) {
        phoneTab.composing = false;
        phoneTab.messages = [];
        phoneTab.openThread = conv;
        loadThread();
    }
    function title(conv) {
        return conv ? conv.names.join(", ") : "";
    }
    // Première lettre ou chiffre du nom (le moteur JS de QML ne connaît pas \p{L})
    function initial(name) {
        for (const ch of name) {
            if (ch.toLowerCase() !== ch.toUpperCase() || (ch >= "0" && ch <= "9")) return ch.toUpperCase();
        }
        return "#";
    }
    function timeText(ms) {
        const d = new Date(ms), now = new Date();
        if (d.toDateString() === now.toDateString()) return Qt.formatTime(d, "hh:mm");
        const yesterday = new Date(now.getTime() - 86400000);
        if (d.toDateString() === yesterday.toDateString()) return Translation.tr("Yesterday");
        return Qt.formatDate(d, d.getFullYear() === now.getFullYear() ? "dd/MM" : "dd/MM/yy");
    }
    // Après un envoi, le téléphone met un instant à confirmer : on recharge un peu plus tard
    function reloadSoon() { reloadTimer.restart(); }

    Process {
        id: statusProc
        command: ["python3", "-I", phoneTab.script, "status"]
        stdout: StdioCollector {
            onStreamFinished: { try { phoneTab.status = JSON.parse(text); } catch (e) {} }
        }
    }
    Process {
        id: threadsProc
        command: ["python3", "-I", phoneTab.script, "threads"]
        stdout: StdioCollector {
            onStreamFinished: { try { phoneTab.threads = JSON.parse(text); } catch (e) {} }
        }
    }
    Process {
        id: threadProc
        stdout: StdioCollector {
            onStreamFinished: {
                try { phoneTab.messages = JSON.parse(text); } catch (e) {}
                phoneTab.loadingThread = false;
            }
        }
    }
    // Suit KDE Connect en continu : nouveau SMS → listes rechargées, batterie/réseau → état
    Process {
        id: watchProc
        running: phoneTab.active
        command: ["python3", "-I", phoneTab.script, "watch"]
        stdout: SplitParser {
            onRead: line => {
                if (line === "sms") {
                    phoneTab.refreshThreads();
                    if (phoneTab.openThread && !phoneTab.loadingThread) phoneTab.loadThread();
                } else if (line === "status") {
                    phoneTab.refreshStatus();
                }
            }
        }
        onRunningChanged: if (!running && phoneTab.active) watchRestart.restart()
    }
    Timer { id: watchRestart; interval: 5000; onTriggered: watchProc.running = phoneTab.active }
    Timer { id: reloadTimer; interval: 2500; onTriggered: { phoneTab.refreshThreads(); phoneTab.loadThread(); } }
    Timer { interval: 60000; running: phoneTab.active; repeat: true; onTriggered: phoneTab.refreshStatus() }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 10
        spacing: 10

        // --- État du téléphone ------------------------------------------------------------
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: header.implicitHeight + 20
            radius: Appearance.rounding.normal
            color: Appearance.colors.colLayer2

            RowLayout {
                id: header
                anchors.fill: parent
                anchors.margins: 10
                spacing: 8

                MaterialSymbol {
                    text: "smartphone"
                    iconSize: Appearance.font.pixelSize.huge
                    color: phoneTab.online ? Appearance.colors.colPrimary : Appearance.colors.colSubtext
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 0
                    StyledText {
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        text: phoneTab.status.name ?? Translation.tr("No phone")
                        font.pixelSize: Appearance.font.pixelSize.normal
                        font.weight: Font.Medium
                        color: Appearance.colors.colOnLayer2
                    }
                    RowLayout {
                        spacing: 4
                        visible: phoneTab.online
                        MaterialSymbol {
                            text: phoneTab.status.charging ? "battery_charging_full" : "battery_android_full"
                            iconSize: Appearance.font.pixelSize.normal
                            color: (phoneTab.status.battery ?? 100) <= 20 && !phoneTab.status.charging
                                ? Appearance.colors.colError : Appearance.colors.colSubtext
                        }
                        StyledText {
                            text: `${phoneTab.status.battery ?? "?"}%`
                            font.pixelSize: Appearance.font.pixelSize.smaller
                            color: Appearance.colors.colSubtext
                        }
                        Item { implicitWidth: 6 }
                        MaterialSymbol {
                            visible: (phoneTab.status.network ?? "") !== ""
                            text: ["signal_cellular_0_bar", "signal_cellular_1_bar", "signal_cellular_2_bar",
                                   "signal_cellular_3_bar", "signal_cellular_4_bar"][Math.max(0, Math.min(4, phoneTab.status.signal ?? 0))]
                            iconSize: Appearance.font.pixelSize.normal
                            color: Appearance.colors.colSubtext
                        }
                        StyledText {
                            text: phoneTab.status.network ?? ""
                            font.pixelSize: Appearance.font.pixelSize.smaller
                            color: Appearance.colors.colSubtext
                        }
                    }
                    StyledText {
                        visible: !phoneTab.online
                        text: phoneTab.status.available ? Translation.tr("Not reachable — same Wi-Fi?")
                                                        : Translation.tr("Pair a phone with KDE Connect")
                        font.pixelSize: Appearance.font.pixelSize.smaller
                        color: Appearance.colors.colSubtext
                    }
                }
                IconToolbarButton {
                    // ToolbarButton remplit la hauteur par défaut : taille fixe ici
                    Layout.fillHeight: false
                    implicitHeight: 34
                    implicitWidth: 34
                    text: "ring_volume"
                    enabled: phoneTab.online
                    onClicked: phoneTab.phone(["ring"])
                    StyledToolTip { text: Translation.tr("Ring the phone") }
                }
                IconToolbarButton {
                    // ToolbarButton remplit la hauteur par défaut : taille fixe ici
                    Layout.fillHeight: false
                    implicitHeight: 34
                    implicitWidth: 34
                    text: "edit_square"
                    enabled: phoneTab.online
                    onClicked: { phoneTab.openThread = null; phoneTab.composing = true; numberField.forceActiveFocus(); }
                    StyledToolTip { text: Translation.tr("New message") }
                }
            }
        }

        // --- Liste des conversations ------------------------------------------------------
        ListView {
            id: threadList
            visible: !phoneTab.openThread && !phoneTab.composing
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            spacing: 2
            model: phoneTab.threads
            ScrollBar.vertical: StyledScrollBar {}

            delegate: RippleButton {
                id: convItem
                required property var modelData
                width: threadList.width
                implicitHeight: convRow.implicitHeight + 16
                buttonRadius: Appearance.rounding.small
                onClicked: phoneTab.open(modelData)

                contentItem: RowLayout {
                    id: convRow
                    anchors.fill: parent
                    anchors.margins: 8
                    spacing: 10
                    Rectangle {
                        implicitWidth: 36
                        implicitHeight: 36
                        radius: Appearance.rounding.full
                        color: convItem.modelData.read ? Appearance.colors.colLayer2 : Appearance.colors.colPrimaryContainer
                        StyledText {
                            anchors.centerIn: parent
                            text: phoneTab.initial(phoneTab.title(convItem.modelData))
                            font.weight: Font.Medium
                            color: convItem.modelData.read ? Appearance.colors.colOnLayer2 : Appearance.colors.colOnPrimaryContainer
                        }
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 1
                        RowLayout {
                            Layout.fillWidth: true
                            StyledText {
                                Layout.fillWidth: true
                                elide: Text.ElideRight
                                text: phoneTab.title(convItem.modelData)
                                font.weight: convItem.modelData.read ? Font.Normal : Font.Bold
                                color: Appearance.colors.colOnLayer1
                            }
                            StyledText {
                                text: phoneTab.timeText(convItem.modelData.date)
                                font.pixelSize: Appearance.font.pixelSize.smallest
                                color: Appearance.colors.colSubtext
                            }
                        }
                        StyledText {
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                            maximumLineCount: 1
                            text: (convItem.modelData.sent ? Translation.tr("You: ") : "") + convItem.modelData.body
                            font.pixelSize: Appearance.font.pixelSize.smaller
                            font.weight: convItem.modelData.read ? Font.Normal : Font.Medium
                            color: convItem.modelData.read ? Appearance.colors.colSubtext : Appearance.colors.colOnLayer1
                        }
                    }
                }
            }

            StyledText {
                anchors.centerIn: parent
                visible: threadList.count === 0
                text: phoneTab.online ? Translation.tr("No messages yet") : ""
                color: Appearance.colors.colSubtext
            }
        }

        // --- Conversation ouverte ---------------------------------------------------------
        ColumnLayout {
            visible: phoneTab.openThread !== null
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 8

            RowLayout {
                Layout.fillWidth: true
                IconToolbarButton { Layout.fillHeight: false; implicitHeight: 34; implicitWidth: 34; text: "arrow_back"; onClicked: { phoneTab.openThread = null; phoneTab.messages = []; } }
                StyledText {
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    text: phoneTab.title(phoneTab.openThread)
                    font.pixelSize: Appearance.font.pixelSize.normal
                    font.weight: Font.Medium
                    color: Appearance.colors.colOnLayer1
                }
                StyledText {
                    visible: phoneTab.loadingThread
                    text: Translation.tr("Loading…")
                    font.pixelSize: Appearance.font.pixelSize.smaller
                    color: Appearance.colors.colSubtext
                }
            }

            ListView {
                id: messageList
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                spacing: 6
                model: phoneTab.messages
                ScrollBar.vertical: StyledScrollBar {}
                onCountChanged: Qt.callLater(() => messageList.positionViewAtEnd())

                delegate: Item {
                    id: msgItem
                    required property var modelData
                    width: messageList.width
                    implicitHeight: bubble.implicitHeight

                    Rectangle {
                        id: bubble
                        anchors.right: msgItem.modelData.sent ? parent.right : undefined
                        anchors.left: msgItem.modelData.sent ? undefined : parent.left
                        width: Math.min(bubbleText.implicitWidth + 24, msgItem.width * 0.82)
                        implicitHeight: bubbleCol.implicitHeight + 14
                        radius: Appearance.rounding.normal
                        color: msgItem.modelData.sent ? Appearance.colors.colPrimaryContainer : Appearance.colors.colLayer2

                        ColumnLayout {
                            id: bubbleCol
                            anchors.fill: parent
                            anchors.margins: 7
                            anchors.leftMargin: 12
                            anchors.rightMargin: 12
                            spacing: 2
                            StyledText {
                                visible: !msgItem.modelData.sent && (phoneTab.openThread?.addresses.length ?? 0) > 1
                                text: msgItem.modelData.names.join(", ")
                                font.pixelSize: Appearance.font.pixelSize.smallest
                                font.weight: Font.Medium
                                color: Appearance.colors.colPrimary
                            }
                            StyledText {
                                id: bubbleText
                                Layout.fillWidth: true
                                wrapMode: Text.Wrap
                                textFormat: Text.PlainText
                                text: msgItem.modelData.body + (msgItem.modelData.attachments ? " 📎" : "")
                                color: msgItem.modelData.sent ? Appearance.colors.colOnPrimaryContainer : Appearance.colors.colOnLayer2
                            }
                            StyledText {
                                Layout.alignment: Qt.AlignRight
                                text: phoneTab.timeText(msgItem.modelData.date)
                                    + (phoneTab.timeText(msgItem.modelData.date).includes(":") ? "" : " " + Qt.formatTime(new Date(msgItem.modelData.date), "hh:mm"))
                                font.pixelSize: Appearance.font.pixelSize.smallest
                                color: Appearance.colors.colSubtext
                            }
                        }
                    }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 6
                ToolbarTextField {
                    Layout.fillHeight: false
                    colBackground: Appearance.colors.colLayer2
                    id: replyField
                    Layout.fillWidth: true
                    placeholderText: Translation.tr("Message")
                    enabled: phoneTab.online
                    onAccepted: sendReply.clicked()
                }
                IconToolbarButton {
                    // ToolbarButton remplit la hauteur par défaut : taille fixe ici
                    Layout.fillHeight: false
                    implicitHeight: 34
                    implicitWidth: 34
                    id: sendReply
                    text: "send"
                    enabled: phoneTab.online && replyField.text.trim() !== ""
                    onClicked: {
                        if (replyField.text.trim() === "") return;
                        phoneTab.phone(["reply", String(phoneTab.openThread.thread), replyField.text]);
                        replyField.text = "";
                        phoneTab.reloadSoon();
                    }
                }
            }
        }

        // --- Nouveau message --------------------------------------------------------------
        ColumnLayout {
            visible: phoneTab.composing
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 8

            RowLayout {
                Layout.fillWidth: true
                IconToolbarButton { Layout.fillHeight: false; implicitHeight: 34; implicitWidth: 34; text: "arrow_back"; onClicked: phoneTab.composing = false }
                StyledText {
                    text: Translation.tr("New message")
                    font.pixelSize: Appearance.font.pixelSize.normal
                    font.weight: Font.Medium
                    color: Appearance.colors.colOnLayer1
                }
            }
            ToolbarTextField {
                Layout.fillHeight: false
                colBackground: Appearance.colors.colLayer2
                id: numberField
                Layout.fillWidth: true
                placeholderText: Translation.tr("Phone number")
                inputMethodHints: Qt.ImhDialableCharactersOnly
            }
            Item { Layout.fillHeight: true }
            RowLayout {
                Layout.fillWidth: true
                spacing: 6
                ToolbarTextField {
                    Layout.fillHeight: false
                    colBackground: Appearance.colors.colLayer2
                    id: newMessageField
                    Layout.fillWidth: true
                    placeholderText: Translation.tr("Message")
                    onAccepted: sendNew.clicked()
                }
                IconToolbarButton {
                    // ToolbarButton remplit la hauteur par défaut : taille fixe ici
                    Layout.fillHeight: false
                    implicitHeight: 34
                    implicitWidth: 34
                    id: sendNew
                    text: "send"
                    enabled: phoneTab.online && numberField.text.trim() !== "" && newMessageField.text.trim() !== ""
                    onClicked: {
                        if (!enabled) return;
                        phoneTab.phone(["send", numberField.text.trim(), newMessageField.text]);
                        numberField.text = "";
                        newMessageField.text = "";
                        phoneTab.composing = false;
                        phoneTab.reloadSoon();
                    }
                }
            }
        }
    }
}
