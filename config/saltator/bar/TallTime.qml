// "17:10" that fills whatever box it gets: digits are rounded strokes of one thickness, so a tall box gives
// tall thin numbers instead of fat ones (bare desktop clock)
import QtQuick
import "warp.js" as Warp

Item {
    id: tall
    property string time: "00:00"
    readonly property color tint: Theme.c.fg
    readonly property bool faded: Theme.gradText
    // turned / tilted card (warp.js). The digits are worked out as outlines, moved into place and only then
    // painted, at real screen pixels: painting them flat and bending the picture leaves steps and blur (no GPU)
    property var hom: null
    property real k: 1          // the card's scale
    property real ox: 0         // the card's top-left on the screen
    property real oy: 0
    property point off: Qt.point(0, 0)      // where this item sits inside the card

    onTimeChanged: c.requestPaint()
    onTintChanged: c.requestPaint()
    onFadedChanged: c.requestPaint()
    onHomChanged: c.requestPaint()
    onKChanged: c.requestPaint()
    onOffChanged: c.requestPaint()

    // card pixels -> screen pixels from the card's top-left
    function put(x, y) { const q = Warp.map(hom, x + off.x, y + off.y); return [q[0] * k, q[1] * k]; }
    readonly property var area: {
        const q = [[0, 0], [width, 0], [width, height], [0, height]].map(p => { const m = Warp.map(hom, p[0] + off.x, p[1] + off.y); return [m[0] * k, m[1] * k]; });
        const xs = q.map(p => p[0]), ys = q.map(p => p[1]);
        return [Math.min(...xs), Math.min(...ys), Math.max(...xs), Math.max(...ys)];
    }

    // strokes of one digit in a w x h box: [{p: [[x, y, sharp?]...], closed}]
    function shape(ch, w, h) {
        const r = Math.min(w / 2, h / 8), m = h / 2, c = h * 0.42, s = r + h * 0.05;
        const box = (a, b) => ({ closed: true, p: [[0, a], [w, a], [w, b], [0, b]] });
        const line = (...p) => ({ closed: false, p: p });
        switch (ch) {
        case "0": return [box(0, h)];
        case "1": return [line([w * 0.15, Math.min(w * 0.55, h * 0.2)], [w * 0.65, 0, 1], [w * 0.65, h])];
        case "2": return [line([0, s], [0, 0], [w, 0], [w, h * 0.5], [0, h * 0.68], [0, h, 1], [w, h])];
        case "3": return [line([0, s], [0, 0], [w, 0], [w, m], [w * 0.3, m]), line([w * 0.3, m], [w, m], [w, h], [0, h], [0, h - s])];
        case "4": return [line([w * 0.72, h], [w * 0.72, 0, 1], [0, h * 0.7, 1], [w, h * 0.7])];
        case "5": return [line([w, 0], [0, 0, 1], [0, c + s], [0, c + s]), line([0, c + s], [0, c], [w, c], [w, h], [0, h], [0, h - s])];
        case "6": return [box(c, h), line([0, c + s], [0, 0], [w, 0], [w, s])];
        case "7": return [line([0, 0], [w, 0, 1], [w * 0.3, h])];
        case "8": return [box(0, m), box(m, h)];
        case "9": return [box(0, h - c), line([w, h - c - s], [w, h], [0, h], [0, h - s])];
        }
        return [];
    }
    // the middle line of a stroke as points, corners rounded with radius r
    function flat(st, r) {
        const p = st.p, n = p.length, out = [];
        const add = q => { const l = out[out.length - 1]; if (!l || Math.hypot(q[0] - l[0], q[1] - l[1]) > 0.01) out.push(q); };
        for (let i = 0; i < n; i++) {
            const b = p[i];
            if (!st.closed && (i === 0 || i === n - 1) || b[2]) { add([b[0], b[1]]); continue; }
            const a = p[(i + n - 1) % n], c = p[(i + 1) % n];
            const la = Math.hypot(a[0] - b[0], a[1] - b[1]), lc = Math.hypot(c[0] - b[0], c[1] - b[1]);
            if (la < 0.01 || lc < 0.01) { add([b[0], b[1]]); continue; }
            const u = [(a[0] - b[0]) / la, (a[1] - b[1]) / la], v = [(c[0] - b[0]) / lc, (c[1] - b[1]) / lc];
            const half = Math.acos(Math.max(-1, Math.min(1, u[0] * v[0] + u[1] * v[1]))) / 2;
            if (half > 1.565 || half < 0.01) { add([b[0], b[1]]); continue; }
            const t = r / Math.tan(half), m = r / Math.sin(half), bl = Math.hypot(u[0] + v[0], u[1] + v[1]);
            const cx = b[0] + (u[0] + v[0]) / bl * m, cy = b[1] + (u[1] + v[1]) / bl * m;
            const a0 = Math.atan2(b[1] + u[1] * t - cy, b[0] + u[0] * t - cx);
            let da = Math.atan2(b[1] + v[1] * t - cy, b[0] + v[0] * t - cx) - a0;
            while (da > Math.PI) da -= 2 * Math.PI;
            while (da < -Math.PI) da += 2 * Math.PI;
            const N = 24;
            for (let j = 0; j <= N; j++) add([cx + r * Math.cos(a0 + da * j / N), cy + r * Math.sin(a0 + da * j / N)]);
        }
        if (st.closed && Math.hypot(out[0][0] - out[out.length - 1][0], out[0][1] - out[out.length - 1][1]) < 0.01) out.pop();
        return out;
    }
    // walks along points and returns the line hw to the left of them; round on the outside of corners
    function beside(p, hw, closed) {
        const n = p.length, out = [], dir = (a, b) => { const l = Math.hypot(b[0] - a[0], b[1] - a[1]); return [(b[0] - a[0]) / l, (b[1] - a[1]) / l]; };
        for (let i = 0; i < n; i++) {
            const q = p[i], first = !closed && i === 0, last = !closed && i === n - 1;
            const e = last ? null : dir(q, p[(i + 1) % n]), d = first ? e : dir(p[(i + n - 1) % n], q), f = last ? d : e;
            const turn = d[0] * f[1] - d[1] * f[0], dot = d[0] * f[0] + d[1] * f[1];
            if (turn < 0 && dot < 0.9) {            // inside of a corner: through the middle, the overlap stays filled
                out.push([q[0] + d[1] * hw, q[1] - d[0] * hw], [q[0], q[1]], [q[0] + f[1] * hw, q[1] - f[0] * hw]);
                continue;
            }
            if (turn < 0.2 && dot > 0) {            // straight on or a gentle bend: one point
                const s = hw / Math.max(0.2, (1 + dot) / 2) / 2;
                out.push([q[0] + (d[1] + f[1]) * s, q[1] - (d[0] + f[0]) * s]);
                continue;
            }
            const a0 = Math.atan2(-d[0], d[1]), da = Math.atan2(turn, dot), N = Math.max(2, Math.ceil(da / 0.12));
            for (let j = 0; j <= N; j++) out.push([q[0] + hw * Math.cos(a0 + da * j / N), q[1] + hw * Math.sin(a0 + da * j / N)]);
        }
        return out;
    }
    function cap(q, from, hw) {     // half a circle around the end of a stroke
        const out = [], a = Math.atan2(from[1] - q[1], from[0] - q[0]);
        for (let j = 1; j < 24; j++) out.push([q[0] + hw * Math.cos(a + Math.PI * j / 24), q[1] + hw * Math.sin(a + Math.PI * j / 24)]);
        return out;
    }
    // closed outlines of one stroke, all turning the same way (holes the other way), so overlaps stay filled
    function outlines(st, r, hw) {
        const p = flat(st, r), l = beside(p, hw, st.closed), rev = beside(p.slice().reverse(), hw, st.closed);
        const area = q => { let s = 0; for (let i = 0; i < q.length; i++) { const a = q[i], b = q[(i + 1) % q.length]; s += a[0] * b[1] - b[0] * a[1]; } return s; };
        const way = (q, plus) => area(q) > 0 === plus ? q : q.reverse();
        if (st.closed) return Math.abs(area(l)) > Math.abs(area(rev)) ? [way(l, true), way(rev, false)] : [way(rev, true), way(l, false)];
        return [way(l.concat(cap(p[p.length - 1], l[l.length - 1], hw), rev, cap(p[0], rev[rev.length - 1], hw)), true)];
    }

    Canvas {
        id: c
        readonly property int m: 2
        readonly property real px0: Math.floor(tall.ox + tall.area[0]) - m
        readonly property real py0: Math.floor(tall.oy + tall.area[1]) - m
        x: (px0 - tall.ox) / tall.k - tall.off.x
        y: (py0 - tall.oy) / tall.k - tall.off.y
        width: Math.ceil(tall.area[2] - tall.area[0]) + 2 * m + 1
        height: Math.ceil(tall.area[3] - tall.area[1]) + 2 * m + 1
        scale: 1 / tall.k
        transformOrigin: Item.TopLeft
        onPx0Changed: requestPaint()
        onPy0Changed: requestPaint()
        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()

        onPaint: {
            const g = getContext("2d"), W = tall.width, H = tall.height, time = tall.time;
            g.reset();
            if (W < 20 || H < 12 || time.length < 5) return;
            // 4 digits, a half-digit gap inside each pair and around the colon
            const d = W / 6.3, lw = Math.min(d * 0.27, H * 0.12);
            const h = H - lw - 2, oy = lw / 2 + 1;
            const r = Math.max(0, Math.min(d / 2, h / 8) - 0.01);
            const dx = tall.ox - px0, dy = tall.oy - py0;
            const at = (x, y) => { const q = tall.put(x, y); return [q[0] + dx, q[1] + dy]; };
            // the fade goes left to right on the card: across its leaning up-down lines, squeezed at the far end
            const A = at(0, H / 2), B = at(W, H / 2), T = at(W / 2, 0), U = at(W / 2, H);
            const vl = Math.max(0.01, Math.hypot(U[0] - T[0], U[1] - T[1])), nx = (U[1] - T[1]) / vl, ny = -(U[0] - T[0]) / vl;
            const run = q => (q[0] - A[0]) * nx + (q[1] - A[1]) * ny, len = run(B) || 1;
            const fade = g.createLinearGradient(A[0], A[1], A[0] + nx * len, A[1] + ny * len);
            for (let i = 0; i <= 4; i++)
                fade.addColorStop(Math.max(0, Math.min(1, run(at(W * i / 4, H / 2)) / len)), tall.faded ? Theme.shade(tall.tint, i / 4) : String(tall.tint));
            g.fillStyle = fade;
            g.beginPath();
            const draw = (q, x, y) => {
                q.forEach((p, i) => { const s = at(x + p[0], y + p[1]); if (i) g.lineTo(s[0], s[1]); else g.moveTo(s[0], s[1]); });
                g.closePath();
            };
            const x0 = (W - 6 * d) / 2, gaps = [0, 1.5, 3.5, 5];
            [0, 1, 3, 4].forEach((n, i) => {
                for (const st of tall.shape(time[n], d, h)) for (const q of tall.outlines(st, r, lw / 2)) draw(q, x0 + gaps[i] * d, oy);
            });
            for (const y of [0.36, 0.64]) {
                const q = [];
                for (let j = 0; j < 48; j++) q.push([lw * 0.62 * Math.cos(j * Math.PI / 24), lw * 0.62 * Math.sin(j * Math.PI / 24)]);
                draw(q, W / 2, oy + h * y);
            }
            g.fill();
        }
    }
}
