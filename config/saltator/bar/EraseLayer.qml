// the erased parts of a desktop card: no GPU, so no real holes. The strokes are filled with the wallpaper that
// is behind the card, pixel for pixel. Lives inside DeskWidget, over the card
import QtQuick
import "warp.js" as Warp

Item {
    id: lay

    property var strokes: []        // [{on: erase / bring back, r, p: [x, y, x, y...], b: [w, h]}] in unscaled card pixels
    property var now: null          // the stroke being painted in the editor
    property real ox: 0             // the card's top-left on the screen
    property real oy: 0
    property real k: 1              // the card's scale, undone here so the wallpaper stays 1:1
    property real screenW: 1920
    property real screenH: 1080
    property bool dim: false        // the editor darkens its wallpaper
    property bool stretch: false    // the card's content stretches with its box (bare clock): so do the strokes
    property string wallSrc: ""     // the picture behind the card (lock screen: its blurred background), "" = wall.png
    property string cut: ""         // auto erase: the wallpaper's subject as a mask (Theme.cutReady), drawn under the strokes
    property var hom: null          // turned / tilted card: strokes follow it (warp.js)
    property var box: ({ x0: 0, y0: 0, x1: width * k, y1: height * k })     // what the card covers, screen pixels from ox / oy
    readonly property int m: 4      // outlines stick out a little

    Canvas {
        id: c
        readonly property string src: lay.wallSrc || "file://" + Theme.home + "/.local/state/saltator/wall.png?" + Theme.wallRev
        property string held: ""
        readonly property string cutSrc: lay.cut ? "file://" + lay.cut + "?" + Theme.cutRev : ""
        property string cutHeld: ""
        readonly property real px0: Math.floor(lay.ox + lay.box.x0) - lay.m
        readonly property real py0: Math.floor(lay.oy + lay.box.y0) - lay.m
        x: (px0 - lay.ox) / lay.k
        y: (py0 - lay.oy) / lay.k
        width: Math.ceil(lay.box.x1 - lay.box.x0) + 2 * lay.m + 1
        height: Math.ceil(lay.box.y1 - lay.box.y0) + 2 * lay.m + 1
        scale: 1 / lay.k
        transformOrigin: Item.TopLeft

        function grab() {
            if (held && held !== src) unloadImage(held);
            held = src;
            loadImage(src);
            requestPaint();
        }
        function grabCut() {
            if (cutHeld && cutHeld !== cutSrc) unloadImage(cutHeld);
            cutHeld = cutSrc;
            if (cutSrc) loadImage(cutSrc);
            requestPaint();
        }
        onSrcChanged: if (available) grab()
        onCutSrcChanged: if (available) grabCut()
        onAvailableChanged: if (available) { grab(); grabCut(); }
        onImageLoaded: requestPaint()
        onPx0Changed: requestPaint()
        onPy0Changed: requestPaint()
        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()
        Connections {
            target: lay
            function onStrokesChanged() { c.requestPaint(); }
            function onNowChanged() { c.requestPaint(); }
            function onKChanged() { c.requestPaint(); }
            function onHomChanged() { c.requestPaint(); }
        }

        onPaint: {
            const g = getContext("2d");
            g.reset();
            if (!isImageLoaded(src)) return;
            g.lineCap = "round";
            g.lineJoin = "round";
            g.fillStyle = g.strokeStyle = "#000000";
            const dx = lay.ox - px0, dy = lay.oy - py0;
            // wall.png is always 1920x1080, shown covering the screen
            const f = Math.max(lay.screenW / 1920, lay.screenH / 1080), w = 1920 * f, h = 1080 * f;
            const wx = (lay.screenW - w) / 2 - px0, wy = (lay.screenH - h) / 2 - py0;
            // the subject first: erase strokes add to it, bring back strokes cut into it
            if (cutSrc && isImageLoaded(cutSrc)) g.drawImage(cutSrc, wx, wy, w, h);
            for (const s of lay.now ? lay.strokes.concat([lay.now]) : lay.strokes) {
                const fx = lay.k * (lay.stretch && s.b ? lay.width / s.b[0] : 1);
                const fy = lay.k * (lay.stretch && s.b ? lay.height / s.b[1] : 1);
                const r = s.r * Math.sqrt(fx * fy);
                g.globalCompositeOperation = s.on ? "source-over" : "destination-out";
                if (lay.hom) {
                    const sx = fx / lay.k, sy = fy / lay.k, R = r * Warp.zoom(lay.hom, lay.width, lay.height);
                    g.lineWidth = 2 * R;
                    let was = null;
                    for (let i = 0; i < s.p.length; i += 2) {
                        const x = s.p[i] * sx, y = s.p[i + 1] * sy, q = Warp.map(lay.hom, x, y);
                        const X = dx + q[0] * lay.k, Y = dy + q[1] * lay.k;
                        g.beginPath();
                        g.arc(X, Y, R, 0, 2 * Math.PI);
                        g.fill();
                        if (was) {
                            g.beginPath();
                            g.moveTo(was[0], was[1]);
                            g.lineTo(X, Y);
                            g.stroke();
                        }
                        was = [X, Y];
                    }
                    continue;
                }
                g.beginPath();
                g.arc(dx + s.p[0] * fx, dy + s.p[1] * fy, r, 0, 2 * Math.PI);
                g.fill();
                if (s.p.length < 4) continue;
                g.lineWidth = 2 * r;
                g.beginPath();
                g.moveTo(dx + s.p[0] * fx, dy + s.p[1] * fy);
                for (let i = 2; i < s.p.length; i += 2) g.lineTo(dx + s.p[i] * fx, dy + s.p[i + 1] * fy);
                g.stroke();
            }
            g.globalCompositeOperation = "source-in";
            g.drawImage(src, wx, wy, w, h);
            if (lay.dim) {
                g.globalCompositeOperation = "source-atop";
                g.globalAlpha = 0.35;
                g.fillStyle = String(Theme.c.outer);
                g.fillRect(0, 0, width, height);
            }
        }
    }
}
