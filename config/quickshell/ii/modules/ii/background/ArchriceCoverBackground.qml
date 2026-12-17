// mev-dots: lock screen background = blurred Spotify cover art (like on macOS).
// Placed in the background layer (Background.qml), under the clock and widgets, so it does not hide them.
// like on macOS, when Spotify is there, the background is its blurred cover art; on track
// change, the new one crossfades in with a slight zoom. Cover art downloaded by the player.
import QtQuick
import QtQuick.Effects
import qs
import qs.services
import qs.modules.common

Item {
    id: archriceCoverBg
    clip: true // the drift does not overflow
    // cover art downloaded by the player (PlayerControl): same file name
    readonly property var spotify: MprisController.players.find(p => MprisController.isSpotify(p)) ?? null
    readonly property string artUrl: spotify?.trackArtUrl ?? ""
    readonly property string art: (GlobalStates.screenLocked && artUrl !== "") ? Qt.resolvedUrl(`${Directories.coverArt}/${Qt.md5(artUrl)}`) : ""
    // the file may not be downloaded yet: retry
    Timer {
        interval: 700
        repeat: true
        running: archriceCoverBg.art !== "" && archriceCoverBg.front.source.toString() !== archriceCoverBg.art
        onTriggered: {
            const next = archriceCoverBg.front === coverA ? coverB : coverA;
            next.source = "";
            next.source = archriceCoverBg.art;
        }
    }
    property Image front: coverA
    opacity: art !== "" && front.status === Image.Ready ? 1 : 0
    visible: opacity > 0
    Behavior on opacity { NumberAnimation { duration: 600; easing.type: Easing.OutCubic } }
    onArtChanged: show()
    Component.onCompleted: show()
    function show() {
        if (art === "" || front.source.toString() === art) return;
        const next = front === coverA ? coverB : coverA;
        next.source = art;
    }
    function swapTo(next) {
        if (next.source.toString() !== art) return;
        const prev = front;
        front = next;
        next.z = 1; prev.z = 0;
        next.opacity = 0; next.scale = 1.12;
        coverIn.target = next; coverZoom.target = next; coverOut.target = prev;
        coverSwap.restart();
    }
    ParallelAnimation {
        id: coverSwap
        NumberAnimation { id: coverIn; property: "opacity"; to: 1; duration: 900; easing.type: Easing.InOutQuad }
        NumberAnimation { id: coverZoom; property: "scale"; to: 1.04; duration: 1400; easing.type: Easing.OutCubic }
        NumberAnimation { id: coverOut; property: "opacity"; to: 0; duration: 900; easing.type: Easing.InOutQuad }
    }

    // mev-dots: when idle on the lock screen, the cover art fades to its sharp version
    property real sharpProgress: GlobalStates.archriceLockIdle ? 1 : 0
    Behavior on sharpProgress { NumberAnimation { duration: 450; easing.type: Easing.OutCubic } }

    // sharp cover art, covered by its blurred copy while the screen is active
    Item {
        id: covers
        anchors.fill: parent
        Item {
            id: zoomer
            // mev-dots: very slight slow zoom in / out, looping
            anchors.fill: parent
            scale: 1.03
            SequentialAnimation on scale {
                running: archriceCoverBg.visible
                loops: Animation.Infinite
                NumberAnimation { from: 1.03; to: 1.08; duration: 14000; easing.type: Easing.InOutSine }
                NumberAnimation { from: 1.08; to: 1.03; duration: 14000; easing.type: Easing.InOutSine }
            }
            Image {
                id: coverA
                anchors.fill: parent
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                cache: false
                opacity: 0
                onStatusChanged: if (status === Image.Ready) archriceCoverBg.swapTo(coverA)
            }
            Image {
                id: coverB
                anchors.fill: parent
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                cache: false
                opacity: 0
                onStatusChanged: if (status === Image.Ready) archriceCoverBg.swapTo(coverB)
            }
        }
    }
    // a MultiEffect whose source is a hidden ShaderEffectSource renders nothing: blur a visible
    // copy of the cover art through its layer instead
    ShaderEffectSource {
        anchors.fill: parent
        sourceItem: covers
        opacity: 1 - archriceCoverBg.sharpProgress
        visible: opacity > 0
        layer.enabled: true
        layer.textureSize: Qt.size(240, 135) // rendered small then scaled up: blended colors
        layer.smooth: true
        layer.effect: MultiEffect {
            blurEnabled: true
            blurMax: 64
            blur: 0.6 // moderate blur: the cover art is still recognizable
            saturation: 0.25
            brightness: -0.12
        }
    }
    Rectangle { // dark veil for readability, lighter over the sharp cover art
        anchors.fill: parent
        color: Qt.rgba(0, 0, 0, 0.28 - 0.14 * archriceCoverBg.sharpProgress)
    }
    Rectangle { // bottom gradient: keeps the player readable over the sharp cover art
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
        height: parent.height * 0.45
        opacity: archriceCoverBg.sharpProgress
        visible: opacity > 0
        gradient: Gradient {
            GradientStop { position: 0; color: "transparent" }
            GradientStop { position: 1; color: Qt.rgba(0, 0, 0, 0.55) }
        }
    }
}
