// ArchRice : section « Windows » de Settings > Quick (ajoutée par scripts/quickshell-look.py).
// Transparence et flou des fenêtres Hyprland, appliqués en direct avec hyprctl et enregistrés
// dans ~/.config/hypr/custom/look.json, relu par custom/general.lua au démarrage.
// L'opacité multiplie celle des règles par application de custom/rules.lua.
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.modules.common
import qs.modules.common.widgets

ContentSection {
    id: windowLookSection
    icon: "blur_on"
    title: Translation.tr("Windows")

    FileView {
        id: lookFile
        path: Quickshell.env("HOME") + "/.config/hypr/custom/look.json"
        blockLoading: true
        onLoadFailed: error => {
            if (error == FileViewError.FileNotFound)
                writeAdapter();
        }

        JsonAdapter {
            id: look
            property real activeOpacity: 1.0
            property real inactiveOpacity: 1.0
            property bool blur: true
            property int blurSize: 12
            property int blurPasses: 3
        }
    }

    // Un curseur envoie beaucoup de valeurs : on applique et on enregistre après une courte pause
    Timer {
        id: applyTimer
        interval: 120
        onTriggered: {
            lookFile.writeAdapter();
            Quickshell.execDetached(["hyprctl", "eval",
                `hl.config({ decoration = { active_opacity = ${look.activeOpacity.toFixed(2)}, `
                + `inactive_opacity = ${look.inactiveOpacity.toFixed(2)}, `
                + `blur = { enabled = ${look.blur}, size = ${look.blurSize}, passes = ${look.blurPasses} } } })`]);
        }
    }

    ConfigSlider {
        text: Translation.tr("Active opacity")
        buttonIcon: "opacity"
        from: 0.3
        to: 1
        stopIndicatorValues: [1]
        value: look.activeOpacity
        onValueChanged: {
            if (Math.abs(value - look.activeOpacity) < 0.005) return;
            look.activeOpacity = Math.round(value * 100) / 100;
            applyTimer.restart();
        }
    }

    ConfigSlider {
        text: Translation.tr("Inactive opacity")
        buttonIcon: "select_window_off"
        from: 0.3
        to: 1
        stopIndicatorValues: [1]
        value: look.inactiveOpacity
        onValueChanged: {
            if (Math.abs(value - look.inactiveOpacity) < 0.005) return;
            look.inactiveOpacity = Math.round(value * 100) / 100;
            applyTimer.restart();
        }
    }

    ConfigSwitch {
        buttonIcon: "blur_on"
        text: Translation.tr("Blur behind windows")
        checked: look.blur
        onCheckedChanged: {
            if (checked === look.blur) return;
            look.blur = checked;
            applyTimer.restart();
        }
    }

    ConfigSlider {
        enabled: look.blur
        opacity: enabled ? 1 : 0.4
        text: Translation.tr("Blur size")
        buttonIcon: "blur_medium"
        usePercentTooltip: false
        from: 1
        to: 30
        stopIndicatorValues: [10]
        value: look.blurSize
        onValueChanged: {
            const v = Math.round(value);
            if (v === look.blurSize) return;
            look.blurSize = v;
            applyTimer.restart();
        }
    }

    ConfigSpinBox {
        enabled: look.blur
        text: Translation.tr("Blur passes")
        icon: "layers"
        from: 1
        to: 6
        stepSize: 1
        value: look.blurPasses
        onValueChanged: {
            if (value === look.blurPasses) return;
            look.blurPasses = value;
            applyTimer.restart();
        }
    }
}
