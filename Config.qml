pragma Singleton
import QtQuick
import Quickshell

// All the knobs live here. Edit, save, and Quickshell reloads the notch live.
Singleton {
    // "floating": a pill near the top centre of any screen.
    // "macbook":  flush with the top edge, sized to hide a physical MacBook notch (Asahi Linux).
    // The DYNAMIC_NOTCH_MODE environment variable overrides this (handy for two launch commands).
    property string defaultMode: "floating"
    readonly property string mode: {
        var e = String(Quickshell.env("DYNAMIC_NOTCH_MODE") || "");
        return (e === "floating" || e === "macbook") ? e : defaultMode;
    }

    // Only show on this output (e.g. "eDP-1"). Empty = every screen. DYNAMIC_NOTCH_SCREEN overrides it.
    property string defaultScreen: ""
    readonly property string screen: String(Quickshell.env("DYNAMIC_NOTCH_SCREEN") || defaultScreen)

    // floating mode: collapsed pill size and gap from the top edge (logical px)
    property int pillWidth: 178
    property int pillHeight: 32
    property int topMargin: 6

    // macbook mode: collapsed size = the hardware notch (logical px). Tune these to your model / scale.
    property int notchWidth: 200
    property int notchHeight: 32
    property bool ears: true                 // small concave corners where the notch meets the top edge

    // expanded panel size (macbook mode adds room for the camera housing on top)
    property int expandedWidth: 430
    property int expandedHeight: 168

    // like button: where favorites are stored (JSON). Empty = favorites.json inside the shell folder.
    property string favoritesFile: ""

    // lyrics timing nudge in seconds: + if lyrics feel late, - if they feel early
    property real lyricsOffset: 0.0
}
