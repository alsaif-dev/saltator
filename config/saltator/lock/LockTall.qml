// copy of bar/TallTime.qml without Theme (the lock is its own process). "17:10" that fills whatever box it gets: digits are rounded strokes of one thickness, so a tall box gives
// tall thin numbers instead of fat ones (bare desktop clock)
import QtQuick

Canvas {
    id: tall
    property string time: "00:00"
    property color tint: "#ffffff"
    property color tint2: tint
    property bool faded: false

    onTimeChanged: requestPaint()
    onTintChanged: requestPaint()
    onTint2Changed: requestPaint()
    onFadedChanged: requestPaint()
    onWidthChanged: requestPaint()
    onHeightChanged: requestPaint()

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
    function trace(g, st, ox, oy, r) {
        const p = st.p, n = p.length;
        g.beginPath();
        if (st.closed) {
            // start in the middle of the left side, so every corner gets its arc
            const my = (p[0][1] + p[n - 1][1]) / 2;
            g.moveTo(ox + p[0][0], oy + my);
            for (let i = 0; i < n; i++) {
                const b = i + 1 < n ? p[i + 1] : [p[0][0], my];
                g.arcTo(ox + p[i][0], oy + p[i][1], ox + b[0], oy + b[1], r);
            }
            g.closePath();
        } else {
            g.moveTo(ox + p[0][0], oy + p[0][1]);
            for (let i = 1; i < n - 1; i++) {
                if (p[i][2]) g.lineTo(ox + p[i][0], oy + p[i][1]);
                else g.arcTo(ox + p[i][0], oy + p[i][1], ox + p[i + 1][0], oy + p[i + 1][1], r);
            }
            g.lineTo(ox + p[n - 1][0], oy + p[n - 1][1]);
        }
        g.stroke();
    }

    onPaint: {
        const g = getContext("2d");
        g.clearRect(0, 0, width, height);
        if (width < 20 || height < 12 || time.length < 5) return;
        // 4 digits, a half-digit gap inside each pair and around the colon
        const d = width / 6.3, lw = Math.min(d * 0.27, height * 0.12);
        const h = height - lw - 2, oy = lw / 2 + 1;
        const r = Math.max(0, Math.min(d / 2, h / 8) - 0.01);
        const fade = g.createLinearGradient(0, 0, width, 0);
        for (let i = 0; i <= 4; i++) fade.addColorStop(i / 4, faded ? Qt.tint(tint, Qt.rgba(tint2.r, tint2.g, tint2.b, i / 4)) : tint);
        g.strokeStyle = fade;
        g.fillStyle = fade;
        g.lineWidth = lw;
        g.lineCap = "round";
        g.lineJoin = "round";
        const x0 = (width - 6 * d) / 2, at = [0, 1.5, 3.5, 5];
        [0, 1, 3, 4].forEach((k, i) => { for (const st of shape(time[k], d, h)) trace(g, st, x0 + at[i] * d, oy, r); });
        for (const y of [0.36, 0.64]) {
            g.beginPath();
            g.arc(width / 2, oy + h * y, lw * 0.62, 0, 2 * Math.PI);
            g.fill();
        }
    }
}
