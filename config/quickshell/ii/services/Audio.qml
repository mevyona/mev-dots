pragma Singleton
pragma ComponentBehavior: Bound
import qs.modules.common
import QtQuick
import Quickshell
import Quickshell.Io // ArchRice
import Quickshell.Services.Pipewire

/**
 * A nice wrapper for default Pipewire audio sink and source.
 */
Singleton {
    id: root

    // Misc props
    property bool ready: sink?.ready ?? false // ArchRice
    // ArchRice : canaux « Média » et « Notifications » (WirePlumber), s'ils existent
    readonly property PwNode mediaSink: Pipewire.nodes.values.find(n => n.name === "archrice.media") ?? null
    readonly property PwNode notificationSink: Pipewire.nodes.values.find(n => n.name === "archrice.notifications") ?? null
    property PwNode sink: mediaSink ?? Pipewire.defaultAudioSink // ArchRice
    property PwNode source: Pipewire.defaultAudioSource
    property string outputKind: "speakers" // ArchRice
    FileView { // ArchRice
        path: Quickshell.env("HOME") + "/.local/state/archrice/audio-output.json"
        watchChanges: true
        onFileChanged: reload()
        onLoaded: { try { root.outputKind = JSON.parse(text()).kind ?? "speakers"; } catch (e) {} }
    }
    function volumeIcon(muted) { // ArchRice
        if (outputKind === "headphones") return muted ? "headset_off" : "headphones";
        if (outputKind === "bluetooth") return muted ? "volume_off" : "speaker";
        return muted ? "volume_off" : "volume_up";
    }
    readonly property real hardMaxValue: 2.00 // People keep joking about setting volume to 5172% so...
    property string audioTheme: Config.options.sounds.theme
    property real value: sink?.audio.volume ?? 0
    // ArchRice : changement de sortie récent (écouteurs connectés…) : volume remis par audio-devices.py
    property real archriceOutputChangedAt: 0
    Connections {
        target: Pipewire
        function onDefaultAudioSinkChanged() { root.archriceOutputChangedAt = Date.now(); }
    }
    
    function friendlyDeviceName(node) {
        return (node.nickname || node.description || Translation.tr("Unknown"));
    }
    function appNodeDisplayName(node) {
        return (node.properties["application.name"] || node.description || node.name)
    }

    // Lists
    function correctType(node, isSink) {
        return (node.isSink === isSink) && node.audio
    }
    function appNodes(isSink) {
        return Pipewire.nodes.values.filter((node) => { // Should be list<PwNode> but it breaks ScriptModel
            return root.correctType(node, isSink) && node.isStream && !(node.name ?? "").startsWith("archrice.") // ArchRice
        })
    }
    function devices(isSink) {
        return Pipewire.nodes.values.filter(node => {
            return root.correctType(node, isSink) && !node.isStream && !(node.name ?? "").startsWith("archrice.") // ArchRice
        })
    }
    readonly property list<var> outputAppNodes: (root.notificationSink ? [root.notificationSink] : []).concat(root.appNodes(true)) // ArchRice
    readonly property list<var> inputAppNodes: root.appNodes(false)
    readonly property list<var> outputDevices: root.devices(true)
    readonly property list<var> inputDevices: root.devices(false)

    // Signals
    signal sinkProtectionTriggered(string reason);

    // Controls
    function toggleMute() {
        Audio.sink.audio.muted = !Audio.sink.audio.muted
    }

    function toggleMicMute() {
        Audio.source.audio.muted = !Audio.source.audio.muted
    }

    function incrementVolume() {
        const currentVolume = Audio.value;
        const step = currentVolume < 0.1 ? 0.01 : 0.02 || 0.2;
        Audio.sink.audio.volume = Math.min(1, Audio.sink.audio.volume + step);
    }
    
    function decrementVolume() {
        const currentVolume = Audio.value;
        const step = currentVolume < 0.1 ? 0.01 : 0.02 || 0.2;
        Audio.sink.audio.volume -= step;
    }

    function setDefaultSink(node) {
        Pipewire.preferredDefaultAudioSink = node;
    }

    function setDefaultSource(node) {
        Pipewire.preferredDefaultAudioSource = node;
    }

    // Internals
    PwObjectTracker {
        objects: [sink, source, notificationSink, Pipewire.defaultAudioSink] // ArchRice
    }

    Connections { // ArchRice : nouvelle sortie → son volume n'est pas une « hausse » à bloquer
        target: archriceProtection
        function onTargetChanged() { archriceProtection.lastReady = false; }
    }

    Connections { // Protection against sudden volume changes
        target: sink?.audio ?? null
        id: archriceProtection // ArchRice
        property bool lastReady: false
        property real lastVolume: 0
        function onVolumeChanged() {
            if (!Config.options.audio.protection.enable) return;
            if (Date.now() - root.archriceOutputChangedAt < 4000) { lastVolume = sink.audio.volume; lastReady = true; return; } // ArchRice
            const newVolume = sink.audio.volume;
            // when resuming from suspend, we should not write volume to avoid pipewire volume reset issues
            if (isNaN(newVolume) || newVolume === undefined || newVolume === null) {
                lastReady = false;
                lastVolume = 0;
                return;
            }
            if (!lastReady) {
                lastVolume = newVolume;
                lastReady = true;
                return;
            }
            const maxAllowedIncrease = Config.options.audio.protection.maxAllowedIncrease / 100; 
            const maxAllowed = Config.options.audio.protection.maxAllowed / 100;

            if (newVolume - lastVolume > maxAllowedIncrease) {
                sink.audio.volume = lastVolume;
                root.sinkProtectionTriggered(Translation.tr("Illegal increment"));
            } else if (newVolume > maxAllowed || newVolume > root.hardMaxValue) {
                root.sinkProtectionTriggered(Translation.tr("Exceeded max allowed"));
                sink.audio.volume = Math.min(lastVolume, maxAllowed);
            }
            lastVolume = sink.audio.volume;
        }
    }

    function playSystemSound(soundName) {
        const ogaPath = `/usr/share/sounds/${root.audioTheme}/stereo/${soundName}.oga`;
        const oggPath = `/usr/share/sounds/${root.audioTheme}/stereo/${soundName}.ogg`;

        // Try playing .oga first
        let command = [
            "ffplay",
            "-nodisp",
            "-autoexit",
            ogaPath
        ];
        Quickshell.execDetached(command);

        // Also try playing .ogg (ffplay will just fail silently if file doesn't exist)
        command = [
            "ffplay",
            "-nodisp",
            "-autoexit",
            oggPath
        ];
        Quickshell.execDetached(command);
    }
}
