// desktop widget edit mode (Theme.deskEdit: right-click desktop > edit widgets, `saltator widgets`), one per screen
// over everything: the wallpaper as backdrop, live copies of this screen's cards to drag around, the selected
// card's toolbar (size, scale, opacity, frame, screen, delete) and the add / grid / reset / done bar at the bottom
// positions are saved on drop as distances from the nearest edges (Theme.deskList)
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "warp.js" as Warp

PanelWindow {
    id: ed

    required property var ctx
    required property var modelData
    screen: modelData

    anchors.top: true
    anchors.bottom: true
    anchors.left: true
    anchors.right: true
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "saltator-desk-edit"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand

    property string selected: ""
    property string addCat: ""          // category whose add list is open
    property bool confirmReset: false
    property bool kinds: false          // the selected card's kind dropdown (normal / bare) is open
    property string brush: ""           // "" / "erase" / "restore": painting on the selected card
    property int brushR: 14
    property bool tilt: false           // the selected card's four corners can be pulled (perspective)
    onSelectedChanged: { brush = ""; kinds = false; tilt = false; }
    function turn(id, d) {
        const w = ctx.inst(id);
        if (w) Theme.editDesk(id, { rot: Warp.deg((w.rot || 0) + d) });
    }
    function undoErase() { if (sel?.erase?.length) Theme.editDesk(selected, { erase: sel.erase.slice(0, -1) }); }
    readonly property bool snap: Theme.settings.desk_grid ?? true
    readonly property int step: 20
    readonly property var sel: selected ? ctx.inst(selected) : null
    readonly property int deskCatIndex: Theme.deskCats.findIndex(c => c.key === addCat)

    function snapV(v) { return snap ? Math.round(v / step) * step : Math.round(v); }
    // save a card's top-left (window coords) as distances from the edges of the screen half it sits in
    function commit(w, x, y, vw, vh, extra) {
        const b = slotOf(w.id)?.bounds ?? { x0: 0, y0: 0, x1: vw, y1: vh };
        x = Math.max(-b.x0, Math.min(width - b.x1, x));
        y = Math.max(-b.y0, Math.min(height - b.y1, y));
        const ax = x + vw / 2 > width / 2 ? 1 : 0;
        const ay = y + vh / 2 > height / 2 ? 1 : 0;
        Theme.editDesk(w.id, Object.assign({
            x: Math.round(ax ? width - x - vw : x) - Theme.sideOff(ax),
            y: Math.round(ay ? height - y - vh : y),
            ax: ax, ay: ay,
        }, extra || {}));
    }
    function slotOf(id) {
        for (let i = 0; i < cards.count; i++) {
            const s = cards.itemAt(i);
            if (s && s.modelData === id) return s;
        }
        return null;
    }
    function nudge(dx, dy) {
        const s = slotOf(selected);
        if (s) commit(s.inst, s.x + dx, s.y + dy, s.width, s.height);
    }
    function scaleBy(id, d) {
        const w = ctx.inst(id);
        if (w) Theme.editDesk(id, { scale: Math.round(Math.max(0.5, Math.min(2.5, (w.scale || 1) + d)) * 100) / 100 });
    }
    function add(info) {
        const x = snapV((width - info.w) / 2), y = snapV(height / 3);
        selected = Theme.addDesk(info.key, Object.assign({ out: modelData.name, x: x, y: y }, info.preset || {}));
        addCat = "";
    }
    // later in the list = drawn over the others
    function toFront(id) { restack(id, true); }
    function toBack(id) { restack(id, false); }
    function restack(id, front) {
        const w = Theme.deskList.find(d => d.id === id);
        if (!w) return;
        const rest = Theme.deskList.filter(d => d.id !== id);
        Theme.setDeskList(front ? rest.concat([w]) : [w].concat(rest));
    }

    // bordered box like the popups
    component Frame: Rectangle {
        default property alias content: inner.data
        property alias spacing: inner.spacing
        z: 10       // over every card, also the raised one being erased
        implicitWidth: inner.implicitWidth + 20
        implicitHeight: inner.implicitHeight + 16
        color: Theme.c.outer
        Rectangle {
            anchors.fill: parent
            anchors.margins: 2
            color: Theme.c.bg
            border.width: 2
            border.color: Theme.c.fg
            Row {
                id: inner
                x: 8; y: 6
                spacing: 4
            }
        }
    }
    component Sep: Rectangle {
        width: 1
        height: 22
        anchors.verticalCenter: parent ? parent.verticalCenter : undefined
        color: Theme.c.dim
    }
    component Label: GradText {
        anchors.verticalCenter: parent ? parent.verticalCenter : undefined
        font.family: Theme.font
        font.pixelSize: 13
        color: Theme.c.mid
        leftPadding: 4
        rightPadding: 4
    }

    // the wallpaper's frame (video wallpapers: the frame `saltator theme` grabbed)
    FileView {
        id: animFile
        path: Theme.home + "/.local/state/saltator/anim"
        __printErrors: false
    }

    Item {
        id: stage
        anchors.fill: parent
        focus: true

        Keys.onPressed: e => {
            const big = e.modifiers & Qt.ShiftModifier ? ed.step : 1;
            if (e.key === Qt.Key_T && !(e.modifiers & Qt.ControlModifier)) Theme.clockTest = !Theme.clockTest;
            else if (e.key === Qt.Key_Escape) {
                if (ed.addCat) ed.addCat = "";
                else if (ed.kinds) ed.kinds = false;
                else if (ed.brush) ed.brush = "";
                else if (ed.tilt) ed.tilt = false;
                else if (ed.selected) ed.selected = "";
                else Theme.deskEdit = false;
            } else if (ed.brush) {
                if (e.key !== Qt.Key_Z || !(e.modifiers & Qt.ControlModifier)) return;
                ed.undoErase();
            } else if ((e.key === Qt.Key_Delete || e.key === Qt.Key_Backspace) && ed.selected) {
                Theme.removeDesk(ed.selected);
                ed.selected = "";
            } else if (e.key === Qt.Key_Left && ed.selected) ed.nudge(-big, 0);
            else if (e.key === Qt.Key_Right && ed.selected) ed.nudge(big, 0);
            else if (e.key === Qt.Key_Up && ed.selected) ed.nudge(0, -big);
            else if (e.key === Qt.Key_Down && ed.selected) ed.nudge(0, big);
            else if (e.key === Qt.Key_BracketRight && ed.selected) ed.toFront(ed.selected);
            else if (e.key === Qt.Key_BracketLeft && ed.selected) ed.toBack(ed.selected);
            else if (e.key === Qt.Key_R && ed.selected && !(e.modifiers & Qt.ControlModifier)) ed.turn(ed.selected, e.modifiers & Qt.ShiftModifier ? -15 : 15);
            else if (e.key === Qt.Key_G) Theme.set("desk_grid", !ed.snap);
            else return;
            e.accepted = true;
        }

        Rectangle { anchors.fill: parent; color: Theme.c.outer }
        Image {
            anchors.fill: parent
            // lock screen editor: the step's own blurred background
            source: Theme.lockMode ? Theme.lockBgUrl(Theme.lockStep)
                : "file://" + Theme.home + "/.local/state/saltator/" + (animFile.loaded ? "anim-frame.png" : "wall.png")
            fillMode: Image.PreserveAspectCrop
            sourceSize.width: ed.modelData.width
            asynchronous: true
            cache: false
        }
        Rectangle { anchors.fill: parent; color: Theme.c.outer; opacity: 0.35 }

        // snap grid: a dot every step
        Canvas {
            id: grid
            anchors.fill: parent
            visible: ed.snap
            readonly property color dot: Theme.c.fg
            onDotChanged: requestPaint()
            onWidthChanged: requestPaint()
            onHeightChanged: requestPaint()
            onPaint: {
                const g = getContext("2d");
                g.reset();
                g.fillStyle = dot;
                g.globalAlpha = 0.28;
                for (let x = ed.step; x < width; x += ed.step)
                    for (let y = ed.step; y < height; y += ed.step)
                        g.fillRect(x - 1, y - 1, 2, 2);
            }
        }

        // where the bar is (it draws over cards placed there)
        Rectangle {
            id: barBand
            visible: !Theme.lockMode    // no bar on the lock screen
            width: Theme.vertical ? Theme.barThick + Theme.barGap : parent.width
            height: Theme.vertical ? parent.height : Theme.barThick + Theme.barGap
            x: Theme.barPos === "right" ? parent.width - width : 0
            y: Theme.barPos === "bottom" ? parent.height - height : 0
            color: Theme.c.outer
            opacity: 0.55
            border.width: 1
            border.color: Theme.c.dim
            GradText {
                anchors.centerIn: parent
                rotation: Theme.vertical ? 90 : 0
                raw: "BAR · cards here sit behind it"
                font.family: Theme.font; font.pixelSize: 13; font.letterSpacing: 2
                color: Theme.c.fg
            }
        }

        // empty space: deselect
        MouseArea {
            anchors.fill: parent
            onPressed: { ed.selected = ""; ed.addCat = ""; ed.confirmReset = false; stage.forceActiveFocus(); }
        }

        Repeater {
            id: cards
            model: ed.ctx.ids ? ed.ctx.ids.split(",") : []

            Item {
                id: slot
                // auto erased cards under the rest, like on the desktop; the one being erased over everything
                z: sel && ed.brush ? 2 : inst.auto ? 0 : 1
                required property string modelData
                readonly property var inst: ed.ctx.inst(modelData) ?? {}
                readonly property bool sel: ed.selected === modelData
                readonly property var info: Theme.deskInfo(inst.key)
                // while dragging / resizing: local values, saved on release
                property real dragX: NaN
                property real dragY: NaN
                property real dragW: NaN
                property real dragH: NaN
                property real dragRot: NaN
                property var dragWarp: null
                readonly property var live: Object.assign({}, inst, isNaN(dragW) ? {} : { w: dragW, h: dragH },
                    isNaN(dragRot) ? {} : { rot: dragRot }, dragWarp ? { warp: dragWarp } : {})
                // turned / tilted: where the box's points really are (slot pixels), and the box around that
                readonly property real k: card.scale
                readonly property real cw: card.width
                readonly property real ch: Math.max(40, card.height)
                readonly property var hom: Warp.active(live) ? Warp.hom(cw, ch, live) : null
                readonly property var bounds: Warp.bounds(cw, ch, live, k)
                function at(px, py) { const q = Warp.map(hom, px, py); return Qt.point(q[0] * k, q[1] * k); }
                // a screen distance in the turned card's own directions
                function unturn(dx, dy) {
                    const a = -(live.rot || 0) * Math.PI / 180;
                    return Qt.point(dx * Math.cos(a) - dy * Math.sin(a), dx * Math.sin(a) + dy * Math.cos(a));
                }
                // resizing: the top-left corner stays where it was
                property point pin
                property real w0
                property real h0
                function sizeStart() {
                    const c = at(0, 0);
                    pin = Qt.point(x + c.x, y + c.y);
                    w0 = card.width;
                    h0 = card.h > 0 ? card.h : card.height;
                    dragX = x;
                    dragY = y;
                }
                function sizeBy(dx, dy) {
                    const d = unturn(dx, dy);
                    const r = v => ed.snap ? Math.round(v / 10) * 10 : Math.round(v);
                    dragW = Math.max(Theme.deskInfo(card.key).minW ?? 60, Math.min(2400, r(w0 + d.x / k)));
                    dragH = Math.max(Theme.deskInfo(card.key).minH ?? 40, Math.min(1600, r(h0 + d.y / k)));
                    const c = at(0, 0);
                    dragX = pin.x - c.x;
                    dragY = pin.y - c.y;
                }
                function sizeEnd() {
                    if (!isNaN(dragW)) ed.commit(inst, dragX, dragY, width, height, { w: dragW, h: dragH });
                    dragW = dragH = dragX = dragY = NaN;
                }
                // the turn handle: off the middle of the top edge, off the bottom one when that's outside the screen
                readonly property point knob: {
                    const t = at(cw / 2, 0), b = at(cw / 2, ch);
                    const n = Math.max(1, Math.hypot(t.x - b.x, t.y - b.y)), ux = (t.x - b.x) / n * 30, uy = (t.y - b.y) / n * 30;
                    const X = slot.x + t.x + ux, Y = slot.y + t.y + uy;
                    return X < 8 || Y < 8 || X > ed.width - 8 || Y > ed.height - 8 ? Qt.point(b.x - ux, b.y - uy) : Qt.point(t.x + ux, t.y + uy);
                }
                // everything of it on the screen, handle too: the toolbars keep off this
                readonly property real sx0: x + bounds.x0
                readonly property real sx1: x + bounds.x1
                readonly property real sy0: y + Math.min(bounds.y0, knob.y - 8)
                readonly property real sy1: y + Math.max(bounds.y1, knob.y + 8)

                width: card.width * card.scale
                height: Math.max(40, card.height) * card.scale
                x: isNaN(dragX) ? ed.ctx.placeX(inst, width, ed.width, bounds) : dragX
                y: isNaN(dragY) ? ed.ctx.placeY(inst, height, ed.height, bounds) : dragY

                DeskWidget {
                    id: card
                    ctx: ed.ctx
                    inst: slot.live
                    originX: slot.x
                    originY: slot.y
                    editing: true
                    // cards that are empty right now still need something to grab
                    opacity: shown ? 1 : 0.5
                }

                // turned and tilted with the card, in its unscaled pixels: outline, grabbing, the eraser
                Item {
                    width: slot.cw
                    height: slot.ch
                    transform: [
                        Matrix4x4 {
                            matrix: {
                                const m = slot.hom;
                                return m ? Qt.matrix4x4(m[0], m[1], 0, m[2], m[3], m[4], 0, m[5], 0, 0, 1, 0, m[6], m[7], 0, 1) : Qt.matrix4x4();
                            }
                        },
                        Scale { xScale: slot.k; yScale: slot.k }
                    ]

                    Rectangle {
                        anchors.fill: parent
                        anchors.margins: -4
                        color: "transparent"
                        border.width: 2 / slot.k
                        antialiasing: !!slot.hom
                        border.color: slot.sel ? Theme.c.bright : move.containsMouse ? Theme.c.fg : "transparent"
                    }
                    // cards with nothing to show right now (no player / no lyrics): say so inside the card
                    Rectangle {
                        visible: !card.shown
                        anchors.centerIn: parent
                        width: tag.implicitWidth + 12
                        height: tag.implicitHeight + 4
                        color: Theme.c.outer
                        GradText {
                            id: tag
                            anchors.centerIn: parent
                            raw: "hidden right now"
                            font.family: Theme.font; font.pixelSize: 13; font.letterSpacing: 1
                            color: Theme.c.fg
                        }
                    }

                    MouseArea {
                        id: move
                        anchors.fill: parent
                        anchors.margins: -4
                        hoverEnabled: true
                        // left drag moves, right drag resizes (top-left corner stays put, like the corner handle)
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        cursorShape: sizing ? Qt.SizeFDiagCursor : pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                        property point grab
                        property bool sizing: false
                        onPressed: m => {
                            ed.selected = slot.modelData;
                            ed.addCat = "";
                            stage.forceActiveFocus();
                            const p = mapToItem(stage, m.x, m.y);
                            sizing = m.button === Qt.RightButton;
                            if (sizing) {
                                grab = p;
                                slot.sizeStart();
                            } else {
                                grab = Qt.point(p.x - slot.x, p.y - slot.y);
                            }
                        }
                        onPositionChanged: m => {
                            if (!pressed) return;
                            const p = mapToItem(stage, m.x, m.y);
                            if (sizing) {
                                slot.sizeBy(p.x - grab.x, p.y - grab.y);
                                return;
                            }
                            slot.dragX = Math.max(-slot.bounds.x0, Math.min(ed.width - slot.bounds.x1, ed.snapV(p.x - grab.x)));
                            slot.dragY = Math.max(-slot.bounds.y0, Math.min(ed.height - slot.bounds.y1, ed.snapV(p.y - grab.y)));
                        }
                        onReleased: {
                            if (sizing) slot.sizeEnd();
                            else if (!isNaN(slot.dragX)) ed.commit(slot.inst, slot.dragX, slot.dragY, slot.width, slot.height);
                            sizing = false;
                            slot.dragX = NaN;
                            slot.dragY = NaN;
                        }
                        onWheel: w => ed.scaleBy(slot.modelData, w.angleDelta.y > 0 ? 0.05 : -0.05)
                    }

                    // eraser: drag paints over the card, strokes are kept in its own unscaled pixels
                    MouseArea {
                        id: paint
                        anchors.fill: parent
                        anchors.margins: -2 * ed.brushR
                        z: 2
                        visible: slot.sel && ed.brush !== ""
                        hoverEnabled: true
                        cursorShape: Qt.CrossCursor
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        function at(m) {
                            const r = v => Math.round(v * 10) / 10;
                            return [r(m.x + anchors.leftMargin), r(m.y + anchors.topMargin)];
                        }
                        onPressed: m => {
                            stage.forceActiveFocus();
                            const p = at(m);
                            // right button does the opposite
                            card.strokeNow = { on: (ed.brush === "erase") === (m.button === Qt.LeftButton),
                                r: Math.round(ed.brushR / card.scale / Warp.zoom(slot.hom, slot.cw, slot.ch) * 10) / 10, p: p, b: [card.width, card.height] };
                        }
                        onPositionChanged: m => {
                            const s = card.strokeNow;
                            if (!s) return;
                            const q = at(m), n = s.p.length;
                            if (Math.hypot(q[0] - s.p[n - 2], q[1] - s.p[n - 1]) < Math.max(1.5, s.r / 5)) return;
                            card.strokeNow = Object.assign({}, s, { p: s.p.concat(q) });
                        }
                        onReleased: {
                            const s = card.strokeNow;
                            if (s) Theme.editDesk(slot.modelData, { erase: (slot.inst.erase ?? []).concat([s]) });
                            card.strokeNow = null;
                        }
                        onCanceled: card.strokeNow = null
                        onWheel: w => ed.brushR = Math.max(2, Math.min(80, ed.brushR + (w.angleDelta.y > 0 ? 2 : -2)))
                    }
                }
                // the brush itself stays round
                Rectangle {
                    visible: paint.visible && (paint.containsMouse || paint.pressed)
                    readonly property point c: slot.at(paint.mouseX + paint.anchors.leftMargin, paint.mouseY + paint.anchors.topMargin)
                    x: c.x - ed.brushR; y: c.y - ed.brushR
                    z: 3
                    width: 2 * ed.brushR; height: width; radius: ed.brushR
                    color: "transparent"
                    border.width: 2
                    border.color: ed.brush === "erase" ? Theme.c.bright : Theme.c.mid
                }

                // bottom-right handle: free width + height, in unscaled card pixels
                Rectangle {
                    visible: slot.sel && !ed.brush && !ed.tilt
                    readonly property point c: slot.at(slot.cw + 4 / slot.k, slot.ch + 4 / slot.k)
                    x: c.x - 7
                    y: c.y - 7
                    width: 12; height: 12
                    color: Theme.c.bright
                    border.width: 2
                    border.color: Theme.c.outer
                    MouseArea {
                        anchors.fill: parent
                        anchors.margins: -4
                        cursorShape: Qt.SizeFDiagCursor
                        property point start
                        onPressed: m => { start = mapToItem(stage, m.x, m.y); slot.sizeStart(); }
                        onPositionChanged: m => {
                            if (!pressed) return;
                            const p = mapToItem(stage, m.x, m.y);
                            slot.sizeBy(p.x - start.x, p.y - start.y);
                        }
                        onReleased: slot.sizeEnd()
                    }
                }
                // round handle: turns the card about its middle (5 degree steps with the grid on)
                Rectangle {
                    visible: slot.sel && !ed.brush
                    x: slot.knob.x - 8
                    y: slot.knob.y - 8
                    width: 16; height: 16; radius: 8
                    color: turnArea.containsMouse || turnArea.pressed ? Theme.c.fg : Theme.c.bright
                    border.width: 2
                    border.color: Theme.c.outer
                    MouseArea {
                        id: turnArea
                        anchors.fill: parent
                        anchors.margins: -5
                        hoverEnabled: true
                        cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                        property real from
                        property real rot0
                        function angle(m) {
                            const p = mapToItem(slot, m.x, m.y);
                            return Math.atan2(p.y - slot.ch * slot.k / 2, p.x - slot.cw * slot.k / 2) * 180 / Math.PI;
                        }
                        onPressed: m => { stage.forceActiveFocus(); from = angle(m); rot0 = slot.inst.rot || 0; }
                        onPositionChanged: m => {
                            if (!pressed) return;
                            const d = rot0 + angle(m) - from;
                            slot.dragRot = Warp.deg(ed.snap ? Math.round(d / 5) * 5 : d);
                        }
                        onReleased: {
                            if (!isNaN(slot.dragRot)) Theme.editDesk(slot.modelData, { rot: slot.dragRot });
                            slot.dragRot = NaN;
                        }
                        onCanceled: slot.dragRot = NaN
                        onDoubleClicked: Theme.editDesk(slot.modelData, { rot: 0 })
                    }
                }
                // tilt: every corner can be pulled on its own, the card lies in perspective between them
                Repeater {
                    model: slot.sel && ed.tilt && !ed.brush ? 4 : 0
                    Rectangle {
                        id: pull
                        required property int index
                        readonly property real bx: index === 1 || index === 2 ? 1 : 0
                        readonly property real by: index > 1 ? 1 : 0
                        readonly property point c: slot.at(bx * slot.cw, by * slot.ch)
                        x: c.x - 8
                        y: c.y - 8
                        width: 16; height: 16
                        color: pullArea.containsMouse || pullArea.pressed ? Theme.c.fg : Theme.c.bright
                        border.width: 2
                        border.color: Theme.c.outer
                        MouseArea {
                            id: pullArea
                            anchors.fill: parent
                            anchors.margins: -5
                            hoverEnabled: true
                            cursorShape: Qt.CrossCursor
                            onPressed: stage.forceActiveFocus()
                            onPositionChanged: m => {
                                if (!pressed) return;
                                const p = mapToItem(slot, m.x, m.y);
                                const mx = slot.cw * slot.k / 2, my = slot.ch * slot.k / 2;
                                const q = slot.unturn(p.x - mx, p.y - my);
                                const r = v => ed.snap ? Math.round(v / 5) * 5 : v;
                                const f = v => Math.round(v * 10000) / 10000;
                                const w = (slot.live.warp ?? [[0, 0], [0, 0], [0, 0], [0, 0]]).slice();
                                w[pull.index] = [f(r(q.x + mx - pull.bx * 2 * mx) / (2 * mx)), f(r(q.y + my - pull.by * 2 * my) / (2 * my))];
                                if (Warp.valid(slot.cw, slot.ch, w)) slot.dragWarp = w;
                            }
                            onReleased: {
                                if (slot.dragWarp) Theme.editDesk(slot.modelData, { warp: slot.dragWarp.some(p => p[0] || p[1]) ? slot.dragWarp : null });
                                slot.dragWarp = null;
                            }
                            onCanceled: slot.dragWarp = null
                        }
                    }
                }
            }
        }

        // ---- selected card's toolbar: under it, or above when there's no room
        Frame {
            id: tools
            readonly property Item slot: { cards.count; return ed.selected ? ed.slotOf(ed.selected) : null; }
            visible: !!slot && !!ed.sel && !ed.brush
            x: slot ? Math.max(8, Math.min(ed.width - width - 8, slot.sx0 - 4)) : 0
            y: !slot ? 0 : slot.sy1 + 12 + height < bottomBar.y - 8 ? slot.sy1 + 12 : Math.max(8, slot.sy0 - 12 - height)

            Label {
                visible: !kindB.visible
                raw: ed.sel ? Theme.deskInfo(ed.sel.key).name.toUpperCase() + (ed.sel.frame ?? true ? "" : " · BARE") : ""
                color: Theme.c.bright
                font.letterSpacing: 1
            }
            // cards that come in kinds: the name opens a list of them under it
            Block {
                id: kindB
                visible: !!ed.sel && Theme.deskVariants(ed.sel.key).length > 1
                // built from translated parts: the whole line has no entry in ru.json
                text: ed.sel ? Theme.tr(Theme.deskInfo(ed.sel.key).name.toLowerCase()) + " · " + Theme.tr(Theme.deskVariantOf(ed.sel).variant) + "  ▾" : ""
                on: ed.kinds
                onClicked: { ed.kinds = !ed.kinds; ed.addCat = ""; }
            }
            Sep {}
            Label {
                raw: tools.slot ? Math.round(tools.slot.width) + "×" + Math.round(tools.slot.height) : ""
                color: Theme.c.fg
            }
            Sep {}
            Block { text: "-"; onClicked: ed.scaleBy(ed.selected, -0.05) }
            Label {
                raw: Math.round((ed.sel?.scale || 1) * 100) + "%"
                color: Theme.c.fg
                width: 46
                horizontalAlignment: Text.AlignHCenter
            }
            Block { text: "+"; onClicked: ed.scaleBy(ed.selected, 0.05) }
            Sep {}
            Block { text: "↺"; onClicked: ed.turn(ed.selected, -15) }
            Label {
                raw: (tools.slot?.live.rot || 0) + "°"
                color: Theme.c.fg
                width: 46
                horizontalAlignment: Text.AlignHCenter
            }
            Block { text: "↻"; onClicked: ed.turn(ed.selected, 15) }
            Block { text: "tilt"; on: ed.tilt; onClicked: ed.tilt = !ed.tilt }
            Block { visible: Warp.active(ed.sel); text: "straighten"; onClicked: { Theme.editDesk(ed.selected, { rot: 0, warp: null }); ed.tilt = false; } }
            Sep {}
            Label { raw: ed.sel?.bare || ed.sel?.key === "disc" ? "OPACITY" : "BACKGROUND" }
            Meter {
                anchors.verticalCenter: parent.verticalCenter
                width: 90
                height: 12
                cells: 10
                value: ed.sel?.opacity ?? 1
                onMoved: v => Theme.editDesk(ed.selected, { opacity: v })
            }
            Sep {}
            Block {
                text: "frame"
                on: ed.sel?.frame ?? true
                onClicked: Theme.editDesk(ed.selected, { frame: !(ed.sel?.frame ?? true) })
            }
            Block {
                text: ed.sel?.out ? "this screen" : "all screens"
                onClicked: Theme.editDesk(ed.selected, { out: ed.sel?.out ? "" : ed.modelData.name })
            }
            Sep {}
            Block {
                text: "center"
                onClicked: {
                    const s = tools.slot;
                    ed.commit(s.inst, (ed.width - s.bounds.x0 - s.bounds.x1) / 2, s.y, s.width, s.height);
                }
            }
            Block { text: "erase"; on: !!ed.sel?.erase?.length || !!ed.sel?.auto; onClicked: { ed.brush = "erase"; ed.addCat = ""; ed.kinds = false; } }
            Block { visible: ed.sel?.key === "clock"; text: "test"; on: Theme.clockTest; onClicked: Theme.clockTest = !Theme.clockTest }
            Block { text: "front"; onClicked: ed.toFront(ed.selected) }
            Block { text: "back"; onClicked: ed.toBack(ed.selected) }
            Block {
                text: "reset"
                onClicked: {
                    const info = Theme.deskInfo(ed.sel.key);
                    Theme.editDesk(ed.selected, { w: info.w, h: info.h || 0, scale: 1, rot: 0, warp: null, opacity: 1, frame: ed.sel.bare ? false : info.preset?.frame ?? true });
                }
            }
            Block {
                text: "delete"
                onClicked: { Theme.removeDesk(ed.selected); ed.selected = ""; }
            }
        }
        // kinds of the selected card, hanging under its name
        Frame {
            visible: tools.visible && ed.kinds
            x: tools.x + 2 + 8 + kindB.x
            y: tools.y + tools.height - 2
            Column {
                spacing: 2
                Repeater {
                    model: ed.sel && Theme.deskVariants(ed.sel.key).length > 1 ? Theme.deskVariants(ed.sel.key) : []
                    Block {
                        required property var modelData
                        width: Math.max(implicitWidth, kindB.width - 20)
                        text: modelData.variant
                        on: !!ed.sel && Theme.deskVariantOf(ed.sel).variant === modelData.variant
                        onClicked: { Theme.setDeskVariant(ed.selected, modelData); ed.kinds = false; }
                    }
                }
            }
        }
        // the eraser's own toolbar, in the same place
        Frame {
            id: eraseBar
            visible: !!s && !!ed.sel && ed.brush !== ""
            readonly property Item s: tools.slot
            // never on the card if there's room: under it, above it, else beside it
            readonly property bool below: !!s && s.sy1 + 12 + height < ed.height - 8
            readonly property bool above: !!s && s.sy0 - 12 - height > 8
            readonly property bool beside: !below && !above
            readonly property real sx: !s ? 0 : s.sx1 + 12 + width < ed.width - 8 ? s.sx1 + 12 : s.sx0 - 12 - width
            x: s ? Math.max(8, Math.min(ed.width - width - 8, beside ? sx : s.sx0 - 4)) : 0
            y: !s ? 0 : below ? s.sy1 + 12 : above ? s.sy0 - 12 - height : Math.round((ed.height - height) / 2)
            Label { visible: Theme.wallMoves; raw: "erasing doesn't work on video wallpapers"; color: Theme.c.fg }
            Block { visible: !Theme.wallMoves; text: "erase"; on: ed.brush === "erase"; onClicked: ed.brush = "erase" }
            Block { visible: !Theme.wallMoves; text: "bring back"; on: ed.brush === "restore"; onClicked: ed.brush = "restore" }
            Sep { visible: !Theme.wallMoves }
            // the wallpaper's subject over the card, found by itself (cutout.py); strokes still add to it / cut into it
            Block {
                visible: !Theme.wallMoves
                text: "auto"
                on: !!ed.sel?.auto
                onClicked: Theme.editDesk(ed.selected, { auto: !ed.sel?.auto })
            }
            // what it looks for on this wallpaper
            Block {
                visible: !Theme.wallMoves && !!ed.sel?.auto
                readonly property var names: ({ anime: "drawn characters", photo: "anything (photos)", depth: "by distance" })
                text: Theme.tr("finds:") + " " + (Theme.cutFamily === "auto"
                    ? Theme.tr("auto") + (Theme.cutInfo.used && !Theme.cutBusy ? " · " + Theme.tr(names[Theme.cutInfo.used]) : "")
                    : Theme.tr(names[Theme.cutFamily] ?? Theme.cutFamily))
                onClicked: Theme.setCutKind(({ auto: "anime", anime: "photo", photo: "depth", depth: "auto" })[Theme.cutFamily] ?? "auto")
            }
            // by distance: how far back it reaches; the pick shows at once, the cut follows when you let go
            Label {
                visible: distance.visible
                raw: "NEAR"
            }
            Meter {
                id: distance
                property real held: -1
                visible: !Theme.wallMoves && !!ed.sel?.auto && (Theme.cutFamily === "depth" || Theme.cutInfo.used === "depth")
                anchors.verticalCenter: parent.verticalCenter
                width: 110
                height: 12
                cells: 20
                value: held >= 0 ? held : (/^depth:\d+$/.test(Theme.cutKind) ? +Theme.cutKind.split(":")[1] : Theme.cutInfo.level ?? 50) / 100
                onMoved: v => { held = v; distanceSet.restart(); }
                Timer {
                    id: distanceSet
                    interval: 350
                    onTriggered: { Theme.setCutKind("depth:" + Math.round(distance.held * 100)); distance.held = -1; }
                }
            }
            Label {
                visible: distance.visible
                raw: "FAR"
            }
            Label {
                visible: !Theme.wallMoves && !!ed.sel?.auto && (Theme.cutBusy || !!Theme.cutError)
                raw: Theme.cutBusy ? "finding the subject…" : Theme.cutError === "setup" ? "needs: saltator cutout-setup"
                    : Theme.cutError === "none" ? "nothing stands out here: erase by hand" : "couldn't cut this one out"
                color: Theme.c.fg
            }
            Sep {}
            Label { raw: "BRUSH" }
            Block { text: "-"; onClicked: ed.brushR = Math.max(2, ed.brushR - 4) }
            Label { raw: String(ed.brushR * 2); color: Theme.c.fg; width: 36; horizontalAlignment: Text.AlignHCenter }
            Block { text: "+"; onClicked: ed.brushR = Math.min(80, ed.brushR + 4) }
            Sep {}
            Block { visible: ed.sel?.key === "clock"; text: "test " + (Theme.clockTest ? Theme.clockTestTime : "00–99"); on: Theme.clockTest; onClicked: Theme.clockTest = !Theme.clockTest }
            Sep { visible: ed.sel?.key === "clock" }
            Block { text: "undo"; onClicked: ed.undoErase() }
            Block { text: "bring back all"; onClicked: Theme.editDesk(ed.selected, { erase: [] }) }
            Sep {}
            Block { text: "done"; on: true; onClicked: ed.brush = "" }
        }
        // text card: its words
        Frame {
            visible: tools.visible && (ed.sel?.key === "text" || ed.sel?.key === "hint")
            x: tools.x
            y: tools.y + tools.height + 4
            Label { raw: "TEXT" }
            Loader {
                // rebuilt per selection so typing isn't fought by a binding
                active: parent.visible
                sourceComponent: Field {
                    width: 320
                    placeholder: "what should it say"
                    Component.onCompleted: text = ed.sel?.text ?? ""
                    onTextChanged: if (ed.sel && text !== (ed.sel.text ?? "")) Theme.editDesk(ed.selected, { text: text })
                    onEscaped: stage.forceActiveFocus()
                    onAccepted: stage.forceActiveFocus()
                }
            }
        }

        // weather card: its city (empty = where your IP is) and °C / °F
        Frame {
            visible: tools.visible && ed.sel?.key === "weather"
            x: tools.x
            y: tools.y + tools.height + 4
            Label { raw: "CITY" }
            Loader {
                active: parent.visible
                sourceComponent: Field {
                    width: 240
                    placeholder: "empty: where your IP is"
                    Component.onCompleted: text = ed.sel?.city ?? ""
                    onTextChanged: if (ed.sel && text !== (ed.sel.city ?? "")) Theme.editDesk(ed.selected, { city: text })
                    onEscaped: stage.forceActiveFocus()
                    onAccepted: stage.forceActiveFocus()
                }
            }
            Block { text: ed.sel?.units === "f" ? "°F" : "°C"; onClicked: Theme.editDesk(ed.selected, { units: ed.sel?.units === "f" ? "c" : "f" }) }
        }

        // photo frame: its picture, fill / whole, corner rounding
        Frame {
            visible: tools.visible && ed.sel?.key === "photo"
            x: tools.x
            y: tools.y + tools.height + 4
            Label { raw: "PICTURE" }
            Block { text: ed.sel?.file ? ed.sel.file.split("/").pop() : "pick…"; width: Math.min(implicitWidth, 220); onClicked: Theme.pickImage(ed.selected) }
            Block { visible: !!ed.sel?.file; text: "change"; onClicked: Theme.pickImage(ed.selected) }
            Sep {}
            Block { text: ed.sel?.fit === "whole" ? "whole" : "fill"; onClicked: Theme.editDesk(ed.selected, { fit: ed.sel?.fit === "whole" ? "fill" : "whole" }) }
            Sep {}
            Label { raw: "CORNERS" }
            Block { text: "-"; onClicked: Theme.editDesk(ed.selected, { round: Math.max(0, Math.min(200, ed.sel?.round ?? 18) - 6) }) }
            Label { raw: (ed.sel?.round ?? 18) >= 999 ? "○" : String(ed.sel?.round ?? 18); color: Theme.c.fg; width: 30; horizontalAlignment: Text.AlignHCenter }
            Block { text: "+"; onClicked: Theme.editDesk(ed.selected, { round: Math.min(200, (ed.sel?.round ?? 18) + 6) }) }
            // on: back to the corners it had before
            Block {
                text: "circle"
                on: (ed.sel?.round ?? 18) >= 999
                onClicked: on ? Theme.editDesk(ed.selected, { round: ed.sel?.roundWas ?? 18 })
                    : Theme.editDesk(ed.selected, { round: 999, roundWas: ed.sel?.round ?? 18 })
            }
        }

        // notes: title, add an item (enter), its items (click one to remove)
        Frame {
            id: noteBar
            visible: tools.visible && ed.sel?.key === "note"
            x: tools.x
            y: tools.y + tools.height + 4
            Label { raw: "TITLE" }
            Loader {
                active: parent.visible
                sourceComponent: Field {
                    width: 140
                    placeholder: "notes"
                    Component.onCompleted: text = ed.sel?.text ?? ""
                    onTextChanged: if (ed.sel && text !== (ed.sel.text ?? "")) Theme.editDesk(ed.selected, { text: text })
                    onEscaped: stage.forceActiveFocus()
                    onAccepted: stage.forceActiveFocus()
                }
            }
            Sep {}
            Label { raw: "ADD" }
            Loader {
                active: parent.visible
                sourceComponent: Field {
                    width: 220
                    placeholder: "type, enter adds it"
                    onEscaped: stage.forceActiveFocus()
                    onAccepted: {
                        const t = text.trim();
                        if (t && ed.sel) Theme.editDesk(ed.selected, { items: (ed.sel.items ?? []).concat([{ t: t, done: false }]) });
                        text = "";
                    }
                }
            }
            Block {
                visible: (ed.sel?.items ?? []).some(i => i.done)
                text: "clear ticked"
                onClicked: Theme.editDesk(ed.selected, { items: (ed.sel?.items ?? []).filter(i => !i.done) })
            }
        }
        Frame {
            visible: noteBar.visible && (ed.sel?.items ?? []).length > 0
            x: tools.x
            y: noteBar.y + noteBar.height + 4
            Column {
                spacing: 2
                Repeater {
                    model: ed.sel?.items ?? []
                    Block {
                        required property var modelData
                        required property int index
                        text: "✕  " + modelData.t
                        width: Math.min(implicitWidth, 420)
                        onClicked: Theme.editDesk(ed.selected, { items: ed.sel.items.filter((_, i) => i !== index) })
                    }
                }
            }
        }

        // avatar (lock screen): its picture + the name under it
        Frame {
            visible: tools.visible && ed.sel?.key === "avatar"
            x: tools.x
            y: tools.y + tools.height + 4
            Label { raw: "PICTURE" }
            Block { text: ed.sel?.file ? ed.sel.file.split("/").pop() : "default"; width: Math.min(implicitWidth, 200); onClicked: Theme.pickImage(ed.selected) }
            Block { visible: !!ed.sel?.file; text: "default"; onClicked: Theme.editDesk(ed.selected, { file: "" }) }
            Sep {}
            Label { raw: "NAME" }
            Loader {
                active: parent.visible
                sourceComponent: Field {
                    width: 180
                    placeholder: Quickshell.env("USER") || "name"
                    Component.onCompleted: text = ed.sel?.text ?? ""
                    onTextChanged: if (ed.sel && text !== (ed.sel.text ?? "")) Theme.editDesk(ed.selected, { text: text })
                    onEscaped: stage.forceActiveFocus()
                    onAccepted: stage.forceActiveFocus()
                }
            }
        }

        // countdown: what for + the date
        Frame {
            visible: tools.visible && ed.sel?.key === "countdown"
            x: tools.x
            y: tools.y + tools.height + 4
            Label { raw: "FOR" }
            Loader {
                active: parent.visible
                sourceComponent: Field {
                    width: 160
                    placeholder: "new year"
                    Component.onCompleted: text = ed.sel?.text ?? ""
                    onTextChanged: if (ed.sel && text !== (ed.sel.text ?? "")) Theme.editDesk(ed.selected, { text: text })
                    onEscaped: stage.forceActiveFocus()
                    onAccepted: stage.forceActiveFocus()
                }
            }
            Sep {}
            Label { raw: "DATE" }
            Loader {
                active: parent.visible
                sourceComponent: Field {
                    width: 200
                    placeholder: "2027-01-01 or 2027-01-01 18:30"
                    Component.onCompleted: text = ed.sel?.when ?? ""
                    onTextChanged: if (ed.sel && text !== (ed.sel.when ?? "")) Theme.editDesk(ed.selected, { when: text })
                    onEscaped: stage.forceActiveFocus()
                    onAccepted: stage.forceActiveFocus()
                }
            }
            Block {
                text: "new year"
                onClicked: Theme.editDesk(ed.selected, { when: (new Date().getFullYear() + 1) + "-01-01", text: ed.sel?.text || "new year" })
            }
        }

        // quote: the quotes file
        Frame {
            visible: tools.visible && ed.sel?.key === "quote"
            x: tools.x
            y: tools.y + tools.height + 4
            Label { raw: "QUOTES" }
            Block { text: "edit quotes.txt"; onClicked: Theme.editQuotes() }
            Label { raw: "one per line: words — who"; color: Theme.c.dim }
        }

        // ---- add list for the open category, above the bottom bar
        Frame {
            id: addList
            visible: !!ed.addCat && ed.addCat !== "#layouts"
            x: Math.max(8, Math.min(ed.width - width - 8, bottomBar.x + (catRow.children[ed.deskCatIndex]?.x ?? 0)))
            y: bottomBar.y - height - 6
            Column {
                spacing: 2
                Repeater {
                    // one row per card, its kinds as chips on the right (the row itself adds the first)
                    model: Theme.deskWidgets.filter((w, i, all) => w.cat === ed.addCat && all.findIndex(o => o.key === w.key) === i)
                    Rectangle {
                        id: addRow
                        required property var modelData
                        readonly property var kinds: Theme.deskVariants(modelData.key)
                        width: 360
                        height: 38
                        color: addArea.containsMouse ? Theme.c.bg_alt : "transparent"
                        border.width: addArea.containsMouse ? 1 : 0
                        border.color: Theme.c.fg
                        Column {
                            x: 8
                            anchors.verticalCenter: parent.verticalCenter
                            GradText {
                                raw: "+ " + modelData.name.toLowerCase()
                                font.family: Theme.font; font.pixelSize: 13; color: Theme.c.bright
                            }
                            GradText {
                                raw: "  " + modelData.desc
                                font.family: Theme.font; font.pixelSize: 13; color: Theme.c.dim
                            }
                        }
                        MouseArea {
                            id: addArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: ed.add(modelData)
                        }
                        Row {
                            visible: addRow.kinds.length > 1
                            anchors.right: parent.right
                            anchors.rightMargin: 6
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 2
                            Repeater {
                                model: addRow.kinds.length > 1 ? addRow.kinds : []
                                Block {
                                    required property var modelData
                                    text: modelData.variant
                                    onClicked: ed.add(modelData)
                                }
                            }
                        }
                    }
                }
            }
        }

        // ---- presets: which widget setup this wallpaper shows
        Frame {
            visible: ed.addCat === "#layouts"
            x: Math.max(8, Math.min(ed.width - width - 8, bottomBar.x + layB.x))
            y: bottomBar.y - height - 6
            DeskLayouts { onLeave: stage.forceActiveFocus() }
        }

        // ---- bottom bar: add by category, grid, reset all, done
        Frame {
            id: bottomBar
            visible: !ed.brush      // out of the way: the card may reach under it
            x: (ed.width - width) / 2
            y: Theme.barPos === "bottom" && !Theme.lockMode ? ed.height - barBand.height - height - 24 : ed.height - height - 24

            Row {
                id: catRow
                spacing: 4
                anchors.verticalCenter: parent.verticalCenter
                Repeater {
                    model: Theme.deskCats
                    Block {
                        required property var modelData
                        text: "+ " + modelData.name.toLowerCase()
                        on: ed.addCat === modelData.key
                        onClicked: { ed.addCat = on ? "" : modelData.key; ed.confirmReset = false; }
                    }
                }
            }
            Sep {}
            // lock screen: which step is edited
            Repeater {
                model: Theme.lockMode ? [[1, "step 1: widgets"], [2, "step 2: password"]] : []
                Block {
                    required property var modelData
                    text: modelData[1]
                    on: Theme.lockStep === modelData[0]
                    onClicked: { Theme.lockStep = modelData[0]; ed.selected = ""; ed.addCat = ""; }
                }
            }
            Block {
                id: layB
                visible: !Theme.lockMode
                text: "preset: " + (Theme.deskLayout || "main")
                on: ed.addCat === "#layouts"
                onClicked: { ed.addCat = on ? "" : "#layouts"; ed.selected = ""; ed.confirmReset = false; }
            }
            Block {
                text: "grid"
                on: ed.snap
                onClicked: Theme.set("desk_grid", !ed.snap)
            }
            Block {
                text: ed.confirmReset ? "reset all?" : "reset"
                on: ed.confirmReset
                onClicked: {
                    if (ed.confirmReset) { Theme.resetDesk(); ed.selected = ""; }
                    ed.confirmReset = !ed.confirmReset;
                }
            }
            Sep {}
            Block {
                text: "done"
                on: true
                pad: 14
                onClicked: Theme.deskEdit = false
            }
        }
        Rectangle {
            anchors.horizontalCenter: bottomBar.horizontalCenter
            anchors.bottom: bottomBar.top
            anchors.bottomMargin: 6
            visible: !ed.addCat && !ed.selected
            width: hint.implicitWidth + 16
            height: hint.implicitHeight + 6
            color: Theme.c.outer
            GradText {
                id: hint
                anchors.centerIn: parent
                raw: "drag to move · right-drag or corner to resize · scroll to scale · round handle or r to turn · arrows nudge · del removes · g grid · esc done"
                font.family: Theme.font; font.pixelSize: 13
                color: Theme.c.fg
            }
        }
    }
}
