import QtQuick

// Monochrome media icons drawn with Canvas: play, pause, next, prev.
Canvas {
    id: g
    property string kind: "play"
    property color col: "white"
    onKindChanged: requestPaint()
    onColChanged: requestPaint()
    onWidthChanged: requestPaint()
    onHeightChanged: requestPaint()
    onPaint: {
        var c = getContext("2d"), W = width, H = height;
        c.reset();
        c.fillStyle = col; c.strokeStyle = col;
        c.lineJoin = "round"; c.lineWidth = Math.max(1, W * 0.08);
        function tri(x0, x1) {                 // triangle pointing right, base at x0, tip at x1
            c.beginPath();
            c.moveTo(x0, H * 0.14); c.lineTo(x1, H * 0.5); c.lineTo(x0, H * 0.86);
            c.closePath(); c.fill(); c.stroke();
        }
        function bar(x, w) {
            var r = w / 2, y0 = H * 0.14, y1 = H * 0.86;
            c.beginPath();
            c.moveTo(x + r, y0); c.arcTo(x + w, y0, x + w, y0 + r, r); c.lineTo(x + w, y1 - r);
            c.arcTo(x + w, y1, x + r, y1, r); c.arcTo(x, y1, x, y1 - r, r); c.lineTo(x, y0 + r);
            c.arcTo(x, y0, x + r, y0, r); c.closePath(); c.fill();
        }
        if (kind === "play") tri(W * 0.2, W * 0.88);
        else if (kind === "pause") { bar(W * 0.2, W * 0.22); bar(W * 0.58, W * 0.22); }
        else {
            if (kind === "prev") { c.translate(W, 0); c.scale(-1, 1); }
            tri(W * 0.06, W * 0.5); tri(W * 0.5, W * 0.94);
        }
    }
}
