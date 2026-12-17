// settings app: a normal window (Mod+Comma / `saltator settings` / SET in the panel) with a page sidebar —
// bar + desktop layout editors (drag widgets between zones), wallpaper & matugen, launcher, lock screen, idle
// Umbriel floats it by title ("saltator settings" window_rule in config.toml)
import QtQuick
import Quickshell
import Quickshell.Io

// created only while open (LazyLoader): toggling a live FloatingWindow's visibility crashed quickshell
LazyLoader {
    active: Theme.settingsOpen

FloatingWindow {
    id: app

    title: "saltator settings"
    implicitWidth: 1000
    implicitHeight: 680
    minimumSize: Qt.size(760, 480)
    color: Theme.c.outer
    visible: true

    // closed by the compositor (Mod+Q etc.): drop the loader after this handler returns
    onVisibleChanged: if (!visible) Qt.callLater(() => Theme.settingsOpen = false)
    Component.onCompleted: { listProc.running = true; root.forceActiveFocus(); }

    readonly property var pages: [
        { id: "bar", name: "Bar" },
        { id: "desktop", name: "Desktop widgets" },
        { id: "wallpaper", name: "Wallpaper & colors" },
        { id: "launcher", name: "Launcher" },
        { id: "lock", name: "Lock screen" },
        { id: "notifs", name: "Notifications" },
        { id: "idle", name: "Idle" },
        { id: "about", name: "Keys & about" },
    ]
    property string dragName: ""   // layout editor chip being dragged (drawn as the ghost)
    property string catOpen: ""    // launcher category whose "add apps" list is showing
    // installed apps for the category editor, one per name + command (same as the launcher)
    readonly property var desktopApps: {
        const seen = {};
        return DesktopEntries.applications.values.filter(a => {
            if (a.noDisplay) return false;
            const k = a.name + "\n" + a.execString;
            if (seen[k]) return false;
            return seen[k] = true;
        }).sort((a, b) => a.name.localeCompare(b.name));
    }
    readonly property string page: pages.some(p => p.id === Theme.settingsPage) ? Theme.settingsPage : "bar"
    // sidebar search: every page shows at once, cut down to the rows whose words match
    property string query: ""
    function match(str) {
        const hay = String(str).toLowerCase();
        return query.toLowerCase().split(/\s+/).filter(w => w).every(w => hay.includes(w));
    }

    // ---- wallpaper / matugen state (same as the old popup)
    property var apps: []          // installed apptheme apps: [{id, name}]
    property string style: "duotone"
    property bool dirty: false     // app colors changed since last apply
    readonly property string apptheme: Theme.home + "/.local/share/serpantinum/src/scripts/theming/apptheme.py"

    FileView {
        id: styleFile
        path: Theme.home + "/.local/state/saltator/style"
        onLoaded: app.style = text().trim() === "original" ? "original" : "duotone"
    }
    Process {
        id: listProc
        command: ["python3", "-I", app.apptheme, "list"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const d = JSON.parse(text);
                    app.apps = (d.apps || d).filter(a => a.installed).map(a => ({ id: a.id, name: a.name || a.id }));
                } catch (e) {}
            }
        }
    }
    function toggleApp(id) {
        const off = Theme.settings.disabled_apps || [];
        Theme.set("disabled_apps", off.includes(id) ? off.filter(x => x !== id) : off.concat([id]));
        dirty = true;
    }

    // ---- shared bits
    component Heading: GradText {
        visible: !app.query
        font.family: Theme.font
        font.pixelSize: 13
        font.letterSpacing: 2
        color: Theme.c.mid
    }
    component Hint: GradText {
        visible: !app.query
        width: parent ? parent.width : 0
        wrapMode: Text.WordWrap
        font.family: Theme.font
        font.pixelSize: 13
        color: Theme.c.dim
    }

    // one setting: name + description on the left, its control on the right
    component SettingRow: Rectangle {
        id: row
        property string title
        property string desc
        default property alias control: ctl.data
        // extra words the search finds this row by
        property string tags: ""
        readonly property bool matched: !app.query || app.match(title + " " + desc + " " + tags)
        visible: matched
        width: parent ? parent.width : 0
        height: Math.max(46, texts.implicitHeight + 18)
        color: Theme.c.bg_alt

        Column {
            id: texts
            anchors.left: parent.left
            anchors.leftMargin: 14
            anchors.right: ctl.left
            anchors.rightMargin: 14
            anchors.verticalCenter: parent.verticalCenter
            spacing: 2
            GradText { raw: row.title; font.family: Theme.font; font.pixelSize: 13; color: Theme.c.bright }
            GradText {
                visible: !!row.desc
                width: parent.width
                wrapMode: Text.WordWrap
                raw: row.desc
                font.family: Theme.font; font.pixelSize: 13; color: Theme.c.dim
            }
        }
        Row {
            id: ctl
            anchors.right: parent.right
            anchors.rightMargin: 12
            anchors.verticalCenter: parent.verticalCenter
            spacing: 4
        }
    }

    // one settings page: shown when picked, or while searching if any row in it matches
    component Page: Column {
        id: pg
        property string pid
        readonly property bool hits: {
            if (!app.query) return false;
            for (const c of children) if (c.matched === true) return true;
            return false;
        }
        visible: app.query ? hits : app.page === pid
        width: parent.width
        spacing: 8
        // page name above its results while searching; click to go there
        Block {
            visible: !!app.query
            pad: 0
            color: "transparent"
            border.width: 0
            text: ((app.pages.find(p => p.id === pg.pid) || {}).name ?? "").toUpperCase() + "  →"
            onClicked: { Theme.settingsPage = pg.pid; search.clear(); }
        }
    }

    // one launcher category: its apps (click to take out) + a searchable list to add more
    component CategoryBox: Rectangle {
        visible: !app.query
        id: box
        required property var modelData
        required property int index
        readonly property bool adding: app.catOpen === modelData.name
        readonly property var members: modelData.apps.map(id => app.desktopApps.find(a => a.id === id)).filter(a => !!a)
        readonly property var candidates: {
            const q = addField.text.trim().toLowerCase();
            return app.desktopApps.filter(a => !modelData.apps.includes(a.id) && (!q || a.name.toLowerCase().includes(q))).slice(0, 30);
        }
        width: parent ? parent.width : 0
        height: boxCol.implicitHeight + 24
        color: Theme.c.bg_alt

        Column {
            id: boxCol
            x: 12; y: 12
            width: parent.width - 24
            spacing: 8

            Item {
                width: parent.width
                height: 24
                GradText {
                    anchors.verticalCenter: parent.verticalCenter
                    raw: box.modelData.name + "   ·   " + box.members.length + (box.members.length === 1 ? " app" : " apps")
                    font.family: Theme.font; font.pixelSize: 13; color: Theme.c.bright
                }
                Row {
                    anchors.right: parent.right
                    spacing: 4
                    Block {
                        text: box.adding ? "done" : "+ apps"
                        on: box.adding
                        onClicked: app.catOpen = box.adding ? "" : box.modelData.name
                    }
                    Block {
                        text: "↑"
                        dimmed: box.index === 0
                        onClicked: if (box.index > 0) Theme.editCategory(box.index, (c, l) => l.splice(box.index - 1, 0, l.splice(box.index, 1)[0]))
                    }
                    Block {
                        text: "↓"
                        dimmed: box.index === Theme.categories.length - 1
                        onClicked: if (box.index < Theme.categories.length - 1) Theme.editCategory(box.index, (c, l) => l.splice(box.index + 1, 0, l.splice(box.index, 1)[0]))
                    }
                    Block {
                        id: del
                        property bool armed: false
                        text: armed ? "sure?" : "delete"
                        on: armed
                        onClicked: armed ? Theme.editCategory(box.index, (c, l) => l.splice(box.index, 1)) : (armed = true)
                        Timer { running: del.armed; interval: 3000; onTriggered: del.armed = false }
                    }
                }
            }

            GradText {
                visible: box.members.length === 0
                raw: "empty — press + apps"
                font.family: Theme.font; font.pixelSize: 13; color: Theme.c.dim
            }
            Flow {
                width: parent.width
                spacing: 6
                Repeater {
                    model: box.members
                    Block {
                        required property var modelData
                        text: modelData.name + "  ×"
                        on: true
                        onClicked: Theme.editCategory(box.index, c => c.apps = c.apps.filter(id => id !== modelData.id))
                    }
                }
            }

            // add apps
            Column {
                visible: box.adding
                width: parent.width
                spacing: 6
                Field {
                    id: addField
                    width: 260
                    implicitHeight: 28
                    placeholder: "filter apps..."
                }
                Flow {
                    width: parent.width
                    spacing: 6
                    Repeater {
                        model: box.adding ? box.candidates : []
                        Block {
                            required property var modelData
                            text: "+ " + modelData.name
                            onClicked: Theme.editCategory(box.index, c => c.apps.push(modelData.id))
                        }
                    }
                }
            }
        }
    }

    // segmented choice bound to a settings key
    component Choice: Row {
        id: choice
        property string key
        property var options: []
        property var labels: options
        property var fallback: options[0]
        spacing: 4
        Repeater {
            model: choice.options.length
            Block {
                required property int index
                text: String(choice.labels[index])
                on: (Theme.settings[choice.key] ?? choice.fallback) === choice.options[index]
                onClicked: Theme.set(choice.key, choice.options[index])
            }
        }
    }
    component Toggle: Block {
        property string key
        property bool fallback: true
        readonly property bool value: Theme.settings[key] ?? fallback
        width: 56
        text: value ? "ON" : "OFF"
        on: value
        onClicked: Theme.set(key, !value)
    }

    // a widget in the layout editor; placed = sitting in a zone (inverted)
    component Chip: Rectangle {
        id: chip
        property var editor
        property string chipKey
        property bool placed: false
        readonly property var w: editor ? editor.info(chipKey) : { name: chipKey, desc: "" }
        readonly property bool dragging: !!editor && editor.dragKey === chipKey
        implicitWidth: chipText.implicitWidth + 24
        implicitHeight: 28
        color: placed ? Theme.c.fg : "transparent"
        border.width: placed ? 0 : 1
        border.color: chipArea.containsMouse ? Theme.c.bright : Theme.c.dim
        opacity: dragging ? 0.3 : 1

        GradText {
            id: chipText
            anchors.centerIn: parent
            raw: chip.w.name
            font.family: Theme.font
            font.pixelSize: 13
            color: chip.placed ? Theme.c.bg : Theme.c.fg
        }
        MouseArea {
            id: chipArea
            anchors.fill: parent
            hoverEnabled: true
            preventStealing: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            cursorShape: chip.dragging ? Qt.ClosedHandCursor : Qt.OpenHandCursor
            property point start
            onEntered: editor.hint = chip.w.name + " — " + chip.w.desc
            onExited: if (!pressed) editor.hint = ""
            onPressed: m => start = Qt.point(m.x, m.y)
            onPositionChanged: m => {
                if (!pressed || !(pressedButtons & Qt.LeftButton)) return;
                if (!chip.dragging && Math.abs(m.x - start.x) + Math.abs(m.y - start.y) < 5) return;
                const p = mapToItem(overlay, m.x, m.y);
                editor.dragKey = chip.chipKey;
                ghost.x = p.x - ghost.width / 2;
                ghost.y = p.y - ghost.height / 2;
                editor.hover = editor.zoneAt(p);
            }
            onReleased: m => {
                if (chip.dragging) {
                    const key = chip.chipKey;
                    const p = mapToItem(overlay, m.x, m.y);
                    editor.dragKey = "";
                    editor.hover = "";
                    editor.drop(key, p);
                } else if (m.button === Qt.RightButton) {
                    if (chip.placed) Theme.place(editor.kind, chip.chipKey, "", -1);
                } else if (!chip.placed) {
                    editor.add(chip.chipKey);
                }
            }
        }
    }

    // one drop box of the layout editor (zone name, or "available")
    component Zone: Rectangle {
        id: zone
        property var editor
        property string name
        property string label
        property var keys: []
        property alias flow: flow
        implicitHeight: Math.max(96, flow.implicitHeight + 40)
        color: Theme.c.bg_alt
        readonly property bool hot: !!editor && editor.hover === name
        border.width: hot ? 2 : 1
        border.color: hot ? Theme.c.bright : Theme.c.dim
        Component.onCompleted: editor.frames[name] = zone

        Heading { x: 12; y: 10; raw: zone.label; font.pixelSize: 13 }
        GradText {
            visible: zone.keys.length === 0
            anchors.centerIn: parent
            raw: zone.name === "available" ? "everything is placed" : "drop widgets here"
            font.family: Theme.font; font.pixelSize: 13; color: Theme.c.dim
        }
        Flow {
            id: flow
            x: 12; y: 30
            width: parent.width - 24
            spacing: 6
            Repeater {
                model: zone.keys
                Chip {
                    required property string modelData
                    editor: zone.editor
                    chipKey: modelData
                    placed: zone.name !== "available"
                }
            }
        }
    }

    // ---- layout editor: Available + one box per zone; drag chips between them
    // click an available chip to add it to its usual zone, right-click a placed chip to take it off
    component LayoutEditor: Column {
        visible: !app.query
        id: ed
        property string kind            // bar_layout | desktop_layout
        property var zones: []          // ["left", "center", "right"]
        property var catalog: []        // Theme.barWidgets / Theme.deskWidgets
        property string dragKey: ""
        property string hover: ""       // zone under the dragged chip ("available" = off)
        property string hint: ""
        property var frames: ({})
        onDragKeyChanged: app.dragName = dragKey ? info(dragKey).name : ""
        readonly property var current: Theme.layout(kind)
        readonly property var unused: catalog.filter(w => !Object.values(current).some(l => l.includes(w.key)))
        function info(key) { return catalog.find(w => w.key === key) || { key: key, name: key, desc: "" }; }

        width: parent ? parent.width : 0
        spacing: 8

        function zoneAt(p) {
            for (const z of ["available"].concat(zones)) {
                const f = frames[z];
                if (!f) continue;
                const q = f.mapFromItem(overlay, p.x, p.y);
                if (q.x >= 0 && q.y >= 0 && q.x <= f.width && q.y <= f.height) return z;
            }
            return "";
        }
        // insertion index = placed chips (minus the dragged one) that come before the drop point
        function indexAt(zone, p) {
            const flow = frames[zone].flow;
            const q = flow.mapFromItem(overlay, p.x, p.y);
            let n = 0;
            for (const c of flow.children) {
                if (!c.chipKey || c.chipKey === dragKey) continue;
                const before = c.y + c.height < q.y || (c.y <= q.y + 4 && c.x + c.width / 2 < q.x);
                if (before) n++;
            }
            return n;
        }
        function drop(key, p) {
            const z = zoneAt(p);
            if (z === "available") Theme.place(kind, key, "", -1);
            else if (z) Theme.place(kind, key, z, indexAt(z, p));
        }
        function add(key) {
            if (kind === "bar_layout") Theme.setWidget(key, true);
            else Theme.setDesk(key, true);
        }

        Zone {
            editor: ed
            width: ed.width
            name: "available"
            label: "AVAILABLE  ·  click to add"
            keys: ed.unused.map(w => w.key)
        }
        Row {
            spacing: 8
            Repeater {
                model: ed.zones
                Zone {
                    required property string modelData
                    editor: ed
                    width: (ed.width - 8 * (ed.zones.length - 1)) / ed.zones.length
                    height: Math.max(implicitHeight, 150)
                    name: modelData
                    label: modelData.toUpperCase()
                    keys: ed.current[modelData] || []
                }
            }
        }
        Item {
            width: ed.width
            height: 26
            GradText {
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - resetBlock.width - 12
                elide: Text.ElideRight
                raw: ed.hint || "drag to move or reorder  ·  drag back to AVAILABLE or right-click to remove"
                font.family: Theme.font; font.pixelSize: 13
                color: ed.hint ? Theme.c.fg : Theme.c.dim
            }
            Block {
                id: resetBlock
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                text: "reset"
                onClicked: Theme.resetLayout(ed.kind)
            }
        }
    }

    // ---- window body
    Item {
        id: root
        anchors.fill: parent
        focus: true
        Keys.onEscapePressed: { if (app.query) search.clear(); else Theme.settingsOpen = false; }
        // ctrl+f, or just start typing, to search
        Keys.onPressed: e => {
            if (e.key === Qt.Key_F && (e.modifiers & Qt.ControlModifier)) { search.focusIn(); e.accepted = true; }
            else if (e.text && /^[\w]$/.test(e.text) && !(e.modifiers & (Qt.ControlModifier | Qt.AltModifier))) {
                search.text += e.text; search.focusIn(); e.accepted = true;
            }
        }

        Rectangle {
            anchors.fill: parent
            color: Theme.c.bg
            border.width: 2
            border.color: Theme.c.fg

            // sidebar
            Rectangle {
                id: side
                x: 2; y: 2
                width: 220
                height: parent.height - 4
                color: Theme.c.outer

                Column {
                    x: 14; y: 16
                    width: parent.width - 28
                    spacing: 4

                    GradText {
                        raw: "SETTINGS"
                        font.family: Theme.font; font.pixelSize: 13; font.bold: true; font.letterSpacing: 3
                        color: Theme.c.bright
                    }
                    GradText {
                        raw: "saltator · changes apply live"
                        font.family: Theme.font; font.pixelSize: 13; color: Theme.c.dim
                    }
                    Item { width: 1; height: 10 }
                    Field {
                        id: search
                        width: parent.width
                        implicitHeight: 28
                        placeholder: "search  (ctrl+f)"
                        onTextChanged: { app.query = text.trim(); scroll.contentY = 0; }
                        onEscaped: { if (text) clear(); else root.forceActiveFocus(); }
                        onAccepted: root.forceActiveFocus()
                    }
                    Item { width: 1; height: 8 }

                    Repeater {
                        model: app.pages
                        Block {
                            required property var modelData
                            width: parent.width
                            height: 30
                            pad: 12
                            text: modelData.name
                            on: app.page === modelData.id
                            onClicked: { Theme.settingsPage = modelData.id; search.clear(); scroll.contentY = 0; }
                        }
                    }
                }
                Block {
                    x: 14
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 14
                    width: parent.width - 28
                    text: "close  (esc)"
                    onClicked: Theme.settingsOpen = false
                }
            }

            Flickable {
                id: scroll
                anchors.left: side.right
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                anchors.margins: 2
                contentHeight: pageCol.implicitHeight + 48
                clip: true
                boundsBehavior: Flickable.StopAtBounds

                Column {
                    id: pageCol
                    x: 24; y: 22
                    width: scroll.width - 48
                    spacing: 8

                    GradText {
                        raw: app.query ? "Search" : (app.pages.find(p => p.id === app.page) || {}).name ?? ""
                        font.family: Theme.font; font.pixelSize: 26; font.bold: true
                        color: Theme.c.bright
                    }
                    Item { width: 1; height: 6 }
                    GradText {
                        visible: !!app.query && !pBar.hits && !pDesk.hits && !pWall.hits && !pLaunch.hits && !pLock.hits && !pNotif.hits && !pIdle.hits && !pAbout.hits
                        raw: "nothing matches \"" + app.query + "\""
                        font.family: Theme.font; font.pixelSize: 13; color: Theme.c.dim
                    }

                    // ================= BAR
                    Page {
                        id: pBar
                        pid: "bar"

                        Heading { raw: "WIDGETS" }
                        LayoutEditor {
                            kind: "bar_layout"
                            zones: Theme.barZones
                            catalog: Theme.barWidgets
                        }

                        Item { width: 1; height: 8 }
                        Heading { raw: "LOOK" }
                        SettingRow {
                            title: "Position"; desc: "screen edge the bar sits on; on left / right widgets stack top to bottom"
                            tags: "side vertical left right top bottom edge"
                            Choice { key: "bar_position"; options: ["bottom", "top", "left", "right"] }
                        }
                        SettingRow {
                            title: "Monitors"; desc: "show the bar on every monitor, or only on one"
                            tags: "screen output display monitor second both"
                            Choice {
                                key: "bar_output"
                                options: ["all"].concat(Quickshell.screens.map(s => s.name))
                                // output names (DP-1, HDMI-A-1 ...)
                                labels: [Quickshell.screens.length === 2 ? "both" : "all"].concat(Quickshell.screens.map(s => s.name))
                                fallback: "all"
                            }
                        }
                        SettingRow {
                            title: "Shape"; desc: "one strip, a box per zone (islands), or a box per widget (pills); the wallpaper shows between boxes"
                            tags: "modular islands pills blocks segments style"
                            Choice { key: "bar_style"; options: ["strip", "islands", "pills"]; fallback: "strip" }
                        }
                        SettingRow {
                            title: "Length"; desc: "share of the screen edge (a side bar grows if its widgets need more)"
                            tags: "width size"
                            Choice { key: "bar_width"; options: ["narrow", "normal", "full"]; fallback: "normal" }
                        }
                        SettingRow {
                            title: "Gap"; desc: "docked to the edge, or lifted off it by a small gap"
                            tags: "floating docked style"
                            Choice { key: "bar_floating"; options: [false, true]; labels: ["docked", "floating"] }
                        }
                        SettingRow {
                            title: "Glitches"; desc: "bar and desktop widget text corrupts into ▓▒░ for a moment now and then (stays in place)"
                            tags: "glitch distort corrupt horror"
                            Toggle { key: "glitch"; fallback: false }
                        }
                        SettingRow {
                            id: glitchRow
                            readonly property int amount: Math.max(10, Theme.settings.glitch_amount ?? 40)
                            title: "Glitch amount"; desc: "10% = a rare blip on one label .. 100% = bar and widgets glitch almost nonstop"
                            tags: "glitch strength intensity often"
                            GradText {
                                width: 44
                                anchors.verticalCenter: parent.verticalCenter
                                horizontalAlignment: Text.AlignRight
                                raw: glitchRow.amount + "%"
                                font.family: Theme.font; font.pixelSize: 13; color: Theme.c.bright
                            }
                            Rectangle {
                                width: 228; height: 22
                                anchors.verticalCenter: parent.verticalCenter
                                color: Theme.c.bg
                                Meter {
                                    anchors.fill: parent
                                    anchors.margins: 4
                                    cells: 20
                                    muted: Theme.settings.glitch !== true
                                    value: glitchRow.amount / 100
                                    onMoved: v => {
                                        const pct = Math.max(10, Math.round(v * 100));
                                        if (pct !== glitchRow.amount) Theme.set("glitch_amount", pct);
                                    }
                                }
                            }
                        }

                        Item { width: 1; height: 8 }
                        Heading { raw: "CLOCK & MEDIA" }
                        SettingRow {
                            title: "Date format"
                            desc: "Date widget, e.g. " + Qt.formatDate(new Date(), Theme.settings.date_format || "dd.MM.yyyy")
                            Choice {
                                key: "date_format"
                                options: ["dd.MM.yyyy", "ddd d MMM", "yyyy-MM-dd", "d MMMM"]
                                labels: ["30.11.2026", "Mon 30 Nov", "ISO", "30 November"]
                            }
                        }
                        SettingRow {
                            title: "Seconds"; desc: "Clock widget shows seconds"
                            Toggle { key: "clock_seconds"; fallback: false }
                        }
                        SettingRow {
                            title: "Media in bar"; desc: "Media widget shows while something is playing (handy to pause without removing it)"
                            Toggle { key: "show_media" }
                        }
                        SettingRow {
                            title: "Text gradient"; desc: "text fades from the theme color to white (bar, widgets, popups)"
                            Toggle { key: "text_gradient" }
                        }
                        SettingRow {
                            title: "Bar gradient"; desc: "meters, progress and visualizer bars fade the same way"
                            Toggle { key: "bar_gradient" }
                        }
                    }

                    // ================= DESKTOP
                    Page {
                        id: pDesk
                        pid: "desktop"

                        Hint { raw: "cards on the wallpaper, under your windows. place them anywhere in edit mode: right-click the desktop > edit widgets, or `saltator widgets`." }
                        Item { width: 1; height: 4 }
                        SettingRow {
                            title: "Edit widgets"; desc: "drag, resize, scale and add cards right on the desktop"
                            Block { text: "EDIT"; on: true; onClicked: { Theme.settingsOpen = false; Theme.deskEdit = true; } }
                        }
                        SettingRow {
                            title: "Snap to grid"; desc: "cards land on a 20px grid while you drag them (G in edit mode)"
                            Toggle { key: "desk_grid" }
                        }
                        SettingRow {
                            title: "Placed"; desc: Theme.deskList.map(w => Theme.deskInfo(w.key).name.toLowerCase()).join(", ") || "nothing"
                            Block {
                                text: "RESET"
                                onClicked: Theme.resetDesk()
                            }
                        }
                        Item { width: 1; height: 8 }
                        Hint { raw: "click the desktop clock for timers, a calendar day for tasks. timers / calendar popups open beside their card." }
                    }

                    // ================= WALLPAPER & COLORS
                    Page {
                        id: pWall
                        pid: "wallpaper"

                        SettingRow {
                            title: "Wallpaper style"; desc: "duotone filter in your hue, or the picture as it is"
                            Repeater {
                                model: ["duotone", "original"]
                                Block {
                                    required property string modelData
                                    text: modelData
                                    on: app.style === modelData
                                    onClicked: {
                                        app.style = modelData;
                                        Quickshell.execDetached(["saltator", "theme", "--style", modelData]);
                                    }
                                }
                            }
                        }
                        SettingRow {
                            title: "Transition"; desc: "how a new wallpaper comes in; random picks a different one (and angle / spot) every time"
                            tags: "wallpaper animation change effect transfer wipe wave grow fade slide"
                            Choice {
                                key: "wall_transition"
                                options: ["random", "burn", "grow", "outer", "wipe", "wave", "fade", "slide", "none"]
                            }
                        }
                        SettingRow {
                            title: "Transition speed"
                            tags: "wallpaper animation duration"
                            Choice { key: "wall_transition_speed"; options: ["fast", "normal", "slow"]; fallback: "normal" }
                            Block { text: "try it"; onClicked: Quickshell.execDetached(["saltator", "wall-show"]) }
                        }
                        SettingRow {
                            title: "Pick wallpaper"; desc: "thumbnail grid with a live preview (Mod+Shift+W)"
                            Block { text: "open picker"; onClicked: Theme.toggle("wall", Quickshell.screens[0]?.name ?? "") }
                        }

                        Item { width: 1; height: 8 }
                        Heading { raw: "APP COLORS (MATUGEN)" }
                        SettingRow {
                            title: "Recolor apps"
                            desc: Theme.settings.matugen
                                ? "apps below follow the wallpaper. click one to leave it alone (its colors get restored)."
                                : "off: apps keep their own colors. applying restores everything saltator changed."
                            Block {
                                width: 56
                                text: Theme.settings.matugen ? "ON" : "OFF"
                                on: Theme.settings.matugen
                                onClicked: { Theme.set("matugen", !Theme.settings.matugen); app.dirty = true; }
                            }
                        }
                        Flow {
                            visible: !app.query
                            width: parent.width
                            spacing: 4
                            opacity: Theme.settings.matugen ? 1 : 0.4
                            Repeater {
                                model: app.apps
                                Block {
                                    required property var modelData
                                    width: Math.floor((pageCol.width - 12) / 4)
                                    text: modelData.id
                                    on: !(Theme.settings.disabled_apps || []).includes(modelData.id)
                                    onClicked: if (Theme.settings.matugen) app.toggleApp(modelData.id)
                                }
                            }
                        }
                        Hint { visible: !app.query && app.apps.length === 0; raw: "loading the app list..." }
                        Row {
                            visible: !app.query
                            spacing: 8
                            Block {
                                text: app.dirty ? "APPLY NOW" : "re-apply"
                                on: app.dirty
                                onClicked: { Quickshell.execDetached(["saltator", "matugen"]); app.dirty = false; }
                            }
                            GradText {
                                anchors.verticalCenter: parent.verticalCenter
                                raw: app.dirty ? "or it applies on the next wallpaper change" : ""
                                font.family: Theme.font; font.pixelSize: 13; color: Theme.c.dim
                            }
                        }
                    }

                    // ================= LAUNCHER
                    Page {
                        id: pLaunch
                        pid: "launcher"

                        SettingRow {
                            title: "Open launcher"; desc: "Mod+R, the Apps bar widget, or `saltator launcher`"
                            Block {
                                text: "open"
                                onClicked: {
                                    Theme.launcherMode = "";
                                    Theme.output = Quickshell.screens[0]?.name ?? "";
                                    Theme.open = "launcher";
                                }
                            }
                        }
                        SettingRow {
                            title: "App icons"; desc: "initials in a box, icons recolored to the palette, original colors, or none"
                            Choice { key: "launcher_icons"; options: ["letters", "tinted", "color", "off"] }
                        }
                        SettingRow {
                            title: "Usage ranking"; desc: "apps you open often float to the top; forget the counts"
                            Block { text: "reset"; onClicked: Theme.resetLaunches() }
                        }

                        Item { width: 1; height: 8 }
                        Heading { raw: "CATEGORIES" }
                        Hint { raw: "tabs in the launcher (←/→ while the search is empty). each shows its apps, most used first. typing still searches every app." }
                        Row {
                            visible: !app.query
                            spacing: 6
                            Field {
                                id: newCat
                                width: 240
                                implicitHeight: 28
                                placeholder: "new category, e.g. games"
                                onAccepted: catAdd.clicked()
                            }
                            Block {
                                id: catAdd
                                height: 28
                                text: "add"
                                onClicked: {
                                    const name = newCat.text.trim().toLowerCase();
                                    if (!name || name === "all" || Theme.categories.some(c => c.name === name)) return;
                                    Theme.setCategories(Theme.categories.concat([{ name: name, apps: [] }]));
                                    newCat.clear();
                                    app.catOpen = name;
                                }
                            }
                        }
                        Repeater {
                            model: Theme.categories
                            CategoryBox {}
                        }

                        Item { width: 1; height: 8 }
                        Heading { raw: "PREFIXES" }
                        Repeater {
                            model: [
                                ["firefox", "apps: fuzzy search by name, keywords, command"],
                                ["= 2*pi", "calculator; Enter copies the result (plain math like 12*4 works without =)"],
                                ["> htop", "run a command; Shift+Enter runs it in foot"],
                                ["/ text", "clipboard history; Enter copies it back (also Mod+V)"],
                            ]
                            Row {
                                required property var modelData
                                readonly property bool matched: !app.query || app.match(modelData.join(" ") + " prefix launcher")
                                visible: matched
                                spacing: 12
                                GradText { width: 110; raw: modelData[0]; font.family: Theme.font; font.pixelSize: 13; color: Theme.c.bright }
                                GradText { raw: modelData[1]; font.family: Theme.font; font.pixelSize: 13; color: Theme.c.fg }
                            }
                        }
                    }

                    // ================= LOCK
                    Page {
                        id: pLock
                        pid: "lock"

                        SettingRow {
                            title: "Lock now"; desc: "Mod+L, the Lock bar widget, or `saltator lock`. auto lock is under Idle."
                            Block { text: "preview"; onClicked: Quickshell.execDetached(["saltator", "lock", "preview"]) }
                            Block { text: "lock"; onClicked: { Theme.settingsOpen = false; Quickshell.execDetached(["saltator", "lock"]); } }
                        }
                        Hint { raw: "preview shows the lock screen without locking; any key or click closes it." }
                        SettingRow {
                            title: "Blurred wallpaper"; desc: "current wallpaper, blurred and dimmed; off = plain background"
                            Toggle { key: "lock_blur" }
                        }
                        SettingRow {
                            id: blurRow
                            readonly property int strength: Theme.settings.lock_blur_strength ?? 65
                            title: "Blur strength"; desc: "0% = sharp wallpaper, 100% = only soft color left. press preview to see it"
                            GradText {
                                width: 44
                                anchors.verticalCenter: parent.verticalCenter
                                horizontalAlignment: Text.AlignRight
                                raw: blurRow.strength + "%"
                                font.family: Theme.font; font.pixelSize: 13; color: Theme.c.bright
                            }
                            // meter cells are bg_alt like the row, so it sits on a bg strip
                            Rectangle {
                                width: 228; height: 22
                                anchors.verticalCenter: parent.verticalCenter
                                color: Theme.c.bg
                                Meter {
                                    anchors.fill: parent
                                    anchors.margins: 4
                                    cells: 20
                                    muted: Theme.settings.lock_blur === false
                                    value: blurRow.strength / 100
                                    onMoved: v => {
                                        const pct = Math.round(v * 100);
                                        if (pct !== (Theme.settings.lock_blur_strength ?? 65)) Theme.set("lock_blur_strength", pct);
                                    }
                                }
                            }
                            Block { text: "preview"; onClicked: Quickshell.execDetached(["saltator", "lock", "preview"]) }
                        }
                        SettingRow {
                            title: "Now playing"; desc: "track and play/pause/skip under the password field"
                            Toggle { key: "lock_media" }
                        }
                        SettingRow {
                            title: "Seconds"; desc: "same switch as the bar clock"
                            Toggle { key: "clock_seconds"; fallback: false }
                        }
                    }

                    // ================= NOTIFICATIONS
                    Page {
                        id: pNotif
                        pid: "notifs"

                        SettingRow {
                            title: "Do not disturb"; desc: "no popups (critical ones still show); history keeps everything"
                            Block { width: 56; text: Notifs.dnd ? "ON" : "OFF"; on: Notifs.dnd; onClicked: Notifs.toggleDnd() }
                        }
                        SettingRow {
                            title: "History"; desc: Notifs.list.length + " notification" + (Notifs.list.length === 1 ? "" : "s") + " (Mod+N)"
                            Block { text: "open"; onClicked: Theme.toggle("notifs", Quickshell.screens[0]?.name ?? "") }
                            Block { text: "clear"; onClicked: Notifs.clear() }
                        }
                    }

                    // ================= IDLE
                    Page {
                        id: pIdle
                        pid: "idle"

                        Hint {
                            visible: !app.query && !!Theme.states.awake
                            raw: "AWAKE is on, so nothing below happens until you turn it off (panel > SCREEN)."
                            color: Theme.c.bright
                        }
                        Repeater {
                            model: [["Lock after", "idle_lock", 15, "lock screen when you're away"], ["Screen off after", "idle_off", 20, "monitors power off (any input wakes them)"]]
                            SettingRow {
                                id: idleRow
                                required property var modelData
                                title: modelData[0]
                                desc: modelData[3]
                                Repeater {
                                    model: [5, 10, 15, 30, 0]
                                    Block {
                                        required property int modelData
                                        width: 56
                                        text: modelData ? modelData + "m" : "never"
                                        on: (Theme.settings[idleRow.modelData[1]] ?? idleRow.modelData[2]) === modelData
                                        onClicked: {
                                            Theme.set(idleRow.modelData[1], modelData);
                                            Quickshell.execDetached(["sh", "-c", "sleep 0.3; exec saltator idle restart"]);
                                        }
                                    }
                                }
                            }
                        }
                        Hint { raw: "game mode (Mod+Shift+G) skips both, since a controller doesn't count as activity." }
                    }

                    // ================= ABOUT
                    Page {
                        id: pAbout
                        pid: "about"
                        spacing: 6

                        Repeater {
                            model: [
                                ["Mod+R", "launcher"], ["Mod+L", "lock"], ["Mod+Comma", "these settings"],
                                ["Mod+S", "control panel"], ["Mod+N", "notifications"], ["Mod+V", "clipboard"],
                                ["Mod+Shift+W", "wallpaper picker"], ["Mod+Shift+G", "game mode"],
                                ["Mod+Shift+Slash", "all keybinds"], ["right-click bar", "quick widget toggles"],
                                ["Mod+P", "screenshot an area: popup to edit, copy text, read QR"],
                                ["Mod+Shift+P", "screenshot straight into the editor"], ["Mod+Alt+P", "screenshot everything"],
                                ["Mod+Shift+S", "capture bar: screenshot or record, area or screen"],
                                ["Mod+Ctrl+R", "record an area (again to stop; pops up like a screenshot)"],
                                ["Mod+Space", "play / pause"], ["Mod+Alt+Left / Right", "previous / next track"],
                                ["Mod+Alt+Up / Down", "volume"], ["Mod+Alt+M", "mute"], ["Mod+F11 / F12", "brightness"],
                                ["Mod+Shift+T", "copy text from a screen area"], ["Mod+Alt+Q", "read a QR code from a screen area"],
                                ["Mod+Shift+R", "restart the shell"],
                            ]
                            Row {
                                required property var modelData
                                readonly property bool matched: !app.query || app.match(modelData.join(" ") + " key keybind shortcut")
                                visible: matched
                                spacing: 12
                                GradText { width: 160; raw: modelData[0]; font.family: Theme.font; font.pixelSize: 13; color: Theme.c.bright }
                                GradText { raw: modelData[1]; font.family: Theme.font; font.pixelSize: 13; color: Theme.c.fg }
                            }
                        }
                        Item { width: 1; height: 10 }
                        Hint { raw: "settings live in ~/.config/saltator/settings.json, the shell in ~/.config/saltator/bar, the lock screen in ~/.config/saltator/lock. `saltator session` restarts the bar." }
                    }
                }
            }
        }

        // drag ghost, above everything
        Item {
            id: overlay
            anchors.fill: parent
            z: 10
            Rectangle {
                id: ghost
                visible: app.dragName !== ""
                width: ghostText.implicitWidth + 24
                height: 28
                color: Theme.c.bright
                GradText {
                    id: ghostText
                    anchors.centerIn: parent
                    raw: app.dragName
                    font.family: Theme.font
                    font.pixelSize: 13
                    color: Theme.c.bg
                }
            }
        }
    }
}
}
