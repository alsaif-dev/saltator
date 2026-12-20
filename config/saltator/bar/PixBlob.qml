// scalloped blob / ring drawn on a coarse pixel grid (software rendering has no shaders, and the steps suit the
// pixel font): the blob clock
import QtQuick

Canvas {
    id: blob

    property int px: 3              // size of one drawn "pixel"
    property int lobes: 12
    property real depth: 0.07       // how deep the scallops go, share of the radius
    property color fill: "transparent"
    property real ring: 0           // ring thickness in px, 0 = no ring
    property real value: 0          // 0..1 of the ring lit, clockwise from the top
    property color track: Theme.c.bg_alt
    property color lit: Theme.c.fg
    // clock hands etc: [{x0, y0, x1, y1, w, color}], everything in shares of the radius from the center
    property var segs: []

    // only repaint when the lit part really moves by a step
    readonly property int steps: Math.round(Math.max(0, Math.min(1, value)) * 120)

    onStepsChanged: requestPaint()
    onFillChanged: requestPaint()
    onTrackChanged: requestPaint()
    onLitChanged: requestPaint()
    onSegsChanged: requestPaint()
    onRingChanged: requestPaint()
    onWidthChanged: requestPaint()
    onHeightChanged: requestPaint()

    onPaint: {
        const g = getContext("2d");
        g.clearRect(0, 0, width, height);
        const n = Math.floor(Math.min(width, height) / px);
        if (n < 3) return;
        const R = n * px / 2, v = steps / 120;
        // lit cells fade theme color -> white along the ring, like the meters
        const shades = [];
        for (let i = 0; i < 12; i++) shades.push(Theme.barGrad ? Theme.shade(lit, i / 11) : String(lit));
        const base = String(fill), off = String(track), solid = fill.a > 0;
        for (let cy = 0; cy < n; cy++) {
            for (let cx = 0; cx < n; cx++) {
                const x = (cx + 0.5) * px - R, y = (cy + 0.5) * px - R;
                const r = Math.hypot(x, y);
                let a = Math.atan2(x, -y);
                if (a < 0) a += 2 * Math.PI;
                // round bumps with the dips on the axes, so no lone pixel sticks out at the top
                const edge = R * (1 - 2 * depth + 2 * depth * Math.abs(Math.sin(lobes * a / 2)));
                if (r > edge) continue;
                let col = solid ? base : "";
                if (ring > 0 && r > edge - ring) {
                    const t = a / (2 * Math.PI);
                    col = t < v ? shades[Math.min(11, Math.floor(t * 12))] : off;
                }
                for (const s of segs) {
                    const dx = s.x1 - s.x0, dy = s.y1 - s.y0, len = dx * dx + dy * dy;
                    const ux = x / R - s.x0, uy = y / R - s.y0;
                    const k = len ? Math.max(0, Math.min(1, (ux * dx + uy * dy) / len)) : 0;
                    if (Math.hypot(ux - k * dx, uy - k * dy) <= s.w) col = String(s.color);
                }
                if (!col) continue;
                g.fillStyle = col;
                g.fillRect(cx * px, cy * px, px, px);
            }
        }
    }
}
