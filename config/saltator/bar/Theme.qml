// shared colors (from ~/.config/saltator/colors.json, rewritten by `saltator theme`), settings, popup state
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: theme

    property var c: ({ bg: "#221838", bg_alt: "#2e2150", fg: "#cfc6ee", bright: "#ece8f7", mid: "#6e5fa8", dim: "#5d5677", outer: "#130e22" })
    readonly property string font: "CozetteVector"
    readonly property string home: Quickshell.env("HOME")

    // ~/.config/saltator/settings.json — also read by the `saltator` script (matugen, disabled_apps)
    readonly property var defaults: ({
        matugen: true,          // recolor matugen apps from the wallpaper
        disabled_apps: [],      // apptheme ids left out of matugen
        bar_width: "normal",    // narrow | normal | full
        clock_seconds: false,
        show_media: true,
        bar_position: "bottom", // bottom | top | left | right
        bar_floating: false,    // lifted off the screen edge instead of docked to it
        bar_style: "strip",     // strip (one band) | islands (a box per zone) | pills (a box per widget)
        bar_output: "all",      // all | an output name (DP-1 ...): which monitors get a bar
        date_format: "dd.MM.yyyy",
        // bar widgets per zone, in order (settings app > BAR drags them around); GAME / REC badges always lead the left zone
        bar_layout: {
            left: ["workspaces", "media"],
            center: ["date", "clock"],
            right: ["tray", "notifs", "vol", "net", "bt"],
        },
        dnd: false,             // notification popups muted (critical still shows)
        dnd_mute: true,         // DND also mutes messaging apps' sounds (not during calls)
        // old desktop columns; only read once to build desktop_widgets
        desktop_layout: {
            left: ["clock", "calendar", "stats", "media"],
            right: ["lyrics", "cava"],
        },
        // free-placed desktop cards (edit mode: right-click desktop > edit widgets, `saltator widgets`), see deskList
        desktop_widgets: null,
        desk_grid: true,        // edit mode snaps to a 20px grid
        launcher_icons: "letters", // letters | tinted | color | off
        lock_blur: true,        // lock screen: blurred wallpaper behind the clock
        lock_media: true,       // lock screen: now playing + controls
        idle_lock: 15,          // minutes until auto lock (0 = never), see `saltator awake`
        idle_off: 20,           // minutes until screens power off (0 = never)
        text_gradient: true,    // GradText: theme color -> white across the text
        bar_gradient: true,     // meters / progress / cava bars fade theme color -> white
        glitch: false,          // bar + desktop widget text corrupts for a moment now and then
        glitch_amount: 40,      // 10 = a rare blip .. 100 = almost always glitching
    })
    readonly property string barPos: ["top", "left", "right"].includes(settings.bar_position) ? settings.bar_position : "bottom"
    readonly property bool top: barPos === "top"
    // side bar: zones stack top / middle / bottom, widgets one under another
    readonly property bool vertical: barPos === "left" || barPos === "right"
    // bar on this monitor? a picked monitor that isn't plugged in falls back to all of them
    function barOn(name) {
        const o = settings.bar_output;
        return !o || o === "all" || o === name || !Quickshell.screens.some(s => s.name === o);
    }
    readonly property string barStyle: ["islands", "pills"].includes(settings.bar_style) ? settings.bar_style : "strip"
    readonly property int barThick: 26   // bar height, or width on a side (same both ways)
    // side bar text: one word per line, long ones split at . : (18.12 -> 18/12, VOL 80% -> VOL/80%), max 4 chars
    function stackText(s) {
        const out = [];
        for (const w of String(s).split(" ").filter(x => x)) {
            if (w.length <= 4) { out.push(w); continue; }
            const parts = w.split(/[.:]/).filter(x => x);
            for (const p of parts.length > 1 ? parts : [w]) out.push(p.slice(0, 4));
        }
        return out.join("\n");
    }
    // desktop cards measure x from the screen edge they're anchored to; a side bar on that edge pushes them in
    function sideOff(ax) { return (barPos === "left" && !ax) || (barPos === "right" && ax) ? barThick + barGap : 0; }
    readonly property bool floating: !!settings.bar_floating
    readonly property int barGap: floating ? 8 : 0   // floating bar's distance from the screen edges

    // every widget the bar / desktop can show: key, name, one-line description (settings app chips)
    readonly property var barWidgets: [
        { key: "workspaces", name: "Workspaces", desc: "numbers for this monitor's workspaces" },
        { key: "media", name: "Media", desc: "now playing; click pause, scroll skip" },
        { key: "date", name: "Date", desc: "date in the chosen format" },
        { key: "clock", name: "Clock", desc: "time, optional seconds" },
        { key: "cpu", name: "CPU", desc: "processor load, click for btop" },
        { key: "ram", name: "RAM", desc: "memory used" },
        { key: "temp", name: "Temp", desc: "CPU temperature, bold when hot" },
        { key: "disk", name: "Disk", desc: "how full / is" },
        { key: "battery", name: "Battery", desc: "laptop, mouse, keyboard, gamepad... click for every device" },
        { key: "uptime", name: "Uptime", desc: "time since boot" },
        { key: "tray", name: "Tray", desc: "app icons; right click for menus" },
        { key: "notifs", name: "Notifications", desc: "count, click for the center" },
        { key: "vol", name: "Volume", desc: "click for sound, scroll to change" },
        { key: "net", name: "Network", desc: "connection name, click for wifi" },
        { key: "bt", name: "Bluetooth", desc: "connected devices, click for bt" },
        { key: "launcher", name: "Apps", desc: "button that opens the launcher" },
        { key: "lock", name: "Lock", desc: "button that locks the screen" },
    ]
    readonly property var deskWidgets: [
        // cat = edit toolbar group, w = default width, h = default height for cards that stretch (else from content)
        { key: "clock", cat: "time", w: 300, name: "Clock", desc: "big clock, click for timers" },
        { key: "calendar", cat: "time", w: 300, name: "Calendar", desc: "month, holidays, click a day for tasks" },
        { key: "text", cat: "time", w: 300, name: "Text", desc: "a line of your own text" },
        { key: "media", cat: "media", w: 300, name: "Now playing", desc: "cover, seek bar, controls" },
        { key: "lyrics", cat: "media", w: 300, h: 302, name: "Lyrics", desc: "synced lyrics from lrclib" },
        { key: "cava", cat: "media", w: 300, h: 162, name: "Visualizer", desc: "blocky cava bars" },
        { key: "cava", cat: "media", w: 300, h: 162, name: "Bare visualizer", desc: "just the bars, no card behind them", preset: { frame: false } },
        { key: "stats", cat: "system", w: 300, name: "System", desc: "cpu ram temp disk meters" },
        { key: "batteries", cat: "system", w: 300, name: "Batteries", desc: "every device with a battery" },
        { key: "activity", cat: "system", w: 580, minW: 580, minH: 200, name: "Activity", desc: "pfp + a year of PC time or github" },
    ]
    readonly property var deskCats: [
        { key: "time", name: "TIME & TEXT" },
        { key: "media", name: "MEDIA" },
        { key: "system", name: "SYSTEM" },
    ]
    readonly property var barZones: ["left", "center", "right"]
    readonly property var deskZones: ["left", "right"]

    // layout = { zone: [keys] }; kind is "bar_layout" or "desktop_layout"
    function layout(kind) { return settings[kind] || defaults[kind]; }
    function zoneOf(kind, key) {
        const l = layout(kind);
        return Object.keys(l).find(z => (l[z] || []).includes(key)) || "";
    }
    // move key into zone at index ("" zone = take it off); index -1 appends
    function place(kind, key, zone, index) {
        const l = layout(kind);
        const next = {};
        for (const z of Object.keys(defaults[kind])) next[z] = (l[z] || []).filter(k => k !== key);
        if (zone && next[zone]) {
            const list = next[zone];
            list.splice(index < 0 || index > list.length ? list.length : index, 0, key);
        }
        set(kind, next);
    }
    function resetLayout(kind) { set(kind, JSON.parse(JSON.stringify(defaults[kind]))); }

    // on/off toggles (bar menu): off removes, on goes back to the zone it has by default (right if none)
    function widget(key) { return zoneOf("bar_layout", key) !== ""; }
    function setWidget(key, value) {
        if (value === widget(key)) return;
        const home = Object.keys(defaults.bar_layout).find(z => defaults.bar_layout[z].includes(key)) || "right";
        place("bar_layout", key, value ? home : "", -1);
    }
    // ---- desktop widgets: [{id, key, out ("" = every screen), x, y, ax, ay, w, h, scale, opacity, frame, text}]
    // x / y are the distance from the left / top edge, or from the right / bottom one when ax / ay is 1
    // (picked on drop by the screen half the card sits in, so cards on "every screen" keep to their edge)
    function deskInfo(key) { return deskWidgets.find(w => w.key === key) || { key: key, w: 300, name: key }; }
    function newDesk(key, extra) {
        const info = deskInfo(key);
        return Object.assign({ id: key + "-" + Date.now().toString(36) + Math.floor(Math.random() * 1000), key: key, out: "",
            x: 40, y: 40, ax: 0, ay: 0, w: info.w, h: info.h || 0, scale: 1, opacity: 1, frame: true, text: "" }, extra || {});
    }
    // the old left / right columns, stacked with each card's usual height
    function deskFromLayout(layout) {
        const est = { clock: 140, calendar: 182, stats: 128, media: 165, lyrics: 302, cava: 162, text: 80 };
        const out = [];
        for (const side of ["left", "right"]) {
            let y = top ? 40 + barThick + barGap : 40;
            for (const key of layout[side] || []) {
                out.push(newDesk(key, { id: key + "-" + side, x: 40, y: y, ax: side === "right" ? 1 : 0 }));
                y += est[key] + 14;
            }
        }
        return out;
    }
    readonly property var deskList: settings.desktop_widgets || deskFromLayout(layout("desktop_layout"))
    function setDeskList(list) { set("desktop_widgets", list); }
    function editDesk(id, patch) {
        setDeskList(deskList.map(w => w.id === id ? Object.assign({}, w, patch) : w));
    }
    function addDesk(key, extra) {
        const w = newDesk(key, extra);
        setDeskList(deskList.concat([w]));
        return w.id;
    }
    function removeDesk(id) { setDeskList(deskList.filter(w => w.id !== id)); }
    function resetDesk() { setDeskList(deskFromLayout(defaults.desktop_layout)); }
    property bool deskEdit: false

    function desk(key) { return deskList.some(w => w.key === key); }
    // timer / calendar popups open beside the card: { left, top, side margin }
    function deskBeside(key) {
        const w = deskList.find(d => d.key === key);
        if (!w) return { left: true, top: 40, margin: 354 };
        return { left: !w.ax, top: w.ay ? 40 : w.y, margin: w.x + Math.round(w.w * w.scale) + 14 };
    }
    function setDesk(key, value) {
        if (value === desk(key)) return;
        if (value) addDesk(key, ["lyrics", "cava"].includes(key) ? { ax: 1 } : {});
        else setDeskList(deskList.filter(w => w.key !== key));
    }
    readonly property bool desktopOn: deskList.length > 0

    // old per-widget toggles (widgets / desktop / desktop_position) -> zone layouts
    function migrate(loaded) {
        if (!loaded.bar_layout && loaded.widgets) {
            const on = k => loaded.widgets[k] ?? true;
            loaded.bar_layout = {
                left: ["workspaces", "media"].filter(on),
                center: ["date", "clock"].filter(on),
                right: ["cpu", "ram", "temp", "disk", "battery", "uptime", "tray", "notifs", "vol", "net", "bt"]
                    .filter(k => loaded.widgets[k] ?? ["tray", "notifs", "vol", "net", "bt"].includes(k)),
            };
        }
        if (!loaded.desktop_layout && loaded.desktop) {
            const on = k => loaded.desktop[k] ?? true;
            const info = ["clock", "calendar", "stats", "media"].filter(on);
            const music = ["lyrics", "cava"].filter(on);
            const right = loaded.desktop_position === "right";
            loaded.desktop_layout = { left: right ? music : info, right: right ? info : music };
        }
        delete loaded.widgets;
        delete loaded.desktop;
        delete loaded.desktop_position;
        return loaded;
    }
    property var settings: defaults

    // GradText: StyledText with one color span per character, theme fg -> white
    readonly property bool gradText: settings.text_gradient ?? true
    readonly property bool barGrad: settings.bar_gradient ?? true
    // cell width of the pixel font per px of size, for spreading a gradient over what an elided text shows
    readonly property real charW: fontMetrics.averageCharacterWidth / 13
    FontMetrics { id: fontMetrics; font.family: theme.font; font.pixelSize: 13 }
    // `from` mixed toward white by t (0..1), as #rrggbb
    function shade(from, t) {
        const hex = String(from).replace("#", "");
        const rgb = [0, 2, 4].map(i => parseInt(hex.substr(hex.length === 8 ? i + 2 : i, 2), 16));
        const k = Math.max(0, Math.min(1, t));
        return "#" + rgb.map(v => Math.round(v + (255 - v) * k).toString(16).padStart(2, "0")).join("");
    }
    // plain object, mutated in place: reading it from bindings never notifies (a counter property looped)
    readonly property var gradStore: ({ map: {}, size: 0 })
    // span: how many characters the full fade covers (0 = the whole string; elided text passes what fits)
    function gradient(str, span, from) {
        const base = from ? String(from) : c.fg;
        const key = base + "\u0001" + (span | 0) + "\u0001" + str;
        const store = gradStore;
        const hit = store.map[key];
        if (hit !== undefined) return hit;
        const chars = Array.from(str);
        const n = Math.max(1, (span > 0 ? Math.min(span, chars.length) : chars.length) - 1);
        const esc = ch => ch === "&" ? "&amp;" : ch === "<" ? "&lt;" : ch === ">" ? "&gt;" : ch;
        let out = "";
        chars.forEach((ch, i) => {
            // styled text collapses spaces like html: keep runs, leading and trailing ones as nbsp
            if (ch === " ") { out += i === 0 || i === chars.length - 1 || chars[i - 1] === " " ? "&nbsp;" : " "; return; }
            if (ch === "\n") { out += "<br>"; return; }
            out += "<font color=\"" + shade(base, i / n) + "\">" + esc(ch) + "</font>";
        });
        // lyrics / clocks churn through strings: start over instead of growing forever
        if (store.size > 2000) { store.map = {}; store.size = 0; }
        store.map[key] = out;
        store.size++;
        return out;
    }

    function set(key, value) {
        const next = Object.assign({}, settings);
        next[key] = value;
        settings = next;
        settingsFile.setText(JSON.stringify(next, null, 2) + "\n");
    }

    // which popup is open ("" / "panel" / "wall" / "notifs" / "launcher" / ...) and on which output
    property string open: ""
    // the settings app is a normal window, not a per-output popup
    property bool settingsOpen: false
    property string settingsPage: "bar"
    property string launcherMode: ""   // prefilled launcher query ("=" calc, ">" command, "/" clipboard)
    property string launcherCat: "all" // launcher category tab, remembered between opens

    // launcher categories: settings.launcher_categories = [{name, apps: [desktop entry ids]}]
    readonly property var categories: settings.launcher_categories || []
    function setCategories(list) { set("launcher_categories", list); }
    function editCategory(i, change) {
        const list = categories.map(c => ({ name: c.name, apps: c.apps.slice() }));
        if (!list[i]) return;
        change(list[i], list);
        setCategories(list);
    }

    // TintIcon.qml: silhouettes that aren't cached yet, made in one batch; tintSerial reloads the images after
    property int tintSerial: 0
    property var tintQueue: ({})
    property var tintTried: ({})    // once per run: an icon magick can't read isn't retried on every reload
    function requestTint(src, hex, out) {
        if (!src || tintTried[out]) return;
        tintTried[out] = true;
        tintQueue[out] = [src, hex, out];
        if (!tintTimer.running) tintTimer.start();   // not restart(): requests keep trickling in while a list scrolls
    }
    Timer {
        id: tintTimer
        interval: 120
        onTriggered: {
            if (tintProc.running) { restart(); return; }
            const jobs = Object.values(theme.tintQueue);
            if (!jobs.length) return;
            theme.tintQueue = {};
            tintProc.command = ["python3", "-I", theme.home + "/.config/saltator/icontint.py"].concat([].concat(...jobs));
            tintProc.running = true;
        }
    }
    Process {
        id: tintProc
        onExited: theme.tintSerial++
    }

    // launcher usage counts (desktop entry id -> launches). kept here because the launcher window is destroyed
    // as soon as an app starts, which would drop a write still pending in it
    property var launchCounts: ({})
    function bumpLaunch(id) {
        const next = Object.assign({}, launchCounts);
        next[id] = (next[id] || 0) + 1;
        launchCounts = next;
        launchFile.setText(JSON.stringify(next) + "\n");
    }
    function resetLaunches() {
        launchCounts = {};
        launchFile.setText("{}\n");
    }
    FileView {
        id: launchFile
        path: theme.home + "/.local/state/saltator/launcher.json"
        watchChanges: true
        __printErrors: false
        onFileChanged: reload()
        onLoaded: { try { theme.launchCounts = JSON.parse(text()) || {}; } catch (e) {} }
    }
    property string panelTab: "sound"  // ControlPanel category
    property string calDate: ""        // CalPopup day (YYYY-MM-DD)
    property string batteryReq: ""     // "OUTPUT|time": `saltator batteries` toggles the battery popup there
    property string activityOn: ""  // output whose date/activity popup should open (IPC)
    property string barMenuOn: ""   // output whose bar menu should open (IPC); reset after use
    property string output: ""

    // glitch effect (settings.glitch): now and then a burst where some GradTexts in the bar and desktop
    // widgets (picked by a hash of their text and the burst's seed) show corrupted characters, in place.
    // glitch_amount (10-100) sets how often, how long and how much of the text
    readonly property bool glitchy: settings.glitch === true
    readonly property real glitchAmt: (Math.max(10, Math.min(100, settings.glitch_amount ?? 40)) - 10) / 90
    property bool glitchOn: false
    property int glitchSeed: 0
    function mix(a, b) { return a + (b - a) * glitchAmt; }
    Timer {
        id: glitchWait
        running: theme.glitchy
        interval: 2500
        onTriggered: {
            theme.glitchSeed = Math.floor(Math.random() * 1e9);
            theme.glitchOn = true;
            glitchHold.interval = theme.mix(220, 420) + Math.random() * theme.mix(80, 240);
            glitchHold.restart();
            // 10%: every 8-20 s .. 100%: back to back
            interval = glitchHold.interval + theme.mix(8000, 120) + Math.random() * theme.mix(12000, 400);
            restart();
        }
    }
    Timer { id: glitchHold; interval: 150; onTriggered: theme.glitchOn = false }
    function glitchHash(str) {
        let h = glitchSeed | 0;
        for (let i = 0; i < str.length; i++) h = Math.imul(h ^ str.charCodeAt(i), 2654435761) >>> 0;
        return (h >>> 0) / 4294967296;
    }
    // 10%: about one text in thirty takes part in a burst .. 100%: almost half
    function glitchHit(str) { return glitchOn && str.length > 0 && glitchHash(str) < mix(0.035, 0.45); }
    function glitchText(str) {
        const junk = "░░░▒·:";   // light shades only: a soft flicker, not a hard block
        let h = glitchHash(str + "x");
        return Array.from(str).map(ch => {
            h = (h * 9301 + 0.49297) % 1;
            return ch !== " " && h < theme.mix(0.1, 0.3) ? junk[Math.floor(h * 1000) % junk.length] : ch;
        }).join("");
    }

    // screenshots (`saltator shot`): the last shot's path (ShotPopup shows while set), its output, a serial that
    // restarts the popup on every new shot, and the editor (ShotEditor) flag
    property string shot: ""
    property string shotOutput: ""
    property int shotSerial: 0
    property bool shotEdit: false

    // night light / keep awake / screen recording, pushed by the `saltator` script over IPC
    property var states: ({ night: false, awake: false, rec: false })
    function setState(key, value) {
        const next = Object.assign({}, states);
        next[key] = value;
        states = next;
    }
    Process {
        running: true
        command: ["saltator", "status"]
        stdout: StdioCollector {
            onStreamFinished: { try { theme.states = JSON.parse(text); } catch (e) {} }
        }
    }

    // on-screen display for volume / brightness keys (Osd.qml); serial bumps re-show it
    property string osdKind: ""
    property int osdValue: 0
    property bool osdMuted: false
    property int osdSerial: 0
    function osd(kind, value, muted) {
        osdKind = kind;
        osdValue = value;
        osdMuted = !!muted;
        osdSerial++;
    }

    function toggle(name, out) {
        if (name === "settings") {
            settingsOpen = !settingsOpen;
            if (settingsOpen && open !== "launcher") open = "";
            return;
        }
        if (open === name) {
            open = "";
        } else {
            output = out;
            open = name;
        }
    }

    FileView {
        path: theme.home + "/.config/saltator/colors.json"
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            try { theme.c = JSON.parse(text()); } catch (e) {}
        }
    }

    FileView {
        id: settingsFile
        path: theme.home + "/.config/saltator/settings.json"
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            try {
                const loaded = JSON.parse(text());
                const migrated = !loaded.bar_layout && !!loaded.widgets;
                theme.settings = Object.assign({}, theme.defaults, theme.migrate(loaded));
                if (migrated) settingsFile.setText(JSON.stringify(theme.settings, null, 2) + "\n");
            } catch (e) {}
        }
    }
}
