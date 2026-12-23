// turned / tilted desktop cards: inst.rot (degrees, about the box's center) and inst.warp (how far each corner is
// pulled, [[x, y] x 4] from the top left clockwise, in shares of the box's size, before turning)
.pragma library

function active(inst) { return !!(inst && (inst.rot || inst.warp)); }

// where the four corners of a w x h box end up
function quad(w, h, inst) {
    const a = (inst?.rot || 0) * Math.PI / 180, s = Math.sin(a), c = Math.cos(a), d = inst?.warp;
    return [[0, 0], [w, 0], [w, h], [0, h]].map((p, i) => {
        const x = p[0] + (d ? d[i][0] * w : 0) - w / 2, y = p[1] + (d ? d[i][1] * h : 0) - h / 2;
        return [w / 2 + x * c - y * s, h / 2 + x * s + y * c];
    });
}

// the perspective map box -> quad: [a b c, d e f, g h] (Heckbert's square to quad)
function hom(w, h, inst) {
    w = Math.max(1, w); h = Math.max(1, h);
    const [p, q, r, t] = quad(w, h, inst);
    const sx = p[0] - q[0] + r[0] - t[0], sy = p[1] - q[1] + r[1] - t[1];
    const ax = q[0] - r[0], ay = q[1] - r[1], bx = t[0] - r[0], by = t[1] - r[1];
    const det = ax * by - bx * ay || 1e-6;
    const g = (sx * by - bx * sy) / det, k = (ax * sy - sx * ay) / det;
    return [(q[0] - p[0] + g * q[0]) / w, (t[0] - p[0] + k * t[0]) / h, p[0],
            (q[1] - p[1] + g * q[1]) / w, (t[1] - p[1] + k * t[1]) / h, p[1], g / w, k / h];
}

function map(m, x, y) {
    if (!m) return [x, y];
    const z = m[6] * x + m[7] * y + 1;
    return [(m[0] * x + m[1] * y + m[2]) / z, (m[3] * x + m[4] * y + m[5]) / z];
}

// how much bigger the whole card got (one size for the eraser everywhere on it: what the brush circle shows)
function zoom(m, w, h) {
    if (!m) return 1;
    const q = [[0, 0], [w, 0], [w, h], [0, h]].map(p => map(m, p[0], p[1]));
    let a = 0;
    for (let i = 0; i < 4; i++) { const n = q[(i + 1) % 4]; a += q[i][0] * n[1] - n[0] * q[i][1]; }
    return Math.sqrt(Math.abs(a) / 2 / Math.max(1, w * h));
}

// the box around the quad, k = the card's scale
function bounds(w, h, inst, k) {
    if (!active(inst)) return { x0: 0, y0: 0, x1: w * k, y1: h * k };
    const q = quad(w, h, inst), xs = q.map(p => p[0] * k), ys = q.map(p => p[1] * k);
    return { x0: Math.min(...xs), y0: Math.min(...ys), x1: Math.max(...xs), y1: Math.max(...ys) };
}

// a corner pulled past the others would fold the card over
function valid(w, h, warp) {
    const q = quad(w, h, { warp: warp });
    for (let i = 0; i < 4; i++) {
        const a = q[i], b = q[(i + 1) % 4], c = q[(i + 2) % 4];
        if ((b[0] - a[0]) * (c[1] - b[1]) - (b[1] - a[1]) * (c[0] - b[0]) < w * h * 0.04) return false;
    }
    return true;
}

// -180 .. 180
function deg(v) { const d = Math.round(v * 10) / 10 % 360; return Math.round((d > 180 ? d - 360 : d <= -180 ? d + 360 : d) * 10) / 10; }
