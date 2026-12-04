#!/usr/bin/env python3
# ArchRice : notifications plus visibles dans Quickshell (end-4) : bulles opaques et plus
# claires, et un peu plus larges (440 px au lieu de 410).
# Les notifications fermées par leur application restent dans le journal.
# Pas de bouton d'action vide. Glisser une bulle vers le haut la ferme.
# Badge rouge avec le nombre de notifications non lues, sur la cloche de la barre du haut.
# (la durée d'affichage, 10 s, est réglée dans config.json par install.sh)
# Usage : python3 scripts/quickshell-notifications.py [~/.config/quickshell/ii]
# Code de sortie 1 si end-4 a changé et qu'un emplacement n'est pas trouvé (rien n'est écrit).
import os
import sys

root = os.path.expanduser(sys.argv[1] if len(sys.argv) > 1 else "~/.config/quickshell/ii")

EDITS = {
    "modules/common/widgets/NotificationGroup.qml": [(
        "        color: popup ? Appearance.colors.colBackgroundSurfaceContainer : Appearance.colors.colLayer2\n"
        "        radius: Appearance.rounding.normal\n",
        "        // ArchRice : bulle opaque et plus claire, pour bien la voir sur n'importe quel fond\n"
        "        color: popup ? Appearance.m3colors.m3surfaceContainerHighest : Appearance.colors.colLayer2\n"
        "        radius: Appearance.rounding.normal\n",
    )],
    "modules/common/Appearance.qml": [(
        "        property real notificationPopupWidth: 410\n",
        "        property real notificationPopupWidth: 440 // ArchRice\n",
    )],
    # Barre du haut : le compteur de non lues d'end-4 (sur la cloche) passe en pastille rouge
    # (le nombre est activé par bar.indicators.notifications.showUnreadCount dans config.json)
    # Journal : une notification fermée par l'application qui l'a envoyée (KDE Connect quand elle
    # disparaît du téléphone, Spotify…) reste dans la barre de droite ; seule la bulle se ferme
    "services/Notifications.qml": [(
        "            if (notification === null) {\n                root.discardNotification(notificationId);\n            }\n",
        "            if (notification === null) { // ArchRice : gardée dans le journal, contenu figé\n"
        "                const k = archriceKeep;\n"
        "                appIcon = k.appIcon ?? \"\"; appName = k.appName ?? \"\"; body = k.body ?? \"\";\n"
        "                image = k.image ?? \"\"; summary = k.summary ?? \"\"; urgency = k.urgency ?? \"normal\";\n"
        "                if (root.list.some(n => n.notificationId === notificationId))\n"
        "                    root.timeoutNotification(notificationId);\n"
        "            }\n",
    ), (
        "        property Timer timer\n",
        "        property Timer timer\n"
        "        // ArchRice : dernier contenu connu, remis quand l'appli ferme la notification\n"
        "        property var archriceKeep: ({})\n"
        "        function archriceSave() {\n"
        "            if (notification) archriceKeep = { appIcon, appName, body, image, summary, urgency };\n"
        "        }\n"
        "        onSummaryChanged: archriceSave()\n"
        "        onBodyChanged: archriceSave()\n"
        "        onAppNameChanged: archriceSave()\n"
        "        onAppIconChanged: archriceSave()\n"
        "        onImageChanged: archriceSave()\n"
        "        Component.onCompleted: archriceSave()\n",
    )],
    # Boutons d'action sans texte (action « par défaut » de certaines applis, ex. Claude Code
    # via kitty) masqués : ils s'affichaient comme un bouton vide
    "modules/common/widgets/NotificationItem.qml": [
        ('                                buttonText: Translation.tr("Close")\n                                urgency: notificationObject.urgency\n                                implicitWidth: (notificationObject.actions.length == 0) ? ',
         '                                buttonText: Translation.tr("Close")\n                                urgency: notificationObject.urgency\n                                implicitWidth: (notificationObject.actions.filter(a => (a.text ?? "").trim() !== "").length == 0) ? '),
        ('                                Layout.fillWidth: true\n                                urgency: notificationObject.urgency\n                                implicitWidth: (notificationObject.actions.length == 0) ? ',
         '                                Layout.fillWidth: true\n                                urgency: notificationObject.urgency\n                                implicitWidth: (notificationObject.actions.filter(a => (a.text ?? "").trim() !== "").length == 0) ? '),
        ('                                model: notificationObject.actions\n',
         '                                model: notificationObject.actions.filter(a => (a.text ?? "").trim() !== "") // ArchRice\n'),
        # Clic sur la notification : ouvre l'appli (action « par défaut », ex. la conversation
        # Discord) et met sa fenêtre au premier plan, puis la retire, comme sur Android
        ("import Quickshell.Services.Notifications\n",
         "import Quickshell.Services.Notifications\nimport Quickshell.Wayland // ArchRice\n"),
        ("            if (mouse.button === Qt.MiddleButton) {\n                root.destroyWithAnimation();\n            }\n",
         "            if (mouse.button === Qt.MiddleButton) {\n                root.destroyWithAnimation();\n            }\n"
         "            else if (mouse.button === Qt.LeftButton) root.archriceOpen(); // ArchRice\n"),
        ("    property var notificationObject\n",
         """    property var notificationObject
    // ArchRice : ouvrir l'appli de la notification (clic gauche)
    readonly property var archriceAliases: ({ "discord": ["discord", "vesktop", "equibop", "webcord", "legcord"] })
    function archriceOpen() {
        const n = root.notificationObject;
        if (!n) return;
        const keys = [n.notification?.desktopEntry, n.appName].filter(k => !!k).map(k => k.toLowerCase());
        const names = keys.flatMap(k => root.archriceAliases[k] ?? [k]);
        const win = ToplevelManager.toplevels.values.find(t => {
            const id = (t.appId ?? "").toLowerCase();
            return id && names.some(k => id === k || id.includes(k) || k.includes(id));
        });
        if (win) win.activate();
        if ((n.actions ?? []).some(a => a.identifier === "default"))
            Notifications.attemptInvokeAction(n.notificationId, "default");
        else
            Notifications.discardNotification(n.notificationId);
    }
"""),
    ],
    "modules/ii/bar/NotificationUnreadCount.qml": [
        ("    iconSize: Appearance.font.pixelSize.larger\n",
         "    iconSize: Appearance.font.pixelSize.larger\n    fill: 1 // ArchRice : cloche pleine\n"),
        ("        radius: Appearance.rounding.full\n        color: Appearance.colors.colOnLayer0\n",
         "        radius: Appearance.rounding.full\n        color: \"#e5484d\" // ArchRice : badge rouge\n"),
        ("            color: Appearance.colors.colLayer0\n            text: Notifications.unread\n",
         "            color: \"white\" // ArchRice\n            text: Notifications.unread\n"),
    ],
}

