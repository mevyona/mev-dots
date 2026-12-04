pragma Singleton
pragma ComponentBehavior: Bound

import qs.modules.common
import qs
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Notifications
import Quickshell.Wayland // ArchRice

/**
 * Provides extra features not in Quickshell.Services.Notifications:
 *  - Persistent storage
 *  - Popup notifications, with timeout
 *  - Notification groups by app
 */
Singleton {
	id: root
    component Notif: QtObject {
        id: wrapper
        required property int notificationId // Could just be `id` but it conflicts with the default prop in QtObject
        property Notification notification
        property list<var> actions: notification?.actions.map((action) => ({
            "identifier": action.identifier,
            "text": action.text,
        })) ?? []
        property bool popup: false
        property bool isTransient: notification?.hints.transient ?? false
        property string appIcon: notification?.appIcon ?? ""
        property string appName: notification?.appName ?? ""
        property string body: notification?.body ?? ""
        property string image: notification?.image ?? ""
        property string summary: notification?.summary ?? ""
        property double time
        property string urgency: notification?.urgency.toString() ?? "normal"
        property Timer timer
        // ArchRice : dernier contenu connu, remis quand l'appli ferme la notification
        property var archriceKeep: ({})
        function archriceSave() {
            if (notification) archriceKeep = { appIcon, appName, body, image, summary, urgency };
        }
        onSummaryChanged: archriceSave()
        onBodyChanged: archriceSave()
        onAppNameChanged: archriceSave()
        onAppIconChanged: archriceSave()
        onImageChanged: archriceSave()
        Component.onCompleted: archriceSave()

        onNotificationChanged: {
            if (notification === null) { // ArchRice : gardée dans le journal, contenu figé
                const k = archriceKeep;
                appIcon = k.appIcon ?? ""; appName = k.appName ?? ""; body = k.body ?? "";
                image = k.image ?? ""; summary = k.summary ?? ""; urgency = k.urgency ?? "normal";
                if (root.list.some(n => n.notificationId === notificationId))
                    root.timeoutNotification(notificationId);
            }
        }
    }

    function notifToJSON(notif) {
        return {
            "notificationId": notif.notificationId,
            "actions": notif.actions,
            "appIcon": notif.appIcon,
            "appName": notif.appName,
            "body": notif.body,
            "image": notif.image,
            "summary": notif.summary,
            "time": notif.time,
            "urgency": notif.urgency,
        }
    }
    function notifToString(notif) {
        return JSON.stringify(notifToJSON(notif), null, 2);
    }

    component NotifTimer: Timer {
        required property int notificationId
        interval: 7000
        running: true
        onTriggered: () => {
            const index = root.list.findIndex((notif) => notif.notificationId === notificationId);
            const notifObject = root.list[index];
            print("[Notifications] Notification timer triggered for ID: " + notificationId + ", transient: " + notifObject?.isTransient);
            if (notifObject.isTransient) root.discardNotification(notificationId);
            else root.timeoutNotification(notificationId);
            destroy()
        }
    }

    property bool silent: false
    property real archriceLastSound: 0 // ArchRice
    property int unread: 0
    property var filePath: Directories.notificationsPath
    property list<Notif> list: []
    property var popupList: list.filter((notif) => notif.popup);
    property bool popupInhibited: (GlobalStates?.sidebarRightOpen ?? false) || silent
    property var latestTimeForApp: ({})
    Component {
        id: notifComponent
        Notif {}
    }
    Component {
        id: notifTimerComponent
        NotifTimer {}
    }

    function stringifyList(list) {
        return JSON.stringify(list.map((notif) => notifToJSON(notif)), null, 2);
    }
    
    onListChanged: {
        // Update latest time for each app
        root.list.forEach((notif) => {
            if (!root.latestTimeForApp[notif.appName] || notif.time > root.latestTimeForApp[notif.appName]) {
                root.latestTimeForApp[notif.appName] = Math.max(root.latestTimeForApp[notif.appName] || 0, notif.time);
            }
        });
        // Remove apps that no longer have notifications
        Object.keys(root.latestTimeForApp).forEach((appName) => {
            if (!root.list.some((notif) => notif.appName === appName)) {
                delete root.latestTimeForApp[appName];
            }
        });
    }

    function appNameListForGroups(groups) {
        return Object.keys(groups).sort((a, b) => {
            // Sort by time, descending
            return groups[b].time - groups[a].time;
        });
    }

    function groupsForList(list) {
        const groups = {};
        list.forEach((notif) => {
            if (!groups[notif.appName]) {
                groups[notif.appName] = {
                    appName: notif.appName,
                    appIcon: notif.appIcon,
                    notifications: [],
                    time: 0
                };
            }
            groups[notif.appName].notifications.push(notif);
            // Always set to the latest time in the group
            groups[notif.appName].time = latestTimeForApp[notif.appName] || notif.time;
        });
        return groups;
    }

    property var groupsByAppName: groupsForList(root.list)
    property var popupGroupsByAppName: groupsForList(root.popupList)
    property list<string> appNameList: appNameListForGroups(root.groupsByAppName)
    property list<string> popupAppNameList: appNameListForGroups(root.popupGroupsByAppName)

    // Quickshell's notification IDs starts at 1 on each run, while saved notifications
    // can already contain higher IDs. This is for avoiding id collisions
    property int idOffset
    signal initDone();
    signal notify(notification: var);
    signal discard(id: int);
    signal discardAll();
    signal timeout(id: var);

	NotificationServer {
        id: notifServer
        // actionIconsSupported: true
        actionsSupported: true
        bodyHyperlinksSupported: true
        bodyImagesSupported: true
        bodyMarkupSupported: true
        bodySupported: true
        imageSupported: true
        keepOnReload: false
        persistenceSupported: true

        onNotification: (notification) => {
            notification.tracked = true
            const newNotifObject = notifComponent.createObject(root, {
                "notificationId": notification.id + root.idOffset,
                "notification": notification,
                "time": Date.now(),
            });
			root.list = [...root.list, newNotifObject];

            // Popup
            if (!root.popupInhibited) {
                newNotifObject.popup = true;
                if (notification.expireTimeout != 0) {
                    newNotifObject.timer = notifTimerComponent.createObject(root, {
                        "notificationId": newNotifObject.notificationId,
                        "interval": notification.expireTimeout < 0 ? (Config?.options.notifications.timeout ?? 7000) : notification.expireTimeout,
                    });
                }
                root.unread++;
            }
            root.notify(newNotifObject);
            // ArchRice : son de notification, sur le canal « Notifications » (rôle Notification)
            if (!root.silent && !(notification.hints?.["suppress-sound"] ?? false)
                    && Date.now() - root.archriceLastSound > 400) {
                root.archriceLastSound = Date.now();
                Quickshell.execDetached(["pw-play", "--properties", "{ media.role = Notification }",
                    "/usr/share/sounds/freedesktop/stereo/message.oga"]);
            }
            // console.log(notifToString(newNotifObject));
            notifFileView.setText(stringifyList(root.list));
        }
    }

    function markAllRead() {
        root.unread = 0;
    }

    // ArchRice : clic sur une notification → met l'appli au premier plan et lance son action
    // par défaut (ex. ouvrir la conversation Discord), sinon ferme la notification
    readonly property var archriceAliases: ({ "discord": ["discord", "vesktop", "equibop", "webcord", "legcord"] })
    function archriceOpen(n) {
        if (!n) return;
        const keys = [n.notification?.desktopEntry, n.appName].filter(k => !!k).map(k => k.toLowerCase());
        const names = keys.reduce((all, k) => all.concat(root.archriceAliases[k] ?? [k]), []); // (pas de flatMap dans Qt)
        const win = ToplevelManager.toplevels.values.find(t => {
            const id = (t.appId ?? "").toLowerCase();
            return id && names.some(k => id === k || id.includes(k) || k.includes(id));
        });
        if (win) win.activate();
        if ((n.actions ?? []).some(a => a.identifier === "default"))
            root.attemptInvokeAction(n.notificationId, "default");
        else
            root.discardNotification(n.notificationId);
    }

    // ArchRice : code de vérification (2FA) dans une notification, même règle que
    // hypr/scripts/phone.py (find_code) ; "" s'il n'y en a pas
    readonly property string archriceCodeKeywords: "(code|v[ée]rification|verify|verification|otp|pin|passcode|mot de passe|password|confirm|s[ée]curit[ée]|security|connexion|login|sign[- ]?in|authenti|2fa|identifiant|acc[èe]s|validation|one[- ]time|usage unique)"
    // Boutons utiles d'une notification : ses actions (sauf « default », qui est le clic) et
    // « Copier » s'il y a un code ; s'il n'y a rien de tout ça, il ne reste que la croix
    function archriceActions(n) {
        return (n?.actions ?? []).filter(a => (a.text ?? "").trim() !== "" && a.identifier !== "default");
    }
    function archriceCodeOf(n) {
        return root.archriceFindCode(((n?.summary ?? "") + "\n" + (n?.body ?? "")).replace(/<[^>]*>/g, " "));
    }
    function archriceOnlyClose(n) {
        return root.archriceActions(n).length === 0 && root.archriceCodeOf(n) === "";
    }
    function archriceFindCode(text) {
        if (!text || !new RegExp(root.archriceCodeKeywords, "i").test(text)) return "";
        const kwPos = [];
        const kre = new RegExp(root.archriceCodeKeywords, "gi");
        let k;
        while ((k = kre.exec(text)) !== null) kwPos.push(k.index);
        // 4 à 8 chiffres, éventuellement coupés (« 123 456 ») ou préfixés (« G-123456 »)
        const cre = /(?:[A-Z]{1,3}-)?(\d{3,4}[ -]\d{3,4}|\d{4,8})/g;
        let best = null, m;
        while ((m = cre.exec(text)) !== null) {
            const before = m.index > 0 ? text[m.index - 1] : "";
            const end = m.index + m[0].length;
            if (/[\w€$£,.]/.test(before)) continue;                      // collé à autre chose
            if (/^[\w€$£%]/.test(text.slice(end)) || /^[.,]\d/.test(text.slice(end))) continue;
            const code = m[1].replace(/[ -]/g, "");
            if (code.length < 4 || code.length > 8) continue;
            if (/^(19|20)\d\d$/.test(code)) continue;                    // une année
            if (/stop\W{0,3}(au|to|=)?\W{0,3}$/i.test(text.slice(Math.max(0, m.index - 12), m.index))) continue;
            const dist = Math.min(...kwPos.map(p => Math.abs(m.index - p)));
            if (best === null || dist < best[0]) best = [dist, code];
        }
        return best ? best[1] : "";
    }

    function discardNotification(id) {
        console.log("[Notifications] Discarding notification with ID: " + id);
        const index = root.list.findIndex((notif) => notif.notificationId === id);
        const notifServerIndex = notifServer.trackedNotifications.values.findIndex((notif) => notif.id + root.idOffset === id);
        if (index !== -1) {
            root.list.splice(index, 1);
            notifFileView.setText(stringifyList(root.list));
            triggerListChange()
        }
        if (notifServerIndex !== -1) {
            notifServer.trackedNotifications.values[notifServerIndex].dismiss()
        }
        root.discard(id); // Emit signal
    }

    function discardAllNotifications() {
        root.list = []
        triggerListChange()
        notifFileView.setText(stringifyList(root.list));
        notifServer.trackedNotifications.values.forEach((notif) => {
            notif.dismiss()
        })
        root.discardAll();
    }

    function cancelTimeout(id) {
        const index = root.list.findIndex((notif) => notif.notificationId === id);
        if (root.list[index] != null)
            root.list[index].timer.stop();
    }

    function timeoutNotification(id) {
        const index = root.list.findIndex((notif) => notif.notificationId === id);
        if (root.list[index] != null)
            root.list[index].popup = false;
        root.timeout(id);
    }

    function timeoutAll() {
        root.popupList.forEach((notif) => {
            root.timeout(notif.notificationId);
        })
        root.popupList.forEach((notif) => {
            notif.popup = false;
        });
    }

    function attemptInvokeAction(id, notifIdentifier) {
        console.log("[Notifications] Attempting to invoke action with identifier: " + notifIdentifier + " for notification ID: " + id);
        const notifServerIndex = notifServer.trackedNotifications.values.findIndex((notif) => notif.id + root.idOffset === id);
        console.log("Notification server index: " + notifServerIndex);
        if (notifServerIndex !== -1) {
            const notifServerNotif = notifServer.trackedNotifications.values[notifServerIndex];
            const action = notifServerNotif.actions.find((action) => action.identifier === notifIdentifier);
            // console.log("Action found: " + JSON.stringify(action));
            action.invoke()
        } 
        else {
            console.log("Notification not found in server: " + id)
        }
        root.discardNotification(id);
    }

    function triggerListChange() {
        root.list = root.list.slice(0)
    }

    function refresh() {
        notifFileView.reload()
    }

    Component.onCompleted: {
        refresh()
    }

    FileView {
        id: notifFileView
        path: Qt.resolvedUrl(filePath)
        onLoaded: {
            const fileContents = notifFileView.text()
            root.list = JSON.parse(fileContents).map((notif) => {
                return notifComponent.createObject(root, {
                    "notificationId": notif.notificationId,
                    "actions": [], // Notification actions are meaningless if they're not tracked by the server or the sender is dead
                    "appIcon": notif.appIcon,
                    "appName": notif.appName,
                    "body": notif.body,
                    "image": notif.image,
                    "summary": notif.summary,
                    "time": notif.time,
                    "urgency": notif.urgency,
                });
            });
            // Find largest notificationId
            let maxId = 0
            root.list.forEach((notif) => {
                maxId = Math.max(maxId, notif.notificationId)
            })

            console.log("[Notifications] File loaded")
            root.idOffset = maxId
            root.initDone()
        }
        onLoadFailed: (error) => {
            if(error == FileViewError.FileNotFound) {
                console.log("[Notifications] File not found, creating new file.")
                root.list = []
                notifFileView.setText(stringifyList(root.list));
            } else {
                console.log("[Notifications] Error loading file: " + error)
            }
        }
    }
}
