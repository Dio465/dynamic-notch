import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire

// Dynamic Notch: Dynamic Island-style media notch for Quickshell. MIT License, (c) 2026 Dio465.
// Settings live in Config.qml.
Item {
    id: notch
    property var player: null
    property bool privacyActive: false
    property bool notificationActive: false
    property color accent: "#30D158"
    property bool pinned: false
    property bool hovering: hoverHandler.hovered
    property bool expanded: hovering || pinned || droppedFile !== ""
    property bool hasMedia: player !== null && player !== undefined && (player.trackTitle || "") !== ""
    property bool playing: hasMedia && player.isPlaying
    property string title: hasMedia ? (player.trackTitle || "") : ""
    property string artist: hasMedia ? (player.trackArtist || player.trackAlbum || "") : ""
    property url artwork: hasMedia ? (player.trackArtUrl || "") : ""
    property string droppedFile: ""
    property string compactLabel: notificationActive ? "Notification" : (privacyActive ? "Privacy" : "")

    // ───────── like (local favorites) + system volume ─────────
    // MPRIS has no portable "like" (Spotify and most players expose none), so the heart is a local favorites list
    // saved as JSON next to the shell files. It does not change anything inside the player.
    readonly property string favPath: Config.favoritesFile !== "" ? Config.favoritesFile : Quickshell.shellPath("favorites.json")
    property var favs: ({})
    readonly property string trackKey: hasMedia ? (artist + " - " + title) : ""
    readonly property bool liked: trackKey !== "" && favs[trackKey] === true
    function toggleLike() {
        if (trackKey === "") return;
        var f = {};
        for (var k in favs) f[k] = true;
        if (f[trackKey]) delete f[trackKey]; else f[trackKey] = true;
        favs = f;
        favFile.setText(JSON.stringify({ version: 1, tracks: Object.keys(f) }, null, 1));
    }
    FileView {
        id: favFile
        path: notch.favPath
        printErrors: false
        onLoaded: {
            try {
                var d = JSON.parse(favFile.text()), o = {};
                var a = d.tracks || [];
                for (var i = 0; i < a.length; i++) o[a[i]] = true;
                notch.favs = o;
            } catch (err) { }
        }
    }
    readonly property var sink: Pipewire.defaultAudioSink
    PwObjectTracker { objects: [notch.sink] }

    // artwork accent for the waveform: average colour of a tiny copy of the cover, brightened for a black background
    property color artAccent: notch.accent
    onArtworkChanged: artAccentTimer.restart()
    Timer { id: artAccentTimer; interval: 250; onTriggered: if (notch.artwork != "") artTint.requestPaint(); else notch.artAccent = notch.accent }
    Canvas {
        id: artTint
        visible: false; width: 10; height: 10
        onPaint: {
            var c = getContext("2d");
            c.reset(); c.clearRect(0, 0, 10, 10);
            try { c.drawImage(artTintSrc, 0, 0, 10, 10); } catch (err) { return; }
            var d;
            try { d = c.getImageData(0, 0, 10, 10).data; } catch (err2) { return; }
            var r = 0, g = 0, b = 0, n = 0;
            for (var i = 0; i < d.length; i += 4) { if (d[i + 3] < 128) continue; r += d[i]; g += d[i + 1]; b += d[i + 2]; n++; }
            if (n === 0) { notch.artAccent = notch.accent; return; }
            r /= n * 255; g /= n * 255; b /= n * 255;
            var mx = Math.max(r, g, b);
            if (mx < 0.08) { notch.artAccent = "#d1d1d6"; return; }       // grey / black cover: light grey bars
            var k = Math.min(3, 0.92 / mx);
            r = Math.min(1, r * k); g = Math.min(1, g * k); b = Math.min(1, b * k);
            var avg = (r + g + b) / 3;                                      // push saturation a little
            r = Math.max(0, Math.min(1, avg + (r - avg) * 1.25)); g = Math.max(0, Math.min(1, avg + (g - avg) * 1.25)); b = Math.max(0, Math.min(1, avg + (b - avg) * 1.25));
            notch.artAccent = Qt.rgba(r, g, b, 1);
        }
    }
    Image {
        id: artTintSrc
        visible: false; source: notch.artwork; sourceSize.width: 10; sourceSize.height: 10
        onStatusChanged: if (status === Image.Ready) artTint.requestPaint()
    }

    // ───────── lyrics ─────────
    // Timing nudge in seconds: raise it (e.g. 0.2) if the lyrics feel late, lower it (e.g. -0.2) if they feel early.
    property real lyricsOffset: Config.lyricsOffset
    property bool lyricsOn: false                       // remembered while the shell runs
    readonly property bool lyricsShown: lyricsOn && hasMedia
    property string lyricsState: "idle"                 // idle | loading | synced | plain | none
    property string lyricsSource: ""                    // which provider answered (for debugging)
    property var lyricLines: []                         // [{ t, text, words: [{ syl: [{ t, d, text }] }] }]  (seconds)
    property string lyricsPlain: ""
    property string lyricsKey: ""
    property var lyricsCache: ({})
    property int lyricsReq: 0
    readonly property real lyricPos: (hasMedia && player.positionSupported) ? player.position : 0

    // smooth clock: last player sample + time elapsed since, re-synced on every sample
    property real lyricNow: 0
    property real lyricAnchorPos: 0
    property double lyricAnchorTime: 0
    readonly property real lyricT: lyricNow + lyricsOffset
    function lyricInterp() {
        return playing ? lyricAnchorPos + (Date.now() - lyricAnchorTime) / 1000 : lyricPos;
    }
    onLyricPosChanged: {
        var ip = lyricInterp();
        if (!playing || Math.abs(lyricPos - ip) > 0.2) { lyricAnchorPos = lyricPos; lyricAnchorTime = Date.now(); }
        lyricNow = lyricInterp();
    }
    onPlayingChanged: { lyricAnchorPos = lyricPos; lyricAnchorTime = Date.now(); lyricNow = lyricPos; }
    Timer {
        interval: 33; repeat: true
        running: notch.expanded && notch.lyricsShown && notch.playing && notch.lyricsState === "synced"
        onTriggered: notch.lyricNow = notch.lyricInterp()
    }
    readonly property int lyricIdx: {
        var L = lyricLines;
        if (lyricsState !== "synced" || !L || L.length === 0) return -1;
        var p = lyricT, lo = 0, hi = L.length - 1, r = -1;
        while (lo <= hi) {
            var m = (lo + hi) >> 1;
            if (L[m].t <= p) { r = m; lo = m + 1; } else hi = m - 1;
        }
        return r;
    }
    onLyricsOnChanged: lyricsEnsure()
    onTitleChanged: lyricsEnsure()
    onArtistChanged: lyricsEnsure()
    onHasMediaChanged: lyricsEnsure()

    function lyricSeek(t) {
        if (!player || !player.canSeek || !player.positionSupported) return;
        try { player.position = Math.max(0, t - lyricsOffset); } catch (err) { }
        try { player.positionChanged(); } catch (err2) { }
    }
    function lyricsCleanTitle(t) {
        var s = String(t || "");
        s = s.replace(/\s*[\(\[][^\)\]]*(feat|ft\.|with |remaster|live|version|edit|mix|mono|stereo|deluxe|bonus|radio|explicit)[^\)\]]*[\)\]]/ig, "");
        s = s.replace(/\s+-\s+.*(remaster|live|version|edit|mix|mono|stereo|deluxe|bonus|single|radio|feat).*$/i, "");
        return s.replace(/\s+/g, " ").trim();
    }
    function lyricsFirstArtist(a) {
        return String(a || "").split(/\s*(?:,|;|&| feat\.? | ft\.? | x )\s*/i)[0].trim();
    }
    // rough syllable count (vowel groups), used when only line timings exist
    function lyricsSyl(w) {
        var m = String(w).toLowerCase().match(/[aeiouyàâäéèêëîïôöùûüÿœæ]+/g);
        return m ? m.length : 1;
    }
    // spreads a line over its sung duration word by word, in proportion to syllables
    function lyricsWords(text, start, dur) {
        var ws = String(text).split(/\s+/).filter(function (x) { return x !== ""; });
        if (ws.length === 0) ws = ["♪"];
        var counts = [], total = 0;
        for (var i = 0; i < ws.length; i++) { counts.push(lyricsSyl(ws[i])); total += counts[i]; }
        var per = dur / total, t = start, out = [];
        for (var j = 0; j < ws.length; j++) {
            var d = counts[j] * per;
            out.push({ syl: [{ t: t, d: Math.max(0.05, d), text: ws[j] }] });
            t += d;
        }
        return out;
    }
    // list: [{ t, text, dur }] sorted; dur < 0 = unknown -> estimate ~0.22 s per syllable, capped by the gap
    function lyricsFromLines(list) {
        var out = [];
        for (var i = 0; i < list.length; i++) {
            var x = list[i], gap = (i + 1 < list.length) ? list[i + 1].t - x.t : 6;
            var text = x.text === "" ? "♪" : x.text;
            var dur = x.dur > 0 ? x.dur : Math.min(gap * 0.95, Math.max(0.6, lyricsSyl(text) * 0.22 + 0.1));
            out.push({ t: x.t, text: text, words: lyricsWords(text, x.t, Math.max(0.3, dur)) });
        }
        return out;
    }
    function lrcParse(txt) {
        var list = [], rows = String(txt || "").split("\n");
        for (var i = 0; i < rows.length; i++) {
            var row = rows[i], stamps = [], m;
            var re = /\[(\d+):(\d+(?:[.:]\d+)?)\]/g;
            while ((m = re.exec(row)) !== null) stamps.push(parseInt(m[1]) * 60 + parseFloat(m[2].replace(":", ".")));
            if (stamps.length === 0) continue;
            var text = row.replace(/\[[^\]]*\]/g, "").replace(/<[^>]*>/g, "").trim();
            for (var k = 0; k < stamps.length; k++) list.push({ t: stamps[k], text: text, dur: -1 });
        }
        list.sort(function (a, b) { return a.t - b.t; });
        return lyricsFromLines(list);
    }
    // LyricsPlus (KPOE) answer: Apple Music / Musixmatch / Spotify data, word timings when available (ms)
    function kpoeParse(d) {
        if (!d || !d.lyrics || !d.lyrics.length) return null;
        var L = d.lyrics, timed = false, hasSyl = false;
        for (var i = 0; i < L.length; i++) {
            if (L[i].time > 0) timed = true;
            if (L[i].syllabus && L[i].syllabus.length) hasSyl = true;
        }
        if (!timed) return null;
        var out = [];
        if (hasSyl) {
            for (var a = 0; a < L.length; a++) {
                var x = L[a], words = [], cur = null;
                if (x.syllabus && x.syllabus.length) {
                    for (var b = 0; b < x.syllabus.length; b++) {
                        var s = x.syllabus[b];
                        if (s.isBackground) continue;
                        var raw = String(s.text || ""), txt = raw.replace(/\s+/g, " ").trim();
                        if (txt !== "") {
                            if (!cur) { cur = { syl: [] }; words.push(cur); }
                            var parts = txt.split(" ");
                            if (parts.length > 1) {
                                // "you were " given as one timed piece: share its time across the words
                                var per = s.duration / 1000 / parts.length;
                                for (var p = 0; p < parts.length; p++) {
                                    if (p > 0) { cur = { syl: [] }; words.push(cur); }
                                    cur.syl.push({ t: s.time / 1000 + p * per, d: Math.max(0.05, per), text: parts[p] });
                                }
                            } else {
                                cur.syl.push({ t: s.time / 1000, d: Math.max(0.05, s.duration / 1000), text: txt });
                            }
                        }
                        if (/\s$/.test(raw)) cur = null;
                    }
                }
                if (words.length === 0) words = lyricsWords(x.text || "♪", x.time / 1000, Math.max(0.3, (x.duration || 2000) / 1000));
                out.push({ t: x.time / 1000, text: x.text || "", words: words });
            }
            out.sort(function (m1, m2) { return m1.t - m2.t; });
        } else {
            var list = [];
            for (var c = 0; c < L.length; c++) list.push({ t: L[c].time / 1000, text: String(L[c].text || "").trim(), dur: L[c].duration > 0 ? L[c].duration / 1000 : -1 });
            list.sort(function (m1, m2) { return m1.t - m2.t; });
            out = lyricsFromLines(list);
        }
        return out.length ? { state: "synced", lines: out, plain: "", src: (d.metadata && d.metadata.source ? d.metadata.source : "LyricsPlus") + (hasSyl ? " (word sync)" : " (line sync)") } : null;
    }
    function kpoePlain(d) {
        if (!d || !d.lyrics || !d.lyrics.length) return "";
        var t = [];
        for (var i = 0; i < d.lyrics.length; i++) t.push(String(d.lyrics[i].text || ""));
        return t.join("\n").trim();
    }
    function lyricsEntry(d) {
        if (d && d.syncedLyrics) {
            var L = lrcParse(d.syncedLyrics);
            if (L.length > 0) return { state: "synced", lines: L, plain: "", src: "LRCLIB (line sync)" };
        }
        if (d && d.plainLyrics) return { state: "plain", lines: [], plain: String(d.plainLyrics), src: "LRCLIB (plain)" };
        return null;
    }
    function lyricsHttp(url, cb) {
        var x = new XMLHttpRequest();
        x.onreadystatechange = function () {
            if (x.readyState === XMLHttpRequest.DONE) cb(x.status, x.responseText);
        };
        x.open("GET", url);
        x.setRequestHeader("Lrclib-Client", "dynamic-notch (Quickshell)");
        x.send();
    }
    function lyricsApply(e) {
        lyricLines = e.lines; lyricsPlain = e.plain; lyricsSource = e.src || ""; lyricsState = e.state;
    }
    function lyricsEnsure() {
        if (!lyricsOn || !hasMedia) return;
        var key = (player.trackArtist || "") + "|" + (player.trackTitle || "");
        if (key === lyricsKey && lyricsState !== "idle") return;
        lyricsKey = key;
        lyricLines = []; lyricsPlain = ""; lyricsState = "loading";
        lyricsDebounce.restart();
    }
    Timer { id: lyricsDebounce; interval: 300; onTriggered: notch.lyricsFetch() }
    function lyricsFetch() {
        if (!lyricsOn || !hasMedia) return;
        var rawTitle = String(player.trackTitle || ""), rawArtist = String(player.trackArtist || "");
        var album = String(player.trackAlbum || "");
        var dur = player.lengthSupported ? Math.round(player.length) : 0;
        var key = rawArtist + "|" + rawTitle;
        lyricsKey = key;
        if (lyricsCache[key]) { lyricsApply(lyricsCache[key]); return; }
        var id = ++lyricsReq;
        var title = lyricsCleanTitle(rawTitle), artist = lyricsFirstArtist(rawArtist);
        var base = "https://lrclib.net/api/";
        var kpoeMirrors = ["https://lyricsplus.binimum.org", "https://lyricsplus.atomix.one"];
        var plainBackup = "", anyOk = false;
        function done(e) {
            if (id !== lyricsReq) return;
            if (!e && plainBackup !== "") e = { state: "plain", lines: [], plain: plainBackup, src: "LyricsPlus (plain)" };
            if (!e) e = { state: "none", lines: [], plain: "", src: "" };
            if (anyOk) lyricsCache[key] = e;
            else lyricsKey = "";                        // network trouble: retry next time
            lyricsApply(e);
        }
        function best(arr) {
            if (!arr || !arr.length) return null;
            var pick = null, pd = 1e9, pickPlain = null, ppd = 1e9;
            for (var i = 0; i < arr.length; i++) {
                var c = arr[i], dd = (dur > 0 && c.duration) ? Math.abs(c.duration - dur) : 0;
                if (c.syncedLyrics && dd < pd) { pick = c; pd = dd; }
                else if (c.plainLyrics && dd < ppd) { pickPlain = c; ppd = dd; }
            }
            if (pick && (dur === 0 || pd <= 10)) return pick;
            if (pickPlain && (dur === 0 || ppd <= 10)) return pickPlain;
            return null;
        }
        function searchQ() {
            lyricsHttp(base + "search?q=" + encodeURIComponent(title + " " + artist), function (st, body) {
                var e = null;
                if (st === 200) { anyOk = true; try { e = lyricsEntry(best(JSON.parse(body))); } catch (err) { } }
                done(e);
            });
        }
        function searchTA() {
            lyricsHttp(base + "search?track_name=" + encodeURIComponent(title) + "&artist_name=" + encodeURIComponent(artist), function (st, body) {
                var e = null;
                if (st === 200) { anyOk = true; try { e = lyricsEntry(best(JSON.parse(body))); } catch (err) { } }
                if (e) done(e); else searchQ();
            });
        }
        function lrclib() {
            var url = base + "get?artist_name=" + encodeURIComponent(rawArtist) + "&track_name=" + encodeURIComponent(rawTitle)
                    + "&album_name=" + encodeURIComponent(album) + (dur > 0 ? "&duration=" + dur : "");
            lyricsHttp(url, function (st, body) {
                var e = null;
                if (st === 200 || st === 404) anyOk = true;
                if (st === 200) { try { e = lyricsEntry(JSON.parse(body)); } catch (err) { } }
                if (e) done(e); else searchTA();
            });
        }
        // 1) LyricsPlus (Apple Music word timings when it has them), 2) LRCLIB line timings
        function kpoe(i) {
            if (id !== lyricsReq) return;
            if (i >= kpoeMirrors.length) { lrclib(); return; }
            var url = kpoeMirrors[i] + "/v2/lyrics/get?title=" + encodeURIComponent(rawTitle) + "&artist=" + encodeURIComponent(rawArtist)
                    + "&album=" + encodeURIComponent(album) + (dur > 0 ? "&duration=" + dur : "")
                    + "&source=apple,lyricsplus,musixmatch,spotify,musixmatch-word";
            lyricsHttp(url, function (st, body) {
                if (st !== 200) { kpoe(i + 1); return; }
                anyOk = true;
                var e = null, d = null;
                try { d = JSON.parse(body); e = kpoeParse(d); } catch (err) { }
                if (e) { done(e); return; }
                if (d) plainBackup = kpoePlain(d);
                lrclib();
            });
        }
        kpoe(0);
    }
    // keeps the player position fresh while the lyrics are on screen
    Timer {
        interval: 220; repeat: true; triggeredOnStart: true
        running: notch.expanded && notch.lyricsShown && notch.playing && notch.lyricsState === "synced"
        onTriggered: { try { notch.player.positionChanged(); } catch (err) { } }
    }



    readonly property bool macbook: Config.mode === "macbook"
    // top padding of the open panel: in macbook mode the content starts below the camera housing
    readonly property int contentTop: macbook ? Config.notchHeight : 14
    width: expanded ? Config.expandedWidth : (macbook ? Config.notchWidth : Config.pillWidth)
    height: expanded ? Config.expandedHeight - 14 + contentTop : (macbook ? Config.notchHeight : Config.pillHeight)
    anchors.horizontalCenter: parent.horizontalCenter
    y: macbook ? 0 : Config.topMargin
    z: 5000
    scale: (expanded || macbook) ? 1 : 0.985
    transformOrigin: Item.Top
    Behavior on width { SpringAnimation { spring: 3.2; damping: 0.62; epsilon: 0.5 } }
    Behavior on height { SpringAnimation { spring: 3.2; damping: 0.62; epsilon: 0.5 } }
    Behavior on scale { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

    Timer {
        id: collapseTimer
        interval: 650
        onTriggered: if (!notch.hovering && !notch.droppedFile) notch.pinned = false
    }
    // Close right away once the pointer is no longer over the notch (unless a file was dropped,
    // or the progress bar is being dragged: then close as soon as the drag ends).
    function collapseIfLeft() {
        if (hovering || droppedFile || progressRow.scrubbing || volRow.scrubbing) return;
        collapseTimer.stop();
        pinned = false;
    }
    onHoveringChanged: {
        if (hovering) {
            pinned = true;
            collapseTimer.stop();
        } else {
            collapseIfLeft();
        }
    }

    // floating mode: open panel
    Rectangle {
        anchors.fill: parent
        visible: notch.expanded && !notch.macbook
        radius: 25
        color: "#000000"
    }
    // macbook mode: pure black, flush with the top edge (square top corners, rounded bottom corners, concave ears)
    Item {
        id: hwShape
        anchors.fill: parent
        visible: notch.macbook
        property real r: notch.expanded ? 24 : Math.min(12, notch.height / 2)
        Behavior on r { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
        Rectangle { anchors.fill: parent; radius: hwShape.r; color: "#000000" }
        Rectangle { width: parent.width; height: Math.min(parent.height, hwShape.r + 1); color: "#000000" }
        Canvas {
            x: -width; y: 0; width: 8; height: 8; visible: Config.ears
            onPaint: { var c = getContext("2d"); c.reset(); c.fillStyle = "#000000"; c.beginPath();
                       c.moveTo(0, 0); c.lineTo(8, 0); c.lineTo(8, 8); c.arc(0, 8, 8, 0, -Math.PI / 2, true); c.closePath(); c.fill(); }
        }
        Canvas {
            x: parent.width; y: 0; width: 8; height: 8; visible: Config.ears
            onPaint: { var c = getContext("2d"); c.reset(); c.fillStyle = "#000000"; c.beginPath();
                       c.moveTo(8, 0); c.lineTo(0, 0); c.lineTo(0, 8); c.arc(8, 8, 8, Math.PI, -Math.PI / 2, false); c.closePath(); c.fill(); }
        }
    }
    MouseArea {
        anchors.fill: parent
        visible: notch.expanded
        z: -2
        onClicked: notch.pinned = false
    }

    // floating mode: collapsed black pill
    Rectangle { visible: !notch.expanded && !notch.macbook; anchors.fill: parent; radius: height / 2; color: "#050507" }

    Text {
        visible: notch.expanded && text !== ""
        x: 30; y: notch.contentTop - 12
        text: notch.compactLabel; color: "#a9a9b0"; font.family: "Inter"; font.pixelSize: 10
    }
    Rectangle {
        visible: notch.expanded
        x: 18; y: notch.contentTop - 9; width: 7; height: 7; radius: 3.5
        color: notch.privacyActive ? "#ff453a" : "#1c1c20"
        border.width: 1; border.color: notch.privacyActive ? "#ff453a" : "#35353b"
    }

    Column {
        anchors.fill: parent
        anchors.leftMargin: 16; anchors.rightMargin: 16
        anchors.topMargin: notch.contentTop - 2
        anchors.bottomMargin: 6
        spacing: 4
        opacity: notch.expanded ? 1 : 0
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: 150 } }

        // elapsed / remaining time helpers + live position while the panel is open
        readonly property real pos: (notch.hasMedia && notch.player.positionSupported) ? notch.player.position : 0
        readonly property real len: (notch.hasMedia && notch.player.lengthSupported) ? notch.player.length : 0
        readonly property real frac: len > 0 ? Math.max(0, Math.min(1, pos / len)) : 0
        function fmt(s) {
            s = Math.max(0, Math.floor(s));
            var m = Math.floor(s / 60), r = s % 60;
            return m + ":" + (r < 10 ? "0" : "") + r;
        }
        Timer {
            interval: 500; repeat: true; triggeredOnStart: true
            running: notch.expanded && notch.hasMedia && !progressRow.scrubbing
            onTriggered: { try { notch.player.positionChanged(); } catch (err) { } }
        }

        // top row: artwork, title / artist, lyrics toggle and a live waveform tinted by the accent
        Item {
            id: topRow
            width: parent.width; height: 44
            Item {
                id: artBox
                width: 44; height: 44
                Rectangle { anchors.fill: parent; radius: 10; color: "#1c1c1e"; visible: !notch.hasMedia || notch.artwork == "" }
                Text { anchors.centerIn: parent; text: "♫"; color: "#8e8e93"; font.pixelSize: 20; visible: !notch.hasMedia || notch.artwork == "" }
                Rectangle { id: artMask; anchors.fill: parent; radius: 10; visible: false; layer.enabled: true }
                Image {
                    anchors.fill: parent; source: notch.artwork; fillMode: Image.PreserveAspectCrop; asynchronous: true
                    visible: notch.artwork != ""
                    layer.enabled: true
                    layer.effect: MultiEffect { maskEnabled: true; maskSource: artMask; maskThresholdMin: 0.5; maskSpreadAtMin: 1.0 }
                }
            }
            Column {
                anchors.left: artBox.right; anchors.leftMargin: 11
                anchors.right: sideTools.left; anchors.rightMargin: 10
                anchors.verticalCenter: parent.verticalCenter; spacing: 2
                Text { width: parent.width; text: notch.hasMedia ? notch.title : (notch.droppedFile !== "" ? "File ready" : "Nothing playing"); color: "white"; font.family: "Inter"; font.pixelSize: 15; font.weight: Font.Bold; elide: Text.ElideRight }
                Text { width: parent.width; text: notch.hasMedia ? notch.artist : (notch.droppedFile !== "" ? notch.droppedFile : "Play something in any MPRIS player"); color: "#8e8e93"; font.family: "Inter"; font.pixelSize: 13; elide: Text.ElideRight }
            }
            Row {
                id: sideTools
                anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                spacing: 10; visible: notch.hasMedia
                Item {
                    id: lyrBtn
                    width: 26; height: 22
                    anchors.verticalCenter: parent.verticalCenter
                    visible: notch.hasMedia
                    opacity: lyrMa.pressed ? 0.55 : 1
                    scale: lyrMa.pressed ? 0.9 : (lyrMa.containsMouse ? 1.06 : 1)
                    Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
                    Behavior on opacity { NumberAnimation { duration: 100 } }
                    Rectangle { anchors.fill: parent; radius: 8; color: "white"; opacity: notch.lyricsOn ? 0.18 : (lyrMa.containsMouse ? 0.12 : 0); Behavior on opacity { NumberAnimation { duration: 120 } } }
                    Canvas {
                        id: lyrGlyph
                        anchors.centerIn: parent; width: 16; height: 14
                        property bool active: notch.lyricsOn
                        onActiveChanged: requestPaint()
                        onPaint: {
                            var c = getContext("2d"), W = width, H = height;
                            c.reset(); c.clearRect(0, 0, W, H);
                            var x = 1, y = 1, w = W - 2, h = H - 4, r = 3.5;
                            c.lineJoin = "round"; c.lineCap = "round"; c.lineWidth = 1.4;
                            c.strokeStyle = active ? "white" : "#d1d1d6"; c.fillStyle = "white";
                            c.beginPath();
                            c.moveTo(x + r, y); c.lineTo(x + w - r, y); c.arcTo(x + w, y, x + w, y + r, r);
                            c.lineTo(x + w, y + h - r); c.arcTo(x + w, y + h, x + w - r, y + h, r);
                            c.lineTo(x + 7, y + h); c.lineTo(x + 3, y + h + 2.6); c.lineTo(x + 3.6, y + h);
                            c.lineTo(x + r, y + h); c.arcTo(x, y + h, x, y + h - r, r);
                            c.lineTo(x, y + r); c.arcTo(x, y, x + r, y, r); c.closePath();
                            if (active) c.fill(); else c.stroke();
                            c.strokeStyle = active ? "#050507" : "#d1d1d6";
                            c.beginPath(); c.moveTo(4, 4.4); c.lineTo(W - 4, 4.4); c.moveTo(4, 7.2); c.lineTo(W - 7, 7.2); c.stroke();
                        }
                    }
                    MouseArea { id: lyrMa; anchors.fill: parent; hoverEnabled: true; onClicked: notch.lyricsOn = !notch.lyricsOn }
                }
                // live waveform
                Row {
                    id: eqRow
                    spacing: 2; height: 20
                    anchors.verticalCenter: parent.verticalCenter
                    Repeater {
                        model: 5
                        Rectangle {
                            id: bar
                            required property int index
                            property real lvl: 6
                            readonly property real peak: [10, 16, 20, 13, 18][index]
                            width: 3; radius: 1.5
                            color: notch.artAccent
                            Behavior on color { ColorAnimation { duration: 350 } }
                            anchors.verticalCenter: parent.verticalCenter
                            height: notch.playing ? lvl : 5
                            Behavior on height { enabled: !notch.playing; NumberAnimation { duration: 160 } }
                            SequentialAnimation on lvl {
                                running: notch.playing && notch.expanded; loops: Animation.Infinite
                                NumberAnimation { to: bar.peak; duration: 240 + bar.index * 70; easing.type: Easing.InOutSine }
                                NumberAnimation { to: 6 + bar.index % 3 * 2; duration: 280 + bar.index * 55; easing.type: Easing.InOutSine }
                            }
                        }
                    }
                }
            }
        }

        Item {
            id: progressRow
            width: parent.width; height: 12; visible: notch.hasMedia
            opacity: notch.lyricsShown ? 0 : 1
            enabled: !notch.lyricsShown
            Behavior on opacity { NumberAnimation { duration: 220 } }
            // seeking: while pressing/dragging the bar, the fill and times follow the pointer; the jump is applied on release
            property bool scrubbing: false
            onScrubbingChanged: if (!scrubbing) notch.collapseIfLeft()
            property real scrubFrac: 0
            readonly property bool seekable: notch.hasMedia && notch.player.canSeek && notch.player.positionSupported
                                            && notch.player.lengthSupported && parent.len > 0
            readonly property real shownFrac: scrubbing ? scrubFrac : parent.frac
            readonly property real shownPos: scrubbing ? scrubFrac * parent.len : parent.pos
            function seekTo(f) {
                if (!seekable) return;
                var t = Math.max(0, Math.min(parent.len - 0.5, f * parent.len));
                try { notch.player.position = t; } catch (err) { }
                scrubbing = false;
                try { notch.player.positionChanged(); } catch (err2) { }
            }
            Text {
                anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter
                text: parent.parent.len > 0 ? parent.parent.fmt(progressRow.shownPos) : ""
                color: progressRow.scrubbing ? "white" : "#8e8e93"; font.family: "Inter"; font.pixelSize: 10; font.weight: Font.Medium
            }
            Text {
                anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                text: parent.parent.len > 0 ? "-" + parent.parent.fmt(parent.parent.len - progressRow.shownPos) : ""
                color: progressRow.scrubbing ? "white" : "#8e8e93"; font.family: "Inter"; font.pixelSize: 10; font.weight: Font.Medium
            }
            Item {
                id: seekTrack
                anchors.horizontalCenter: parent.horizontalCenter; anchors.verticalCenter: parent.verticalCenter
                width: parent.width - 72; height: parent.height          // invisible, taller hit area
                Rectangle {
                    id: seekBar
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width
                    height: (seekMa.containsMouse || progressRow.scrubbing) && progressRow.seekable ? 6 : 4
                    radius: height / 2; color: "#3c3c40"
                    Behavior on height { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
                    Rectangle { width: parent.width * progressRow.shownFrac; height: parent.height; radius: parent.radius; color: "#f2f2f7" }
                    Rectangle {
                        width: 10; height: 10; radius: 5; color: "white"
                        anchors.verticalCenter: parent.verticalCenter
                        x: Math.max(-5, Math.min(parent.width - 5, progressRow.shownFrac * parent.width - 5))
                        visible: false                                   // iOS shows no knob
                        opacity: visible ? 1 : 0
                    }
                }
                MouseArea {
                    id: seekMa
                    anchors.fill: parent
                    hoverEnabled: true
                    enabled: notch.expanded
                    cursorShape: progressRow.seekable ? Qt.PointingHandCursor : Qt.ArrowCursor
                    preventStealing: true
                    function fracAt(mx) { return width > 0 ? Math.max(0, Math.min(1, mx / width)) : 0; }
                    onPressed: mouse => { if (progressRow.seekable) { progressRow.scrubFrac = fracAt(mouse.x); progressRow.scrubbing = true; } }
                    onPositionChanged: mouse => { if (pressed && progressRow.scrubbing) progressRow.scrubFrac = fracAt(mouse.x); }
                    onReleased: mouse => { if (progressRow.scrubbing) { progressRow.scrubFrac = fracAt(mouse.x); progressRow.seekTo(progressRow.scrubFrac); } }
                    onCanceled: progressRow.scrubbing = false
                }
            }
        }

        // controls: small heart at the left, large filled iOS-style rewind / play-pause / forward centered
        Item {
            id: ctrlRow
            width: parent.width; height: 24; visible: notch.hasMedia
            opacity: notch.lyricsShown ? 0 : 1
            enabled: !notch.lyricsShown
            Behavior on opacity { NumberAnimation { duration: 220 } }
            Item {
                id: likeBtn
                width: 24; height: 24
                anchors.left: parent.left; anchors.leftMargin: -6; anchors.verticalCenter: parent.verticalCenter
                opacity: likeMa.pressed ? 0.55 : 1
                scale: likeMa.pressed ? 0.88 : (likeMa.containsMouse ? 1.08 : 1)
                Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
                Behavior on opacity { NumberAnimation { duration: 100 } }
                Canvas {
                    id: heart
                    anchors.centerIn: parent; width: 17; height: 15
                    property bool filled: notch.liked
                    onFilledChanged: requestPaint()
                    onPaint: {
                        var c = getContext("2d"), W = width, H = height;
                        c.reset(); c.clearRect(0, 0, W, H);
                        c.lineJoin = "round"; c.lineWidth = 1.7;
                        c.beginPath();
                        c.moveTo(W / 2, H - 1.5);
                        c.bezierCurveTo(-W * 0.12, H * 0.55, W * 0.08, 1, W / 2, H * 0.3);
                        c.bezierCurveTo(W * 0.92, 1, W * 1.12, H * 0.55, W / 2, H - 1.5);
                        c.closePath();
                        if (filled) { c.fillStyle = "#ff3b58"; c.fill(); } else { c.strokeStyle = "#8e8e93"; c.stroke(); }
                    }
                    SequentialAnimation on scale {
                        id: heartPop
                        running: false
                        NumberAnimation { to: 1.28; duration: 110; easing.type: Easing.OutCubic }
                        NumberAnimation { to: 1.0; duration: 180; easing.type: Easing.OutBack }
                    }
                }
                MouseArea { id: likeMa; anchors.fill: parent; hoverEnabled: true; onClicked: { notch.toggleLike(); heartPop.restart(); } }
            }
            Row {
                anchors.centerIn: parent; spacing: 30; visible: notch.hasMedia; z: 10
                Item {
                    width: 28; height: 24
                    opacity: prevMa.pressed ? 0.5 : 1
                    scale: prevMa.pressed ? 0.88 : 1
                    Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
                    Behavior on opacity { NumberAnimation { duration: 100 } }
                    MediaGlyph { anchors.centerIn: parent; width: 24; height: 18; kind: "prev"; col: "white" }
                    MouseArea { id: prevMa; anchors.fill: parent; hoverEnabled: true; onClicked: if (notch.player && notch.player.canGoPrevious) notch.player.previous() }
                }
                Item {
                    width: 28; height: 24
                    opacity: playMa.pressed ? 0.5 : 1
                    scale: playMa.pressed ? 0.88 : 1
                    Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
                    Behavior on opacity { NumberAnimation { duration: 100 } }
                    MediaGlyph { anchors.centerIn: parent; width: 20; height: 22; kind: notch.playing ? "pause" : "play"; col: "white" }
                    MouseArea { id: playMa; anchors.fill: parent; hoverEnabled: true; onClicked: if (notch.player && notch.player.canTogglePlaying) notch.player.togglePlaying() }
                }
                Item {
                    width: 28; height: 24
                    opacity: nextMa.pressed ? 0.5 : 1
                    scale: nextMa.pressed ? 0.88 : 1
                    Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
                    Behavior on opacity { NumberAnimation { duration: 100 } }
                    MediaGlyph { anchors.centerIn: parent; width: 24; height: 18; kind: "next"; col: "white" }
                    MouseArea { id: nextMa; anchors.fill: parent; hoverEnabled: true; onClicked: if (notch.player && notch.player.canGoNext) notch.player.next() }
                }
            }
        }

        // volume: system output volume (default PipeWire sink), drag, scroll, or click the speaker to mute
        Item {
            id: volRow
            width: parent.width; height: 16
            opacity: notch.lyricsShown ? 0 : 1
            enabled: !notch.lyricsShown
            Behavior on opacity { NumberAnimation { duration: 220 } }
            property bool scrubbing: false
            property real dragVal: 0
            readonly property var audio: notch.sink && notch.sink.audio ? notch.sink.audio : null
            readonly property real vol: audio ? Math.max(0, Math.min(1, audio.volume)) : 0
            readonly property real shown: scrubbing ? dragVal : (audio && audio.muted ? 0 : vol)
            onScrubbingChanged: if (!scrubbing) notch.collapseIfLeft()
            function setVol(f) {
                if (!audio) return;
                f = Math.max(0, Math.min(1, f));
                dragVal = f;
                try { audio.muted = false; audio.volume = f; } catch (err) { }
            }
            Item {
                id: volTrack
                anchors.fill: parent
                clip: true
                layer.enabled: true
                layer.effect: MultiEffect { maskEnabled: true; maskSource: volMask; maskThresholdMin: 0.5; maskSpreadAtMin: 1.0 }
                Rectangle { anchors.fill: parent; color: "#2c2c2e" }
                Rectangle {
                    id: volFill
                    anchors.left: parent.left; anchors.top: parent.top; anchors.bottom: parent.bottom
                    width: Math.max(0, parent.width * volRow.shown)
                    color: "#f2f2f7"
                    Behavior on width { enabled: !volRow.scrubbing; NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
                }
                Canvas {
                    id: volIcon
                    x: 8; anchors.verticalCenter: parent.verticalCenter; width: 13; height: 11
                    property bool muted: volRow.audio ? volRow.audio.muted : false
                    property real shown: volRow.shown
                    onMutedChanged: requestPaint()
                    onShownChanged: requestPaint()
                    onPaint: {
                        var c = getContext("2d"), W = width, H = height;
                        c.reset(); c.clearRect(0, 0, W, H);
                        // on the white fill the icon is dark grey; on the dark track it is light grey
                        var onFill = volTrack.width * shown >= x + W;
                        var col = onFill ? "#3a3a3c" : "#aeaeb2";
                        c.fillStyle = col; c.strokeStyle = col; c.lineWidth = 1.6; c.lineCap = "round"; c.lineJoin = "round";
                        c.save(); c.scale(W / 18, H / 16);
                        c.beginPath(); c.moveTo(1, 5.5); c.lineTo(4.5, 5.5); c.lineTo(9, 1.5); c.lineTo(9, 14.5); c.lineTo(4.5, 10.5); c.lineTo(1, 10.5); c.closePath(); c.fill();
                        if (muted) { c.beginPath(); c.moveTo(12, 5.5); c.lineTo(16.5, 10.5); c.moveTo(16.5, 5.5); c.lineTo(12, 10.5); c.stroke(); }
                        else { c.beginPath(); c.arc(9.5, 8, 3.6, -0.9, 0.9); c.stroke(); if (shown > 0.5) { c.beginPath(); c.arc(9.5, 8, 6.6, -0.9, 0.9); c.stroke(); } }
                        c.restore();
                    }
                }
                MouseArea {
                    id: volMa
                    anchors.fill: parent
                    hoverEnabled: true
                    enabled: notch.expanded && volRow.audio !== null
                    cursorShape: Qt.PointingHandCursor
                    preventStealing: true
                    function fracAt(mx) { return width > 0 ? Math.max(0, Math.min(1, mx / width)) : 0; }
                    onPressed: mouse => { if (mouse.x < 26) return; volRow.scrubbing = true; volRow.setVol(fracAt(mouse.x)); }
                    onPositionChanged: mouse => { if (pressed && volRow.scrubbing) volRow.setVol(fracAt(mouse.x)); }
                    onReleased: volRow.scrubbing = false
                    onCanceled: volRow.scrubbing = false
                    onClicked: mouse => { if (mouse.x < 26 && volRow.audio) volRow.audio.muted = !volRow.audio.muted; }
                    onWheel: wheel => { volRow.setVol((volRow.audio ? volRow.vol : 0) + (wheel.angleDelta.y > 0 ? 0.04 : -0.04)); wheel.accepted = true; }
                }
            }
            Rectangle { id: volMask; anchors.fill: parent; radius: height / 2; visible: false; layer.enabled: true }
        }

    }


    // lyrics view: replaces the artwork / controls / progress area (below the header) with a crossfade
    Item {
        id: lyricsView
        z: 1
        anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top; anchors.bottom: parent.bottom
        anchors.leftMargin: 14; anchors.rightMargin: 14; anchors.topMargin: notch.contentTop + 50; anchors.bottomMargin: 8
        clip: true
        opacity: (notch.expanded && notch.lyricsShown) ? 1 : 0
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: 220 } }

        Text {
            anchors.centerIn: parent
            visible: notch.lyricsState === "loading" || notch.lyricsState === "none" || notch.lyricsState === "idle"
            text: notch.lyricsState === "none" ? "Lyrics unavailable" : "Loading…"
            color: "#8e8e93"; font.family: "Inter"; font.pixelSize: 13; font.weight: Font.Medium
        }

        Column {
            id: lyricsCol
            visible: notch.lyricsState === "synced"
            property real cur: 0
            property bool ready: false          // no animation while the list is first laid out
            width: lyricsView.width
            spacing: 12
            y: lyricsView.height * 0.42 - cur
            // the single motion that carries the list to the new line
            Behavior on y { enabled: lyricsCol.ready; NumberAnimation { duration: 420; easing.type: Easing.OutCubic } }
            Timer { id: lyricsReadyTimer; interval: 150; onTriggered: lyricsCol.ready = true }
            Connections {
                target: notch
                function onLyricLinesChanged() { lyricsCol.ready = false; lyricsReadyTimer.restart(); }
            }
            Repeater {
                model: notch.lyricsState === "synced" ? notch.lyricLines : []
                Item {
                    id: lyrLine
                    required property int index
                    required property var modelData
                    readonly property int dist: index - notch.lyricIdx
                    readonly property bool isCur: dist === 0
                    readonly property bool near: dist <= 0 && dist >= -1
                    readonly property bool isCenter: index === Math.max(0, notch.lyricIdx)
                    readonly property real cy: y + height / 2
                    onCyChanged: if (isCenter) lyricsCol.cur = cy
                    onIsCenterChanged: if (isCenter) lyricsCol.cur = cy
                    Component.onCompleted: if (isCenter) lyricsCol.cur = cy
                    width: lyricsView.width / 1.2
                    height: lyrFlow.implicitHeight
                    transformOrigin: Item.Left
                    scale: isCur ? 1.2 : 1
                    opacity: isCur ? 1 : (Math.abs(dist) === 1 ? 0.45 : (Math.abs(dist) === 2 ? 0.2 : 0))
                    Behavior on scale { NumberAnimation { duration: 420; easing.type: Easing.OutCubic } }
                    Behavior on opacity { NumberAnimation { duration: 420; easing.type: Easing.OutCubic } }
                    // words wrap like normal text; every word / syllable is lit by its own timing
                    Flow {
                        id: lyrFlow
                        width: parent.width
                        spacing: 4
                        Repeater {
                            model: lyrLine.modelData.words
                            Row {
                                id: wordRow
                                required property var modelData
                                Repeater {
                                    model: wordRow.modelData.syl
                                    Item {
                                        id: sylItem
                                        required property var modelData
                                        readonly property real f: lyrLine.isCur
                                            ? Math.max(0, Math.min(1, (notch.lyricT - modelData.t) / modelData.d))
                                            : (lyrLine.dist < 0 ? 1 : 0)
                                        width: sylBase.implicitWidth; height: sylBase.implicitHeight
                                        Text {
                                            id: sylBase
                                            y: lyrLine.isCur ? -1.5 * sylItem.f : 0          // sung syllables lift a hair, like Apple Music
                                            text: sylItem.modelData.text
                                            color: Qt.rgba(1, 1, 1, lyrLine.isCur ? 0.36 : 1)
                                            font.family: "Inter"; font.pixelSize: 14; font.weight: Font.Bold
                                            Behavior on color { ColorAnimation { duration: 300 } }
                                        }
                                        Item {
                                            visible: lyrLine.near
                                            y: sylBase.y
                                            width: sylBase.width * sylItem.f; height: sylBase.height
                                            clip: true
                                            Text { text: sylItem.modelData.text; color: "white"; font: sylBase.font }
                                        }
                                    }
                                }
                            }
                        }
                    }
                    MouseArea {
                        anchors.fill: parent
                        enabled: Math.abs(lyrLine.dist) <= 2 && notch.player && notch.player.canSeek
                        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                        onClicked: notch.lyricSeek(lyrLine.modelData.t)
                    }
                }
            }
        }


        Flickable {
            anchors.fill: parent
            visible: notch.lyricsState === "plain"
            contentWidth: width; contentHeight: plainText.height
            boundsBehavior: Flickable.StopAtBounds
            Text {
                id: plainText
                width: parent.width
                text: notch.lyricsPlain
                wrapMode: Text.WordWrap
                color: "#c7c7cc"; font.family: "Inter"; font.pixelSize: 13; font.weight: Font.Medium
                lineHeight: 1.25
            }
        }

        // soft top / bottom fade, like Apple Music
        Rectangle {
            anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top; height: 10
            gradient: Gradient { GradientStop { position: 0; color: "#000000" } GradientStop { position: 1; color: "#00000000" } }
        }
        Rectangle {
            anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom; height: 16
            gradient: Gradient { GradientStop { position: 0; color: "#00000000" } GradientStop { position: 1; color: "#000000" } }
        }
    }


    HoverHandler { id: hoverHandler }
    MouseArea {
        // Only the compact notch toggles pinning. In the expanded panel, the media buttons own their clicks.
        visible: !notch.expanded
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onClicked: mouse => { if (mouse.button === Qt.RightButton) notch.pinned = false; else notch.pinned = !notch.pinned; }
    }
    DropArea {
        anchors.fill: parent
        z: -2
        onEntered: notch.pinned = true
        onDropped: drop => {
            if (drop.urls && drop.urls.length > 0) {
                var s = String(drop.urls[0]);
                notch.droppedFile = decodeURIComponent(s.replace(/^file:\/\//, "").split("/").pop());
                notch.pinned = true;
            }
        }
    }
}
