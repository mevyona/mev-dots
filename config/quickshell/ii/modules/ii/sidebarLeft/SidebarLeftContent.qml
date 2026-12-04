import Quickshell.Wayland
import Quickshell.Io
import Quickshell
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Qt5Compat.GraphicalEffects
import Qt.labs.synchronizer

Item {
    id: root
    required property var scopeRoot
    property int sidebarPadding: 10
    anchors.fill: parent
    property bool aiChatEnabled: Config.options.policies.ai !== 0
    property bool translatorEnabled: Config.options.sidebar.translator.enable
    property bool animeEnabled: Config.options.policies.weeb !== 0
    property bool animeCloset: Config.options.policies.weeb === 2
    property var tabButtonList: [
        {"icon": "smartphone", "name": Translation.tr("Phone")}, // ArchRice
        ...(root.archriceBudsConnected ? [{"icon": "earbuds", "name": Translation.tr("Earbuds")}] : []), // ArchRice
        ...(root.aiChatEnabled ? [{"icon": "neurology", "name": Translation.tr("Intelligence")}] : []),
        ...(root.translatorEnabled ? [{"icon": "translate", "name": Translation.tr("Translator")}] : []),
        ...((root.animeEnabled && !root.animeCloset) ? [{"icon": "bookmark_heart", "name": Translation.tr("Anime")}] : [])
    ]
    readonly property bool archriceBudsConnected: BluetoothStatus.connectedDevices.some(d => d.paired && (d.name ?? "").startsWith("QCY")) // ArchRice
    property int tabCount: swipeView.count

    function focusActiveItem() {
        swipeView.currentItem.forceActiveFocus()
    }

    Keys.onPressed: (event) => {
        if (event.modifiers === Qt.ControlModifier) {
            if (event.key === Qt.Key_PageDown) {
                swipeView.incrementCurrentIndex()
                event.accepted = true;
            }
            else if (event.key === Qt.Key_PageUp) {
                swipeView.decrementCurrentIndex()
                event.accepted = true;
            }
        }
    }

    ColumnLayout {
        anchors {
            fill: parent
            margins: sidebarPadding
        }
        spacing: sidebarPadding

        Toolbar {
            visible: tabButtonList.length > 1 // ArchRice : masquée s'il n'y a qu'un onglet
            Layout.alignment: Qt.AlignHCenter
            enableShadow: false
            ToolbarTabBar {
                id: tabBar
                Layout.alignment: Qt.AlignHCenter
                tabButtonList: root.tabButtonList
                currentIndex: swipeView.currentIndex
            }
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.fillHeight: true
            implicitWidth: swipeView.implicitWidth
            implicitHeight: swipeView.implicitHeight
            radius: Appearance.rounding.normal
            color: "transparent" // ArchRice : pas de box dans une box

            SwipeView { // Content pages
                id: swipeView
                anchors.fill: parent
                spacing: 10
                currentIndex: tabBar.currentIndex

                clip: true
                layer.enabled: true
                layer.effect: OpacityMask {
                    maskSource: Rectangle {
                        width: swipeView.width
                        height: swipeView.height
                        radius: Appearance.rounding.small
                    }
                }

                contentChildren: [
                    phoneTabComponent.createObject(), // ArchRice
                    ...(root.archriceBudsConnected ? [earbudsTabComponent.createObject()] : []), // ArchRice
                    ...(root.aiChatEnabled ? [aiChat.createObject()] : []),
                    ...(root.translatorEnabled ? [translator.createObject()] : []),
                    ...((root.tabButtonList.length === 0 || (!root.aiChatEnabled && !root.translatorEnabled && root.animeCloset)) ? [placeholder.createObject()] : []),
                    ...(root.animeEnabled ? [anime.createObject()] : []),
                ]
            }
        }

        // >>> ArchRice : onglet Phone
        Component {
            id: phoneTabComponent
            Item {
                id: phoneTab

                readonly property string script: Quickshell.env("HOME") + "/.config/hypr/scripts/phone.py"
                property var status: ({})
                property var threads: []
                property var messages: []
                property var contacts: []
                property var recentImages: []
                property var pendingFiles: []      // images à joindre au prochain envoi
                property bool pickerOpen: false
                property var openThread: null      // conversation ouverte (dernier message du fil)
                property bool composing: false     // écran « nouveau message »
                property bool loadingThread: false
                property string view: "messages"   // liste affichée : « messages » ou « notifications »
                property var phoneNotifs: []       // notifications affichées sur le téléphone
                property string replyingTo: ""     // notification à laquelle on répond
                property bool dropHover: false     // fichier glissé au-dessus de l'onglet
                readonly property bool online: status.available === true && status.reachable === true
                readonly property bool writing: openThread !== null || composing
                // La barre peut recréer ses onglets : seul l'onglet réellement affiché, barre ouverte, travaille
                readonly property bool active: SwipeView.view !== null && GlobalStates.sidebarLeftOpen
                onActiveChanged: if (active) { refreshStatus(); refreshThreads(); refreshNotifs(); }

                function phone(args) {
                    Quickshell.execDetached(["python3", "-I", phoneTab.script, ...args]);
                }
                function refreshStatus() { if (!statusProc.running) statusProc.running = true; }
                function refreshThreads() { if (!threadsProc.running) threadsProc.running = true; }
                function refreshNotifs() { if (!notifsProc.running) notifsProc.running = true; }
                // Notification effacée ou réponse envoyée : retirée tout de suite, la liste se recharge ensuite
                function dismissNotif(n) {
                    phoneTab.phoneNotifs = phoneTab.phoneNotifs.filter(x => x.id !== n.id);
                    phone(["dismiss", String(n.id)]);
                }
                function replyNotif(n, text) {
                    if (text.trim() === "") return;
                    phone(["notif-reply", String(n.id), text]);
                    phoneTab.replyingTo = "";
                    phoneTab.refreshNotifs();
                }
                // Fichiers envoyés au téléphone (dossier Téléchargements), par le bouton ou un glisser-déposer
                function shareFiles(files) {
                    const list = files.map(f => decodeURIComponent(String(f).replace(/^file:\/\//, ""))).filter(f => f !== "");
                    if (list.length > 0) phone(["share", ...list]);
                }
                function loadThread() {
                    if (!phoneTab.openThread) return;
                    threadProc.command = ["python3", "-I", phoneTab.script, "thread", String(phoneTab.openThread.thread), "40"];
                    phoneTab.loadingThread = true;
                    threadProc.running = true;
                }
                function resetComposer() {
                    messageField.text = "";
                    phoneTab.pendingFiles = [];
                    phoneTab.pickerOpen = false;
                }
                function open(conv) {
                    phoneTab.composing = false;
                    phoneTab.messages = [];
                    phoneTab.openThread = conv;
                    resetComposer();
                    loadThread();
                    Qt.callLater(() => messageField.forceActiveFocus()); // prêt à écrire, sans cliquer
                }
                function startCompose() {
                    phoneTab.openThread = null;
                    phoneTab.composing = true;
                    numberField.text = "";
                    resetComposer();
                    if (phoneTab.contacts.length === 0 && !contactsProc.running) contactsProc.running = true;
                    numberField.forceActiveFocus();
                }
                function back() {
                    phoneTab.openThread = null;
                    phoneTab.composing = false;
                    phoneTab.messages = [];
                    resetComposer();
                }
                function send() {
                    const text = messageField.text;
                    if (!phoneTab.online || (text.trim() === "" && phoneTab.pendingFiles.length === 0)) return;
                    if (phoneTab.composing) {
                        if (numberField.text.trim() === "") return;
                        phone(["send", numberField.text.trim(), text, ...phoneTab.pendingFiles]);
                        phoneTab.composing = false;
                    } else if (phoneTab.openThread) {
                        phone(["reply", String(phoneTab.openThread.thread), text, ...phoneTab.pendingFiles]);
                    }
                    resetComposer();
                    reloadSoon();
                }
                function addFile(file) {
                    if (file && !phoneTab.pendingFiles.includes(file)) phoneTab.pendingFiles = [...phoneTab.pendingFiles, file];
                }
                function removeFile(file) {
                    phoneTab.pendingFiles = phoneTab.pendingFiles.filter(f => f !== file);
                }
                function togglePicker() {
                    phoneTab.pickerOpen = !phoneTab.pickerOpen;
                    if (phoneTab.pickerOpen && !recentProc.running) recentProc.running = true;
                }
                function browse() {
                    // La fenêtre de choix passe au-dessus du bureau : on ferme la barre, on la rouvre après
                    GlobalStates.sidebarLeftOpen = false;
                    pickProc.running = true;
                }
                function openAttachment(att) {
                    phoneTab.previewGif = att.mime === "image/gif";
                    attachProc.command = ["python3", "-I", phoneTab.script, "attachment", String(att.part), att.uid];
                    attachProc.running = true;
                }
                // Aperçu en grand, par-dessus l'écran (comme Discord) ; Échap ou clic à côté pour fermer
                property bool ringConfirm: false   // fenêtre « faire sonner ? » affichée
                property string previewPath: ""
                property bool previewGif: false
                function showPreview(path, gif) {
                    phoneTab.previewGif = gif;
                    phoneTab.previewPath = path;
                }
                function savePreview() {
                    const dir = Quickshell.env("HOME") + "/Pictures/Phone";
                    const ext = phoneTab.previewGif ? ".gif" : ".jpg";
                    Quickshell.execDetached(["bash", "-c", 'mkdir -p "$1" && cp "$2" "$1/$(date +%Y%m%d-%H%M%S)$3"'
                        + ' && notify-send -a Phone -i image "Image enregistrée" "~/Pictures/Phone"', "save", dir, phoneTab.previewPath, ext]);
                }
                function digits(s) {
                    const d = (s || "").replace(/\D/g, "");
                    return d.length >= 9 ? d.slice(-9) : d;
                }
                // Contacts filtrés par le champ « numéro » (nom ou chiffres)
                function filteredContacts() {
                    const q = numberField.text.trim().toLowerCase();
                    if (q === "") return phoneTab.contacts;
                    const qd = q.replace(/\D/g, "");
                    return phoneTab.contacts.filter(c => c.name.toLowerCase().includes(q)
                        || (qd.length > 0 && c.number.replace(/\D/g, "").includes(qd)));
                }
                // Contact choisi : sa conversation si elle existe, sinon nouveau message vers son numéro
                function pickContact(c) {
                    const conv = phoneTab.threads.find(t => t.addresses.length === 1 && digits(t.addresses[0]) === c.key);
                    if (conv) {
                        open(conv);
                    } else {
                        numberField.text = c.number;
                        messageField.forceActiveFocus();
                    }
                }
                function fileName(p) { return p.split("/").pop(); }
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
                // --- Défilement à inertie (pavé tactile) : la liste suit les doigts, puis continue sur sa
                // lancée et ralentit quand on les lève (Qt ne le fait pas tout seul pour le pavé tactile)
                property var kinetic: ({})       // par liste : derniers mouvements [temps, delta]
                property var kineticView: null   // liste qui défilait en dernier (fin détectée par timer)
                function kineticWheel(view, key, ev) {
                    // Molette de souris (crans de 120, pas de pixels) : comportement normal de Qt
                    if (ev.pixelDelta.y === 0 && ev.phase === Qt.NoScrollPhase) { ev.accepted = false; return; }
                    const now = Date.now();
                    const st = phoneTab.kinetic[key] ?? (phoneTab.kinetic[key] = { samples: [] });
                    if (ev.phase === Qt.ScrollBegin) { view.cancelFlick(); st.samples = []; }
                    const dy = ev.pixelDelta.y !== 0 ? ev.pixelDelta.y : ev.angleDelta.y / 8;
                    if (dy !== 0) {
                        view.cancelFlick();
                        const top = view.originY, bottom = Math.max(top, top + view.contentHeight - view.height);
                        view.contentY = Math.max(top, Math.min(view.contentY - dy, bottom));
                        st.samples.push([now, dy]);
                        st.samples = st.samples.filter(s => now - s[0] < 100);
                        phoneTab.kineticView = { view: view, key: key };
                        kineticEnd.restart();
                    }
                    if (ev.phase === Qt.ScrollEnd) kineticRelease(view, key);
                    ev.accepted = true;
                }
                function kineticRelease(view, key) {
                    kineticEnd.stop();
                    const st = phoneTab.kinetic[key];
                    if (!st) return;
                    const now = Date.now();
                    const recent = st.samples.filter(s => now - s[0] < 100);
                    st.samples = [];
                    if (recent.length < 2) return;  // doigts arrêtés avant d'être levés : pas d'élan
                    const span = Math.max(16, now - recent[0][0]);
                    const velocity = recent.reduce((a, s) => a + s[1], 0) * 1000 / span;
                    if (Math.abs(velocity) > 80) view.flick(0, velocity * 1.4);
                }
                // Sans signal « doigts levés » (ScrollEnd), la fin du geste est déduite d'une courte pause
                Timer {
                    id: kineticEnd
                    interval: 70
                    onTriggered: if (phoneTab.kineticView) phoneTab.kineticRelease(phoneTab.kineticView.view, phoneTab.kineticView.key)
                }

                // Après un envoi, le téléphone met un instant à confirmer : on recharge un peu plus tard
                function reloadSoon() { reloadTimer.restart(); }
                function reloadAll() {
                    phone(["refresh"]);
                    refreshStatus();
                    refreshThreads();
                    loadThread();
                    reloadSoon();
                }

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
                Process {
                    id: notifsProc
                    command: ["python3", "-I", phoneTab.script, "notifications"]
                    stdout: StdioCollector {
                        onStreamFinished: { try { phoneTab.phoneNotifs = JSON.parse(text); } catch (e) {} }
                    }
                }
                Process {
                    id: sharePickProc
                    command: ["zenity", "--file-selection", "--multiple", "--separator=\n", "--title=Envoyer au téléphone"]
                    stdout: StdioCollector {
                        onStreamFinished: {
                            phoneTab.shareFiles(text.split("\n").filter(f => f.trim() !== ""));
                            GlobalStates.sidebarLeftOpen = true;
                        }
                    }
                }
                Process {
                    id: contactsProc
                    command: ["python3", "-I", phoneTab.script, "contacts"]
                    stdout: StdioCollector {
                        onStreamFinished: { try { phoneTab.contacts = JSON.parse(text); } catch (e) {} }
                    }
                }
                Process {
                    id: recentProc
                    command: ["python3", "-I", phoneTab.script, "recent-images"]
                    stdout: StdioCollector {
                        onStreamFinished: { try { phoneTab.recentImages = JSON.parse(text); } catch (e) {} }
                    }
                }
                Process {
                    id: attachProc
                    stdout: StdioCollector {
                        onStreamFinished: {
                            try {
                                const p = JSON.parse(text).path;
                                if (p) phoneTab.showPreview(p, phoneTab.previewGif);
                            } catch (e) {}
                        }
                    }
                }
                Process {
                    id: pickProc
                    command: ["zenity", "--file-selection", "--multiple", "--separator=\n",
                              "--title=Images à envoyer", "--file-filter=Images | *.jpg *.jpeg *.png *.gif *.webp *.JPG *.PNG"]
                    stdout: StdioCollector {
                        onStreamFinished: {
                            for (const f of text.split("\n")) if (f.trim() !== "") phoneTab.addFile(f.trim());
                            phoneTab.pickerOpen = false;
                            GlobalStates.sidebarLeftOpen = true;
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
                            } else if (line === "notifs") {
                                phoneTab.refreshNotifs();
                            } else if (line === "status") {
                                phoneTab.refreshStatus();
                            }
                        }
                    }
                    onRunningChanged: if (!running && phoneTab.active) watchRestart.restart()
                }
                Connections {
                    target: GlobalFocusGrab
                    function onDismissed() { phoneTab.previewPath = ""; }
                }
                LazyLoader {
                    active: phoneTab.previewPath !== ""
                    PanelWindow {
                        id: previewWindow
                        color: "transparent"
                        anchors { top: true; bottom: true; left: true; right: true }
                        exclusionMode: ExclusionMode.Ignore
                        WlrLayershell.layer: WlrLayer.Overlay
                        WlrLayershell.namespace: "quickshell:phonePreview"
                        WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
                        // fait partie du même groupe que la barre : cliquer dedans ne la ferme pas
                        Component.onCompleted: GlobalFocusGrab.addDismissable(previewWindow)
                        Component.onDestruction: GlobalFocusGrab.removeDismissable(previewWindow)

                        Rectangle {
                            id: previewBackdrop
                            anchors.fill: parent
                            color: Qt.rgba(0, 0, 0, 0.82)
                            opacity: 0
                            Component.onCompleted: opacity = 1
                            Behavior on opacity { NumberAnimation { duration: 150 } }
                            focus: true
                            Keys.onEscapePressed: phoneTab.previewPath = ""
                            MouseArea { anchors.fill: parent; onClicked: phoneTab.previewPath = "" }

                            Image {
                                id: previewStill
                                anchors.centerIn: parent
                                visible: !phoneTab.previewGif
                                width: Math.min(sourceSize.width, parent.width * 0.85)
                                height: Math.min(sourceSize.height, parent.height * 0.85)
                                fillMode: Image.PreserveAspectFit
                                asynchronous: true
                                source: phoneTab.previewGif ? "" : "file://" + encodeURI(phoneTab.previewPath)
                                MouseArea { anchors.fill: parent }  // clic sur l'image : ne ferme pas
                            }
                            AnimatedImage {
                                anchors.centerIn: parent
                                visible: phoneTab.previewGif
                                width: Math.min(sourceSize.width * 2, parent.width * 0.85)
                                height: Math.min(sourceSize.height * 2, parent.height * 0.85)
                                fillMode: Image.PreserveAspectFit
                                playing: visible
                                source: phoneTab.previewGif ? "file://" + encodeURI(phoneTab.previewPath) : ""
                                MouseArea { anchors.fill: parent }
                            }
                            Row {
                                anchors.top: parent.top
                                anchors.right: parent.right
                                anchors.margins: 24
                                spacing: 10
                                IconToolbarButton {
                                    Layout.fillHeight: false
                                    implicitHeight: 40
                                    implicitWidth: 40
                                    text: "download"
                                    onClicked: phoneTab.savePreview()
                                    StyledToolTip { text: Translation.tr("Save to Pictures") }
                                }
                                IconToolbarButton {
                                    Layout.fillHeight: false
                                    implicitHeight: 40
                                    implicitWidth: 40
                                    text: "close"
                                    onClicked: phoneTab.previewPath = ""
                                    StyledToolTip { text: Translation.tr("Close (Esc)") }
                                }
                            }
                        }
                    }
                }
                Timer { id: watchRestart; interval: 5000; onTriggered: watchProc.running = phoneTab.active }
                Timer { id: reloadTimer; interval: 2500; onTriggered: { phoneTab.refreshThreads(); phoneTab.loadThread(); } }
                Timer { interval: 60000; running: phoneTab.active; repeat: true; onTriggered: phoneTab.refreshStatus() }

                // Fichiers glissés sur l'onglet (depuis Nautilus…) : envoyés au téléphone
                DropArea {
                    anchors.fill: parent
                    z: 100
                    enabled: phoneTab.online
                    onEntered: drag => { phoneTab.dropHover = drag.hasUrls; }
                    onExited: phoneTab.dropHover = false
                    onDropped: drop => {
                        phoneTab.dropHover = false;
                        if (drop.hasUrls) phoneTab.shareFiles(drop.urls);
                    }
                    Rectangle {
                        anchors.fill: parent
                        anchors.margins: 6
                        visible: phoneTab.dropHover
                        radius: Appearance.rounding.normal
                        color: Appearance.colors.colPrimaryContainer
                        opacity: 0.95
                        border.width: 2
                        border.color: Appearance.colors.colPrimary
                        ColumnLayout {
                            anchors.centerIn: parent
                            MaterialSymbol {
                                Layout.alignment: Qt.AlignHCenter
                                text: "upload_file"
                                iconSize: 48
                                color: Appearance.colors.colOnPrimaryContainer
                            }
                            StyledText {
                                text: Translation.tr("Drop to send to the phone")
                                color: Appearance.colors.colOnPrimaryContainer
                            }
                        }
                    }
                }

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
                                // Envoyer des fichiers au téléphone (on peut aussi les glisser sur l'onglet)
                                Layout.fillHeight: false
                                implicitHeight: 34
                                implicitWidth: 34
                                text: "upload_file"
                                enabled: phoneTab.online && !sharePickProc.running
                                onClicked: { GlobalStates.sidebarLeftOpen = false; sharePickProc.running = true; }
                                StyledToolTip { text: Translation.tr("Send files to the phone") }
                            }
                            IconToolbarButton {
                                // ToolbarButton remplit la hauteur par défaut : taille fixe ici
                                Layout.fillHeight: false
                                implicitHeight: 34
                                implicitWidth: 34
                                text: "notifications_active" // ring_volume paraissait plus bas que les autres
                                enabled: phoneTab.online
                                onClicked: phoneTab.ringConfirm = true // confirmation d'abord (pas en plein cours)
                                StyledToolTip { text: Translation.tr("Ring the phone") }
                            }
                            IconToolbarButton {
                                // Recharger : redemande les conversations au téléphone, puis tout relit
                                Layout.fillHeight: false
                                implicitHeight: 34
                                implicitWidth: 34
                                text: "refresh"
                                enabled: phoneTab.online && !threadsProc.running
                                onClicked: phoneTab.reloadAll()
                                StyledToolTip { text: Translation.tr("Reload messages") }
                            }
                            IconToolbarButton {
                                Layout.fillHeight: false
                                implicitHeight: 34
                                implicitWidth: 34
                                text: "edit_square"
                                enabled: phoneTab.online
                                onClicked: phoneTab.startCompose()
                                StyledToolTip { text: Translation.tr("New message") }
                            }
                        }
                    }

                    // --- Messages / Notifications -----------------------------------------------------
                    RowLayout {
                        visible: !phoneTab.writing
                        Layout.fillWidth: true
                        spacing: 6
                        Repeater {
                            model: [
                                { key: "messages", icon: "chat", label: Translation.tr("Messages") },
                                { key: "notifications", icon: "notifications", label: Translation.tr("Notifications") },
                            ]
                            delegate: RippleButton {
                                id: tabButton
                                required property var modelData
                                Layout.fillWidth: true
                                implicitHeight: 34
                                buttonRadius: Appearance.rounding.full
                                toggled: phoneTab.view === modelData.key
                                colBackground: Appearance.colors.colLayer2
                                onClicked: {
                                    phoneTab.view = modelData.key;
                                    if (modelData.key === "notifications") phoneTab.refreshNotifs();
                                }
                                contentItem: Item {
                                  RowLayout {
                                    anchors.centerIn: parent
                                    spacing: 6
                                    MaterialSymbol {
                                        text: tabButton.modelData.icon
                                        iconSize: Appearance.font.pixelSize.larger
                                        color: tabButton.toggled ? Appearance.colors.colOnPrimary : Appearance.colors.colOnLayer2
                                    }
                                    StyledText {
                                        text: tabButton.modelData.label
                                            + (tabButton.modelData.key === "notifications" && phoneTab.phoneNotifs.length > 0
                                               ? ` (${phoneTab.phoneNotifs.length})` : "")
                                        color: tabButton.toggled ? Appearance.colors.colOnPrimary : Appearance.colors.colOnLayer2
                                    }
                                  }
                                }
                            }
                        }
                    }

                    // --- Liste des conversations ------------------------------------------------------
                    ListView {
                        id: threadList
                        flickDeceleration: 1800
                        maximumFlickVelocity: 6000
                        visible: !phoneTab.writing && phoneTab.view === "messages"
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        clip: true
                        spacing: 2
                        model: phoneTab.threads
                        MouseArea {
                            parent: threadList
                            anchors.fill: parent
                            z: 10
                            acceptedButtons: Qt.NoButton
                            onWheel: ev => phoneTab.kineticWheel(threadList, "threadList", ev)
                        }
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
                                        visible: !convItemPhoto.visible
                                        text: phoneTab.initial(phoneTab.title(convItem.modelData))
                                        font.weight: Font.Medium
                                        color: convItem.modelData.read ? Appearance.colors.colOnLayer2 : Appearance.colors.colOnPrimaryContainer
                                    }
                                    // Photo du contact (fiche synchronisée par KDE Connect), découpée en rond
                                    Image {
                                        id: convItemPhoto
                                        anchors.fill: parent
                                        visible: status === Image.Ready
                                        source: convItem.modelData.photo ? "file://" + encodeURI(convItem.modelData.photo) : ""
                                        sourceSize.width: 72
                                        sourceSize.height: 72
                                        fillMode: Image.PreserveAspectCrop
                                        asynchronous: true
                                        layer.enabled: true
                                        layer.effect: OpacityMask {
                                            maskSource: Rectangle { width: 36; height: 36; radius: 18 }
                                        }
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
                                        text: (convItem.modelData.sent ? Translation.tr("You: ") : "")
                                            + (convItem.modelData.body !== "" ? convItem.modelData.body
                                               : (convItem.modelData.attachments > 0 ? "🖼 " + Translation.tr("Image") : ""))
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

                    // --- Notifications du téléphone ---------------------------------------------------
                    ListView {
                        id: notifList
                        flickDeceleration: 1800
                        maximumFlickVelocity: 6000
                        visible: !phoneTab.writing && phoneTab.view === "notifications"
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        clip: true
                        spacing: 6
                        model: phoneTab.phoneNotifs
                        MouseArea {
                            parent: notifList
                            anchors.fill: parent
                            z: 10
                            acceptedButtons: Qt.NoButton
                            onWheel: ev => phoneTab.kineticWheel(notifList, "notifList", ev)
                        }
                        ScrollBar.vertical: StyledScrollBar {}

                        delegate: Rectangle {
                            id: notifCard
                            required property var modelData
                            readonly property bool replying: phoneTab.replyingTo === String(modelData.id)
                            width: notifList.width
                            implicitHeight: notifCol.implicitHeight + 20
                            radius: Appearance.rounding.normal
                            color: Appearance.colors.colLayer2

                            ColumnLayout {
                                id: notifCol
                                anchors { left: parent.left; right: parent.right; top: parent.top; margins: 10 }
                                spacing: 4
                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 8
                                    Image {
                                        visible: notifCard.modelData.icon !== ""
                                        source: notifCard.modelData.icon !== "" ? "file://" + encodeURI(notifCard.modelData.icon.replace(/^file:\/\//, "")) : ""
                                        sourceSize.width: 40
                                        sourceSize.height: 40
                                        Layout.preferredWidth: 20
                                        Layout.preferredHeight: 20
                                        fillMode: Image.PreserveAspectFit
                                    }
                                    StyledText {
                                        Layout.fillWidth: true
                                        elide: Text.ElideRight
                                        text: notifCard.modelData.app
                                        font.pixelSize: Appearance.font.pixelSize.smaller
                                        color: Appearance.colors.colSubtext
                                    }
                                    IconToolbarButton {
                                        visible: notifCard.modelData.replyable
                                        Layout.fillHeight: false
                                        implicitHeight: 28
                                        implicitWidth: 28
                                        text: "reply"
                                        onClicked: {
                                            phoneTab.replyingTo = notifCard.replying ? "" : String(notifCard.modelData.id);
                                            if (phoneTab.replyingTo !== "") Qt.callLater(() => notifReplyField.forceActiveFocus());
                                        }
                                        StyledToolTip { text: Translation.tr("Reply") }
                                    }
                                    IconToolbarButton {
                                        visible: notifCard.modelData.dismissable
                                        Layout.fillHeight: false
                                        implicitHeight: 28
                                        implicitWidth: 28
                                        text: "close"
                                        onClicked: phoneTab.dismissNotif(notifCard.modelData)
                                        StyledToolTip { text: Translation.tr("Dismiss on the phone") }
                                    }
                                }
                                StyledText {
                                    Layout.fillWidth: true
                                    visible: text !== ""
                                    wrapMode: Text.Wrap
                                    text: notifCard.modelData.title
                                    font.weight: Font.Medium
                                    color: Appearance.colors.colOnLayer2
                                }
                                StyledText {
                                    Layout.fillWidth: true
                                    visible: text !== ""
                                    wrapMode: Text.Wrap
                                    maximumLineCount: 4
                                    elide: Text.ElideRight
                                    text: notifCard.modelData.text
                                    font.pixelSize: Appearance.font.pixelSize.smaller
                                    color: Appearance.colors.colSubtext
                                }
                                RowLayout {
                                    visible: notifCard.replying
                                    Layout.fillWidth: true
                                    spacing: 6
                                    ToolbarTextField {
                                        id: notifReplyField
                                        Layout.fillWidth: true
                                        placeholderText: Translation.tr("Reply…")
                                        onAccepted: { phoneTab.replyNotif(notifCard.modelData, text); text = ""; }
                                    }
                                    IconToolbarButton {
                                        Layout.fillHeight: false
                                        implicitHeight: 34
                                        implicitWidth: 34
                                        text: "send"
                                        onClicked: { phoneTab.replyNotif(notifCard.modelData, notifReplyField.text); notifReplyField.text = ""; }
                                    }
                                }
                            }
                        }

                        StyledText {
                            anchors.centerIn: parent
                            visible: notifList.count === 0
                            text: phoneTab.online ? Translation.tr("No notifications on the phone") : ""
                            color: Appearance.colors.colSubtext
                        }
                    }

                    // --- En-tête de la conversation ou du nouveau message -----------------------------
                    RowLayout {
                        visible: phoneTab.writing
                        Layout.fillWidth: true
                        IconToolbarButton {
                            Layout.fillHeight: false
                            implicitHeight: 34
                            implicitWidth: 34
                            text: "arrow_back"
                            onClicked: phoneTab.back()
                        }
                        StyledText {
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                            text: phoneTab.composing ? Translation.tr("New message") : phoneTab.title(phoneTab.openThread)
                            font.pixelSize: Appearance.font.pixelSize.normal
                            font.weight: Font.Medium
                            color: Appearance.colors.colOnLayer1
                        }
                        StyledText {
                            visible: phoneTab.loadingThread || attachProc.running
                            text: attachProc.running ? Translation.tr("Opening image…") : Translation.tr("Loading…")
                            font.pixelSize: Appearance.font.pixelSize.smaller
                            color: Appearance.colors.colSubtext
                        }
                    }

                    // --- Messages de la conversation --------------------------------------------------
                    ListView {
                        id: messageList
                        flickDeceleration: 1800
                        maximumFlickVelocity: 6000
                        visible: phoneTab.openThread !== null
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        clip: true
                        spacing: 6
                        model: phoneTab.messages
                        MouseArea {
                            parent: messageList
                            anchors.fill: parent
                            z: 10
                            acceptedButtons: Qt.NoButton
                            onWheel: ev => phoneTab.kineticWheel(messageList, "messageList", ev)
                        }
                        ScrollBar.vertical: StyledScrollBar {}
                        onCountChanged: Qt.callLater(() => messageList.positionViewAtEnd())

                        delegate: Item {
                            id: msgItem
                            required property var modelData
                            readonly property bool hasImages: modelData.attachments.length > 0
                            width: messageList.width
                            implicitHeight: bubble.implicitHeight

                            Rectangle {
                                id: bubble
                                // image seule (sans texte) : pas de bulle de couleur autour, image aux coins arrondis
                                readonly property bool imageOnly: msgItem.hasImages && msgItem.modelData.body === "" && !msgItem.modelData.code
                                anchors.right: msgItem.modelData.sent ? parent.right : undefined
                                anchors.left: msgItem.modelData.sent ? undefined : parent.left
                                // arrondi + 2 px : sinon un demi-pixel manquant renvoie la dernière lettre à la ligne
                                width: Math.min(Math.max(bubbleText.visible ? Math.ceil(bubbleText.implicitWidth) + 2 : 0,
                                                         msgItem.hasImages ? 200 : 0, timeLabel.implicitWidth) + 24,
                                                msgItem.width * 0.82)
                                implicitHeight: bubbleCol.implicitHeight + 14
                                radius: Appearance.rounding.normal
                                color: bubble.imageOnly ? "transparent"
                                     : msgItem.modelData.sent ? Appearance.colors.colPrimaryContainer : Appearance.colors.colLayer2

                                ColumnLayout {
                                    id: bubbleCol
                                    anchors.fill: parent
                                    anchors.margins: bubble.imageOnly ? 0 : 7
                                    anchors.leftMargin: bubble.imageOnly ? 0 : 12
                                    anchors.rightMargin: bubble.imageOnly ? 0 : 12
                                    spacing: 4
                                    StyledText {
                                        visible: !msgItem.modelData.sent && (phoneTab.openThread?.addresses.length ?? 0) > 1
                                        text: msgItem.modelData.names.join(", ")
                                        font.pixelSize: Appearance.font.pixelSize.smallest
                                        font.weight: Font.Medium
                                        color: Appearance.colors.colPrimary
                                    }
                                    // Images : miniature envoyée par le téléphone (image fixe) ; les GIF sont
                                    // téléchargés en entier pour s'animer. Clic = aperçu en grand.
                                    Repeater {
                                        model: msgItem.modelData.attachments
                                        delegate: Item {
                                            id: thumb
                                            required property var modelData
                                            readonly property bool isGif: thumb.modelData.mime === "image/gif"
                                            // image envoyée depuis le PC (trace locale) : déjà sur le disque
                                            property string fullPath: thumb.modelData.local ?? ""
                                            // proportions du GIF une fois chargé, sinon de la miniature
                                            // (taille réelle chargée : sourceSize vaut 600×0 quand on la limite)
                                            readonly property real ratio: anim.visible && anim.implicitWidth > 0
                                                ? anim.implicitHeight / anim.implicitWidth
                                                : still.status === Image.Ready && still.implicitWidth > 0
                                                ? still.implicitHeight / still.implicitWidth : 0.75
                                            Layout.fillWidth: true
                                            Layout.preferredHeight: Math.min(260, width * ratio)

                                            Image {
                                                id: still
                                                anchors.fill: parent
                                                visible: !anim.visible
                                                fillMode: Image.PreserveAspectFit
                                                horizontalAlignment: msgItem.modelData.sent ? Image.AlignRight : Image.AlignLeft
                                                layer.enabled: true
                                                layer.effect: OpacityMask {
                                                    maskSource: Rectangle {
                                                        width: still.width
                                                        height: still.height
                                                        color: "transparent"
                                                        Rectangle {
                                                            x: msgItem.modelData.sent ? parent.width - still.paintedWidth : 0
                                                            y: (parent.height - still.paintedHeight) / 2
                                                            width: still.paintedWidth
                                                            height: still.paintedHeight
                                                            radius: Appearance.rounding.normal
                                                        }
                                                    }
                                                }
                                                asynchronous: true
                                                sourceSize.width: 600
                                                source: thumb.modelData.local ? "file://" + encodeURI(thumb.modelData.local)
                                                      : thumb.modelData.thumb ? `data:image/png;base64,${thumb.modelData.thumb}` : ""
                                            }
                                            AnimatedImage {
                                                id: anim
                                                anchors.fill: parent
                                                visible: thumb.isGif && status === AnimatedImage.Ready
                                                fillMode: Image.PreserveAspectFit
                                                horizontalAlignment: msgItem.modelData.sent ? Image.AlignRight : Image.AlignLeft
                                                layer.enabled: true
                                                layer.effect: OpacityMask {
                                                    maskSource: Rectangle {
                                                        width: anim.width
                                                        height: anim.height
                                                        color: "transparent"
                                                        Rectangle {
                                                            x: msgItem.modelData.sent ? parent.width - anim.paintedWidth : 0
                                                            y: (parent.height - anim.paintedHeight) / 2
                                                            width: anim.paintedWidth
                                                            height: anim.paintedHeight
                                                            radius: Appearance.rounding.normal
                                                        }
                                                    }
                                                }
                                                asynchronous: true
                                                playing: visible && phoneTab.active
                                                source: thumb.isGif && thumb.fullPath ? "file://" + encodeURI(thumb.fullPath) : ""
                                            }
                                            // GIF : fichier complet demandé au téléphone (ou pris dans le cache)
                                            Process {
                                                running: thumb.isGif && thumb.fullPath === ""
                                                command: ["python3", "-I", phoneTab.script, "attachment",
                                                          String(thumb.modelData.part), thumb.modelData.uid]
                                                stdout: StdioCollector {
                                                    onStreamFinished: { try { thumb.fullPath = JSON.parse(text).path ?? ""; } catch (e) {} }
                                                }
                                            }
                                            MaterialSymbol {
                                                anchors.centerIn: parent
                                                visible: still.status !== Image.Ready && !anim.visible
                                                text: "image"
                                                iconSize: Appearance.font.pixelSize.huge
                                                color: Appearance.colors.colSubtext
                                            }
                                            MouseArea {
                                                anchors.fill: parent
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: thumb.fullPath ? phoneTab.showPreview(thumb.fullPath, thumb.isGif)
                                                                          : phoneTab.openAttachment(thumb.modelData)
                                            }
                                        }
                                    }
                                    StyledText {
                                        id: bubbleText
                                        visible: msgItem.modelData.body !== ""
                                        Layout.fillWidth: true
                                        wrapMode: Text.Wrap
                                        textFormat: Text.PlainText
                                        text: msgItem.modelData.body
                                        color: msgItem.modelData.sent ? Appearance.colors.colOnPrimaryContainer : Appearance.colors.colOnLayer2
                                    }
                                    // Code de vérification détecté par phone.py : un clic le copie
                                    RippleButton {
                                        id: codeButton
                                        visible: !!msgItem.modelData.code
                                        property bool copied: false
                                        implicitHeight: 30
                                        implicitWidth: codeRow.implicitWidth + 20
                                        buttonRadius: Appearance.rounding.full
                                        colBackground: Appearance.colors.colSecondaryContainer
                                        onClicked: {
                                            Quickshell.clipboardText = msgItem.modelData.code;
                                            codeButton.copied = true;
                                            copiedTimer.restart();
                                        }
                                        Timer { id: copiedTimer; interval: 2000; onTriggered: codeButton.copied = false }
                                        contentItem: RowLayout {
                                            id: codeRow
                                            anchors.centerIn: parent
                                            spacing: 6
                                            MaterialSymbol {
                                                text: codeButton.copied ? "check" : "content_copy"
                                                iconSize: Appearance.font.pixelSize.normal
                                                color: Appearance.colors.colOnSecondaryContainer
                                            }
                                            StyledText {
                                                text: codeButton.copied ? Translation.tr("Copied") : (msgItem.modelData.code ?? "")
                                                font.weight: Font.Medium
                                                font.letterSpacing: 1
                                                color: Appearance.colors.colOnSecondaryContainer
                                            }
                                        }
                                    }
                                    StyledText {
                                        id: timeLabel
                                        Layout.alignment: (bubble.imageOnly && !msgItem.modelData.sent) ? Qt.AlignLeft : Qt.AlignRight
                                        text: phoneTab.timeText(msgItem.modelData.date)
                                            + (phoneTab.timeText(msgItem.modelData.date).includes(":") ? "" : " " + Qt.formatTime(new Date(msgItem.modelData.date), "hh:mm"))
                                        font.pixelSize: Appearance.font.pixelSize.smallest
                                        color: Appearance.colors.colSubtext
                                    }
                                }
                            }
                        }
                    }

                    // --- Nouveau message : destinataire et contacts -----------------------------------
                    ToolbarTextField {
                        id: numberField
                        visible: phoneTab.composing
                        Layout.fillWidth: true
                        Layout.fillHeight: false
                        colBackground: Appearance.colors.colLayer2
                        placeholderText: Translation.tr("Name or phone number")
                        inputMethodHints: Qt.ImhNoPredictiveText
                    }
                    ListView {
                        id: contactList
                        flickDeceleration: 1800
                        maximumFlickVelocity: 6000
                        visible: phoneTab.composing
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        clip: true
                        spacing: 2
                        model: phoneTab.composing ? phoneTab.filteredContacts() : []
                        MouseArea {
                            parent: contactList
                            anchors.fill: parent
                            z: 10
                            acceptedButtons: Qt.NoButton
                            onWheel: ev => phoneTab.kineticWheel(contactList, "contactList", ev)
                        }
                        ScrollBar.vertical: StyledScrollBar {}

                        delegate: RippleButton {
                            id: contactItem
                            required property var modelData
                            width: contactList.width
                            implicitHeight: contactRow.implicitHeight + 12
                            buttonRadius: Appearance.rounding.small
                            onClicked: phoneTab.pickContact(modelData)

                            contentItem: RowLayout {
                                id: contactRow
                                anchors.fill: parent
                                anchors.margins: 6
                                spacing: 10
                                Rectangle {
                                    implicitWidth: 32
                                    implicitHeight: 32
                                    radius: Appearance.rounding.full
                                    color: Appearance.colors.colLayer2
                                    StyledText {
                                        anchors.centerIn: parent
                                        visible: !contactItemPhoto.visible
                                        text: phoneTab.initial(contactItem.modelData.name)
                                        color: Appearance.colors.colOnLayer2
                                    }
                                    // Photo du contact (fiche synchronisée par KDE Connect), découpée en rond
                                    Image {
                                        id: contactItemPhoto
                                        anchors.fill: parent
                                        visible: status === Image.Ready
                                        source: contactItem.modelData.photo ? "file://" + encodeURI(contactItem.modelData.photo) : ""
                                        sourceSize.width: 64
                                        sourceSize.height: 64
                                        fillMode: Image.PreserveAspectCrop
                                        asynchronous: true
                                        layer.enabled: true
                                        layer.effect: OpacityMask {
                                            maskSource: Rectangle { width: 32; height: 32; radius: 16 }
                                        }
                                    }
                                }
                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 0
                                    StyledText {
                                        Layout.fillWidth: true
                                        elide: Text.ElideRight
                                        text: contactItem.modelData.name
                                        color: Appearance.colors.colOnLayer1
                                    }
                                    StyledText {
                                        text: contactItem.modelData.number
                                        font.pixelSize: Appearance.font.pixelSize.smaller
                                        color: Appearance.colors.colSubtext
                                    }
                                }
                            }
                        }

                        StyledText {
                            anchors.centerIn: parent
                            visible: contactList.count === 0
                            text: phoneTab.contacts.length === 0 ? Translation.tr("Loading contacts…") : Translation.tr("No contact — type a number")
                            color: Appearance.colors.colSubtext
                        }
                    }

                    // --- Images à joindre ---------------------------------------------------------------
                    Flow {
                        visible: phoneTab.writing && phoneTab.pendingFiles.length > 0
                        Layout.fillWidth: true
                        spacing: 6
                        Repeater {
                            model: phoneTab.pendingFiles
                            delegate: Rectangle {
                                id: chip
                                required property string modelData
                                width: 64
                                height: 64
                                radius: Appearance.rounding.small
                                color: Appearance.colors.colLayer2
                                clip: true
                                Image {
                                    anchors.fill: parent
                                    fillMode: Image.PreserveAspectCrop
                                    asynchronous: true
                                    sourceSize.width: 128
                                    source: "file://" + encodeURI(chip.modelData)
                                }
                                Rectangle {
                                    anchors.top: parent.top
                                    anchors.right: parent.right
                                    anchors.margins: 2
                                    width: 20
                                    height: 20
                                    radius: 10
                                    color: Appearance.colors.colLayer1
                                    MaterialSymbol {
                                        anchors.centerIn: parent
                                        text: "close"
                                        iconSize: 14
                                        color: Appearance.colors.colOnLayer1
                                    }
                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: phoneTab.removeFile(chip.modelData)
                                    }
                                }
                            }
                        }
                    }

                    // Sélecteur : images récentes + « Parcourir… »
                    Rectangle {
                        visible: phoneTab.writing && phoneTab.pickerOpen
                        Layout.fillWidth: true
                        implicitHeight: Math.min(pickerGrid.contentHeight, 200) + 16
                        radius: Appearance.rounding.normal
                        color: Appearance.colors.colLayer2

                        GridView {
                            id: pickerGrid
                            anchors.fill: parent
                            anchors.margins: 8
                            clip: true
                            cellWidth: Math.floor(width / 4)
                            cellHeight: cellWidth
                            model: ["__browse__", ...phoneTab.recentImages]
                            delegate: Item {
                                id: pickItem
                                required property string modelData
                                width: pickerGrid.cellWidth
                                height: pickerGrid.cellHeight
                                Rectangle {
                                    anchors.fill: parent
                                    anchors.margins: 3
                                    radius: Appearance.rounding.small
                                    color: Appearance.colors.colLayer1
                                    clip: true
                                    Image {
                                        visible: pickItem.modelData !== "__browse__"
                                        anchors.fill: parent
                                        fillMode: Image.PreserveAspectCrop
                                        asynchronous: true
                                        sourceSize.width: 160
                                        source: pickItem.modelData !== "__browse__" ? "file://" + encodeURI(pickItem.modelData) : ""
                                    }
                                    ColumnLayout {
                                        visible: pickItem.modelData === "__browse__"
                                        anchors.centerIn: parent
                                        spacing: 2
                                        MaterialSymbol {
                                            Layout.alignment: Qt.AlignHCenter
                                            text: "folder_open"
                                            iconSize: Appearance.font.pixelSize.huge
                                            color: Appearance.colors.colOnLayer1
                                        }
                                        StyledText {
                                            Layout.alignment: Qt.AlignHCenter
                                            text: Translation.tr("Browse…")
                                            font.pixelSize: Appearance.font.pixelSize.smallest
                                            color: Appearance.colors.colOnLayer1
                                        }
                                    }
                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            if (pickItem.modelData === "__browse__") phoneTab.browse();
                                            else { phoneTab.addFile(pickItem.modelData); phoneTab.pickerOpen = false; }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // --- Saisie : joindre une image, message, envoyer ---------------------------------
                    RowLayout {
                        visible: phoneTab.writing
                        Layout.fillWidth: true
                        spacing: 6
                        IconToolbarButton {
                            Layout.fillHeight: false
                            implicitHeight: 34
                            implicitWidth: 34
                            text: "image"
                            toggled: phoneTab.pickerOpen
                            enabled: phoneTab.online
                            onClicked: phoneTab.togglePicker()
                            StyledToolTip { text: Translation.tr("Attach images") }
                        }
                        ToolbarTextField {
                            id: messageField
                            Layout.fillWidth: true
                            Layout.fillHeight: false
                            colBackground: Appearance.colors.colLayer2
                            placeholderText: Translation.tr("Message")
                            enabled: phoneTab.online
                            onAccepted: phoneTab.send()
                        }
                        IconToolbarButton {
                            Layout.fillHeight: false
                            implicitHeight: 34
                            implicitWidth: 34
                            text: "send"
                            enabled: phoneTab.online && (messageField.text.trim() !== "" || phoneTab.pendingFiles.length > 0)
                                && (!phoneTab.composing || numberField.text.trim() !== "")
                            onClicked: phoneTab.send()
                            StyledToolTip { text: Translation.tr("Send") }
                        }
                    }
                }

                // Confirmation avant de faire sonner le téléphone (il sonne fort, même en silencieux)
                Rectangle {
                    visible: phoneTab.ringConfirm
                    anchors.fill: parent
                    z: 100
                    radius: Appearance.rounding.normal
                    color: Qt.rgba(0, 0, 0, 0.6)
                    focus: visible
                    Keys.onEscapePressed: phoneTab.ringConfirm = false
                    MouseArea { anchors.fill: parent; onClicked: phoneTab.ringConfirm = false }
                    Rectangle {
                        anchors.centerIn: parent
                        width: Math.min(parent.width - 40, 320)
                        implicitHeight: ringCol.implicitHeight + 36
                        radius: Appearance.rounding.large
                        color: Appearance.colors.colLayer1
                        MouseArea { anchors.fill: parent } // les clics dans la carte ne la ferment pas
                        ColumnLayout {
                            id: ringCol
                            anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; margins: 18 }
                            spacing: 10
                            MaterialSymbol {
                                Layout.alignment: Qt.AlignHCenter
                                text: "notifications_active"
                                iconSize: 32
                                color: Appearance.colors.colError
                            }
                            StyledText {
                                Layout.alignment: Qt.AlignHCenter
                                text: Translation.tr("Ring the phone?")
                                font.pixelSize: Appearance.font.pixelSize.large
                                color: Appearance.colors.colOnLayer1
                            }
                            StyledText {
                                Layout.fillWidth: true
                                horizontalAlignment: Text.AlignHCenter
                                wrapMode: Text.WordWrap
                                text: Translation.tr("It will ring loudly, even in silent mode.")
                                font.pixelSize: Appearance.font.pixelSize.small
                                color: Appearance.colors.colSubtext
                            }
                            RowLayout {
                                Layout.fillWidth: true
                                Layout.topMargin: 4
                                spacing: 8
                                RippleButton {
                                    Layout.fillWidth: true
                                    implicitHeight: 38
                                    buttonRadius: Appearance.rounding.full
                                    colBackground: Appearance.colors.colLayer2
                                    onClicked: phoneTab.ringConfirm = false
                                    contentItem: StyledText {
                                        horizontalAlignment: Text.AlignHCenter
                                        verticalAlignment: Text.AlignVCenter
                                        text: Translation.tr("Cancel")
                                        color: Appearance.colors.colOnLayer2
                                    }
                                }
                                RippleButton {
                                    Layout.fillWidth: true
                                    implicitHeight: 38
                                    buttonRadius: Appearance.rounding.full
                                    colBackground: Appearance.colors.colError
                                    colBackgroundHover: Appearance.colors.colErrorHover ?? Appearance.colors.colError
                                    onClicked: { phoneTab.ringConfirm = false; phoneTab.phone(["ring"]); }
                                    contentItem: StyledText {
                                        horizontalAlignment: Text.AlignHCenter
                                        verticalAlignment: Text.AlignVCenter
                                        text: Translation.tr("Ring")
                                        color: Appearance.colors.colOnError
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
        // <<< ArchRice : onglet Phone

        // >>> ArchRice : onglet Écouteurs
        Component {
            id: earbudsTabComponent
            Item {
                id: budsTab

                readonly property string script: Quickshell.env("HOME") + "/.config/hypr/scripts/earbuds.py"
                property var st: ({})
                readonly property bool linked: st.connected === true
                readonly property var anc: st.anc ?? ({ mode: "off" })
                readonly property var sceneList: [
                    { id: "indoor", name: Translation.tr("Indoor"), levels: true },
                    { id: "commute", name: Translation.tr("Commute"), levels: true },
                    { id: "noisy", name: Translation.tr("Noisy"), levels: true },
                    { id: "wind", name: Translation.tr("Wind"), levels: false },
                    { id: "adaptive", name: Translation.tr("Adaptive"), levels: false }
                ]
                readonly property var currentScene: sceneList.find(s => s.id === anc.scene) ?? sceneList[2]
                property string refused: ""
                readonly property string imgDir: "file://" + Quickshell.env("HOME") + "/.local/share/archrice/earbuds/"
                // Photos absentes : téléchargement (une seule fois) au premier affichage de l'onglet
                Process {
                    running: budsTab.visible
                    command: [Quickshell.env("HOME") + "/.config/hypr/scripts/earbuds-images.sh"]
                }

                // Le lien n'est ouvert que barre ouverte ; une ligne JSON par changement d'état
                Process {
                    running: GlobalStates.sidebarLeftOpen && budsTab.visible
                    command: [budsTab.script, "watch"]
                    stdout: SplitParser {
                        onRead: data => {
                            try {
                                const d = JSON.parse(data);
                                if (budsTab.pending && d.anc && JSON.stringify(d.anc) !== budsTab.pending) {
                                    budsTab.refused = "";
                                }
                                budsTab.st = d;
                            } catch (e) {}
                        }
                    }
                }

                // Commande envoyée : si l'état ne bouge pas, les écouteurs l'ont refusée
                property string pending: ""
                Timer {
                    id: refuseCheck
                    interval: 2500
                    onTriggered: {
                        if (budsTab.pending && JSON.stringify(budsTab.anc) === budsTab.pending)
                            budsTab.refused = Translation.tr("The earbuds refused: wear both of them");
                        budsTab.pending = "";
                    }
                }
                Timer { running: budsTab.refused !== ""; interval: 6000; onTriggered: budsTab.refused = "" }

                function send(args) {
                    if (args[0] === "anc") {
                        pending = JSON.stringify(anc);
                        refuseCheck.restart();
                    }
                    Quickshell.execDetached([script, ...args]);
                }

                function sideText(b) {
                    return (b && b.level > 0) ? `${b.level} %` : "—";
                }

                Flickable {
                    anchors.fill: parent
                    anchors.margins: 12
                    contentHeight: col.implicitHeight
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds

                    ColumnLayout {
                        id: col
                        width: parent.width
                        spacing: 10

                        // En-tête : nom et état, comme la ligne du haut de la barre de droite
                        RowLayout {
                            Layout.fillWidth: true
                            Layout.leftMargin: 4
                            spacing: 10
                            MaterialSymbol {
                                text: "earbuds"
                                iconSize: 26
                                fill: budsTab.linked ? 1 : 0
                                color: Appearance.colors.colOnLayer1
                            }
                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: -2
                                StyledText {
                                    Layout.fillWidth: true
                                    elide: Text.ElideRight
                                    text: budsTab.st.name ?? Translation.tr("Earbuds")
                                    font.pixelSize: Appearance.font.pixelSize.large
                                    color: Appearance.colors.colOnLayer1
                                }
                                StyledText {
                                    text: budsTab.linked ? (budsTab.st.profile === "call" ? Translation.tr("Connected · call quality") : Translation.tr("Connected")) : Translation.tr("Connecting…")
                                    font.pixelSize: Appearance.font.pixelSize.smaller
                                    color: Appearance.colors.colSubtext
                                }
                            }
                        }

                        // Batterie façon macOS : photo de chaque écouteur, pourcentage et niveau dessous
                        // (photos téléchargées depuis le site QCY par earbuds-images.sh, pas dans le dépôt)
                        Rectangle {
                            visible: budsTab.linked
                            Layout.fillWidth: true
                            implicitHeight: 178
                            radius: Appearance.rounding.normal
                            color: Appearance.colors.colLayer1
                            RowLayout {
                                anchors.fill: parent
                                anchors.margins: 12
                                spacing: 8
                                Repeater {
                                    model: [
                                        { k: "left", label: Translation.tr("Left"), img: "bud-left.png" },
                                        { k: "right", label: Translation.tr("Right"), img: "bud-right.png" },
                                        // boîtier : jamais transmis par le firmware 2.0.6 (QCYKit), affiché s'il l'est un jour
                                        ...((budsTab.st.battery?.case?.level ?? 0) > 0 ? [{ k: "case", label: Translation.tr("Case"), img: "case.png" }] : [])
                                    ]
                                    // colonnes de même largeur (conteneur sans largeur minimale), contenu centré
                                    delegate: Item {
                                        id: side
                                        required property var modelData
                                        readonly property var b: budsTab.st.battery?.[modelData.k]
                                        readonly property bool active: (b?.level ?? 0) > 0
                                        Layout.fillWidth: true
                                        Layout.fillHeight: true
                                        Layout.preferredWidth: 1
                                      ColumnLayout {
                                        anchors.centerIn: parent
                                        spacing: 4
                                        Image {
                                            Layout.alignment: Qt.AlignHCenter
                                            Layout.preferredHeight: 100
                                            Layout.preferredWidth: 100
                                            fillMode: Image.PreserveAspectFit
                                            mipmap: true
                                            cache: false // photos régénérées par earbuds-images.sh --force
                                            source: budsTab.imgDir + side.modelData.img
                                            opacity: side.active ? 1 : 0.35
                                            MaterialSymbol { // si les photos ne sont pas (encore) là
                                                anchors.centerIn: parent
                                                visible: parent.status !== Image.Ready
                                                text: "earbuds"
                                                iconSize: 48
                                                color: Appearance.colors.colSubtext
                                            }
                                        }
                                        RowLayout {
                                            Layout.alignment: Qt.AlignHCenter
                                            spacing: 2
                                            MaterialSymbol {
                                                visible: side.b?.charging ?? false
                                                text: "bolt"
                                                iconSize: 16
                                                fill: 1
                                                color: Appearance.colors.colPrimary
                                            }
                                            StyledText {
                                                text: side.active ? `${side.b.level} %` : "—"
                                                font.pixelSize: Appearance.font.pixelSize.large
                                                font.weight: Font.Medium
                                                color: Appearance.colors.colOnLayer1
                                            }
                                        }
                                        Rectangle { // niveau
                                            Layout.alignment: Qt.AlignHCenter
                                            Layout.preferredWidth: 70
                                            Layout.preferredHeight: 4
                                            radius: 2
                                            color: Appearance.colors.colSecondaryContainer
                                            Rectangle {
                                                width: parent.width * Math.min(1, (side.b?.level ?? 0) / 100)
                                                height: parent.height
                                                radius: 2
                                                color: (side.b?.level ?? 0) <= 20 ? Appearance.colors.colError : Appearance.colors.colPrimary
                                            }
                                        }
                                        StyledText {
                                            Layout.alignment: Qt.AlignHCenter
                                            text: side.active ? side.modelData.label : Translation.tr("%1 · not in use").arg(side.modelData.label)
                                            font.pixelSize: Appearance.font.pixelSize.smaller
                                            color: Appearance.colors.colSubtext
                                        }
                                    }
                                      }
                                }
                            }
                        }

                        // Mode sonore : panneau comme les réglages rapides de droite (tuiles colLayer2 sur colLayer1)
                        Rectangle {
                            visible: budsTab.linked
                            Layout.fillWidth: true
                            implicitHeight: modeCol.implicitHeight + 20
                            radius: Appearance.rounding.normal
                            color: Appearance.colors.colLayer1
                            ColumnLayout {
                                id: modeCol
                                anchors { fill: parent; margins: 10 }
                                spacing: 8
                            // Mode sonore : tuiles comme les réglages rapides de droite
                            StyledText {
                                visible: budsTab.linked
                                Layout.leftMargin: 4
                                Layout.topMargin: 4
                                text: Translation.tr("Sound mode")
                                font.pixelSize: Appearance.font.pixelSize.small
                                color: Appearance.colors.colSubtext
                            }
                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 6
                                Repeater {
                                    model: [
                                        { id: "anc", name: Translation.tr("ANC"), icon: "noise_control_on", args: ["anc", "noisy", "3"] },
                                        { id: "transparency", name: Translation.tr("Transparency"), icon: "hearing", args: ["anc", "transparency", "3"] },
                                        { id: "off", name: Translation.tr("Off"), icon: "noise_control_off", args: ["anc", "off"] }
                                    ]
                                    delegate: GroupButton {
                                        id: tile
                                        required property var modelData
                                        Layout.fillWidth: true
                                        Layout.preferredWidth: 1 // tuiles de même largeur
                                        baseHeight: 72
                                        bounce: false
                                        toggled: budsTab.anc.mode === modelData.id
                                        colBackground: Appearance.colors.colLayer2
                                        colBackgroundHover: Appearance.colors.colLayer2Hover
                                        colBackgroundActive: Appearance.colors.colLayer2Active
                                        buttonRadius: toggled ? Appearance.rounding.large : Appearance.rounding.full
                                        buttonRadiusPressed: Appearance.rounding.normal
                                        onClicked: if (!toggled) budsTab.send(modelData.args)
                                        contentItem: ColumnLayout {
                                            spacing: 2
                                            MaterialSymbol {
                                                Layout.alignment: Qt.AlignHCenter
                                                text: tile.modelData.icon
                                                iconSize: 24
                                                fill: tile.toggled ? 1 : 0
                                                color: tile.toggled ? Appearance.colors.colOnPrimary : Appearance.colors.colOnLayer2
                                            }
                                            StyledText {
                                                Layout.alignment: Qt.AlignHCenter
                                                text: tile.modelData.name
                                                font.pixelSize: Appearance.font.pixelSize.smaller
                                                font.weight: 600
                                                color: tile.toggled ? Appearance.colors.colOnPrimary : Appearance.colors.colOnLayer2
                                            }
                                        }
                                    }
                                }
                            }

                            // Réduction : scène et niveau
                            Flow {
                                visible: budsTab.anc.mode === "anc"
                                Layout.fillWidth: true
                                spacing: 6
                                Repeater {
                                    model: budsTab.sceneList
                                    delegate: GroupButton {
                                        id: chip
                                        required property var modelData
                                        bounce: false
                                        horizontalPadding: 14
                                        baseHeight: 34
                                        toggled: budsTab.anc.scene === modelData.id
                                        colBackground: Appearance.colors.colLayer2
                                        colBackgroundHover: Appearance.colors.colLayer2Hover
                                        colBackgroundActive: Appearance.colors.colLayer2Active
                                        buttonRadius: Appearance.rounding.full
                                        onClicked: budsTab.send(["anc", modelData.id, String(Math.max(1, budsTab.anc.level || 3))])
                                        contentItem: StyledText {
                                            text: chip.modelData.name
                                            horizontalAlignment: Text.AlignHCenter
                                            font.pixelSize: Appearance.font.pixelSize.small
                                            color: chip.toggled ? Appearance.colors.colOnPrimary : Appearance.colors.colOnLayer2
                                        }
                                    }
                                }
                            }
                            RowLayout {
                                visible: budsTab.anc.mode === "anc" && budsTab.currentScene.levels
                                Layout.fillWidth: true
                                spacing: 6
                                StyledText {
                                    Layout.leftMargin: 4
                                    text: Translation.tr("Strength")
                                    font.pixelSize: Appearance.font.pixelSize.small
                                    color: Appearance.colors.colSubtext
                                }
                                Repeater {
                                    model: [1, 2, 3]
                                    delegate: GroupButton {
                                        id: lvl
                                        required property int modelData
                                        Layout.fillWidth: true
                                        bounce: false
                                        baseHeight: 34
                                        toggled: budsTab.anc.level === modelData
                                        colBackground: Appearance.colors.colLayer2
                                        colBackgroundHover: Appearance.colors.colLayer2Hover
                                        colBackgroundActive: Appearance.colors.colLayer2Active
                                        buttonRadius: Appearance.rounding.full
                                        onClicked: budsTab.send(["anc", budsTab.currentScene.id, String(modelData)])
                                        contentItem: StyledText {
                                            text: lvl.modelData
                                            horizontalAlignment: Text.AlignHCenter
                                            color: lvl.toggled ? Appearance.colors.colOnPrimary : Appearance.colors.colOnLayer2
                                        }
                                    }
                                }
                            }

                            // Transparence : intensité 1 à 6 (curseur de la barre de droite) et voix
                            Rectangle {
                                visible: budsTab.anc.mode === "transparency"
                                Layout.fillWidth: true
                                implicitHeight: transCol.implicitHeight + 8
                                radius: Appearance.rounding.normal
                                color: Appearance.colors.colLayer2
                                ColumnLayout {
                                    id: transCol
                                    anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter }
                                    anchors.leftMargin: 12
                                    anchors.rightMargin: 8
                                    spacing: 0
                                    StyledSlider {
                                        id: transSlider
                                        Layout.fillWidth: true
                                        enabled: !budsTab.anc.voice
                                        opacity: enabled ? 1 : 0.4
                                        configuration: StyledSlider.Configuration.M
                                        from: 1
                                        to: 6
                                        stepSize: 1
                                        snapMode: Slider.SnapAlways
                                        usePercentTooltip: false
                                        stopIndicatorValues: []
                                        value: budsTab.anc.voice ? 3 : Math.max(1, budsTab.anc.level ?? 3)
                                        onPressedChanged: if (!pressed) budsTab.send(["anc", "transparency", String(Math.round(value))])
                                        MaterialSymbol {
                                            anchors { verticalCenter: parent.verticalCenter; right: parent.right; rightMargin: 8 }
                                            text: "hearing"
                                            iconSize: 20
                                            color: transSlider.value >= 5.5 ? Appearance.colors.colOnPrimary : Appearance.colors.colOnSecondaryContainer
                                        }
                                    }
                                }
                            }
                            GroupButton {
                                id: voiceTile
                                visible: budsTab.anc.mode === "transparency"
                                Layout.fillWidth: true
                                bounce: false
                                baseHeight: 52
                                toggled: budsTab.anc.voice === true
                                colBackground: Appearance.colors.colLayer2
                                colBackgroundHover: Appearance.colors.colLayer2Hover
                                colBackgroundActive: Appearance.colors.colLayer2Active
                                buttonRadius: toggled ? Appearance.rounding.large : Appearance.rounding.full
                                onClicked: budsTab.send(toggled ? ["anc", "transparency", "3"] : ["anc", "voice"])
                                contentItem: RowLayout {
                                    spacing: 10
                                    MaterialSymbol {
                                        Layout.leftMargin: 8
                                        text: "record_voice_over"
                                        iconSize: 22
                                        fill: voiceTile.toggled ? 1 : 0
                                        color: voiceTile.toggled ? Appearance.colors.colOnPrimary : Appearance.colors.colOnLayer2
                                    }
                                    StyledText {
                                        Layout.fillWidth: true
                                        text: Translation.tr("Voice enhancement")
                                        font.weight: 600
                                        font.pixelSize: Appearance.font.pixelSize.small
                                        color: voiceTile.toggled ? Appearance.colors.colOnPrimary : Appearance.colors.colOnLayer2
                                    }
                                }
                            }

                            }
                        }

                        // Mode jeu (latence réduite)
                        GroupButton {
                            id: gameTile
                            visible: budsTab.linked
                            Layout.fillWidth: true
                            Layout.topMargin: 4
                            bounce: false
                            baseHeight: 56
                            toggled: budsTab.st.game === true
                            colBackground: Appearance.colors.colLayer1
                            colBackgroundHover: Appearance.colors.colLayer1Hover
                            colBackgroundActive: Appearance.colors.colLayer1Active
                            buttonRadius: toggled ? Appearance.rounding.large : Appearance.rounding.full
                            onClicked: {
                                budsTab.st = Object.assign({}, budsTab.st, { game: !toggled });
                                budsTab.send(["game", toggled ? "on" : "off"]);
                            }
                            contentItem: RowLayout {
                                spacing: 10
                                MaterialSymbol {
                                    Layout.leftMargin: 8
                                    text: "sports_esports"
                                    iconSize: 22
                                    fill: gameTile.toggled ? 1 : 0
                                    color: gameTile.toggled ? Appearance.colors.colOnPrimary : Appearance.colors.colOnLayer1
                                }
                                ColumnLayout {
                                    spacing: -2
                                    StyledText {
                                        text: Translation.tr("Game mode")
                                        font.weight: 600
                                        font.pixelSize: Appearance.font.pixelSize.small
                                        color: gameTile.toggled ? Appearance.colors.colOnPrimary : Appearance.colors.colOnLayer1
                                    }
                                    StyledText {
                                        text: gameTile.toggled ? Translation.tr("Low latency") : Translation.tr("Off")
                                        font.pixelSize: Appearance.font.pixelSize.smaller
                                        color: gameTile.toggled ? Appearance.colors.colOnPrimary : Appearance.colors.colSubtext
                                    }
                                }
                                Item { Layout.fillWidth: true }
                            }
                        }

                        // Son en qualité « appel » (profil mains libres) : proposer de repasser en musique
                        RippleButton {
                            visible: budsTab.linked && budsTab.st.profile === "call"
                            Layout.fillWidth: true
                            implicitHeight: 52
                            buttonRadius: Appearance.rounding.normal
                            colBackground: Appearance.colors.colErrorContainer
                            colBackgroundHover: Appearance.colors.colErrorContainerHover ?? Appearance.colors.colErrorContainer
                            onClicked: budsTab.send(["audio-fix"])
                            contentItem: RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 14
                                anchors.rightMargin: 14
                                spacing: 10
                                MaterialSymbol { text: "call_quality"; iconSize: 22; color: Appearance.colors.colOnErrorContainer }
                                StyledText {
                                    Layout.fillWidth: true
                                    wrapMode: Text.WordWrap
                                    text: Translation.tr("Call-quality audio. Click to switch back to music quality")
                                    font.pixelSize: Appearance.font.pixelSize.small
                                    color: Appearance.colors.colOnErrorContainer
                                }
                            }
                        }

                        StyledText {
                            visible: budsTab.refused !== ""
                            Layout.fillWidth: true
                            Layout.leftMargin: 4
                            wrapMode: Text.WordWrap
                            text: budsTab.refused
                            font.pixelSize: Appearance.font.pixelSize.smaller
                            color: Appearance.colors.colError
                        }

                        // Écouteurs absents
                        ColumnLayout {
                            visible: !budsTab.linked
                            Layout.fillWidth: true
                            Layout.topMargin: 60
                            spacing: 8
                            MaterialSymbol {
                                Layout.alignment: Qt.AlignHCenter
                                text: "earbuds"
                                iconSize: 56
                                color: Appearance.colors.colSubtext
                            }
                            StyledText {
                                Layout.alignment: Qt.AlignHCenter
                                horizontalAlignment: Text.AlignHCenter
                                text: Translation.tr("Connecting to the earbuds…")
                                color: Appearance.colors.colSubtext
                            }
                        }
                    }
                }
            }
        }
        // <<< ArchRice : onglet Écouteurs

        Component {
            id: aiChat
            AiChat {}
        }
        Component {
            id: translator
            Translator {}
        }
        Component {
            id: anime
            Anime {}
        }
        Component {
            id: placeholder
            Item {
                StyledText {
                    anchors.centerIn: parent
                    text: root.animeCloset ? Translation.tr("Nothing") : Translation.tr("Enjoy your empty sidebar...")
                    color: Appearance.colors.colSubtext
                }
            }
        }
    }
}