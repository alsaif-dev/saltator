// screenshot editor (EDIT in the shot popup, Mod+Shift+P): draw on the shot and copy / save it.
// pen, marker, line, arrow, box, ring, text, pixelate (redact), crop, and stickers: free icons searched
// on iconify.design (arrows, circles, emoji...), tinted with the ink color. stickers and text stay movable:
// drag them, wheel to resize, right-click to remove. Enter = save + copy + close.
// shapes go on canvases in image pixels; the editor shows the image scaled to fit, and the saved picture
// is a grab of the unscaled composition (crop applied with magick after)
// Umbriel floats it by title ("saltator shot" window_rule)
import QtQuick
import Quickshell
import Quickshell.Io

// created only while open (LazyLoader): toggling a live FloatingWindow's visibility crashed quickshell
LazyLoader {
    active: Theme.shotEdit && Theme.shot !== ""

FloatingWindow {
    id: ed

    title: "saltator shot"
    implicitWidth: 1400
    implicitHeight: 860
    minimumSize: Qt.size(900, 560)
    color: Theme.c.outer
    visible: true

    onVisibleChanged: if (!visible) Qt.callLater(ed.quit)
    Component.onCompleted: { pixProc.running = true; root.forceActiveFocus(); stickers.search("arrow"); }

    readonly property string file: Theme.shot
    readonly property string pixFile: Quickshell.env("XDG_RUNTIME_DIR") + "/saltator-shot-pix.png"
    readonly property var tools: [
        ["pen", "P"], ["marker", "M"], ["line", "L"], ["arrow", "A"], ["box", "R"], ["ring", "O"],
        ["text", "T"], ["pixel", "B"], ["crop", "C"], ["sticker", "S"],
    ]
    readonly property var inks: ["#ff3344", "#ffcc00", "#33dd66", "#3399ff", "#ffffff", "#111111", String(Theme.c.fg)]
    property string tool: "arrow"
    property string ink: "#ff3344"
    property int size: 6          // stroke width in screen px (shapes scale it to the image)
    property bool fill: false
    property var ops: []          // drawn things, in image px: shapes on the canvas, text/stickers as items
    property var undone: []
    property var live: null       // shape being dragged out
    property var crop: null       // {x, y, w, h} in image px, applied on save
    property bool dirty: false
    property bool closeArmed: false
    property string status: "drag to draw · wheel on a sticker/text resizes, right-click removes · Enter saves + copies"
    property string qr: ""
    property bool pixReady: false

    readonly property real k: 1 / stage.scale    // screen px -> image px
    readonly property real stroke: size * k

    function quit() { Theme.shotEdit = false; Theme.shot = ""; }
    function push(o) { ops = ops.concat([o]); undone = []; dirty = true; closeArmed = false; base.requestPaint(); }
    function undo() {
        if (!ops.length) return;
        undone = undone.concat([ops[ops.length - 1]]);
        ops = ops.slice(0, -1);
        dirty = true;
        base.requestPaint();
    }
    function redo() {
        if (!undone.length) return;
        ops = ops.concat([undone[undone.length - 1]]);
        undone = undone.slice(0, -1);
        dirty = true;
        base.requestPaint();
    }
    function remove(o) { ops = ops.filter(x => x !== o); dirty = true; base.requestPaint(); }
    function copyText(t) { Quickshell.execDetached(["wl-copy", "--", t]); }

    // ---- painting (image px)
    function paintOp(ctx, o) {
        ctx.save();
        ctx.strokeStyle = o.c;
        ctx.fillStyle = o.c;
        ctx.lineWidth = o.w;
        ctx.lineCap = "round";
        ctx.lineJoin = "round";
        const x = Math.min(o.x1, o.x2), y = Math.min(o.y1, o.y2);
        const w = Math.abs(o.x2 - o.x1), h = Math.abs(o.y2 - o.y1);
        switch (o.t) {
        case "pen":
        case "marker":
            if (o.t === "marker") { ctx.globalAlpha = 0.38; ctx.lineCap = "square"; ctx.lineJoin = "miter"; }
            ctx.beginPath();
            ctx.moveTo(o.p[0], o.p[1]);
            if (o.p.length === 2) ctx.lineTo(o.p[0] + 0.1, o.p[1]);
            for (let i = 2; i < o.p.length; i += 2) ctx.lineTo(o.p[i], o.p[i + 1]);
            ctx.stroke();
            break;
        case "line":
        case "arrow": {
            const a = Math.atan2(o.y2 - o.y1, o.x2 - o.x1);
            const hl = o.t === "arrow" ? Math.max(o.w * 3.6, 14) : 0;
            ctx.beginPath();
            ctx.moveTo(o.x1, o.y1);
            ctx.lineTo(o.x2 - Math.cos(a) * hl * 0.7, o.y2 - Math.sin(a) * hl * 0.7);
            ctx.stroke();
            if (hl) {
                const hw = hl * 0.62;
                ctx.beginPath();
                ctx.moveTo(o.x2, o.y2);
                ctx.lineTo(o.x2 - Math.cos(a) * hl - Math.sin(a) * hw, o.y2 - Math.sin(a) * hl + Math.cos(a) * hw);
                ctx.lineTo(o.x2 - Math.cos(a) * hl + Math.sin(a) * hw, o.y2 - Math.sin(a) * hl - Math.cos(a) * hw);
                ctx.closePath();
                ctx.fill();
            }
            break;
        }
        case "box":
            if (o.f) ctx.fillRect(x, y, w, h);
            else { ctx.lineJoin = "miter"; ctx.strokeRect(x, y, w, h); }
            break;
        case "ring":
            ctx.beginPath();
            ctx.ellipse(x, y, w, h);
            if (o.f) ctx.fill(); else ctx.stroke();
            break;
        case "pixel":
            // blocky copy of the shot made by magick on open; solid box until it's there
            if (ed.pixReady) ctx.drawImage("file://" + ed.pixFile, x, y, w, h, x, y, w, h);
            else { ctx.fillStyle = "#111111"; ctx.fillRect(x, y, w, h); }
            break;
        }
        ctx.restore();
    }

    // ---- save / copy: grab the unscaled composition, crop, copy as png
    property string afterSave: ""     // "" | "close"
    function save(then) {
        afterSave = then || "";
        status = "saving...";
        comp.grabToImage(r => {
            if (!r.saveToFile(ed.file)) { ed.status = "couldn't write " + ed.file; return; }
            const c = ed.crop;
            finishProc.command = ["sh", "-c",
                (c ? 'magick "$1" -crop "$2" +repage "$1" && ' : "") + 'wl-copy --type image/png < "$1"',
                "_", ed.file, c ? Math.round(c.w) + "x" + Math.round(c.h) + "+" + Math.round(c.x) + "+" + Math.round(c.y) : ""];
            finishProc.running = true;
        });
    }
    Process {
        id: finishProc
        onExited: code => {
            ed.dirty = false;
            ed.status = code === 0 ? "saved + copied: " + ed.file.split("/").pop() : "saving failed (" + code + ")";
            if (code === 0 && ed.afterSave === "close") ed.quit();
        }
    }
    Process {
        id: pixProc
        command: ["saltator", "scan", "pix", ed.file, ed.pixFile]
        onExited: code => { ed.pixReady = code === 0; if (ed.pixReady) base.loadImage("file://" + ed.pixFile); }
    }
    Process {
        id: textProc
        command: ["saltator", "scan", "text", ed.file]
        stdout: StdioCollector {
            onStreamFinished: {
                const t = text.trim();
                if (!t) { ed.status = "no text found"; return; }
                ed.copyText(t);
                ed.status = "text copied: " + t.replace(/\s+/g, " ");
            }
        }
    }
    Process {
        id: qrProc
        command: ["saltator", "scan", "qr", ed.file]
        stdout: StdioCollector {
            onStreamFinished: {
                ed.qr = text.trim();
                if (!ed.qr) { ed.status = "no QR code found"; return; }
                ed.copyText(ed.qr);
                ed.status = "QR copied: " + ed.qr.replace(/\s+/g, " ");
            }
        }
    }

    // ---- sticker search (iconify: free open-licensed icon sets). one search request, then one request per
    // icon set for the svg bodies (fetching each icon on its own got rate-limited); svgs are built here as
    // data urls, and mono icons (currentColor) get the ink color
    QtObject {
        id: stickers
        property var results: []
        property var svgs: ({})       // "set:name" -> svg markup
        property string state: ""     // "" | "loading" | "error" | "empty"
        property bool tint: true
        property int req: 0
        function get(u, done) {
            const x = new XMLHttpRequest();
            x.onreadystatechange = () => {
                if (x.readyState !== XMLHttpRequest.DONE) return;
                let d = null;
                try { d = x.status === 200 ? JSON.parse(x.responseText) : null; } catch (e) {}
                done(d);
            };
            x.open("GET", u);
            x.send();
        }
        function url(icon) {
            const svg = svgs[icon];
            if (!svg) return "";
            return "data:image/svg+xml;utf8," + encodeURIComponent(tint ? svg.replace(/currentColor/g, ed.ink) : svg);
        }
        function search(q) {
            q = q.trim();
            if (!q) return;
            const id = ++req;
            state = "loading";
            get("https://api.iconify.design/search?limit=64&query=" + encodeURIComponent(q), d => {
                if (id !== req) return;
                const icons = d?.icons ?? [];
                if (!d) { results = []; state = "error"; return; }
                if (!icons.length) { results = []; state = "empty"; return; }
                const sets = {};
                for (const ic of icons) {
                    const [set, name] = ic.split(":");
                    if (!svgs[ic]) (sets[set] = sets[set] || []).push(name);
                }
                const pending = Object.keys(sets);
                let left = pending.length;
                const finish = () => {
                    if (id !== req) return;
                    results = icons.filter(ic => !!svgs[ic]);
                    state = results.length ? "" : "error";
                };
                if (!left) { finish(); return; }
                for (const set of pending) {
                    get("https://api.iconify.design/" + set + ".json?icons=" + sets[set].join(","), data => {
                        if (data?.icons) {
                            for (const name of sets[set]) {
                                const parent = data.aliases?.[name]?.parent;
                                const ic = data.icons[name] ?? (parent ? data.icons[parent] : null);
                                if (!ic) continue;
                                const w = ic.width ?? data.width ?? 16, h = ic.height ?? data.height ?? 16;
                                svgs[set + ":" + name] = '<svg xmlns="http://www.w3.org/2000/svg" width="256" height="256" viewBox="'
                                    + (ic.left ?? 0) + " " + (ic.top ?? 0) + " " + w + " " + h + '">' + ic.body + "</svg>";
                            }
                        }
                        if (--left === 0) { stickers.svgsChanged(); finish(); }
                    });
                }
            });
        }
        // a sticker in the middle of the shot, a fifth of the shorter side
        function place(icon) {
            const src = url(icon);
            if (!src) return;
            const s = Math.round(Math.min(comp.width, comp.height) / 5);
            ed.push({ t: "sticker", src: src, x: comp.width / 2 - s / 2, y: comp.height / 2 - s / 2, s: s });
            ed.status = "sticker added · drag to move, wheel to resize, right-click removes";
        }
    }

    component Sep: Rectangle { width: 2; height: 22; color: Theme.c.bg_alt; anchors.verticalCenter: parent.verticalCenter }

    Item {
        id: root
        anchors.fill: parent
        focus: true

        Keys.onPressed: e => {
            const ctrl = e.modifiers & Qt.ControlModifier;
            if (ctrl && e.key === Qt.Key_Z) { (e.modifiers & Qt.ShiftModifier) ? ed.redo() : ed.undo(); e.accepted = true; return; }
            if (ctrl && e.key === Qt.Key_Y) { ed.redo(); e.accepted = true; return; }
            if (ctrl && e.key === Qt.Key_C) { ed.save(); e.accepted = true; return; }
            if (ctrl && e.key === Qt.Key_S) { ed.save(); e.accepted = true; return; }
            if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) { ed.save("close"); e.accepted = true; return; }
            if (e.key === Qt.Key_Escape) {
                if (ed.live) { ed.live = null; live.requestPaint(); }
                else if (!ed.dirty || ed.closeArmed) ed.quit();
                else { ed.closeArmed = true; ed.status = "unsaved changes: Esc again to throw them away, Enter to save"; }
                e.accepted = true;
                return;
            }
            if (ctrl) return;
            const t = ed.tools.find(t => t[1] === e.text.toUpperCase());
            if (t) { ed.tool = t[0]; e.accepted = true; return; }
            if (e.text >= "1" && e.text <= "4") { ed.size = [3, 6, 10, 16][+e.text - 1]; e.accepted = true; return; }
            if (e.text.toUpperCase() === "F") { ed.fill = !ed.fill; e.accepted = true; }
        }

        Rectangle {
            anchors.fill: parent
            color: Theme.c.bg
            border.width: 2
            border.color: Theme.c.fg
        }

        // ---- top toolbar: tools, ink, size
        Column {
            id: bar
            x: 14; y: 12
            width: parent.width - 28
            spacing: 8

            Row {
                spacing: 4
                Repeater {
                    model: ed.tools
                    Block {
                        required property var modelData
                        text: modelData[0] + " " + modelData[1]
                        on: ed.tool === modelData[0]
                        onClicked: { ed.tool = modelData[0]; root.forceActiveFocus(); }
                    }
                }
            }
            Row {
                spacing: 6
                Repeater {
                    model: ed.inks
                    Rectangle {
                        required property string modelData
                        anchors.verticalCenter: parent.verticalCenter
                        width: 22; height: 22
                        color: modelData
                        border.width: ed.ink === modelData ? 3 : 1
                        border.color: ed.ink === modelData ? Theme.c.bright : Theme.c.bg_alt
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: ed.ink = parent.modelData }
                    }
                }
                Sep {}
                Repeater {
                    model: [3, 6, 10, 16]
                    Block {
                        required property int modelData
                        required property int index
                        width: 34
                        text: ["s", "m", "l", "xl"][index]
                        on: ed.size === modelData
                        onClicked: ed.size = modelData
                    }
                }
                Sep {}
                Block { text: ed.fill ? "filled F" : "outline F"; on: ed.fill; onClicked: ed.fill = !ed.fill }
                Sep {}
                Block { text: "undo"; dimmed: !ed.ops.length; onClicked: ed.undo() }
                Block { text: "redo"; dimmed: !ed.undone.length; onClicked: ed.redo() }
                Block {
                    text: "clear"
                    dimmed: !ed.ops.length && !ed.crop
                    onClicked: { ed.ops = []; ed.undone = []; ed.crop = null; ed.dirty = true; base.requestPaint(); }
                }
                Sep {}
                Block { text: textProc.running ? "reading..." : "copy text"; onClicked: if (!textProc.running) textProc.running = true }
                Block { text: "read qr"; onClicked: qrProc.running = true }
            }
        }

        // ---- the shot
        Item {
            id: view
            anchors.left: parent.left
            anchors.right: side.visible ? side.left : parent.right
            anchors.top: bar.bottom
            anchors.bottom: foot.top
            anchors.margins: 14
            clip: true

            // checkerboard-ish backdrop so the image edge shows
            Rectangle { anchors.fill: parent; color: Theme.c.outer }

            Item {
                id: stage
                width: shot.implicitWidth
                height: shot.implicitHeight
                scale: width > 0 && view.width > 0 && view.height > 0 ? Math.min(2, view.width / width, view.height / height) : 1
                transformOrigin: Item.TopLeft
                x: Math.round((view.width - width * scale) / 2)
                y: Math.round((view.height - height * scale) / 2)

                // drawing input sits under the composition: stickers / text take their own clicks first
                MouseArea {
                    id: draw
                    anchors.fill: parent
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    cursorShape: ed.tool === "text" ? Qt.IBeamCursor : ed.tool === "sticker" ? Qt.ArrowCursor : Qt.CrossCursor
                    property real sx: 0
                    property real sy: 0
                    function clampX(v) { return Math.max(0, Math.min(stage.width, v)); }
                    function clampY(v) { return Math.max(0, Math.min(stage.height, v)); }
                    onPressed: m => {
                        root.forceActiveFocus();
                        if (m.button === Qt.RightButton) { ed.live = null; live.requestPaint(); return; }
                        sx = clampX(m.x); sy = clampY(m.y);
                        switch (ed.tool) {
                        case "pen":
                        case "marker":
                            ed.live = { t: ed.tool, c: ed.ink, w: ed.tool === "marker" ? ed.stroke * 3 : ed.stroke, p: [sx, sy] };
                            break;
                        case "text":
                            typing.start(sx, sy);
                            return;
                        case "sticker":
                            return;
                        case "crop":
                            ed.crop = null;
                            ed.live = { t: "crop", x1: sx, y1: sy, x2: sx, y2: sy };
                            break;
                        default:
                            ed.live = { t: ed.tool, c: ed.ink, w: ed.stroke, f: ed.fill, x1: sx, y1: sy, x2: sx, y2: sy };
                        }
                        live.requestPaint();
                    }
                    onPositionChanged: m => {
                        const o = ed.live;
                        if (!o || !pressed) return;
                        let x = clampX(m.x), y = clampY(m.y);
                        if (o.p) { o.p.push(x, y); live.requestPaint(); return; }
                        // shift: straight lines snap to 45°, boxes / rings go square
                        if (m.modifiers & Qt.ShiftModifier) {
                            const dx = x - sx, dy = y - sy;
                            if (o.t === "line" || o.t === "arrow") {
                                const a = Math.round(Math.atan2(dy, dx) / (Math.PI / 4)) * (Math.PI / 4), d = Math.hypot(dx, dy);
                                x = sx + Math.cos(a) * d; y = sy + Math.sin(a) * d;
                            } else {
                                const d = Math.max(Math.abs(dx), Math.abs(dy));
                                x = sx + Math.sign(dx || 1) * d; y = sy + Math.sign(dy || 1) * d;
                            }
                        }
                        o.x2 = x; o.y2 = y;
                        if (o.t === "crop") ed.liveChanged();
                        live.requestPaint();
                    }
                    onReleased: {
                        const o = ed.live;
                        ed.live = null;
                        live.requestPaint();
                        if (!o) return;
                        if (o.t === "crop") {
                            const w = Math.abs(o.x2 - o.x1), h = Math.abs(o.y2 - o.y1);
                            if (w > 4 && h > 4) {
                                ed.crop = { x: Math.min(o.x1, o.x2), y: Math.min(o.y1, o.y2), w: w, h: h };
                                ed.dirty = true;
                                ed.status = "crop set · drag again to change, clear to drop it";
                            }
                            return;
                        }
                        // a click without a drag only counts for the pen (a dot)
                        if (!o.p && Math.hypot(o.x2 - o.x1, o.y2 - o.y1) < 3) return;
                        ed.push(o);
                    }
                }

                // ---- what gets saved
                Item {
                    id: comp
                    anchors.fill: parent

                    Image {
                        id: shot
                        source: ed.file ? "file://" + ed.file : ""
                        cache: false
                    }
                    Canvas {
                        id: base
                        anchors.fill: parent
                        onImageLoaded: requestPaint()
                        onPaint: {
                            const ctx = getContext("2d");
                            ctx.clearRect(0, 0, width, height);
                            for (const o of ed.ops) if (o.t !== "text" && o.t !== "sticker") ed.paintOp(ctx, o);
                        }
                    }
                    Repeater {
                        model: ed.ops
                        Item {
                            id: thing
                            required property int index
                            // the op itself (not modelData, which is a copy): moves / resizes write back into it
                            readonly property var o: ed.ops[index] ?? ({})
                            readonly property bool isText: o.t === "text"
                            visible: o.t === "text" || o.t === "sticker"
                            x: o.x ?? 0
                            y: o.y ?? 0
                            property real s: o.s ?? 0
                            width: isText ? label.implicitWidth : s
                            height: isText ? label.implicitHeight : s

                            Text {
                                id: label
                                visible: thing.isText
                                text: thing.o.text ?? ""
                                color: thing.o.c ?? "white"
                                font.family: Theme.font
                                font.bold: true
                                font.pixelSize: Math.max(4, thing.s)
                                // outline in the opposite brightness so it reads on any background
                                style: Text.Outline
                                styleColor: label.color.hslLightness > 0.5 ? "#111111" : "#ffffff"
                            }
                            Image {
                                visible: !thing.isText
                                anchors.fill: parent
                                source: thing.isText ? "" : thing.o.src ?? ""
                                sourceSize.width: 256
                                sourceSize.height: 256
                                fillMode: Image.PreserveAspectFit
                                asynchronous: true
                            }
                            MouseArea {
                                anchors.fill: parent
                                enabled: thing.visible
                                acceptedButtons: Qt.LeftButton | Qt.RightButton
                                cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                                drag.target: thing
                                onPressed: m => { root.forceActiveFocus(); if (m.button === Qt.RightButton) ed.remove(thing.o); }
                                onReleased: { thing.o.x = thing.x; thing.o.y = thing.y; ed.dirty = true; }
                                onWheel: w => {
                                    thing.s = Math.max(thing.isText ? 6 : 12, thing.s * (w.angleDelta.y > 0 ? 1.12 : 1 / 1.12));
                                    thing.o.s = thing.s;
                                    ed.dirty = true;
                                }
                            }
                        }
                    }
                }

                // ---- editor-only layers (not saved)
                Canvas {
                    id: live
                    anchors.fill: parent
                    onPaint: {
                        const ctx = getContext("2d");
                        ctx.clearRect(0, 0, width, height);
                        if (ed.live && ed.live.t !== "crop") ed.paintOp(ctx, ed.live);
                    }
                }
                // crop: dim what gets cut away
                Item {
                    readonly property var r: ed.live && ed.live.t === "crop"
                        ? { x: Math.min(ed.live.x1, ed.live.x2), y: Math.min(ed.live.y1, ed.live.y2), w: Math.abs(ed.live.x2 - ed.live.x1), h: Math.abs(ed.live.y2 - ed.live.y1) }
                        : ed.crop
                    visible: !!r
                    anchors.fill: parent
                    Rectangle { x: 0; y: 0; width: parent.width; height: parent.r?.y ?? 0; color: "#b0000000" }
                    Rectangle { x: 0; y: (parent.r?.y ?? 0) + (parent.r?.h ?? 0); width: parent.width; height: parent.height - y; color: "#b0000000" }
                    Rectangle { x: 0; y: parent.r?.y ?? 0; width: parent.r?.x ?? 0; height: parent.r?.h ?? 0; color: "#b0000000" }
                    Rectangle { x: (parent.r?.x ?? 0) + (parent.r?.w ?? 0); y: parent.r?.y ?? 0; width: parent.width - x; height: parent.r?.h ?? 0; color: "#b0000000" }
                    Rectangle {
                        x: parent.r?.x ?? 0; y: parent.r?.y ?? 0; width: parent.r?.w ?? 0; height: parent.r?.h ?? 0
                        color: "transparent"
                        border.width: 2 * ed.k
                        border.color: Theme.c.bright
                    }
                }
                // text tool: type in place, Enter places it, Esc drops it
                TextInput {
                    id: typing
                    visible: false
                    color: ed.ink
                    font.family: Theme.font
                    font.bold: true
                    font.pixelSize: Math.max(16, ed.size * 5) * ed.k
                    cursorVisible: visible
                    function start(px, py) {
                        if (visible) commit();
                        x = px; y = py; text = ""; visible = true; forceActiveFocus();
                    }
                    function commit() {
                        if (visible && text.trim()) ed.push({ t: "text", text: text, c: ed.ink, x: x, y: y, s: font.pixelSize });
                        visible = false;
                        root.forceActiveFocus();
                    }
                    Keys.onReturnPressed: commit()
                    Keys.onEnterPressed: commit()
                    Keys.onEscapePressed: { visible = false; root.forceActiveFocus(); }
                    onActiveFocusChanged: if (!activeFocus && visible) commit()
                    Rectangle {
                        anchors.fill: parent
                        anchors.margins: -3 * ed.k
                        z: -1
                        color: "transparent"
                        border.width: ed.k
                        border.color: Theme.c.bright
                    }
                }
            }
        }

        // ---- stickers: search the free icon sets
        Rectangle {
            id: side
            visible: ed.tool === "sticker"
            anchors.right: parent.right
            anchors.top: bar.bottom
            anchors.bottom: foot.top
            anchors.margins: 14
            width: 300
            color: Theme.c.outer

            Column {
                id: sideCol
                x: 10; y: 10
                width: parent.width - 20
                spacing: 8
                GradText {
                    raw: "STICKERS"
                    gradAny: true
                    font.family: Theme.font; font.pixelSize: 13; font.letterSpacing: 2
                    color: Theme.c.mid
                }
                Field {
                    id: stickerQuery
                    width: parent.width
                    implicitHeight: 28
                    placeholder: "search: arrow, circle, cat..."
                    onAccepted: stickers.search(text)
                    onEscaped: root.forceActiveFocus()
                }
                Flow {
                    width: parent.width
                    spacing: 4
                    Repeater {
                        model: ["arrow", "circle", "check", "close", "warning", "star", "heart", "pointer", "emoji", "cat"]
                        Block {
                            required property string modelData
                            text: modelData
                            onClicked: { stickerQuery.text = modelData; stickers.search(modelData); }
                        }
                    }
                }
                Row {
                    spacing: 6
                    Block { text: stickers.tint ? "tinted with ink" : "own colors"; on: stickers.tint; onClicked: stickers.tint = !stickers.tint }
                }
            }
            GridView {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: sideCol.bottom
                anchors.bottom: parent.bottom
                anchors.margins: 10
                clip: true
                cellWidth: Math.floor(width / 4)
                cellHeight: cellWidth
                model: stickers.results
                boundsBehavior: Flickable.StopAtBounds
                delegate: Rectangle {
                    required property string modelData
                    width: GridView.view.cellWidth - 4
                    height: width
                    color: hov.containsMouse ? Theme.c.bg_alt : "transparent"
                    border.width: hov.containsMouse ? 1 : 0
                    border.color: Theme.c.fg
                    Image {
                        anchors.fill: parent
                        anchors.margins: 8
                        source: stickers.url(parent.modelData)
                        sourceSize.width: 64
                        sourceSize.height: 64
                        fillMode: Image.PreserveAspectFit
                        asynchronous: true
                    }
                    MouseArea {
                        id: hov
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: stickers.place(parent.modelData)
                    }
                }
                GradText {
                    anchors.centerIn: parent
                    visible: stickers.state !== ""
                    raw: ({ loading: "searching...", error: "no connection?", empty: "nothing found" })[stickers.state] ?? ""
                    font.family: Theme.font; font.pixelSize: 13; color: Theme.c.dim
                }
            }
        }

        // ---- bottom: status, save
        Item {
            id: foot
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.margins: 14
            height: 28

            GradText {
                anchors.left: parent.left
                anchors.right: actions.left
                anchors.rightMargin: 12
                anchors.verticalCenter: parent.verticalCenter
                elide: Text.ElideRight
                raw: ed.status
                font.family: Theme.font; font.pixelSize: 13; color: Theme.c.fg
            }
            Row {
                id: actions
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                spacing: 6
                Block {
                    visible: /^[a-z][a-z0-9+.-]*:\/\/\S+$/i.test(ed.qr)
                    text: "open qr link"
                    onClicked: Quickshell.execDetached(["xdg-open", ed.qr])
                }
                Block { text: "folder"; onClicked: Quickshell.execDetached(["xdg-open", ed.file.replace(/\/[^/]*$/, "")]) }
                Block { text: "save + copy  ctrl+s"; onClicked: ed.save() }
                Block { text: "done  enter"; on: true; onClicked: ed.save("close") }
                Block { text: ed.closeArmed ? "discard?" : "close"; onClicked: { if (!ed.dirty || ed.closeArmed) ed.quit(); else ed.closeArmed = true; } }
            }
        }
    }
}
}
