// desktop widget edit mode (Theme.deskEdit: right-click desktop > edit widgets, `saltator widgets`), one per screen
// over everything: the wallpaper as backdrop, live copies of this screen's cards to drag around, the selected
// card's toolbar (size, scale, opacity, frame, screen, delete) and the add / grid / reset / done bar at the bottom
// positions are saved on drop as distances from the nearest edges (Theme.deskList)
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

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
    property string brush: ""           // "" / "erase" / "restore": painting on the selected card
    property int brushR: 14
    onSelectedChanged: brush = ""
    function undoErase() { if (sel?.erase?.length) Theme.editDesk(selected, { erase: sel.erase.slice(0, -1) }); }
    readonly property bool snap: Theme.settings.desk_grid ?? true
    readonly property int step: 20
    readonly property var sel: selected ? ctx.inst(selected) : null
    readonly property int deskCatIndex: Theme.deskCats.findIndex(c => c.key === addCat)

    function snapV(v) { return snap ? Math.round(v / step) * step : Math.round(v); }
    // save a card's top-left (window coords) as distances from the edges of the screen half it sits in
    function commit(w, x, y, vw, vh, extra) {
        x = Math.max(0, Math.min(width - vw, x));
        y = Math.max(0, Math.min(height - vh, y));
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
                else if (ed.brush) ed.brush = "";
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
            else if (e.key === Qt.Key_G) Theme.set("desk_grid", !ed.snap);
            else return;
            e.accepted = true;
        }

        Rectangle { anchors.fill: parent; color: Theme.c.outer }
        Image {
            anchors.fill: parent
            source: "file://" + Theme.home + "/.local/state/saltator/" + (animFile.loaded ? "anim-frame.png" : "wall.png")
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
                z: sel && ed.brush ? 1 : 0
                required property string modelData
                readonly property var inst: ed.ctx.inst(modelData) ?? {}
                readonly property bool sel: ed.selected === modelData
                readonly property var info: Theme.deskInfo(inst.key)
                // while dragging / resizing: local values, saved on release
                property real dragX: NaN
                property real dragY: NaN
                property real dragW: NaN
                property real dragH: NaN
                readonly property var live: isNaN(dragW) ? inst : Object.assign({}, inst, { w: dragW, h: dragH })

                width: card.width * card.scale
                height: Math.max(40, card.height) * card.scale
                x: isNaN(dragX) ? ed.ctx.placeX(inst, width, ed.width) : dragX
                y: isNaN(dragY) ? ed.ctx.placeY(inst, height, ed.height) : dragY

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

                Rectangle {
                    anchors.fill: parent
                    anchors.margins: -4
                    color: "transparent"
                    border.width: 2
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
                    property real w0
                    property real h0
                    onPressed: m => {
                        ed.selected = slot.modelData;
                        ed.addCat = "";
                        stage.forceActiveFocus();
                        const p = mapToItem(stage, m.x, m.y);
                        sizing = m.button === Qt.RightButton;
                        if (sizing) {
                            grab = p;
                            w0 = card.width;
                            h0 = card.h > 0 ? card.h : card.height;
                            slot.dragX = slot.x;
                            slot.dragY = slot.y;
                        } else {
                            grab = Qt.point(p.x - slot.x, p.y - slot.y);
                        }
                    }
                    onPositionChanged: m => {
                        if (!pressed) return;
                        const p = mapToItem(stage, m.x, m.y);
                        if (sizing) {
                            const s = card.scale;
                            const r = v => ed.snap ? Math.round(v / 10) * 10 : Math.round(v);
                            slot.dragW = Math.max(Theme.deskInfo(card.key).minW ?? 60, Math.min(2400, r(w0 + (p.x - grab.x) / s)));
                            slot.dragH = Math.max(Theme.deskInfo(card.key).minH ?? 40, Math.min(1600, r(h0 + (p.y - grab.y) / s)));
                            return;
                        }
                        slot.dragX = Math.max(0, Math.min(ed.width - slot.width, ed.snapV(p.x - grab.x)));
                        slot.dragY = Math.max(0, Math.min(ed.height - slot.height, ed.snapV(p.y - grab.y)));
                    }
                    onReleased: {
                        if (sizing && !isNaN(slot.dragW))
                            ed.commit(slot.inst, slot.dragX, slot.dragY, slot.width, slot.height, { w: slot.dragW, h: slot.dragH });
                        else if (!sizing && !isNaN(slot.dragX))
                            ed.commit(slot.inst, slot.dragX, slot.dragY, slot.width, slot.height);
                        sizing = false;
                        slot.dragW = NaN;
                        slot.dragH = NaN;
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
                        return [r((m.x + anchors.leftMargin) / card.scale), r((m.y + anchors.topMargin) / card.scale)];
                    }
                    onPressed: m => {
                        stage.forceActiveFocus();
                        // right button does the opposite
                        card.strokeNow = { on: (ed.brush === "erase") === (m.button === Qt.LeftButton),
                            r: Math.round(ed.brushR / card.scale * 10) / 10, p: at(m), b: [card.width, card.height] };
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
                    Rectangle {
                        visible: paint.containsMouse || paint.pressed
                        x: paint.mouseX - ed.brushR; y: paint.mouseY - ed.brushR
                        width: 2 * ed.brushR; height: width; radius: ed.brushR
                        color: "transparent"
                        border.width: 2
                        border.color: ed.brush === "erase" ? Theme.c.bright : Theme.c.mid
                    }
                }

                // bottom-right handle: free width + height, in unscaled card pixels
                Rectangle {
                    visible: slot.sel && !ed.brush
                    x: parent.width + 4 - 7
                    y: parent.height + 4 - 7
                    width: 12; height: 12
                    color: Theme.c.bright
                    border.width: 2
                    border.color: Theme.c.outer
                    MouseArea {
                        anchors.fill: parent
                        anchors.margins: -4
                        cursorShape: Qt.SizeFDiagCursor
                        property point start
                        property real w0
                        property real h0
                        onPressed: m => {
                            start = mapToItem(stage, m.x, m.y);
                            w0 = card.width;
                            h0 = card.h > 0 ? card.h : card.height;
                            // keep the top-left corner still while the size changes
                            slot.dragX = slot.x;
                            slot.dragY = slot.y;
                        }
                        onPositionChanged: m => {
                            if (!pressed) return;
                            const p = mapToItem(stage, m.x, m.y);
                            const s = card.scale;
                            const r = v => ed.snap ? Math.round(v / 10) * 10 : Math.round(v);
                            slot.dragW = Math.max(Theme.deskInfo(card.key).minW ?? 60, Math.min(2400, r(w0 + (p.x - start.x) / s)));
                            slot.dragH = Math.max(Theme.deskInfo(card.key).minH ?? 40, Math.min(1600, r(h0 + (p.y - start.y) / s)));
                        }
                        onReleased: {
                            if (!isNaN(slot.dragW))
                                ed.commit(slot.inst, slot.dragX, slot.dragY, slot.width, slot.height, { w: slot.dragW, h: slot.dragH });
                            slot.dragW = NaN;
                            slot.dragH = NaN;
                            slot.dragX = NaN;
                            slot.dragY = NaN;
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
            x: slot ? Math.max(8, Math.min(ed.width - width - 8, slot.x - 4)) : 0
            y: !slot ? 0 : slot.y + slot.height + 12 + height < bottomBar.y - 8 ? slot.y + slot.height + 12 : Math.max(8, slot.y - 12 - height)

            Label {
                raw: ed.sel ? Theme.deskInfo(ed.sel.key).name.toUpperCase() + (ed.sel.frame ?? true ? "" : " · BARE") : ""
                color: Theme.c.bright
                font.letterSpacing: 1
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
            Label { raw: ed.sel?.bare ? "OPACITY" : "BACKGROUND" }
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
                    ed.commit(s.inst, (ed.width - s.width) / 2, s.y, s.width, s.height);
                }
            }
            Block { text: "erase"; on: !!ed.sel?.erase?.length; onClicked: { ed.brush = "erase"; ed.addCat = ""; } }
            Block { visible: ed.sel?.key === "clock"; text: "test"; on: Theme.clockTest; onClicked: Theme.clockTest = !Theme.clockTest }
            Block { text: "front"; onClicked: ed.toFront(ed.selected) }
            Block { text: "back"; onClicked: ed.toBack(ed.selected) }
            Block {
                text: "reset"
                onClicked: {
                    const info = Theme.deskInfo(ed.sel.key);
                    Theme.editDesk(ed.selected, { w: info.w, h: info.h || 0, scale: 1, opacity: 1, frame: ed.sel.bare ? false : info.preset?.frame ?? true });
                }
            }
            Block {
                text: "delete"
                onClicked: { Theme.removeDesk(ed.selected); ed.selected = ""; }
            }
        }
        // the eraser's own toolbar, in the same place
        Frame {
            id: eraseBar
            visible: !!s && !!ed.sel && ed.brush !== ""
            readonly property Item s: tools.slot
            // never on the card if there's room: under it, above it, else beside it
            readonly property bool below: !!s && s.y + s.height + 12 + height < ed.height - 8
            readonly property bool above: !!s && s.y - 12 - height > 8
            readonly property bool beside: !below && !above
            readonly property real sx: !s ? 0 : s.x + s.width + 12 + width < ed.width - 8 ? s.x + s.width + 12 : s.x - 12 - width
            x: s ? Math.max(8, Math.min(ed.width - width - 8, beside ? sx : s.x - 4)) : 0
            y: !s ? 0 : below ? s.y + s.height + 12 : above ? s.y - 12 - height : Math.round((ed.height - height) / 2)
            Label { visible: Theme.wallMoves; raw: "erasing doesn't work on video wallpapers"; color: Theme.c.fg }
            Block { visible: !Theme.wallMoves; text: "erase"; on: ed.brush === "erase"; onClicked: ed.brush = "erase" }
            Block { visible: !Theme.wallMoves; text: "bring back"; on: ed.brush === "restore"; onClicked: ed.brush = "restore" }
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
            visible: tools.visible && ed.sel?.key === "text"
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

        // ---- add list for the open category, above the bottom bar
        Frame {
            id: addList
            visible: !!ed.addCat && ed.addCat !== "#layouts"
            x: Math.max(8, Math.min(ed.width - width - 8, bottomBar.x + (catRow.children[ed.deskCatIndex]?.x ?? 0)))
            y: bottomBar.y - height - 6
            Column {
                spacing: 2
                Repeater {
                    model: Theme.deskWidgets.filter(w => w.cat === ed.addCat)
                    Rectangle {
                        required property var modelData
                        width: 300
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
            y: Theme.barPos === "bottom" ? ed.height - barBand.height - height - 24 : ed.height - height - 24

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
            Block {
                id: layB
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
                raw: "drag to move · right-drag or corner to resize · scroll to scale · arrows nudge · del removes · g grid · esc done"
                font.family: Theme.font; font.pixelSize: 13
                color: Theme.c.fg
            }
        }
    }
}
