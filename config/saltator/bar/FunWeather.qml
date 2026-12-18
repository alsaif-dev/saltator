// rain + seasons on the desktop (settings > Fun), behind windows, click-through:
//   rain (fun_rain on, or "weather" when wttr.in says so): slanted drops, splashes, puddles that grow while it rains,
//   lightning flashes when it thunders; weather snow falls like the desktop snow.
//   seasons (fun_season): winter snow, spring petals, summer-night fireflies, autumn leaves, bats on Halloween,
//   fireworks around midnight at New Year.
import QtQuick
import Quickshell
import Quickshell.Wayland

Scope {
    id: wx
    required property var modelData
    property bool paused: false

    // what falls / floats: "snow" | "petal" | "leaf" | "firefly" | "bat" | ""
    readonly property string drift: {
        if (Theme.weatherSnow && Theme.settings.fun_snow !== true) return "snow";
        if (Theme.settings.fun_season !== true) return "";
        const s = Theme.season;
        if (s === "winter") return Theme.settings.fun_snow === true ? "" : "snow";
        return ({ spring: "petal", summer: "firefly", autumn: "leaf", halloween: "bat" })[s] ?? "";
    }
    readonly property bool fireworks: Theme.settings.fun_season === true && Theme.season === "newyear"

    LazyLoader {
        active: Theme.raining || wx.drift !== "" || wx.fireworks

        PanelWindow {
            id: win
            screen: wx.modelData
            anchors { top: true; bottom: true; left: true; right: true }
            exclusionMode: ExclusionMode.Ignore
            color: "transparent"
            mask: Region {}
            WlrLayershell.layer: WlrLayer.Bottom
            WlrLayershell.namespace: "saltator-weather"
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

            property int tick: 0
            Timer { interval: 40; repeat: true; running: !wx.paused; onTriggered: win.tick++ }
            // the ground: top of the bar when it's at the bottom, else the screen edge
            readonly property real ground: {
                const b = Theme.barRects[wx.modelData.name];
                return b && Theme.barPos === "bottom" ? b.y : height;
            }

            // ---- rain
            Repeater {
                model: Theme.raining ? 150 : 0
                Item {
                    id: drop
                    required property int index
                    readonly property real depth: Math.random()
                    property real fx: Math.random() * win.width
                    property real fy: Math.random() * win.height
                    // nearer drops land lower: fake depth on a flat screen
                    property real land: win.ground - (1 - depth) * win.height * 0.35
                    property int splash: 0
                    Rectangle {
                        visible: drop.splash === 0
                        x: Math.round(drop.fx); y: Math.round(drop.fy)
                        width: 1 + Math.round(drop.depth); height: 8 + drop.depth * 10
                        rotation: 12
                        color: Theme.c.bright
                        opacity: 0.25 + drop.depth * 0.45
                    }
                    // splash: two little arcs out to the sides
                    Repeater {
                        model: drop.splash > 0 ? 2 : 0
                        Rectangle {
                            required property int index
                            x: Math.round(drop.fx + (index ? 1 : -1) * (7 - drop.splash) * 1.6)
                            y: Math.round(drop.land - (drop.splash > 3 ? 4 : 2))
                            width: 2; height: 2
                            color: Theme.c.bright
                            opacity: drop.splash / 7
                        }
                    }
                    Connections {
                        target: win
                        function onTickChanged() {
                            if (drop.splash > 0) {
                                if (--drop.splash === 0) {
                                    drop.fy = -20 - Math.random() * 200;
                                    drop.fx = Math.random() * (win.width + 200) - 100;
                                    drop.land = win.ground - (1 - drop.depth) * win.height * 0.35;
                                }
                                return;
                            }
                            drop.fy += 14 + drop.depth * 10;
                            drop.fx -= 3;
                            if (drop.fy >= drop.land) { drop.fy = drop.land; drop.splash = 7; }
                        }
                    }
                }
            }
            // puddles grow while it rains and dry up after
            Repeater {
                model: 5
                Rectangle {
                    required property int index
                    property real size: 0
                    readonly property real cx: win.width * (0.12 + index * 0.19 + (index % 2) * 0.05)
                    visible: size > 2
                    x: cx - size / 2
                    y: win.ground - 6 - (index % 3) * 26
                    width: size; height: Math.max(2, size / 9)
                    radius: height / 2
                    color: Theme.c.bright
                    opacity: 0.18
                    Timer {
                        interval: 500; repeat: true; running: true
                        onTriggered: parent.size = Theme.raining ? Math.min(90 + parent.index * 25, parent.size + 1.5) : Math.max(0, parent.size - 0.6)
                    }
                }
            }
            // lightning: a flash (twice) and a bolt
            Rectangle {
                id: flash
                anchors.fill: parent
                color: "#ffffff"
                opacity: 0
                SequentialAnimation {
                    id: flashAnim
                    NumberAnimation { target: flash; property: "opacity"; to: 0.55; duration: 50 }
                    NumberAnimation { target: flash; property: "opacity"; to: 0.05; duration: 90 }
                    NumberAnimation { target: flash; property: "opacity"; to: 0.4; duration: 50 }
                    NumberAnimation { target: flash; property: "opacity"; to: 0; duration: 500 }
                }
            }
            Canvas {
                id: bolt
                anchors.fill: parent
                opacity: flash.opacity * 1.8
                property var path: []
                onPaint: {
                    const ctx = getContext("2d");
                    ctx.clearRect(0, 0, width, height);
                    if (!path.length) return;
                    ctx.strokeStyle = "#ffffff";
                    ctx.lineWidth = 3;
                    ctx.beginPath();
                    ctx.moveTo(path[0][0], path[0][1]);
                    for (const p of path) ctx.lineTo(p[0], p[1]);
                    ctx.stroke();
                }
            }
            Timer {
                running: Theme.thunder && !wx.paused
                interval: 20000
                repeat: true
                onTriggered: {
                    interval = 12000 + Math.random() * 40000;
                    let x = win.width * (0.15 + Math.random() * 0.7), y = 0;
                    const p = [[x, y]];
                    while (y < win.ground * 0.75) { y += 30 + Math.random() * 50; x += (Math.random() - 0.5) * 90; p.push([x, y]); }
                    bolt.path = p;
                    bolt.requestPaint();
                    flashAnim.restart();
                    Theme.achieve("lightning");
                }
            }

            // ---- seasons + weather snow: one kind of thing drifting at a time
            Repeater {
                model: wx.drift === "" ? 0 : wx.drift === "bat" ? 6 : wx.drift === "firefly" ? 26 : wx.drift === "snow" ? 90 : 34
                Item {
                    id: bit
                    required property int index
                    readonly property string kind: wx.drift
                    readonly property real depth: Math.random()
                    property real fx: Math.random() * win.width
                    property real fy: Math.random() * win.height
                    property real phase: Math.random() * 6.28
                    property real spin: Math.random() * 360
                    readonly property var leafColors: ["#d08a3c", "#b8552b", "#e0b04a", "#9c3f22"]
                    readonly property string tone: kind === "leaf" ? leafColors[index % 4] : kind === "petal" ? (index % 3 ? "#f4c2d0" : "#ffffff") : Theme.c.bright
                    x: Math.round(fx + (kind === "bat" ? 0 : Math.sin(phase) * (kind === "leaf" ? 40 : 16) * (0.4 + depth)))
                    y: Math.round(fy + (kind === "bat" ? Math.sin(phase * 2) * 30 : 0))

                    Rectangle {
                        visible: bit.kind === "snow"
                        width: bit.depth > 0.7 ? 3 : 2; height: width
                        color: Theme.c.bright
                        opacity: 0.4 + bit.depth * 0.5
                    }
                    Rectangle {
                        visible: bit.kind === "leaf" || bit.kind === "petal"
                        width: bit.kind === "leaf" ? 7 : 5; height: bit.kind === "leaf" ? 4 : 3
                        rotation: bit.spin
                        color: bit.tone
                        opacity: 0.6 + bit.depth * 0.35
                    }
                    Rectangle {
                        visible: bit.kind === "firefly"
                        width: 3; height: 3; radius: 1.5
                        color: "#f6f2a0"
                        opacity: 0.2 + 0.8 * Math.abs(Math.sin(bit.phase * 1.7))
                        Rectangle { anchors.centerIn: parent; width: 9; height: 9; radius: 4.5; color: "#f6f2a0"; opacity: 0.18 }
                    }
                    Text {
                        visible: bit.kind === "bat"
                        text: Math.sin(bit.phase * 6) > 0 ? "^v^" : "-v-"
                        font.family: Theme.font; font.pixelSize: 16 + Math.round(bit.depth * 8); font.bold: true
                        color: Theme.c.outer
                    }
                    Connections {
                        target: win
                        function onTickChanged() {
                            const k = bit.kind;
                            if (k === "firefly") {
                                bit.phase += 0.04;
                                bit.fx += Math.cos(bit.phase * 0.7 + bit.index) * 0.8;
                                bit.fy += Math.sin(bit.phase * 0.5 + bit.index * 2) * 0.6;
                                if (bit.fy < win.height * 0.35) bit.fy += 1;
                                return;
                            }
                            if (k === "bat") {
                                bit.phase += 0.05;
                                bit.fx += 2.5 + bit.depth * 2;
                                if (bit.fx > win.width + 40) { bit.fx = -60; bit.fy = Math.random() * win.height * 0.6; }
                                return;
                            }
                            bit.fy += k === "snow" ? 0.6 + bit.depth * 2 : k === "leaf" ? 1 + bit.depth * 1.6 : 0.8 + bit.depth * 1.2;
                            bit.phase += k === "leaf" ? 0.025 : 0.035;
                            bit.spin += k === "snow" ? 0 : 4 + bit.depth * 4;
                            if (bit.fy > win.ground) { bit.fy = -10; bit.fx = Math.random() * win.width; }
                        }
                    }
                }
            }

            // ---- New Year fireworks: rockets climb, burst into a ring of sparks that fall and fade
            Repeater {
                model: wx.fireworks ? 4 : 0
                Item {
                    id: rocket
                    required property int index
                    property real rx: win.width * (0.2 + Math.random() * 0.6)
                    property real ry: win.height
                    property real peak: win.height * (0.15 + Math.random() * 0.3)
                    property int burst: -1 - index * 20     // <0 waiting, 0 rising, >0 burst age
                    property string tone: [Theme.c.bright, "#ff7a7a", "#ffd76a", "#7ad7ff", "#b6ff7a"][Math.floor(Math.random() * 5)]
                    Rectangle {
                        visible: rocket.burst === 0
                        x: rocket.rx; y: rocket.ry
                        width: 2; height: 6
                        color: rocket.tone
                    }
                    Repeater {
                        model: rocket.burst > 0 ? 28 : 0
                        Rectangle {
                            required property int index
                            readonly property real ang: index / 28 * 6.283
                            readonly property real r: Math.sqrt(rocket.burst) * 22
                            x: rocket.rx + Math.cos(ang) * r
                            y: rocket.peak + Math.sin(ang) * r + rocket.burst * rocket.burst * 0.04
                            width: 3; height: 3
                            color: rocket.tone
                            opacity: Math.max(0, 1 - rocket.burst / 45)
                        }
                    }
                    Connections {
                        target: win
                        function onTickChanged() {
                            if (rocket.burst < 0) { rocket.burst++; return; }
                            if (rocket.burst === 0) {
                                rocket.ry -= 14;
                                if (rocket.ry <= rocket.peak) rocket.burst = 1;
                                return;
                            }
                            if (++rocket.burst > 45) {
                                rocket.burst = -Math.floor(Math.random() * 40);
                                rocket.rx = win.width * (0.15 + Math.random() * 0.7);
                                rocket.ry = win.height;
                                rocket.peak = win.height * (0.12 + Math.random() * 0.33);
                                rocket.tone = [Theme.c.bright, "#ff7a7a", "#ffd76a", "#7ad7ff", "#b6ff7a"][Math.floor(Math.random() * 5)];
                            }
                        }
                    }
                }
            }
        }
    }
}