# Bulles : glisser vers le haut (clic maintenu, ou deux doigts vers le haut sur le pavé
# tactile) les fait disparaître, comme sur un téléphone
EDITS["modules/common/widgets/NotificationGroup.qml"] += [
        ("        onDragReleased: (diffX, diffY) => {\n"
         "            if (Math.abs(diffX) > root.dragConfirmThreshold)\n"
         "                root.destroyWithAnimation(diffX < 0);\n"
         "            else \n",
         "        onDragReleased: (diffX, diffY) => {\n"
         "            if (Math.abs(diffX) > root.dragConfirmThreshold)\n"
         "                root.destroyWithAnimation(diffX < 0);\n"
         "            else if (root.popup && diffY < -40 && Math.abs(diffY) > Math.abs(diffX)) // ArchRice\n"
         "                root.archriceSwipeUp();\n"
         "            else \n"),
        ("    function toggleExpanded() {\n",
         "    // ArchRice : disparition vers le haut\n"
         "    property real archriceUpForced: 0\n"
         "    property bool archriceLeaving: false\n"
         "    property real archriceWheelAcc: 0\n"
         "    // suit le doigt : clic maintenu, ou deux doigts sur le pavé tactile\n"
         "    readonly property real archriceUpY: archriceLeaving ? archriceUpForced\n"
         "        : (root.popup && dragManager.dragging && Math.abs(dragManager.dragDiffY) > Math.abs(dragManager.dragDiffX))\n"
         "            ? Math.min(0, dragManager.dragDiffY) : Math.min(0, archriceWheelAcc)\n"
         "    function archriceSwipeUp() {\n"
         "        if (archriceLeaving) return;\n"
         "        // part de là où on l'a lâchée (au relâchement, la position revenait à 0 un instant)\n"
         "        archriceUpForced = Math.min(archriceUpY, dragManager.dragDiffY, archriceWheelAcc, 0);\n"
         "        archriceLeaving = true;\n"
         "        archriceUpAnim.from = archriceUpForced;\n"
         "        archriceUpAnim.to = -(root.height + 30);\n"
         "        archriceUpAnim.duration = Math.max(90, 220 * (1 + archriceUpForced / (root.height + 30)));\n"
         "        archriceUpAnim.start();\n"
         "    }\n"
         "    NumberAnimation {\n"
         "        id: archriceUpAnim\n"
         "        target: root\n"
         "        property: \"archriceUpForced\"\n"
         "        duration: 220\n"
         "        easing.type: Easing.InCubic\n"
         "        onFinished: root.notifications.forEach(notif => Qt.callLater(() => Notifications.discardNotification(notif.notificationId)))\n"
         "    }\n"
         "    WheelHandler {\n"
         "        enabled: root.popup\n"
         "        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad\n"
         "        onWheel: event => {\n"
         "            if (event.pixelDelta.y === 0) return; // molette classique : ignorée\n"
         "            root.archriceWheelAcc += event.pixelDelta.y;\n"
         "            archriceWheelReset.restart();\n"
         "            // au-delà de la hauteur de la bulle : elle part tout de suite\n"
         "            if (root.archriceWheelAcc < -root.height * 0.9) root.archriceSwipeUp();\n"
         "        }\n"
         "    }\n"
         "    // fin du geste : la bulle part si on l'a assez poussée, sinon elle revient\n"
         "    Timer {\n"
         "        id: archriceWheelReset\n"
         "        interval: 160\n"
         "        onTriggered: {\n"
         "            if (root.archriceWheelAcc < -40) root.archriceSwipeUp();\n"
         "            else root.archriceWheelAcc = 0;\n"
         "        }\n"
         "    }\n"
         "    Connections {\n"
         "        target: dragManager\n"
         "        function onDraggingChanged() {\n"
         "            if (!root.popup) return;\n"
         "            if (dragManager.dragging) { archriceSwipeCooldown.stop(); GlobalStates.archriceNotifSwiping = true; }\n"
         "            else archriceSwipeCooldown.restart();\n"
         "        }\n"
         "    }\n"
         "    // la barre (lecteur, infobulles) reste muette 1 s après le glissement\n"
         "    Timer { id: archriceSwipeCooldown; interval: 1000; onTriggered: GlobalStates.archriceNotifSwiping = false }\n"
         "\n"
         "    function toggleExpanded() {\n"),
        ("        radius: Appearance.rounding.normal\n        anchors.leftMargin: root.xOffset\n",
         "        radius: Appearance.rounding.normal\n        anchors.leftMargin: root.xOffset\n"
         "        // ArchRice : suit le doigt vers le haut et s'efface\n"
         "        transform: Translate {\n"
         "            y: root.archriceUpY\n"
         "            Behavior on y { enabled: !dragManager.dragging && !root.archriceLeaving && !archriceWheelReset.running; NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }\n"
         "        }\n"
         "        opacity: 1 + Math.min(0, root.archriceUpY) / Math.max(1, root.height + 30)\n"),
]

