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
    Component.onCompleted: { listProc.running = true; kbList.running = true; root.forceActiveFocus(); }

    readonly property var pages: [
        { id: "bar", name: "Bar" },
        { id: "desktop", name: "Desktop widgets" },
        { id: "wallpaper", name: "Wallpaper & colors" },
        { id: "launcher", name: "Launcher" },
        { id: "lock", name: "Lock & idle" },
        { id: "notifs", name: "Notifications" },
        { id: "keys", name: "Keybinds" },
        { id: "input", name: "Mouse & keyboard" },
        { id: "fun", name: "Fun" },
        { id: "about", name: "About" },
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
    readonly property string page: Theme.settingsPage === "idle" ? "lock" : pages.some(p => p.id === Theme.settingsPage) ? Theme.settingsPage : "bar"
    // the keys / input pages show the config as it is now (it may have been edited elsewhere)
    onPageChanged: if (page === "keys" || page === "input") { inpLocal = {}; kbList.running = true; }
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

    // ---- lock screen (~/.config/saltator/lock.json, shared with `saltator lock edit`); same defaults as lock/shell.qml
    property var lockSaved: null
    FileView {
        id: lockFile
        path: Theme.home + "/.config/saltator/lock.json"
        printErrors: false
        watchChanges: true
        onFileChanged: reload()
        onLoaded: { try { const j = JSON.parse(text()); if (j && Array.isArray(j.widgets)) app.lockSaved = j; } catch (e) {} }
    }
    readonly property var lock: Object.assign({
        blur1: Math.min(100, (Theme.settings.lock_blur_strength ?? 65) + 40),
        blur2: Theme.settings.lock_blur_strength ?? 65,
        dim1: 25, dim2: 40, steps: true, back: 20, grid: true,
        widgets: [
            { id: "clock", key: "clock", x: 0.5, y: 0.4, s: 9 },
            { id: "date", key: "date", x: 0.5, y: 0.49, s: 1 },
        ].concat(Theme.settings.lock_media === false ? [] : [{ id: "media", key: "media", x: 0.5, y: 0.6, s: 4 }])
         .concat([{ id: "hint", key: "hint", x: 0.5, y: 0.955, s: 1 }])
    }, lockSaved ?? {})
    function lockSet(p) {
        const next = Object.assign({}, lock, p);
        lockSaved = next;
        lockFile.setText(JSON.stringify(next, null, 1) + "\n");
    }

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

    // ---- keybinds + mouse / keyboard: ~/.config/saltator/binds.py edits Umbriel's config (it reloads live)
    readonly property string bindsPy: Theme.home + "/.config/saltator/binds.py"
    property var kb: null           // binds.py list: { compositor, binds: [...], touchpad, input: {mouse, touchpad, keyboard} }
    property var capture: null      // waiting for keys: { orig, action } (a bind) or { add: true, cmd } (new shortcut)
    property string held: ""        // modifiers held while capturing
    property var conflict: null     // { args, msg }: the new keys are taken; replace or cancel
    property var kbQueue: []
    property var kbLast: []
    property var inpLocal: ({})     // input values set here, shown before binds.py has re-read them
    readonly property var kbGroups: {
        const out = [];
        for (const b of (kb?.binds ?? [])) {
            let g = out.find(x => x.name === b.group);
            if (!g) out.push(g = { name: b.group, binds: [] });
            g.binds.push(b);
        }
        return out;
    }
    Process {
        id: kbList
        command: ["python3", "-I", app.bindsPy, "list"]
        stdout: StdioCollector {
            onStreamFinished: { try { app.kb = JSON.parse(text); } catch (e) { app.kb = { compositor: "none" }; } }
        }
    }
    Process {
        id: kbRun
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const r = JSON.parse(text);
                    if (r.error && /is already/.test(r.error)) app.conflict = { args: app.kbLast, msg: r.error };
                } catch (e) {}
                kbList.running = true;
                app.kbNext();
            }
        }
    }
    function kbCall(args) {
        if (args[0] === "bind" || args[0] === "add") Theme.achieve("rebind");
        kbQueue = kbQueue.concat([args]);
        kbNext();
    }
    function kbNext() {
        if (kbRun.running || !kbQueue.length) return;
        kbLast = kbQueue[0];
        kbQueue = kbQueue.slice(1);
        kbRun.command = ["python3", "-I", bindsPy].concat(kbLast);
        kbRun.running = true;
    }
    function inVal(path, fallback) {
        if (path in inpLocal) return inpLocal[path];
        const [sect, key] = path.split(".");
        return kb?.input?.[sect]?.[key] ?? fallback;
    }
    function setInput(path, v) {
        inpLocal = Object.assign({}, inpLocal, { [path]: v });
        kbCall(["input", path, JSON.stringify(v)]);
    }
    // meters fire on every pixel of a drag: write once it settles
    property var inPending: ({})
    function setInputLater(path, v) {
        inpLocal = Object.assign({}, inpLocal, { [path]: v });
        inPending = Object.assign({}, inPending, { [path]: v });
        inTimer.restart();
    }
    Timer {
        id: inTimer
        interval: 300
        onTriggered: { for (const k in app.inPending) app.kbCall(["input", k, JSON.stringify(app.inPending[k])]); app.inPending = {}; }
    }

    // keycode -> Umbriel key name: the physical key, so Shift+1 is "Shift+1" (not "!") on any layout
    // (Wayland keycodes = evdev + 8)
    readonly property var keyCodes: {
        const m = { 9: "Escape", 20: "Minus", 21: "Equal", 22: "Backspace", 23: "Tab", 34: "BracketLeft",
                    35: "BracketRight", 36: "Return", 47: "Semicolon", 48: "Apostrophe", 49: "Grave", 51: "Backslash",
                    59: "Comma", 60: "Period", 61: "Slash", 65: "Space", 95: "F11", 96: "F12", 107: "Print",
                    110: "Home", 111: "Up", 112: "Page_Up", 113: "Left", 114: "Right", 115: "End", 116: "Down",
                    117: "Page_Down", 118: "Insert", 119: "Delete", 121: "XF86AudioMute", 122: "XF86AudioLowerVolume",
                    123: "XF86AudioRaiseVolume", 171: "XF86AudioNext", 172: "XF86AudioPlay", 173: "XF86AudioPrev",
                    174: "XF86AudioStop", 232: "XF86MonBrightnessDown", 233: "XF86MonBrightnessUp" };
        "1234567890".split("").forEach((c, i) => m[10 + i] = c);
        "QWERTYUIOP".split("").forEach((c, i) => m[24 + i] = c);
        "ASDFGHJKL".split("").forEach((c, i) => m[38 + i] = c);
        "ZXCVBNM".split("").forEach((c, i) => m[52 + i] = c);
        for (let i = 0; i < 10; i++) m[67 + i] = "F" + (i + 1);
        return m;
    }
    function keyName(e) {
        const n = keyCodes[e.nativeScanCode];
        if (n) return n;
        if (e.key >= Qt.Key_A && e.key <= Qt.Key_Z || e.key >= Qt.Key_0 && e.key <= Qt.Key_9) return String.fromCharCode(e.key);
        if (e.key >= Qt.Key_F1 && e.key <= Qt.Key_F24) return "F" + (e.key - Qt.Key_F1 + 1);
        return "";
    }
    function modsOf(m) {
        const out = [];
        if (m & Qt.MetaModifier) out.push("Mod");
        if (m & Qt.ControlModifier) out.push("Ctrl");
        if (m & Qt.AltModifier) out.push("Alt");
        if (m & Qt.ShiftModifier) out.push("Shift");
        return out;
    }
    function startCapture(c) { conflict = null; held = ""; capture = c; root.forceActiveFocus(); }
    function captureKey(e) {
        const mods = modsOf(e.modifiers);
        if ([Qt.Key_Meta, Qt.Key_Super_L, Qt.Key_Super_R, Qt.Key_Control, Qt.Key_Alt, Qt.Key_AltGr, Qt.Key_Shift].includes(e.key)) {
            held = mods.join("+");
            return;
        }
        if (!mods.length && e.key === Qt.Key_Escape) { capture = null; return; }
        if (!mods.length && e.key === Qt.Key_Backspace && !capture.add) {
            kbCall(["bind", capture.orig, capture.action, ""]);
            capture = null;
            return;
        }
        const name = keyName(e);
        if (!name) return;
        const combo = mods.concat([name]).join("+");
        if (capture.add) kbCall(["add", combo, capture.cmd]);
        else kbCall(["bind", capture.orig, capture.action, combo]);
        capture = null;
    }
    Loader {
        active: !!app.capture
        source: "KeyGrab.qml"
        onLoaded: item.window = app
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
        readonly property bool matched: !app.query || app.match(title + " " + desc + " " + tags + " " + Theme.tr(title) + " " + Theme.tr(desc))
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
    // the dock's pinned apps: click one to pick it, then move / remove it or swap it for another app
    component DockApps: Rectangle {
        id: dab
        visible: !app.query || "dock apps pinned".includes(app.query.toLowerCase())
        property string picked: ""
        readonly property var pins: Theme.dockPins
        readonly property int at: pins.indexOf(picked)
        readonly property var members: pins.map(id => app.desktopApps.find(a => a.id === id) ?? { id: id, name: id })
        readonly property var candidates: {
            const q = dabField.text.trim().toLowerCase();
            return app.desktopApps.filter(a => !pins.includes(a.id) && (!q || a.name.toLowerCase().includes(q))).slice(0, 40);
        }
        function edit(f) { const l = pins.slice(); f(l); Theme.setDockPins(l); }
        width: parent ? parent.width : 0
        height: dabCol.implicitHeight + 24
        color: Theme.c.bg_alt

        Column {
            id: dabCol
            x: 12; y: 12
            width: parent.width - 24
            spacing: 8

            Item {
                width: parent.width
                height: 24
                GradText {
                    anchors.verticalCenter: parent.verticalCenter
                    raw: "Apps in the dock   ·   " + dab.pins.length
                    font.family: Theme.font; font.pixelSize: 13; color: Theme.c.bright
                }
                Row {
                    anchors.right: parent.right
                    spacing: 4
                    visible: dab.at >= 0
                    Block { text: "← move"; dimmed: dab.at === 0; onClicked: if (dab.at > 0) dab.edit(l => l.splice(dab.at - 1, 0, l.splice(dab.at, 1)[0])) }
                    Block { text: "move →"; dimmed: dab.at === dab.pins.length - 1; onClicked: if (dab.at < dab.pins.length - 1) dab.edit(l => l.splice(dab.at + 1, 0, l.splice(dab.at, 1)[0])) }
                    Block { text: "remove"; onClicked: { dab.edit(l => l.splice(dab.at, 1)); dab.picked = ""; } }
                }
            }
            GradText {
                width: parent.width
                wrapMode: Text.WordWrap
                raw: dab.pins.length === 0 ? "empty — add apps below" : "click an app to move, remove or swap it"
                font.family: Theme.font; font.pixelSize: 13; color: Theme.c.dim
            }
            Flow {
                width: parent.width
                spacing: 6
                Repeater {
                    model: dab.members
                    Block {
                        required property var modelData
                        text: modelData.name
                        on: dab.picked === modelData.id
                        onClicked: dab.picked = on ? "" : modelData.id
                    }
                }
            }
            Item { width: 1; height: 4 }
            Row {
                spacing: 10
                Field {
                    id: dabField
                    width: 260
                    implicitHeight: 28
                    placeholder: "filter apps..."
                }
                GradText {
                    anchors.verticalCenter: parent.verticalCenter
                    raw: dab.at >= 0 ? "click an app to put it in place of " + dab.members[dab.at].name : "click an app to add it"
                    font.family: Theme.font; font.pixelSize: 13; color: Theme.c.mid
                }
            }
            Flow {
                width: parent.width
                spacing: 6
                Repeater {
                    model: dab.candidates
                    Block {
                        required property var modelData
                        text: (dab.at >= 0 ? "⇄ " : "+ ") + modelData.name
                        dimmed: true
                        onClicked: {
                            const id = modelData.id;
                            if (dab.at >= 0) { dab.edit(l => l[dab.at] = id); dab.picked = id; }
                            else dab.edit(l => l.push(id));
                        }
                    }
                }
            }
        }
    }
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
    // a choice / switch bound to an Umbriel input setting (binds.py), e.g. path "mouse.accel_profile"
    component InChoice: Row {
        id: inc
        property string path
        property var options: []
        property var labels: options
        property var fallback: options[0]
        spacing: 4
        Repeater {
            model: inc.options.length
            Block {
                required property int index
                text: String(inc.labels[index])
                on: app.inVal(inc.path, inc.fallback) === inc.options[index]
                onClicked: app.setInput(inc.path, inc.options[index])
            }
        }
    }
    component InToggle: Block {
        property string path
        property bool fallback: false
        readonly property bool value: app.inVal(path, fallback)
        width: 56
        text: value ? "ON" : "OFF"
        on: value
        onClicked: app.setInput(path, !value)
    }
    // pointer speed -1..1 as a 20-cell meter
    component InSpeed: Row {
        id: isp
        property string path
        readonly property real v: app.inVal(path, 0)
        spacing: 4
        GradText {
            width: 44
            anchors.verticalCenter: parent.verticalCenter
            horizontalAlignment: Text.AlignRight
            raw: (isp.v > 0 ? "+" : "") + isp.v.toFixed(1)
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
                value: (isp.v + 1) / 2
                onMoved: x => {
                    const n = Math.round((x * 2 - 1) * 10) / 10;
                    if (n !== isp.v) app.setInputLater(isp.path, n);
                }
            }
        }
        Block { text: "0"; onClicked: app.setInput(isp.path, 0) }
    }

    // one shortcut: what it does, its keys (click, then press new ones)
    component KeyRow: Rectangle {
        id: kr
        required property var modelData
        readonly property bool matched: !app.query || app.match([modelData.label, modelData.key, modelData.action, modelData.group, "key keybind shortcut"].join(" "))
        readonly property bool capturing: !!app.capture && !app.capture.add && app.capture.orig === modelData.orig && app.capture.action === modelData.action
        visible: matched
        width: parent ? parent.width : 0
        height: 34
        color: Theme.c.bg_alt

        GradText {
            x: 14
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width - krBtns.width - 40
            elide: Text.ElideRight
            raw: kr.modelData.label
            font.family: Theme.font; font.pixelSize: 13
            color: kr.modelData.key ? Theme.c.bright : Theme.c.dim
        }
        Row {
            id: krBtns
            anchors.right: parent.right
            anchors.rightMargin: 8
            anchors.verticalCenter: parent.verticalCenter
            spacing: 4
            Block {
                visible: kr.modelData.custom
                text: "delete"
                onClicked: app.kbCall(["delete", kr.modelData.key])
            }
            Block {
                visible: !kr.modelData.custom && kr.modelData.key !== kr.modelData.orig
                text: "reset"
                onClicked: app.kbCall(["bind", kr.modelData.orig, kr.modelData.action, kr.modelData.orig])
            }
            Block {
                width: 200
                text: kr.capturing ? (app.held ? app.held + "+ …" : "press keys …") : (kr.modelData.key || "none")
                on: kr.capturing
                dimmed: !kr.modelData.key && !kr.capturing
                onClicked: kr.capturing ? (app.capture = null) : app.startCapture({ orig: kr.modelData.orig, action: kr.modelData.action })
            }
        }
    }

    // a number setting on a meter: key, from..to (fallback when unset), shown with unit
    component Range: Row {
        id: rng
        property string key
        property real from: 0
        property real to: 100
        property real fallback: 0
        property string unit: ""
        readonly property real v: Theme.settings[key] ?? fallback
        spacing: 4
        GradText {
            width: 44
            anchors.verticalCenter: parent.verticalCenter
            horizontalAlignment: Text.AlignRight
            raw: Math.round(rng.v) + rng.unit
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
                value: (rng.v - rng.from) / (rng.to - rng.from)
                onMoved: x => {
                    const n = Math.round(rng.from + x * (rng.to - rng.from));
                    if (n !== Math.round(rng.v)) Theme.set(rng.key, n);
                }
            }
        }
        Block { text: "reset"; dimmed: true; onClicked: Theme.set(rng.key, rng.fallback) }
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
        Keys.onEscapePressed: e => {
            if (app.capture) app.captureKey(e);
            else if (app.query) search.clear();
            else Theme.settingsOpen = false;
        }
        // ctrl+f, or just start typing, to search
        Keys.onPressed: e => {
            if (app.capture) { app.captureKey(e); e.accepted = true; return; }
            if (e.key === Qt.Key_F && (e.modifiers & Qt.ControlModifier)) { search.focusIn(); e.accepted = true; }
            else if (e.text && /^[\p{L}\p{N}_]$/u.test(e.text) && !(e.modifiers & (Qt.ControlModifier | Qt.AltModifier))) {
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
                        id: settingsTitle
                        raw: "SETTINGS"
                        font.family: Theme.font; font.pixelSize: 13; font.bold: true; font.letterSpacing: 3
                        color: Theme.c.bright
                        // like a phone's build number: tap it seven times
                        property int taps: 0
                        MouseArea {
                            anchors.fill: parent
                            onClicked: {
                                settingsTitle.taps++;
                                tapReset.restart();
                                if (settingsTitle.taps === 7) {
                                    Theme.unlockSecret();
                                    Theme.achieve("developer");
                                    Theme.settingsPage = "fun";
                                }
                            }
                        }
                        Timer { id: tapReset; interval: 2500; onTriggered: settingsTitle.taps = 0 }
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
                        visible: !!app.query && !pBar.hits && !pDesk.hits && !pWall.hits && !pLaunch.hits && !pLock.hits && !pNotif.hits && !pKeys.hits && !pInput.hits && !pFun.hits && !pAbout.hits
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
                        Item { width: 1; height: 8 }
                        Heading { raw: "CLOCK & MEDIA" }
                        SettingRow {
                            title: "Date format"
                            desc: "Date widget, e.g. " + Theme.fmt(new Date(), Theme.settings.date_format || "dd.MM.yyyy")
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
                            title: "Mode"; desc: "dark or light shell, terminal and apps; the wallpaper stays as it is"
                            tags: "light dark mode theme day night white"
                            Repeater {
                                model: ["dark", "light"]
                                Block {
                                    required property string modelData
                                    text: modelData
                                    on: (Theme.settings.light_mode === true) === (modelData === "light")
                                    onClicked: {
                                        if ((Theme.settings.light_mode === true) === (modelData === "light")) return;
                                        Theme.set("light_mode", modelData === "light");
                                        // after settings.json is written: gen.py reads light_mode from it
                                        Quickshell.execDetached(["sh", "-c", "sleep 0.5; exec saltator theme"]);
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
                        Heading { raw: "DOCK" }
                        SettingRow {
                            title: "Dock"; desc: "apps on an edge of the screen. auto: on an empty screen, or touch that edge. right-click an app there to pin, move or close it"
                            tags: "dock"
                            Choice { key: "dock"; options: ["auto", "always", "off"] }
                        }
                        SettingRow {
                            title: "Position"; desc: "screen edge the dock sits on; on left / right the icons stack top to bottom"
                            tags: "dock side vertical left right top bottom edge"
                            Choice { key: "dock_position"; options: ["bottom", "top", "left", "right"] }
                        }
                        DockApps {}
                        SettingRow {
                            title: "Background"; desc: "how solid the dock is: 0% = icons float on the wallpaper"
                            tags: "dock transparency opacity"
                            Range { key: "dock_opacity"; from: 0; to: 100; fallback: 72; unit: "%" }
                        }
                        SettingRow {
                            title: "Corners"; desc: "rounding of the dock and the hover highlight: 0 = square"
                            tags: "dock radius rounding"
                            Range { key: "dock_radius"; from: 0; to: 40; fallback: 18; unit: "px" }
                        }
                        SettingRow {
                            title: "Icon size"; desc: "the dock grows with it"
                            tags: "dock icons size"
                            Range { key: "dock_icon"; from: 20; to: 72; fallback: 36; unit: "px" }
                        }
                        SettingRow {
                            title: "Outline"; desc: "thin line around the dock"
                            tags: "dock border"
                            Toggle { key: "dock_outline" }
                        }
                        SettingRow {
                            title: "Window ticks"; desc: "marks under apps with open windows"
                            tags: "dock indicator dots"
                            Toggle { key: "dock_ticks" }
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
                                readonly property bool matched: !app.query || app.match(modelData.join(" ") + " " + modelData.map(Theme.tr).join(" ") + " prefix launcher")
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
                            title: "Lock now"; desc: "Mod+L, the Lock bar widget, or `saltator lock`. auto lock is below."
                            Block { text: "preview"; onClicked: Quickshell.execDetached(["saltator", "lock", "preview"]) }
                            Block { text: "lock"; onClicked: { Theme.settingsOpen = false; Quickshell.execDetached(["saltator", "lock"]); } }
                        }
                        SettingRow {
                            visible: matched && app.lock.steps !== false
                            title: "Layout"; desc: "add, drag and resize the widgets of step 1, on your wallpaper (G = grid)"
                            tags: "lock screen widgets edit customize move position grid add size"
                            Block {
                                text: "EDIT"
                                on: true
                                onClicked: { Theme.settingsOpen = false; Quickshell.execDetached(["saltator", "lock", "edit", Theme.output || (Quickshell.screens[0]?.name ?? "")]); }
                            }
                        }
                        Hint { raw: "two steps: wallpaper + your widgets, then any key or click shows the time and the password field. preview shows it without locking." }
                        SettingRow {
                            title: "Widgets step"; desc: "off = straight to the time + password, like before"
                            tags: "lock screen two steps widgets"
                            Block { width: 56; text: app.lock.steps !== false ? "ON" : "OFF"; on: app.lock.steps !== false; onClicked: app.lockSet({ steps: app.lock.steps === false }) }
                        }
                        SettingRow {
                            title: "Blurred wallpaper"; desc: "current wallpaper, blurred and dimmed; off = plain background"
                            Toggle { key: "lock_blur" }
                        }
                        // blur + darkness of both steps
                        Repeater {
                            model: [["Step 1 blur", "blur1", "widgets step: 0% = sharp wallpaper"], ["Step 1 darker", "dim1", "widgets step: how much the wallpaper is darkened"],
                                ["Step 2 blur", "blur2", "password step: 100% = only soft color left"], ["Step 2 darker", "dim2", "password step: how much the wallpaper is darkened"]]
                            SettingRow {
                                id: lockMeter
                                required property var modelData
                                readonly property int value: app.lock[modelData[1]] ?? 0
                                visible: matched && (app.lock.steps !== false || modelData[1].endsWith("2"))
                                title: modelData[0]; desc: modelData[2]
                                tags: "lock screen blur dim dark step"
                                GradText {
                                    width: 44
                                    anchors.verticalCenter: parent.verticalCenter
                                    horizontalAlignment: Text.AlignRight
                                    raw: lockMeter.value + "%"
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
                                        value: lockMeter.value / 100
                                        onMoved: v => {
                                            const pct = Math.round(v * 100);
                                            if (pct !== lockMeter.value) app.lockSet({ [lockMeter.modelData[1]]: pct });
                                        }
                                    }
                                }
                            }
                        }
                        SettingRow {
                            visible: matched && app.lock.steps !== false
                            title: "Back to widgets after"; desc: "with nothing typed, the password step goes back to the widgets"
                            tags: "lock screen step timeout idle"
                            Repeater {
                                model: [10, 20, 30, 60, 0]
                                Block {
                                    required property int modelData
                                    width: 56
                                    text: modelData ? modelData + "s" : "never"
                                    on: (app.lock.back ?? 20) === modelData
                                    onClicked: app.lockSet({ back: modelData })
                                }
                            }
                        }
                        SettingRow {
                            title: "Seconds"; desc: "same switch as the bar clock"
                            Toggle { key: "clock_seconds"; fallback: false }
                        }


                        Item { width: 1; height: 8 }
                        Heading { raw: "WHEN IDLE" }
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

                    // ================= NOTIFICATIONS
                    Page {
                        id: pNotif
                        pid: "notifs"

                        SettingRow {
                            title: "Do not disturb"; desc: "no popups (critical ones still show); history keeps everything"
                            Block { width: 56; text: Notifs.dnd ? "ON" : "OFF"; on: Notifs.dnd; onClicked: Notifs.toggleDnd() }
                        }
                        SettingRow {
                            title: "Mute app sounds"; desc: "while DND is on, Telegram, Discord and other messengers stay silent; a call you are in still has sound"
                            Toggle { key: "dnd_mute"; fallback: true }
                        }
                        SettingRow {
                            title: "History"; desc: Notifs.list.length + " notification" + (Notifs.list.length === 1 ? "" : "s") + " (Mod+N)"
                            Block { text: "open"; onClicked: Theme.toggle("notifs", Quickshell.screens[0]?.name ?? "") }
                            Block { text: "clear"; onClicked: Notifs.clear() }
                        }
                    }

                    // ================= KEYBINDS
                    Page {
                        id: pKeys
                        pid: "keys"

                        Hint {
                            visible: !app.query && !!app.kb && app.kb.compositor !== "umbriel"
                            raw: ({
                                hyprland: "on Hyprland the keys live in ~/.config/hypr/config/keybinds.lua; this page edits Umbriel's config.",
                                niri: "on niri the keys live in ~/.config/niri/config.kdl (binds); this page edits Umbriel's config.",
                                sway: "on sway the keys live in ~/.config/sway/config (bindsym); this page edits Umbriel's config.",
                            })[app.kb?.compositor] ?? "no Umbriel config (~/.config/umbriel/config.toml) to edit."
                            color: Theme.c.bright
                        }
                        Hint {
                            raw: "click a shortcut, then press the new keys. Esc cancels, Backspace removes it. Umbriel picks the change up at once, and saltator updates keep it."
                        }
                        Hint { visible: !app.query && !app.kb; raw: "reading the keybinds..." }

                        // the new keys are taken
                        Rectangle {
                            visible: !!app.conflict
                            width: parent.width
                            height: 40
                            color: Theme.c.bg_alt
                            border.width: 1
                            border.color: Theme.c.bright
                            GradText {
                                x: 14
                                anchors.verticalCenter: parent.verticalCenter
                                raw: (app.conflict?.msg ?? "") + "  —  move it here?"
                                font.family: Theme.font; font.pixelSize: 13; color: Theme.c.bright
                            }
                            Row {
                                anchors.right: parent.right
                                anchors.rightMargin: 8
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 4
                                Block {
                                    text: "replace"
                                    on: true
                                    onClicked: { app.kbCall(app.conflict.args.concat(["--force"])); app.conflict = null; }
                                }
                                Block { text: "cancel"; onClicked: app.conflict = null }
                            }
                        }

                        Repeater {
                            model: app.kbGroups
                            Column {
                                id: kg
                                required property var modelData
                                readonly property bool matched: !app.query || modelData.binds.some(b => app.match([b.label, b.key, b.action, b.group, "key keybind shortcut"].join(" ")))
                                visible: matched
                                width: parent.width
                                spacing: 4
                                Item { visible: !app.query; width: 1; height: 6 }
                                Heading { raw: kg.modelData.name.toUpperCase() }
                                Repeater {
                                    model: kg.modelData.binds
                                    KeyRow {}
                                }
                            }
                        }

                        Item { width: 1; height: 8 }
                        Heading { visible: !app.query && app.kb?.compositor === "umbriel"; raw: "ADD A SHORTCUT" }
                        SettingRow {
                            visible: matched && app.kb?.compositor === "umbriel"
                            title: "Run a command"
                            desc: "e.g. firefox, foot -e htop, saltator shot full"
                            tags: "new custom add shortcut command app"
                            Field {
                                id: newCmd
                                width: 240
                                implicitHeight: 28
                                placeholder: "command"
                                onAccepted: newKeys.clicked()
                            }
                            Block {
                                id: newKeys
                                width: 120
                                readonly property bool capturing: !!app.capture && !!app.capture.add
                                text: capturing ? (app.held ? app.held + "+ …" : "press keys …") : "set keys"
                                on: capturing
                                dimmed: !newCmd.text.trim()
                                onClicked: {
                                    if (capturing) { app.capture = null; return; }
                                    if (!newCmd.text.trim()) return;
                                    app.startCapture({ add: true, cmd: newCmd.text.trim() });
                                    newCmd.clear();
                                }
                            }
                        }
                    }

                    // ================= MOUSE & KEYBOARD
                    Page {
                        id: pInput
                        pid: "input"

                        Hint {
                            visible: !app.query && !!app.kb && app.kb.compositor !== "umbriel"
                            raw: ({
                                niri: "these edit Umbriel's config; on niri set them in ~/.config/niri/saltator-local.kdl (input).",
                                sway: "these edit Umbriel's config; on sway set them in ~/.config/sway/saltator-local (input).",
                            })[app.kb?.compositor] ?? "these edit Umbriel's config; on Hyprland set them in ~/.config/hypr/config/settings.lua (input)."
                            color: Theme.c.bright
                        }
                        Heading { raw: "MOUSE" }
                        SettingRow {
                            title: "Pointer speed"; desc: "-1 slow .. 0 normal .. +1 fast"
                            tags: "mouse sensitivity speed dpi pointer"
                            InSpeed { path: "mouse.sensitivity" }
                        }
                        SettingRow {
                            title: "Acceleration"
                            desc: "flat: the pointer moves the same however fast you move (good for games). adaptive: fast flicks go further"
                            tags: "mouse accel acceleration profile flat adaptive raw input"
                            InChoice { path: "mouse.accel_profile"; options: ["flat", "adaptive"]; fallback: "adaptive" }
                        }
                        SettingRow {
                            title: "Natural scrolling"; desc: "content follows the wheel, like a phone"
                            tags: "mouse scroll reverse invert wheel"
                            InToggle { path: "mouse.natural_scroll" }
                        }
                        SettingRow {
                            title: "Left-handed"; desc: "swap the left and right buttons"
                            tags: "mouse buttons swap"
                            InToggle { path: "mouse.left_handed" }
                        }

                        Item { visible: !app.query && !!app.kb?.touchpad; width: 1; height: 8 }
                        Heading { visible: !app.query && !!app.kb?.touchpad; raw: "TOUCHPAD" }
                        SettingRow {
                            visible: matched && !!app.kb?.touchpad
                            title: "Touchpad speed"; desc: "-1 slow .. 0 normal .. +1 fast"
                            tags: "touchpad trackpad sensitivity speed pointer"
                            InSpeed { path: "touchpad.sensitivity" }
                        }
                        SettingRow {
                            visible: matched && !!app.kb?.touchpad
                            title: "Tap to click"; tags: "touchpad trackpad tap click"
                            InToggle { path: "touchpad.tap"; fallback: true }
                        }
                        SettingRow {
                            visible: matched && !!app.kb?.touchpad
                            title: "Natural scrolling"; desc: "two-finger scroll moves the content, like a phone"
                            tags: "touchpad trackpad scroll reverse"
                            InToggle { path: "touchpad.natural_scroll" }
                        }
                        SettingRow {
                            visible: matched && !!app.kb?.touchpad
                            title: "Off while typing"; tags: "touchpad trackpad palm disable typing"
                            InToggle { path: "touchpad.disable_while_typing"; fallback: true }
                        }

                        Item { width: 1; height: 8 }
                        Heading { raw: "KEYBOARD" }
                        SettingRow {
                            title: "Repeat delay"; desc: "how long a held key waits before repeating"
                            tags: "keyboard repeat delay hold"
                            InChoice { path: "keyboard.repeat_delay"; options: [200, 300, 400, 600]; labels: ["200ms", "300ms", "400ms", "600ms"]; fallback: 600 }
                        }
                        SettingRow {
                            title: "Repeat rate"; desc: "characters per second while a key is held"
                            tags: "keyboard repeat rate speed"
                            InChoice { path: "keyboard.repeat_rate"; options: [15, 25, 40, 60]; labels: ["15/s", "25/s", "40/s", "60/s"]; fallback: 25 }
                        }
                        SettingRow {
                            title: "Layouts"
                            desc: "comma-separated, e.g. us,ru,de" + (app.inVal("keyboard.options", "") ? "  ·  switch: " + app.inVal("keyboard.options", "") : "") + "  ·  Enter to save"
                            tags: "keyboard layout language russian xkb"
                            Field {
                                id: layoutField
                                width: 160
                                implicitHeight: 28
                                placeholder: "us"
                                Component.onCompleted: text = app.inVal("keyboard.layout", "us")
                                Connections {
                                    target: app
                                    function onKbChanged() { if (!layoutField.activeFocus) layoutField.text = app.inVal("keyboard.layout", "us"); }
                                }
                                onAccepted: {
                                    const v = text.replace(/\s+/g, "");
                                    if (v) app.setInput("keyboard.layout", v);
                                    root.forceActiveFocus();
                                }
                            }
                        }
                        SettingRow {
                            title: "Layout switch"; desc: "keys that change the layout"
                            tags: "keyboard layout switch toggle xkb options"
                            InChoice {
                                path: "keyboard.options"
                                options: ["grp:alt_shift_toggle", "grp:win_space_toggle", "grp:ctrl_shift_toggle", "grp:caps_toggle"]
                                labels: ["Alt+Shift", "Super+Space", "Ctrl+Shift", "Caps Lock"]
                                fallback: ""
                            }
                        }
                    }

                    // ================= FUN
                    Page {
                        id: pFun
                        pid: "fun"

                        Hint { raw: "harmless jokes for the bar, the desktop and whoever looks at your screen." }
                        Item { width: 1; height: 4 }
                        Heading { raw: "BAR" }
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
                        SettingRow {
                            title: "Bar text"; desc: "rewrites the bar and desktop widget text (settings stay readable)"
                            tags: "uwu leet 1337 backwards reverse text owo"
                            Choice { key: "fun_text"; options: ["off", "uwu", "leet", "backwards"]; labels: ["off", "uwu", "l33t", "sdrawkcab"] }
                        }
                        SettingRow {
                            title: "Haunted bar"; desc: "every few minutes something in the bar misbehaves for a few seconds: the clock runs backwards, the volume climbs to 666, workspaces shuffle"
                            tags: "haunt ghost spooky clock volume 666"
                            Toggle { key: "fun_haunt"; fallback: false }
                            Block { text: "try it"; onClicked: Theme.tryHaunt() }
                        }
                        SettingRow {
                            title: "Mood face"; desc: "a bar widget: a little face that reacts to CPU, RAM and heat. click it"
                            tags: "mood face emoji kaomoji widget cpu"
                            Block {
                                text: Theme.widget("mood") ? "in the bar" : "add to bar"
                                on: Theme.widget("mood")
                                onClicked: {
                                    const l = JSON.parse(JSON.stringify(Theme.layout("bar_layout")));
                                    if (Theme.widget("mood")) for (const z in l) l[z] = l[z].filter(k => k !== "mood");
                                    else l.right = ["mood"].concat(l.right || []);
                                    Theme.set("bar_layout", l);
                                }
                            }
                        }
                        SettingRow {
                            title: "Upside down"; desc: "once a day, at a random time, every screen turns upside down for half a minute, apps and all (the mouse doesn't turn with it)"
                            tags: "flip upside down rotate australia"
                            Toggle { key: "fun_flip"; fallback: false }
                            Block { text: "try it"; onClicked: Theme.flip() }
                        }

                        Item { width: 1; height: 8 }
                        Heading { raw: "DESKTOP" }
                        SettingRow {
                            title: "Activate Linux"; desc: "the unactivated-Windows watermark, bottom right of every screen, above everything (clicks go through)"
                            tags: "watermark activate windows license joke прикол активация"
                            Toggle { key: "fun_activate"; fallback: false }
                        }
                        SettingRow {
                            title: "Watermark name"; desc: "what the watermark wants you to activate"
                            tags: "watermark activate name distro"
                            Choice { key: "fun_activate_name"; options: ["Linux", "saltator", "distro"]; labels: ["Linux", "saltator", Theme.distro || "distro"] }
                        }
                        SettingRow {
                            title: "Snow"; desc: "pixel snow falls over the wallpaper, behind your windows"
                            tags: "snow winter christmas new year flakes"
                            Toggle { key: "fun_snow"; fallback: false }
                        }
                        SettingRow {
                            title: "Rain"; desc: "drops, splashes, puddles and lightning. weather: only when it really rains / snows / thunders where you are (wttr.in, by your IP)"
                            tags: "rain weather storm thunder lightning puddle"
                            Choice { key: "fun_rain"; options: ["off", "on", "weather"] }
                        }
                        SettingRow {
                            title: "Seasons"; desc: "winter snow, spring petals, fireflies on summer nights, autumn leaves, bats on Halloween, fireworks at New Year's midnight"
                            tags: "season leaves petals fireflies halloween bats fireworks new year"
                            Toggle { key: "fun_season"; fallback: false }
                        }
                        SettingRow {
                            title: "Bouncing logo"; desc: "a logo drifts around the desktop behind your windows and changes color on every wall. hitting a corner counts"
                            tags: "dvd logo bounce screensaver corner"
                            Toggle { key: "fun_dvd"; fallback: false }
                        }
                        SettingRow {
                            title: "Cursor trail"; desc: "sparks behind the cursor while it moves over the desktop"
                            tags: "trail sparkle mouse cursor"
                            Toggle { key: "fun_trail"; fallback: false }
                        }
                        SettingRow {
                            title: "Guestbook"; desc: "a desktop card anyone at your desk can scribble on; add it in edit widgets"
                            tags: "guestbook note sticky draw scribble card"
                            Block { text: "edit widgets"; onClicked: { Theme.settingsOpen = false; Theme.deskEdit = true; } }
                        }

                        Item { width: 1; height: 8 }
                        Heading { raw: "SCREENSAVER" }
                        SettingRow {
                            title: "Screensaver"; desc: "when you're away, before the lock: pipes, a starfield or falling characters in your colors. any input ends it"
                            tags: "screensaver idle pipes stars matrix"
                            Choice { key: "fun_saver"; options: ["off", "pipes", "stars", "matrix"] }
                        }
                        SettingRow {
                            title: "Starts after"; desc: "idle minutes (set it below the auto lock on Lock & idle)"
                            tags: "screensaver idle minutes"
                            Choice { key: "fun_saver_after"; options: [1, 2, 5, 10]; labels: ["1m", "2m", "5m", "10m"]; fallback: 5 }
                            Block { text: "try it"; onClicked: { Theme.settingsOpen = false; if ((Theme.settings.fun_saver ?? "off") === "off") Theme.set("fun_saver", "pipes"); Theme.saverOn = true; } }
                        }

                        Item { width: 1; height: 8 }
                        Heading { raw: "PRANKS" }
                        Hint { raw: "full screen on every monitor; any key or click makes it go away, nothing really happens. also `saltator panic`." }
                        SettingRow {
                            title: "Kernel panic"; desc: "a Linux kernel panic, with a few extra lines about too much rice"
                            tags: "crash panic fake prank kernel"
                            Block { text: "PANIC"; on: true; onClicked: { Theme.settingsOpen = false; Theme.startPrank("panic"); } }
                        }
                        SettingRow {
                            title: "Blue screen"; desc: "the other operating system's sad face, with a progress counter and a QR code to nowhere"
                            tags: "bsod blue screen crash prank windows"
                            Block { text: "BSOD"; on: true; onClicked: { Theme.settingsOpen = false; Theme.startPrank("bsod"); } }
                        }
                        SettingRow {
                            title: "Endless update"; desc: "\"working on updates\" that crawls up to 99% and stays there"
                            tags: "update prank windows progress"
                            Block { text: "UPDATE"; on: true; onClicked: { Theme.settingsOpen = false; Theme.startPrank("update"); } }
                        }

                        Item { width: 1; height: 8 }
                        Heading { raw: "ACHIEVEMENTS" }
                        Hint { raw: Object.keys(Theme.ach.got).filter(k => !(Theme.achievementList.find(a => a.id === k) || {}).secret).length + " / " + Theme.achievementList.filter(a => !a.secret).length + " unlocked" }
                        Hint {
                            visible: !app.query && Object.keys(Theme.ach.got).some(k => (Theme.achievementList.find(a => a.id === k) || {}).secret)
                            raw: Theme.achievementList.filter(a => a.secret && Theme.ach.got[a.id]).length + " / " + Theme.achievementList.filter(a => a.secret).length + " secret"
                        }
                        // five minutes on this page
                        Timer { running: app.page === "fun" && !app.query; interval: 300000; onTriggered: Theme.achieve("stillhere") }
                        Flow {
                            visible: !app.query
                            width: parent.width
                            spacing: 6
                            Repeater {
                                model: Theme.achievementList
                                Rectangle {
                                    required property var modelData
                                    readonly property bool got: !!Theme.ach.got[modelData.id]
                                    visible: !modelData.secret || got || Theme.settings.fun_secret === true
                                    width: (parent.width - 6) / 2
                                    height: 46
                                    color: got ? Theme.c.bg_alt : "transparent"
                                    border.width: got ? 0 : 1
                                    border.color: Theme.c.dim
                                    // its tier's trophy once unlocked, a silhouette before (Theme.achIcon)
                                    Image {
                                        x: 8
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: 32; height: 32
                                        smooth: false
                                        cache: false
                                        source: Theme.trophyGen > 0 ? "file://" + Theme.achIcon(modelData.id, parent.got) : ""
                                    }
                                    Column {
                                        x: 48
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: parent.width - 60
                                        spacing: 2
                                        GradText {
                                            raw: parent.parent.got ? Theme.tr(modelData.name) : "???"
                                            tr: false
                                            font.family: Theme.font; font.pixelSize: 13
                                            color: parent.parent.got ? Theme.c.bright : Theme.c.dim
                                        }
                                        GradText {
                                            width: parent.width
                                            elide: Text.ElideRight
                                            raw: modelData.secret && !parent.parent.got ? "secret" : modelData.desc
                                            font.family: Theme.font; font.pixelSize: 13; color: Theme.c.dim
                                        }
                                    }
                                }
                            }
                        }

                        // konami code in the launcher shows this
                        Item { visible: Theme.settings.fun_secret === true; width: 1; height: 8 }
                        Heading { visible: !app.query && Theme.settings.fun_secret === true; raw: "SECRET" }
                        Hint { visible: !app.query && Theme.settings.fun_secret === true; raw: "you found it. ↑↑↓↓←→←→BA" }
                        SettingRow {
                            visible: matched && Theme.settings.fun_secret === true
                            title: "Party mode"; desc: "the whole palette spins round the color wheel"
                            tags: "party rainbow hue secret"
                            Toggle { key: "fun_party"; fallback: false }
                        }
                        SettingRow {
                            visible: matched && Theme.settings.fun_secret === true
                            title: "Screen filter"; desc: "over everything, apps too: an old CRT, sepia film, chunky pixels, or a little drunk. off in game mode"
                            tags: "filter crt film pixel drunk retro secret shader"
                            Choice { key: "fun_filter"; options: ["off", "crt", "film", "pixel", "drunk"]; labels: ["off", "crt", "film", "pixel", "drunk"] }
                        }
                        SettingRow {
                            visible: matched && Theme.settings.fun_secret === true
                            title: "Screen tricks"; desc: "one barrel roll, or 20 seconds of everything mirrored (the mouse stays the right way round)"
                            tags: "barrel roll mirror spin secret"
                            Block { text: "barrel roll"; onClicked: Theme.screenFx("roll") }
                            Block { text: "mirror"; onClicked: { Quickshell.execDetached(["saltator", "mirror", "20"]); Theme.achieve("mirror"); } }
                        }
                        Hint {
                            visible: !app.query && Theme.settings.fun_secret === true
                            raw: "there's more. try typing things into the launcher: things you'd say to a computer, or to a bird."
                        }
                    }

                    // ================= ABOUT
                    Page {
                        id: pAbout
                        pid: "about"
                        spacing: 6

                        SettingRow {
                            title: "Language"; desc: "shell text: bar, widgets, popups, settings. auto follows $LANG"
                            tags: "language russian english язык русский"
                            Choice { key: "lang"; options: ["auto", "en", "ru"]; labels: ["auto", "English", "Русский"] }
                        }
                        Item { width: 1; height: 10 }

                        Repeater {
                            model: [
                                ["right-click bar", "quick widget toggles"],
                                ["right-click desktop", "desktop menu: edit widgets, wallpaper"],
                                ["Mod+Shift+Slash", "every keybind at a glance"],
                                ["Keybinds page", "change any shortcut, or add your own"],
                            ]
                            Row {
                                required property var modelData
                                readonly property bool matched: !app.query || app.match(modelData.join(" ") + " " + modelData.map(Theme.tr).join(" ") + " key keybind shortcut help")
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
