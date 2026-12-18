// settings > Fun, one per screen: "Activate Linux" watermark (overlay), bouncing logo + snow (desktop layer, behind
// windows), cursor trail; the rest lives in FunPrank / FunWeather / FunSaver.qml.
// Every window here lets clicks through. Nothing is built while its switch is off.
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

Scope {
    id: fun
    required property var modelData
    property bool paused: false     // game mode: no animations eating frames

    // ---- Activate Linux
    LazyLoader {
        active: Theme.settings.fun_activate === true

        PanelWindow {
            id: markWin
            screen: fun.modelData
            anchors.bottom: true
            anchors.right: true
            // sits above the bar like the real one sits above the taskbar
            margins.bottom: 46
            margins.right: 56
            implicitWidth: Math.ceil(mark.implicitWidth) + 4
            implicitHeight: Math.ceil(mark.implicitHeight) + 4
            color: "transparent"
            exclusiveZone: 0
            mask: Region {}
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "saltator-watermark"
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

            readonly property string what: {
                const n = Theme.settings.fun_activate_name;
                return n === "saltator" ? "saltator" : n === "distro" ? (Theme.distro || "Linux") : "Linux";
            }
            Column {
                id: mark
                spacing: 2
                opacity: 0.5
                Text {
                    text: Theme.ru ? "Активация " + markWin.what : "Activate " + markWin.what
                    font.family: "Noto Sans"; font.pixelSize: 24; font.weight: Font.Light
                    color: "#ffffff"
                }
                Text {
                    text: Theme.ru ? "Чтобы активировать " + markWin.what + ", перейдите в раздел «Параметры»."
                                   : "Go to Settings to activate " + markWin.what + "."
                    font.family: "Noto Sans"; font.pixelSize: 15
                    color: "#ffffff"
                }
            }
        }
    }

    // ---- bouncing logo + snow + cursor trail: one click-through layer over the wallpaper
    LazyLoader {
        active: Theme.settings.fun_dvd === true || Theme.settings.fun_snow === true || Theme.settings.fun_trail === true

        PanelWindow {
            id: deskFun
            screen: fun.modelData
            anchors { top: true; bottom: true; left: true; right: true }
            exclusionMode: ExclusionMode.Ignore
            color: "transparent"
            mask: Region {}
            WlrLayershell.layer: WlrLayer.Bottom
            WlrLayershell.namespace: "saltator-fun"
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

            property int tick: 0
            Timer {
                interval: 40
                repeat: true
                running: !fun.paused
                onTriggered: deskFun.tick++
            }

            // snow: pixel flakes, each with its own speed and sway; past the bottom they start again on top
            Repeater {
                model: Theme.settings.fun_snow === true ? 90 : 0
                Text {
                    id: flake
                    required property int index
                    readonly property real depth: Math.random()       // 0 far .. 1 near
                    property real fx: Math.random() * deskFun.width
                    property real fy: Math.random() * deskFun.height
                    property real phase: Math.random() * 6.28
                    x: Math.round(fx + Math.sin(phase) * 14 * depth)
                    y: Math.round(fy)
                    text: depth > 0.75 ? "*" : depth > 0.35 ? "•" : "·"
                    font.family: Theme.font
                    font.pixelSize: depth > 0.75 ? 16 : 13
                    color: depth > 0.6 ? Theme.c.bright : Theme.c.fg
                    opacity: 0.35 + depth * 0.55
                    Connections {
                        target: deskFun
                        function onTickChanged() {
                            flake.fy += 0.6 + flake.depth * 2.2;
                            flake.phase += 0.03 + flake.depth * 0.03;
                            if (flake.fy > deskFun.height) { flake.fy = -20; flake.fx = Math.random() * deskFun.width; }
                        }
                    }
                }
            }

            // ---- cursor trail: little sparks where the cursor went over the desktop, fading out
            property var trail: []
            readonly property bool here: Theme.pointer.out === fun.modelData.name
            Connections {
                target: Theme
                enabled: Theme.settings.fun_trail === true
                function onPointerChanged() {
                    if (!deskFun.here) return;
                    const last = deskFun.trail[0];
                    if (last && Math.hypot(last.x - Theme.pointer.x, last.y - Theme.pointer.y) < 10) return;
                    deskFun.trail = [{ x: Theme.pointer.x, y: Theme.pointer.y, t: Date.now(), c: Math.floor(Math.random() * 3) }]
                        .concat(deskFun.trail).slice(0, 18);
                }
            }
            Repeater {
                model: Theme.settings.fun_trail === true ? 18 : 0
                Text {
                    required property int index
                    readonly property var p: deskFun.trail[index] ?? null
                    // age from the shared tick so it fades even while the cursor rests
                    readonly property real age: p ? (deskFun.tick, (Date.now() - p.t) / 600) : 1
                    visible: !!p && age < 1
                    x: p ? p.x + 6 : 0
                    y: p ? p.y + 4 + age * 10 : 0
                    text: ["*", "+", "·"][p ? p.c : 0]
                    font.family: Theme.font; font.pixelSize: 13
                    color: [Theme.c.bright, Theme.c.fg, Theme.c.mid][p ? p.c : 0]
                    opacity: (1 - age) * (1 - index / 22)
                }
            }

            // bouncing logo: changes color on every wall; both walls at once = a corner
            Item {
                id: dvd
                visible: Theme.settings.fun_dvd === true
                width: logo.width
                height: logo.height + corners.height + 2
                property real px: deskFun.width * 0.3
                property real py: deskFun.height * 0.25
                property real vx: 2.4
                property real vy: 1.8
                property int hue: 0
                property int hits: 0
                readonly property var colors: [Theme.c.fg, Theme.c.bright, Theme.c.mid, "#ffffff", Theme.c.dim]
                x: Math.round(px)
                y: Math.round(py)
                Connections {
                    target: deskFun
                    enabled: dvd.visible
                    function onTickChanged() {
                        let wall = 0;
                        dvd.px += dvd.vx;
                        dvd.py += dvd.vy;
                        const maxX = deskFun.width - dvd.width, maxY = deskFun.height - dvd.height;
                        if (dvd.px <= 0 || dvd.px >= maxX) { dvd.vx = -dvd.vx; dvd.px = Math.max(0, Math.min(maxX, dvd.px)); wall++; }
                        if (dvd.py <= 0 || dvd.py >= maxY) { dvd.vy = -dvd.vy; dvd.py = Math.max(0, Math.min(maxY, dvd.py)); wall++; }
                        if (wall) dvd.hue = (dvd.hue + 1) % dvd.colors.length;
                        if (wall === 2) { dvd.hits++; Theme.achieve("corner"); if (dvd.hits >= 10) Theme.achieve("corner10"); }
                    }
                }
                Rectangle {
                    id: logo
                    width: logoText.implicitWidth + 28
                    height: logoText.implicitHeight + 14
                    color: dvd.colors[dvd.hue]
                    Text {
                        id: logoText
                        anchors.centerIn: parent
                        text: "saltator"
                        font.family: Theme.font; font.pixelSize: 26; font.bold: true; font.letterSpacing: 2
                        color: Theme.c.bg
                    }
                }
                Text {
                    id: corners
                    anchors.top: logo.bottom
                    anchors.topMargin: 2
                    anchors.horizontalCenter: logo.horizontalCenter
                    text: dvd.hits ? Theme.tr("corners") + ": " + dvd.hits : ""
                    font.family: Theme.font; font.pixelSize: 13
                    color: dvd.colors[dvd.hue]
                }
            }
        }
    }

    // ---- pranks (kernel panic, blue screen, fake update), rain / seasons, screensaver
    FunPrank { modelData: fun.modelData }
    FunWeather { modelData: fun.modelData; paused: fun.paused }
    FunSaver { modelData: fun.modelData }
}
