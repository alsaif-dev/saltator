// app dock on an edge of each screen (settings dock_position: bottom | top | left | right): pinned apps (settings dock_apps, desktop entry ids) then running ones.
// click: open, or focus (again: next window of that app); middle click: new window; right-click: pin / move / close.
// settings dock: auto (on an empty screen, or touch its screen edge) | always | off
// windows: Umbriel via `umbriel subscribe windows` (shell.qml passes them in), niri / sway / Hyprland via
// the wlr foreign-toplevel list
import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets

PanelWindow {
    id: dock

    required property var modelData
    property var wins: []           // Umbriel's window list, [] elsewhere
    property bool paused: false     // game mode
    screen: modelData

    readonly property string mode: ["always", "off"].includes(Theme.settings.dock) ? Theme.settings.dock : "auto"
    visible: mode !== "off" && !paused

    readonly property bool umb: Theme.compositor === "umbriel"
    // one shape for both sources: { id, app, title, active, output, shown, full, tl }
    readonly property var windows: umb
        ? wins.map(w => ({ id: w.id, app: w.app_id || "", title: w.title || "", active: !!w.active, output: w.output,
            shown: !!w.visible, full: !!w.fullscreen, tl: null }))
        : ToplevelManager.toplevels.values.map(t => ({ id: "", app: t.appId || "", title: t.title || "", active: t.activated,
            output: t.screens.length ? t.screens[0].name : "", shown: true, full: t.fullscreen, tl: t }))

    // pins: settings, or the most launched apps until the first pin / unpin
    readonly property var pins: Theme.dockPins
    readonly property var items: {
        DesktopEntries.applications.values.length;
        const out = [];
        for (const id of pins) {
            const e = DesktopEntries.byId(id);
            if (e) out.push({ key: id, entry: e, pinned: true, wins: [] });
        }
        for (const w of windows) {
            if (!w.app) continue;
            const e = DesktopEntries.heuristicLookup(w.app);
            const key = e ? e.id : "app:" + w.app;
            let it = out.find(i => i.key === key);
            if (!it) { it = { key: key, entry: e, pinned: false, wins: [], app: w.app }; out.push(it); }
            it.wins.push(w);
        }
        return out;
    }

    function setPins(list) { Theme.setDockPins(list); }
    function pin(it) { if (it.entry && !pins.includes(it.entry.id)) setPins(pins.concat([it.entry.id])); }
    function unpin(it) { setPins(pins.filter(p => p !== it.key)); }
    function move(it, d) {
        const p = pins.slice(), i = p.indexOf(it.key), j = i + d;
        if (i < 0 || j < 0 || j >= p.length) return;
        p.splice(i, 1);
        p.splice(j, 0, it.key);
        setPins(p);
    }
    // the bar runs with QT_QUICK_BACKEND=software: keep it out of launched apps (same as the launcher)
    function launch(e) {
        if (!e) return;
        Theme.bumpLaunch(e.id);
        const clean = c => ["env", "-u", "QT_QUICK_BACKEND"].concat(c);
        if (e.runInTerminal) Quickshell.execDetached(clean(["foot"].concat(e.command)));
        else Quickshell.execDetached({ command: clean(e.command), workingDirectory: e.workingDirectory });
    }
    function focus(w) {
        if (w.tl) w.tl.activate();
        else Quickshell.execDetached(["umbriel", "msg", "window-focus", w.id]);
    }
    function close(w) {
        if (w.tl) w.tl.close();
        else Quickshell.execDetached(["umbriel", "msg", "window-close", w.id]);
    }
    function activate(it) {
        if (!it.wins.length) { launch(it.entry); return; }
        // focused already: step to its next window
        const i = it.wins.findIndex(w => w.active);
        focus(it.wins[i >= 0 ? (i + 1) % it.wins.length : 0]);
    }

    // auto: up on a screen with no windows (Umbriel knows which are visible), or while the mouse is at it
    readonly property bool emptyHere: umb && !windows.some(w => w.output === modelData.name && w.shown)
    readonly property bool fullHere: windows.some(w => w.output === modelData.name && w.shown && w.full)
    property bool hot: false
    readonly property bool open: !fullHere && (mode === "always" || hot || menu.active || emptyHere)
    Timer { id: cool; interval: 600; onTriggered: dock.hot = false }

    // looks: settings dock_icon (px), dock_opacity (%), dock_radius (px), dock_outline, dock_ticks
    readonly property int iconPx: Theme.dockIcon
    readonly property int cell: iconPx + 12
    readonly property real alpha: Math.max(0, Math.min(100, Theme.settings.dock_opacity ?? 72)) / 100
    readonly property int radius: Math.max(0, Math.min(40, Theme.settings.dock_radius ?? 18))
    readonly property bool outline: Theme.settings.dock_outline ?? true
    readonly property bool ticks: Theme.settings.dock_ticks ?? true
    readonly property string pos: Theme.dockPos
    readonly property bool side: pos === "left" || pos === "right"   // icons stack top to bottom
    // the bar is on the same edge of this screen: the dock sits past it
    readonly property bool byBar: Theme.barPos === pos && Theme.barOn(modelData.name)
    readonly property int lift: byBar ? Theme.barGap + Theme.barThick + 8 : 8
    readonly property int tipRoom: side ? 240 : 28   // for the app name, on the inner side of the dock

    anchors.bottom: pos === "bottom"
    anchors.top: pos === "top"
    anchors.left: pos === "left"
    anchors.right: pos === "right"
    implicitWidth: side ? tipRoom + panel.width + lift : Math.max(panel.width, 200) + 40
    implicitHeight: side ? Math.max(panel.height, 200) + 40 : tipRoom + panel.height + lift
    color: "transparent"
    // -1: placed from the screen edge itself, not above the bar's zone (lift already clears the bar)
    exclusiveZone: mode === "always" && !byBar ? Theme.dockRoom : -1
    WlrLayershell.namespace: "saltator-dock"
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    // hidden: only a 3px strip on the screen edge takes the mouse; open by hover: the dock and the way to the edge;
    // open on its own (empty screen): just the dock, the bar next to it stays clickable
    mask: Region { item: !dock.open ? edge : dock.hot ? reach : panel }

    Item {
        id: edge
        x: dock.pos === "left" ? 0 : dock.pos === "right" ? dock.width - 3 : panel.x
        y: dock.pos === "top" ? 0 : dock.pos === "bottom" ? dock.height - 3 : panel.y
        width: dock.side ? 3 : panel.width
        height: dock.side ? panel.height : 3
    }
    Item {
        id: reach
        x: dock.pos === "left" ? 0 : panel.x
        y: dock.pos === "top" ? 0 : panel.y
        width: dock.pos === "left" ? panel.x + panel.width : dock.pos === "right" ? dock.width - panel.x : panel.width
        height: dock.pos === "top" ? panel.y + panel.height : dock.pos === "bottom" ? dock.height - panel.y : panel.height
    }

    HoverHandler {
        onHoveredChanged: {
            if (hovered) { cool.stop(); dock.hot = true; }
            else cool.restart();
        }
    }

    // name of the hovered app, on the inner side of the dock
    Rectangle {
        visible: tip.label !== "" && dock.open && !menu.active
        x: dock.pos === "left" ? panel.x + panel.width + 6 : dock.pos === "right" ? panel.x - width - 6
            : Math.max(0, Math.min(dock.width - width, tip.cx - width / 2))
        y: dock.side ? tip.cy - height / 2 : dock.pos === "top" ? panel.y + panel.height + 4 : panel.y - height - 4
        width: Math.min(tip.implicitWidth + 16, dock.side ? dock.tipRoom - 6 : dock.width); height: 22
        clip: true
        radius: 8
        color: Theme.c.fg
        GradText { id: tip; property real cx: 0; property real cy: 0; property string label: ""; anchors.centerIn: parent; raw: label; grad: false
            font.family: Theme.font; font.pixelSize: 13; color: Theme.c.bg }
    }

    Rectangle {
        id: panel
        // centered along the edge, slides off it when hidden
        x: dock.pos === "left" ? (dock.open ? dock.lift : -width - 4)
            : dock.pos === "right" ? (dock.open ? dock.tipRoom : dock.width + 4) : Math.round((dock.width - width) / 2)
        y: dock.pos === "top" ? (dock.open ? dock.lift : -height - 4)
            : dock.pos === "bottom" ? (dock.open ? dock.tipRoom : dock.height + 4) : Math.round((dock.height - height) / 2)
        Behavior on x { enabled: dock.side; NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
        Behavior on y { enabled: !dock.side; NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
        width: row.width + 12
        height: row.height + 12
        radius: Math.min(dock.radius, (dock.cell + 12) / 2)
        color: Qt.alpha(Theme.c.bg, dock.alpha)
        border.width: dock.outline ? 1 : 0
        border.color: Qt.alpha(Theme.c.fg, 0.18)
        GradText {
            visible: dock.items.length === 0 && !dock.side
            anchors.centerIn: parent
            raw: "open apps show up here"
            font.family: Theme.font; font.pixelSize: 13; color: Theme.c.mid
        }
        Grid {
            id: row
            x: 6; y: 6
            columns: dock.side ? 1 : Math.max(1, dock.items.length)
            height: dock.items.length ? implicitHeight : dock.cell
            width: dock.items.length || !dock.side ? implicitWidth : dock.cell
            spacing: 2
            Repeater {
                model: dock.items
                Item {
                    id: slot
                    required property var modelData
                    required property int index
                    readonly property var it: modelData
                    readonly property bool active: it.wins.some(w => w.active)
                    readonly property string name: it.entry ? it.entry.name : it.app
                    readonly property string style: Theme.settings.launcher_icons || "letters"
                    width: dock.cell; height: dock.cell

                    // gap between pinned and running-only apps
                    Rectangle {
                        visible: !slot.it.pinned && slot.index > 0 && dock.items[slot.index - 1].pinned
                        x: dock.side ? 12 : -2; y: dock.side ? -2 : 12
                        width: dock.side ? dock.cell - 24 : 1; height: dock.side ? 1 : dock.cell - 24
                        color: Qt.alpha(Theme.c.fg, 0.3)
                    }
                    Rectangle {
                        anchors.fill: parent
                        anchors.margins: 1
                        radius: Math.min(12, dock.radius * 0.7)
                        color: area.containsMouse ? Qt.alpha(Theme.c.fg, 0.14) : slot.active ? Qt.alpha(Theme.c.fg, 0.07) : "transparent"
                    }
                    IconImage {
                        visible: slot.style === "color"
                        anchors.centerIn: parent
                        implicitSize: dock.iconPx
                        source: visible ? Quickshell.iconPath(slot.it.entry?.icon ?? slot.it.app, "application-x-executable") : ""
                    }
                    TintIcon {
                        visible: slot.style === "tinted"
                        anchors.centerIn: parent
                        size: dock.iconPx
                        source: visible ? (slot.it.entry?.icon || slot.it.app || "application-x-executable") : ""
                    }
                    Rectangle {
                        visible: slot.style !== "color" && slot.style !== "tinted"
                        anchors.centerIn: parent
                        width: dock.iconPx - 4; height: dock.iconPx - 4
                        radius: Math.min(9, dock.radius * 0.5)
                        color: Qt.alpha(Theme.c.fg, 0.1)
                        GradText {
                            anchors.centerIn: parent
                            raw: {
                                const w = slot.name.split(/[\s\-_.]+/).filter(x => /^[A-Za-z0-9\u00C0-\uFFFF]/.test(x));
                                return (w.length > 1 ? w[0][0] + w[1][0] : (w[0] || "?").slice(0, 2)).toUpperCase();
                            }
                            font.family: Theme.font; font.pixelSize: 13; font.bold: true; color: Theme.c.fg
                        }
                    }
                    // one tick per window (up to 3), the focused app's ticks long and bright; on the screen edge side
                    Grid {
                        visible: dock.ticks
                        columns: dock.side ? 1 : 3
                        x: dock.pos === "left" ? 1 : dock.pos === "right" ? slot.width - width - 1 : Math.round((slot.width - width) / 2)
                        y: dock.pos === "top" ? 1 : dock.pos === "bottom" ? slot.height - height - 1 : Math.round((slot.height - height) / 2)
                        spacing: 3
                        Repeater {
                            model: Math.min(3, slot.it.wins.length)
                            Rectangle {
                                readonly property int len: slot.active ? 12 : 4
                                width: dock.side ? 3 : len; height: dock.side ? len : 3
                                radius: 1.5
                                color: slot.active ? Theme.c.bright : Qt.alpha(Theme.c.fg, 0.55)
                            }
                        }
                    }
                    MouseArea {
                        id: area
                        anchors.fill: parent
                        hoverEnabled: true
                        acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
                        cursorShape: Qt.PointingHandCursor
                        onContainsMouseChanged: if (containsMouse) {
                            tip.label = slot.name;
                            const p = slot.mapToItem(dock.contentItem, slot.width / 2, slot.height / 2);
                            tip.cx = p.x; tip.cy = p.y;
                        } else if (tip.label === slot.name) tip.label = ""
                        onClicked: m => {
                            if (m.button === Qt.MiddleButton) dock.launch(slot.it.entry);
                            else if (m.button === Qt.RightButton) {
                                menu.target = slot.it;
                                const p = slot.mapToItem(dock.contentItem, slot.width / 2, slot.height / 2);
                                menu.cx = p.x; menu.cy = p.y;
                                menu.active = true;
                            } else dock.activate(slot.it);
                        }
                    }
                }
            }
        }
    }

    // right-click menu: its own popup on the inner side of the dock
    LazyLoader {
        id: menu
        property var target: null
        property real cx: 0
        property real cy: 0
        active: false
        PopupWindow {
            id: pop
            anchor.window: dock
            anchor.rect.x: dock.pos === "left" ? panel.x + panel.width + 6 : dock.pos === "right" ? panel.x - implicitWidth - 6
                : Math.max(0, menu.cx - implicitWidth / 2)
            anchor.rect.y: dock.side ? menu.cy - implicitHeight / 2
                : dock.pos === "top" ? panel.y + panel.height + 6 : panel.y - implicitHeight - 6
            implicitWidth: col.width + 8
            implicitHeight: col.height + 8
            visible: true
            color: "transparent"
            readonly property var it: menu.target
            readonly property bool canMove: it.pinned
            Rectangle {
                anchors.fill: parent
                radius: 12
                color: Qt.alpha(Theme.c.bg, 0.92)
                border.width: 1
                border.color: Qt.alpha(Theme.c.fg, 0.25)
                HoverHandler { onHoveredChanged: if (!hovered) shut.restart(); else shut.stop() }
                Timer { id: shut; interval: 900; onTriggered: menu.active = false }
                Column {
                    id: col
                    x: 4; y: 4
                    padding: 4
                    spacing: 2
                    Repeater {
                        model: [
                            { t: pop.it.entry ? "new window" : "", f: () => dock.launch(pop.it.entry) },
                            { t: pop.it.pinned ? "unpin" : pop.it.entry ? "pin" : "", f: () => pop.it.pinned ? dock.unpin(pop.it) : dock.pin(pop.it) },
                            { t: pop.canMove ? (dock.side ? "↑ move up" : "← move left") : "", f: () => dock.move(pop.it, -1) },
                            { t: pop.canMove ? (dock.side ? "↓ move down" : "move right →") : "", f: () => dock.move(pop.it, 1) },
                            { t: pop.it.wins.length ? (pop.it.wins.length > 1 ? "close all" : "close") : "", f: () => pop.it.wins.forEach(w => dock.close(w)) },
                            { t: "edit dock…", f: () => { Theme.settingsPage = "launcher"; if (!Theme.settingsOpen) Theme.toggle("settings", dock.modelData.name); } },
                        ].filter(o => o.t)
                        Block {
                            required property var modelData
                            width: Math.max(implicitWidth, 120)
                            text: modelData.t
                            onClicked: { modelData.f(); menu.active = false; }
                        }
                    }
                }
            }
        }
    }
}