# Pendant qu'on fait glisser une bulle, la souris passe sur la barre (l'horloge est juste
# au-dessus) : les infobulles de la barre restent fermées jusqu'à ce que la souris quitte
# l'élément survolé
EDITS["GlobalStates.qml"] = [(
    "    property bool archricePopupHovered: false\n",
    "    property bool archricePopupHovered: false\n"
    "    property bool archriceNotifSwiping: false // ArchRice : bulle de notification en glissement\n",
)]
# (le suivi du glissement est dans le bloc « disparition vers le haut » ci-dessus)
EDITS["modules/common/widgets/NotificationGroup.qml"].append(
    ("import qs.services\n", "import qs // ArchRice\nimport qs.services\n"))
EDITS["modules/ii/bar/StyledPopup.qml"] = [
    ("import qs.modules.common\n", "import qs // ArchRice\nimport qs.modules.common\n"),
    ("    active: hoverTarget && hoverTarget.containsMouse\n",
     "    // ArchRice : pas d'infobulle pendant le glissement d'une notification (et 1 s après)\n"
     "    active: hoverTarget && hoverTarget.containsMouse && !GlobalStates.archriceNotifSwiping\n"),
]

# Bulles : quitter la bulle avec la souris ne la ferme plus tout de suite (end-4), elle reste
# encore 3 s
EDITS["modules/common/widgets/NotificationGroup.qml"].append((
    "        else root.notifications.forEach(notif => {\n"
    "            Notifications.timeoutNotification(notif.notificationId);\n"
    "        });\n",
    "        else root.notifications.forEach(notif => { // ArchRice : encore 3 s après le survol\n"
    "            if (notif.timer) { notif.timer.interval = 3000; notif.timer.restart(); }\n"
    "            else Notifications.timeoutNotification(notif.notificationId);\n"
    "        });\n",
))

