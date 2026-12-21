// app dock at the bottom of each screen: pinned apps (settings dock_apps, desktop entry ids) then running ones.
// click: open, or focus (again: next window of that app); middle click: new window; right-click: pin / move / close.
// settings dock: auto (on an empty screen, or touch the bottom edge) | always | off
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
    readonly property var pins: {
        DesktopEntries.applications.values.length;   // re-run once entries load
        if (Array.isArray(Theme.settings.dock_apps)) return Theme.settings.dock_apps;
        return Object.entries(Theme.launchCounts).sort((a, b) => b[1] - a[1]).map(e => e[0])
            .filter(id => !!DesktopEntries.byId(id)).slice(0, 6);
    }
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

    function setPins(list) { Theme.set("dock_apps", list); }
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
    readonly property int lift: Theme.barPos === "bottom" ? Theme.barGap + Theme.barThick + 8 : 8
    readonly property int tipH: 28

    anchors.bottom: true
    implicitWidth: Math.max(panel.width, 200) + 40
    implicitHeight: tipH + panel.height + lift
    color: "transparent"
    // -1: placed from the screen edge itself, not above the bar's zone (lift already clears the bar)
    exclusiveZone: mode === "always" && Theme.barPos !== "bottom" ? Theme.dockRoom : -1
    WlrLayershell.namespace: "saltator-dock"
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    // hidden: only a 3px strip on the screen edge takes the mouse; open by hover: the dock and the way down to it;
    // open on its own (empty screen): just the dock, the bar under it stays clickable
    mask: Region { item: !dock.open ? edge : dock.hot ? reach : panel }

    Item { id: edge; x: panel.x; width: panel.width; y: dock.height - 3; height: 3 }
    Item { id: reach; x: panel.x; width: panel.width; y: panel.y; height: dock.height - panel.y }

    HoverHandler {
        onHoveredChanged: {
            if (hovered) { cool.stop(); dock.hot = true; }
            else cool.restart();
        }
    }

    // name of the hovered app, above the dock
    Rectangle {
        visible: tip.label !== "" && dock.open && !menu.active
        x: Math.max(0, Math.min(dock.width - width, tip.cx - width / 2))
        y: panel.y - height - 4
        width: tip.implicitWidth + 16; height: 22
        radius: 8
        color: Theme.c.fg
        GradText { id: tip; property real cx: 0; property string label: ""; anchors.centerIn: parent; raw: label; grad: false
            font.family: Theme.font; font.pixelSize: 13; color: Theme.c.bg }
    }

    Rectangle {
        id: panel
        anchors.horizontalCenter: parent.horizontalCenter
        y: dock.open ? dock.tipH : dock.height + 4
        Behavior on y { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
        width: row.width + 12
        height: dock.cell + 12
        radius: Math.min(dock.radius, height / 2)
        color: Qt.alpha(Theme.c.bg, dock.alpha)
        border.width: dock.outline ? 1 : 0
        border.color: Qt.alpha(Theme.c.fg, 0.18)
        GradText {
            visible: dock.items.length === 0
            anchors.centerIn: parent
            raw: "open apps show up here"
            font.family: Theme.font; font.pixelSize: 13; color: Theme.c.mid
        }
        Row {
            id: row
            x: 6; y: 6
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
                        x: -2; y: 12; width: 1; height: dock.cell - 24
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
                    // one tick per window (up to 3), the focused app's ticks wide and bright
                    Row {
                        visible: dock.ticks
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 1
                        spacing: 3
                        Repeater {
                            model: Math.min(3, slot.it.wins.length)
                            Rectangle {
                                width: slot.active ? 12 : 4; height: 3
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
                            tip.cx = slot.mapToItem(dock.contentItem, slot.width / 2, 0).x;
                        } else if (tip.label === slot.name) tip.label = ""
                        onClicked: m => {
                            if (m.button === Qt.MiddleButton) dock.launch(slot.it.entry);
                            else if (m.button === Qt.RightButton) {
                                menu.target = slot.it;
                                menu.cx = slot.mapToItem(dock.contentItem, slot.width / 2, 0).x;
                                menu.active = true;
                            } else dock.activate(slot.it);
                        }
                    }
                }
            }
        }
    }

    // right-click menu: its own popup above the dock
    LazyLoader {
        id: menu
        property var target: null
        property real cx: 0
        active: false
        PopupWindow {
            id: pop
            anchor.window: dock
            anchor.rect.x: Math.max(0, menu.cx - implicitWidth / 2)
            anchor.rect.y: panel.y - implicitHeight - 6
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
                            { t: pop.canMove ? "← move left" : "", f: () => dock.move(pop.it, -1) },
                            { t: pop.canMove ? "move right →" : "", f: () => dock.move(pop.it, 1) },
                            { t: pop.it.wins.length ? (pop.it.wins.length > 1 ? "close all" : "close") : "", f: () => pop.it.wins.forEach(w => dock.close(w)) },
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
