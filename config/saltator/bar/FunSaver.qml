// screensaver (settings > Fun): after fun_saver_after idle minutes (Idle.qml sets Theme.saverOn) every screen shows
// pipes, a starfield or falling characters in the theme colors. Any input ends it; the lock still comes on time.
import QtQuick
import Quickshell
import Quickshell.Wayland

Scope {
    id: saver
    required property var modelData

    LazyLoader {
        active: Theme.saverOn && (!!Theme.saverOverride || (Theme.settings.fun_saver !== "off" && !!Theme.settings.fun_saver))

        PanelWindow {
            id: win
            screen: saver.modelData
            anchors { top: true; bottom: true; left: true; right: true }
            exclusionMode: ExclusionMode.Ignore
            color: Theme.c.outer
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "saltator-saver"
            WlrLayershell.keyboardFocus: saver.modelData === Quickshell.screens[0] ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

            readonly property string kind: Theme.saverOverride || Theme.settings.fun_saver
            property bool armed: false
            Timer { running: true; interval: 1500; onTriggered: win.armed = true }
            Timer { running: true; interval: 60000; onTriggered: Theme.achieve("saver") }
            function end() { if (armed) Theme.saverOn = false; }

            Item {
                anchors.fill: parent
                focus: true
                Keys.onPressed: e => { win.armed = true; win.end(); e.accepted = true; }
                MouseArea {
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.BlankCursor
                    onPositionChanged: win.end()
                    onClicked: win.end()
                }
            }

            Canvas {
                id: cv
                anchors.fill: parent
                property int frame: 0
                // pipes
                property var pipes: []
                // stars: [x, y, z] around the center
                property var stars: []
                // matrix: one drop row per column
                property var drops: []
                readonly property string glyphs: "01アイウエオカキクケコサシスセソタチツテトナニヌネノ<>{}[]#$%&*+=saltator"
                // the canvas has no size yet when it's created
                onWidthChanged: if (width > 0) reset()
                function reset() {
                    frame = 0;
                    pipes = [0, 1, 2].map(i => ({ x: Math.floor(Math.random() * width / 24) * 24, y: Math.floor(Math.random() * height / 24) * 24,
                                                  d: Math.floor(Math.random() * 4), c: [Theme.c.fg, Theme.c.bright, Theme.c.mid][i] }));
                    stars = Array.from({ length: 320 }, () => [(Math.random() - 0.5) * width * 2, (Math.random() - 0.5) * height * 2, Math.random() * width]);
                    drops = Array.from({ length: Math.ceil(width / 16) }, () => -Math.floor(Math.random() * 60));
                    wipe = true;
                }
                property bool wipe: true
                Timer {
                    interval: win.kind === "pipes" ? 30 : 50
                    repeat: true
                    running: true
                    onTriggered: { cv.frame++; cv.requestPaint(); }
                }
                onPaint: {
                    const ctx = getContext("2d");
                    const k = win.kind;
                    if (wipe) { ctx.fillStyle = Theme.c.outer; ctx.fillRect(0, 0, width, height); wipe = false; }
                    if (k === "pipes") {
                        // three pipes on a 24px grid, turning now and then; start over after a while
                        if (frame > 1400) { reset(); return; }
                        const dirs = [[1, 0], [0, 1], [-1, 0], [0, -1]];
                        for (const p of pipes) {
                            if (Math.random() < 0.18) {
                                p.d = (p.d + (Math.random() < 0.5 ? 1 : 3)) % 4;
                                ctx.fillStyle = Theme.c.bright;
                                ctx.fillRect(p.x - 7, p.y - 7, 14, 14);   // a joint at the turn
                            }
                            const [dx, dy] = dirs[p.d];
                            ctx.fillStyle = p.c;
                            ctx.fillRect(Math.min(p.x, p.x + dx * 24) - 4, Math.min(p.y, p.y + dy * 24) - 4, Math.abs(dx) * 24 + 8, Math.abs(dy) * 24 + 8);
                            p.x += dx * 24; p.y += dy * 24;
                            if (p.x < 0 || p.y < 0 || p.x > width || p.y > height) {
                                p.x = Math.floor(Math.random() * width / 24) * 24;
                                p.y = Math.floor(Math.random() * height / 24) * 24;
                            }
                        }
                    } else if (k === "stars") {
                        ctx.fillStyle = Theme.c.outer;
                        ctx.fillRect(0, 0, width, height);
                        const cx = width / 2, cy = height / 2;
                        for (const s of stars) {
                            s[2] -= 24;
                            if (s[2] < 1) { s[0] = (Math.random() - 0.5) * width * 2; s[1] = (Math.random() - 0.5) * height * 2; s[2] = width; }
                            const f = 260 / s[2];
                            const x = cx + s[0] * f, y = cy + s[1] * f;
                            const size = Math.max(1, 3 - s[2] / width * 3);
                            ctx.fillStyle = s[2] < width * 0.3 ? Theme.c.bright : s[2] < width * 0.6 ? Theme.c.fg : Theme.c.mid;
                            ctx.fillRect(x, y, size, size);
                        }
                    } else {
                        // matrix: fade the frame a little, then a new character under every drop
                        ctx.fillStyle = Qt.rgba(Qt.color(Theme.c.outer).r, Qt.color(Theme.c.outer).g, Qt.color(Theme.c.outer).b, 0.14);
                        ctx.fillRect(0, 0, width, height);
                        ctx.font = "16px '" + Theme.font + "'";
                        for (let i = 0; i < drops.length; i++) {
                            const y = drops[i] * 18;
                            if (drops[i] >= 0) {
                                ctx.fillStyle = Theme.c.bright;
                                ctx.fillText(glyphs.charAt(Math.floor(Math.random() * glyphs.length)), i * 16, y);
                                ctx.fillStyle = Theme.c.fg;
                                ctx.fillText(glyphs.charAt(Math.floor(Math.random() * glyphs.length)), i * 16, y - 18);
                            }
                            drops[i]++;
                            if (y > height && Math.random() > 0.96) drops[i] = -Math.floor(Math.random() * 20);
                        }
                    }
                }
            }
        }
    }
}