# Glisser vers le haut : la liste des bulles (qui défile verticalement) volait le geste ;
# la bulle le garde
EDITS["modules/common/widgets/NotificationGroup.qml"].append((
    "        interactive: !expanded\n        automaticallyReset: false\n",
    "        interactive: !expanded\n        automaticallyReset: false\n"
    "        preventStealing: root.popup // ArchRice : la liste ne vole plus le glissement vertical\n",
))

# Batterie : carillons doux ArchRice au branchement / débranchement (config/sounds, copiés
# dans ~/.local/share/sounds/archrice par install.sh) au lieu du clic du thème freedesktop.
# L'état doit rester stable 0,4 s (débrancher passe par des états intermédiaires, et asusd change
# de mode d'énergie au même instant) ; jamais deux fois le même son de suite.
# archricePluggedStable sert aussi à la carte « Chargeur » (scripts/quickshell-media.py).
EDITS["services/Battery.qml"] = [(
    """    onIsPluggedInChanged: {
        if (!root.available || !root.soundEnabled) return;
        if (isPluggedIn) {
            Audio.playSystemSound("power-plug")
        } else {
            Audio.playSystemSound("power-unplug")
        }
    }""",
    """    // ArchRice : état du chargeur stabilisé, carillons doux
    // (valeur copiée au démarrage, pas une liaison : sinon elle suivrait isPluggedIn tout de suite)
    property bool archricePluggedStable: false
    Component.onCompleted: archricePluggedStable = isPluggedIn
    onIsPluggedInChanged: archricePlugDebounce.restart()
    Timer {
        id: archricePlugDebounce
        interval: 400
        onTriggered: {
            if (root.isPluggedIn === root.archricePluggedStable) return;
            root.archricePluggedStable = root.isPluggedIn;
            if (!root.available || !root.soundEnabled) return;
            Quickshell.execDetached(["pw-play", "--media-role", "Notification",
                Quickshell.env("HOME") + "/.local/share/sounds/archrice/" + (root.isPluggedIn ? "power-plug" : "power-unplug") + ".oga"]);
        }
    }""")]

out = []
for rel, edits in EDITS.items():
    path = os.path.join(root, rel)
    with open(path, encoding="utf-8") as f:
        text = f.read()
    for old, new in edits:
        if new in text:
            continue
        if text.count(old) != 1:
            print(f"Notifications : emplacement introuvable dans {rel} (end-4 a changé ?)")
            sys.exit(1)
        text = text.replace(old, new)
    out.append((path, text))
for path, text in out:
    with open(path, "w", encoding="utf-8") as f:
        f.write(text)
print("Notifications : bulles plus visibles")
