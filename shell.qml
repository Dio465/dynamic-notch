// Dynamic Notch: a Dynamic Island-style media notch for Quickshell.
// Run:  qs -c dynamic-notch            (when cloned to ~/.config/quickshell/dynamic-notch)
//   or  qs -p /path/to/dynamic-notch
// Mode: edit Config.qml, or  DYNAMIC_NOTCH_MODE=macbook qs -c dynamic-notch

import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Services.Mpris

ShellRoot {
    id: root

    // the player to show: the first one that is playing, else the first one found
    readonly property var player: {
        var ps = Mpris.players.values, first = null;
        for (var i = 0; i < ps.length; i++) {
            if (ps[i].isPlaying) return ps[i];
            if (!first) first = ps[i];
        }
        return first;
    }

    Variants {
        model: Quickshell.screens.filter(function (s) { return Config.screen === "" || s.name === Config.screen; })

        PanelWindow {
            id: win
            required property var modelData
            screen: modelData

            // a transparent strip at the top centre; only the notch itself takes input
            anchors.top: true
            implicitWidth: Config.expandedWidth + 40
            implicitHeight: Config.expandedHeight + Math.max(Config.notchHeight, Config.topMargin + 14) + 24
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            exclusiveZone: 0

            WlrLayershell.namespace: "dynamic-notch"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

            // clicks outside the notch go straight through to the windows below
            mask: Region { item: notch }

            DynamicNotch {
                id: notch
                player: root.player
            }
        }
    }
}
