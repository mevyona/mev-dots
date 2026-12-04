import qs.services
import QtQuick
import qs.modules.ii.onScreenDisplay

OsdValueIndicator {
    id: osdValues
    value: Audio.sink?.audio.volume ?? 0
    icon: Audio.volumeIcon(Audio.sink?.audio.muted ?? false) // ArchRice
    name: Translation.tr("Volume")
}
