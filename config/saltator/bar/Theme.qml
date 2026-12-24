// shared colors (from ~/.config/saltator/colors.json, rewritten by `saltator theme`), settings, popup state
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: theme

    // colors.json; c is what everything draws with (party mode spins its hue, see below)
    property var cFile: ({ bg: "#221838", bg_alt: "#2e2150", fg: "#cfc6ee", bright: "#ece8f7", mid: "#6e5fa8", dim: "#5d5677", outer: "#130e22" })
    readonly property var c: partyOn ? partyColors : cFile
    // settings > Mode light: gen.py wrote a light palette (light bg, dark text); highlights fade to black, not white
    readonly property bool light: Qt.color(cFile.bg).hslLightness > 0.5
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
            right: ["privacy", "updates", "tray", "notifs", "vol", "net", "bt"],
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
        desk_layouts: [],       // named presets [{name, widgets}], next to desktop_widgets ("main")
        desk_layout: "",        // the one for wallpapers without their own ("" = main)
        desk_walls: ({}),       // { wallpaper path: layout name }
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
        lang: "auto",           // auto ($LANG) | en | ru: shell text language (lang/ru.json)
        // fun page
        fun_activate: false,    // "Activate Linux" watermark, bottom right of every screen
        fun_activate_name: "Linux", // Linux | saltator | distro
        fun_dvd: false,         // bouncing logo on the desktop
        fun_snow: false,        // snow falls over the wallpaper
        fun_text: "off",        // off | uwu | leet | backwards: bar + desktop widget text
        fun_trail: false,       // sparks behind the cursor over the desktop
        fun_rain: "off",        // off | on | weather (rain / snow / thunder from wttr.in for your IP's location)
        fun_season: false,      // leaves, petals, fireflies, bats on Halloween, fireworks at New Year
        fun_saver: "off",       // off | pipes | stars | matrix: screensaver when idle (before the lock)
        fun_saver_after: 5,     // minutes
        fun_haunt: false,       // the bar misbehaves for a few seconds now and then
        fun_flip: false,        // once a day every screen turns upside down (apps too) for half a minute
        fun_secret: false,      // konami code in the launcher unlocks the secret section
        fun_party: false,       // secret: the theme hue spins
        fun_filter: "off",      // secret: off | crt | drunk | film | pixel, an Umbriel screen effect (`saltator fx`)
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
        { key: "mood", name: "Mood", desc: "a little face that reacts to CPU, RAM and heat" },
        { key: "privacy", name: "Privacy", desc: "MIC / CAM / SCR while an app uses them; click for which" },
        { key: "updates", name: "Updates", desc: "pending package updates, click to update in foot" },
    ]
    readonly property var deskWidgets: [
        // cat = edit toolbar group, w = default width, h = default height for cards that stretch (else from content)
        { key: "clock", cat: "time", w: 300, name: "Clock", variant: "normal", desc: "big clock, click for timers" },
        { key: "clock", cat: "time", w: 300, name: "Bare clock", variant: "bare", desc: "just digits, they stretch to the box", preset: { frame: false, bare: true, h: 160, opacity: 0.8 } },
        { key: "calendar", cat: "time", w: 300, name: "Calendar", desc: "month, holidays, click a day for tasks" },
        { key: "text", cat: "time", w: 300, name: "Text", desc: "a line of your own text" },
        { key: "media", cat: "media", w: 300, name: "Now playing", desc: "cover, seek bar, controls" },
        { key: "lyrics", cat: "media", w: 300, h: 302, name: "Lyrics", desc: "synced lyrics from lrclib" },
        { key: "cava", cat: "media", w: 300, h: 162, name: "Visualizer", variant: "normal", desc: "blocky cava bars" },
        { key: "cava", cat: "media", w: 300, h: 162, name: "Bare visualizer", variant: "bare", desc: "just the bars, no card behind them", preset: { frame: false } },
        { key: "disc", cat: "media", w: 220, name: "Disc", desc: "spinning cover; click pauses, scroll skips", preset: { frame: false } },
        { key: "stats", cat: "system", w: 300, name: "System", desc: "cpu ram temp disk meters" },
        { key: "discord", cat: "system", w: 300, name: "Discord DMs", desc: "who messaged or called you, names only" },
        { key: "batteries", cat: "system", w: 300, name: "Batteries", desc: "every device with a battery" },
        { key: "weather", cat: "time", w: 300, name: "Weather", desc: "now + 3 days from wttr.in, set a city in the edit bar" },
        { key: "blobclock", cat: "time", w: 160, name: "Blob clock", variant: "blob", desc: "analog, click for timers", preset: { frame: false } },
        { key: "blobclock", cat: "time", w: 160, name: "Bare hands", variant: "bare hands", desc: "analog, just hands and four marks", preset: { frame: false, bare: true } },
        { key: "guestbook", cat: "time", w: 300, h: 200, name: "Guestbook", desc: "a sticky note anyone can scribble on" },
        { key: "photo", cat: "media", w: 260, h: 260, name: "Photo frame", desc: "a picture you pick, rounded corners", preset: { round: 18 } },
        { key: "note", cat: "time", w: 280, name: "Notes", desc: "a todo list: click an item to tick it" },
        { key: "countdown", cat: "time", w: 300, name: "Countdown", desc: "days / hours until a date you set" },
        { key: "quote", cat: "time", w: 340, name: "Quote", desc: "a line from your quotes file, new every day" },
        // lock screen only (bar/lock.qml): the add list shows them there
        { key: "pass", cat: "lock", w: 380, name: "Password", desc: "where you type it: dots, wrong / checking", lockOnly: true, preset: { frame: false, h: 52 } },
        { key: "avatar", cat: "lock", w: 200, name: "Avatar", desc: "your picture and name", lockOnly: true, preset: { frame: false } },
        { key: "date", cat: "lock", w: 360, name: "Date", desc: "MONDAY, 21 DECEMBER", lockOnly: true, preset: { frame: false } },
        { key: "hint", cat: "lock", w: 300, name: "Hint", desc: "press any key / type to unlock", lockOnly: true, preset: { frame: false } },
        { key: "activity", cat: "system", w: 580, minW: 580, minH: 200, name: "Activity", desc: "pfp + a year of PC time or github" },
    ]
    readonly property var deskCats: [
        { key: "time", name: "TIME & TEXT" },
        { key: "media", name: "MEDIA" },
        { key: "system", name: "SYSTEM" },
    ].concat(lockMode ? [{ key: "lock", name: "LOCK" }] : [])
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
    // kinds of one card (clock: normal / bare), picked in the editor's name dropdown
    function deskVariants(key) { return deskWidgets.filter(w => w.key === key); }
    // a card's kind: the one whose preset's bare / frame it has (bare clocks set both, so bare is asked first)
    function deskVariantOf(inst) {
        const vs = deskVariants(inst.key);
        const has = (v, k) => v.preset?.[k] !== undefined && v.preset[k] === (inst[k] ?? (k === "frame"));
        return vs.find(v => has(v, "bare")) ?? vs.find(v => v.preset?.bare === undefined && (inst.bare ?? false) === false && has(v, "frame"))
            ?? vs.find(v => !v.preset?.bare && v.preset?.frame === undefined) ?? vs[0];
    }
    function setDeskVariant(id, v) {
        editDesk(id, Object.assign({ bare: false, frame: true, opacity: 1, h: v.h || 0 }, v.preset || {}));
    }
    function deskInfo(key) { return deskWidgets.find(w => w.key === key) || { key: key, w: 300, name: key }; }
    function newDesk(key, extra) {
        const info = deskInfo(key);
        return Object.assign({ id: key + "-" + Date.now().toString(36) + Math.floor(Math.random() * 1000), key: key, out: "",
            x: 40, y: 40, ax: 0, ay: 0, w: info.w, h: info.h || 0, scale: 1, opacity: 1, frame: true, text: "" }, info.preset || {}, extra || {});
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
    // ---- presets: every wallpaper has its own card setup. "" = main (desktop_widgets), the rest by name in
    // desk_layouts; desk_walls says which one a wallpaper uses, wallpapers without an entry show desk_layout.
    // The first edit on such a wallpaper makes its own copy.
    property string wall: ""        // current wallpaper's path
    FileView {
        path: theme.home + "/.local/state/saltator/source"
        blockLoading: true
        watchChanges: true
        onFileChanged: reload()
        // `saltator theme` truncates before it writes: skip the empty moment
        onLoaded: { const w = text().trim(); if (w) theme.wall = w; }
    }
    // erased card parts show pieces of wall.png: bumped when it was redrawn. Video wallpapers move, so nothing is erased there
    property int wallRev: 0
    readonly property bool wallMoves: /\.(mp4|webm|mkv|mov|gif)$/i.test(wall)
    FileView {
        path: theme.home + "/.local/state/saltator/wall.png"
        preload: false
        watchChanges: true
        onFileChanged: wallSettle.restart()
    }
    Timer { running: true; interval: 1500; onTriggered: theme.cutNeed() }
    Timer { id: wallSettle; interval: 500; onTriggered: { theme.wallRev++; theme.cutNeed(); } }
    // auto erase (card inst.auto): the wallpaper's subject cut out by cutout.py (rembg, own venv) as a white + alpha
    // mask, once per wallpaper; EraseLayer draws the wallpaper through it over the card
    readonly property bool cutWanted: !wallMoves && deskList.some(w => w.auto)
    // what finds the subject, per wallpaper (settings.cut_kinds): auto (anime, else photo, else depth) / anime / photo
    // / depth:N (everything nearer than N, 0..100; plain "depth" = where near and far split)
    readonly property string cutKind: (settings.cut_kinds || {})[wall] ?? "auto"
    readonly property string cutFamily: cutKind.split(":")[0]
    // what the last cut used ("anime" / "photo" / "depth") and its depth level, from cutout.py's stdout
    property var cutInfo: ({})
    function setCutKind(k) { set("cut_kinds", Object.assign({}, settings.cut_kinds || {}, { [wall]: k })); }
    readonly property string cutFile: wall ? home + "/.cache/saltator/cutout/" + Qt.md5(cutKind === "auto" ? wall : wall + "|" + cutKind) + ".png" : ""
    property string cutReady: ""        // cutFile once it exists
    property int cutRev: 0
    property string cutError: ""
    readonly property bool cutBusy: cutProc.running
    onCutWantedChanged: cutNeed()
    onCutFileChanged: cutNeed()
    function cutNeed() {
        if (!cutWanted || !cutFile) return;
        if (cutProc.running) { cutProc.again = true; return; }
        cutProc.target = cutFile;
        cutProc.kind = cutKind;
        cutProc.running = true;
    }
    Process {
        id: cutProc
        property string target: ""
        property bool again: false
        property string kind: "auto"
        command: [theme.home + "/.local/share/saltator/cutout-env/bin/python", "-I", theme.home + "/.config/saltator/cutout.py",
            theme.home + "/.local/state/saltator/wall.png", target, kind]
        stderr: StdioCollector { id: cutErr }
        stdout: StdioCollector { onStreamFinished: { try { theme.cutInfo = JSON.parse(text); } catch (e) { theme.cutInfo = {}; } } }
        onExited: code => {
            if (code === 0) { theme.cutReady = target; theme.cutRev++; theme.cutError = ""; }
            // 4: nothing clearly stands out (landscapes): an empty mask, nothing drawn
            else if (code === 4) { theme.cutReady = ""; theme.cutError = "none"; }
            else theme.cutError = code === 3 || code === 127 || code === -1 ? "setup" : "failed";
            // the wallpaper changed while it ran: once more for the new one
            if (again) { again = false; Qt.callLater(theme.cutNeed); }
        }
    }
    readonly property var deskLayouts: settings.desk_layouts || []
    function hasLayout(name) { return name === "" || deskLayouts.some(l => l.name === name); }
    readonly property string deskDefault: hasLayout(settings.desk_layout || "") ? settings.desk_layout || "" : ""
    readonly property bool deskPinned: { const n = (settings.desk_walls || {})[wall]; return n !== undefined && hasLayout(n); }
    readonly property string deskLayout: deskPinned ? settings.desk_walls[wall] : deskDefault
    readonly property var mainDesk: settings.desktop_widgets || deskFromLayout(layout("desktop_layout"))
    readonly property var deskList: lockMode ? lockCards(lockStep)
        : deskLayout ? deskLayouts.find(l => l.name === deskLayout)?.widgets ?? mainDesk : mainDesk
    readonly property bool deskOwn: deskPinned && !Object.entries(settings.desk_walls).some(([w, n]) => w !== wall && n === deskLayout)
    function setDeskList(list) {
        if (lockMode) { lockPatch({ ["cards" + lockStep]: list }); return; }
        if (wall && !deskOwn) { forkDesk("", list); return; }
        if (!deskLayout) set("desktop_widgets", list);
        else set("desk_layouts", deskLayouts.map(l => l.name === deskLayout ? { name: l.name, widgets: list } : l));
    }
    function wallsWith(name) { return Object.assign({}, settings.desk_walls || {}, { [wall]: name }); }
    function freeName(name) {
        const base = (name || "").trim().slice(0, 28) || "preset";
        let n = base, i = 2;
        while (n === "main" || hasLayout(n)) n = base + " " + i++;
        return n;
    }
    // a new preset for this wallpaper, named after its file unless a name is given
    function forkDesk(name, list) {
        const n = freeName((name || "").trim() || wall.split("/").pop().replace(/\.[^.]*$/, ""));
        const patch = { desk_layouts: deskLayouts.concat([{ name: n, widgets: JSON.parse(JSON.stringify(list)) }]) };
        if (wall) patch.desk_walls = wallsWith(n);
        else patch.desk_layout = n;
        setAll(patch);
        return n;
    }
    function addLayout(name) { return forkDesk(name, deskList); }
    // show a preset on this wallpaper
    function useLayout(name) {
        if (!hasLayout(name)) return;
        if (wall) set("desk_walls", wallsWith(name));
        else set("desk_layout", name);
    }
    // what wallpapers without their own preset start from
    function startLayout(name) { if (hasLayout(name)) set("desk_layout", name); }
    function removeLayout(name) {
        if (!name) return;
        const walls = {};
        for (const [w, n] of Object.entries(settings.desk_walls || {})) if (n !== name) walls[w] = n;
        setAll({ desk_layouts: deskLayouts.filter(l => l.name !== name), desk_walls: walls,
            desk_layout: deskDefault === name ? "" : deskDefault });
    }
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
    // dock on "always": room it keeps from windows. with the bar on the same edge the bar reserves it (a zone of the
    // dock's own would push the bar over the dock)
    // dock pins: settings dock_apps (desktop entry ids), or the most launched apps until it's first edited
    readonly property var dockPins: {
        DesktopEntries.applications.values.length;   // again once entries load
        if (Array.isArray(settings.dock_apps)) return settings.dock_apps;
        return Object.entries(launchCounts).sort((a, b) => b[1] - a[1]).map(e => e[0])
            .filter(id => !!DesktopEntries.byId(id)).slice(0, 6);
    }
    function setDockPins(list) { set("dock_apps", list); }
    readonly property int dockIcon: Math.max(20, Math.min(72, settings.dock_icon ?? 36))
    readonly property string dockPos: ["top", "left", "right"].includes(settings.dock_position) ? settings.dock_position : "bottom"
    readonly property int dockRoom: settings.dock === "always" ? dockIcon + 40 : 0
    // editor "test": clocks run through 00:00, 11:11 ... 99:99 so erased bits that only show at some hours turn up
    property bool clockTest: false
    property int clockTestDigit: 0
    readonly property string clockTestTime: { const d = String(clockTestDigit); return d + d + ":" + d + d; }
    onDeskEditChanged: if (!deskEdit) clockTest = false
    onClockTestChanged: clockTestDigit = 0
    property Timer clockTestTick: Timer {
        interval: 800; repeat: true; running: theme.clockTest
        onTriggered: theme.clockTestDigit = (theme.clockTestDigit + 1) % 10
    }

    // photo frame: pick its picture with zenity. The editor (an overlay) would cover the dialog: it closes meanwhile
    property string deskPick: ""
    property bool pickBack: false
    readonly property bool picking: picker.running
    function pickImage(id) {
        if (picker.running) return;
        deskPick = id;
        pickBack = deskEdit;
        deskEdit = false;
        picker.running = true;
    }
    Process {
        id: picker
        command: ["zenity", "--file-selection", "--title=saltator photo", "--filename=" + theme.home + "/Pictures/",
                  "--file-filter=images | *.png *.jpg *.jpeg *.webp *.gif *.bmp *.PNG *.JPG *.JPEG *.GIF *.WEBP"]
        stdout: StdioCollector {
            onStreamFinished: {
                const p = text.trim();
                if (p) theme.editDesk(theme.deskPick, { file: p });
                if (theme.pickBack) theme.deskEdit = true;
            }
        }
    }
    // quote card: one per line in this file ("words — who"); made with a few on first use
    readonly property string quotesFile: home + "/.config/saltator/quotes.txt"
    function editQuotes() {
        Quickshell.execDetached(["sh", "-c", 'f="$1"; [ -s "$f" ] || printf "%s\n" "$2" > "$f"; exec xdg-open "$f"', "sh", quotesFile, defaultQuotes.join("\n")]);
    }
    readonly property var defaultQuotes: [
        "The only way to do great work is to love what you do. — Steve Jobs",
        "Simplicity is prerequisite for reliability. — Edsger Dijkstra",
        "Stay hungry, stay foolish. — Whole Earth Catalog",
        "Well done is better than well said. — Benjamin Franklin",
        "It always seems impossible until it's done. — Nelson Mandela",
        "Talk is cheap. Show me the code. — Linus Torvalds",
        "Whether you think you can, or you think you can't, you're right. — Henry Ford",
        "Fall seven times, stand up eight. — Japanese proverb",
    ]

    function desk(key) { return lockMode ? lockCards(1).concat(lockCards(2)).some(w => w.key === key) : deskList.some(w => w.key === key); }

    // ---- lock screen. Its own process (bar/lock.qml, SALTATOR_LOCK=1) runs these same cards: step 1 (widgets)
    // and step 2 (password) each have a list in ~/.config/saltator/lock.json (cards1 / cards2), edited with the
    // desktop editor (`saltator lock edit`). The bar reads the file too, to keep the blurred backgrounds ready
    readonly property bool lockMode: Quickshell.env("SALTATOR_LOCK") === "1"
    readonly property bool lockEditing: lockMode && Quickshell.env("SALTATOR_LOCK_EDIT") === "1"
    // the step deskList is (runtime: the one showing, starts at 2 when there's no widgets step; editor: the one edited)
    property int lockStep: !lockEditing && lockCfg.steps === false ? 2 : 1
    property var lockSaved: ({})
    FileView {
        id: lockFile
        path: theme.home + "/.config/saltator/lock.json"
        blockLoading: true
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: { try { const j = JSON.parse(text()); if (j && typeof j === "object") theme.lockSaved = j; } catch (e) {} }
    }
    readonly property var lockCfg: Object.assign({
        blur1: Math.min(100, (settings.lock_blur_strength ?? 65) + 40),
        blur2: settings.lock_blur_strength ?? 65,
        dim1: 25, dim2: 40, steps: true, back: 20,
    }, lockSaved)
    function lockPatch(p) {
        if (!lockEditing) return;
        const next = Object.assign({}, lockSaved, p);
        lockSaved = next;
        lockFile.setText(JSON.stringify(next, null, 1) + "\n");
    }
    function lockCards(step) { return lockSaved["cards" + step] ?? lockDefaults(step); }
    // first run: step 1 from the old lock widgets (centers as screen shares -> edge distances), step 2 = time + password
    function lockDefaults(step) {
        const card = (key, cx, cy, w, h, extra) => {
            const x = cx * 1920 - w / 2, y = cy * 1080 - h / 2;
            return newDesk(key, Object.assign({ id: key + "-lock" + step + "-" + Math.round(cx * 100) + Math.round(cy * 100),
                x: Math.round(cx > 0.5 ? 1920 - x - w : x), ax: cx > 0.5 ? 1 : 0,
                y: Math.round(cy > 0.5 ? 1080 - y - h : y), ay: cy > 0.5 ? 1 : 0 }, extra || {}));
        };
        if (step === 2)
            return [card("clock", 0.5, 0.36, 420, 120, { frame: false, scale: 1.4 }), card("pass", 0.5, 0.56, 380, 60, {})];
        const map = { clock: ["clock", { frame: false }], tall: ["clock", { frame: false, bare: true, h: 300, w: 300 }],
            media: ["media", {}], disc: ["disc", { frame: false }], text: ["text", {}], hint: ["hint", { frame: false }],
            date: ["date", { frame: false }] };
        const old = Array.isArray(lockSaved.widgets) ? lockSaved.widgets
            : [{ key: "clock", x: 0.5, y: 0.4 }, { key: "media", x: 0.5, y: 0.6 }, { key: "hint", x: 0.5, y: 0.955 }];
        return old.filter(o => map[o.key]).map(o => {
            const [key, extra] = map[o.key];
            const info = deskInfo(key);
            const w = extra.w ?? info.w, h = extra.h ?? info.h ?? 120;
            return card(key, o.x, o.y, w, h, Object.assign({}, extra, o.text ? { text: o.text } : {}));
        });
    }
    // typed password + PAM state, shared by every screen's password card
    property string lockPw: ""
    property string lockStatus: ""          // "" | "checking" | "wrong" | PAM message
    property int lockFails: 0
    readonly property string avatarFile: settings.activity_avatar || home + "/.face"

    // both steps' backgrounds, blurred + dimmed once by magick (the same picture erased card parts show):
    // ~/.cache/saltator/lock-bg-<blur>-<dim>.png, remade when wall.png is newer
    function lockBgPath(step) { return home + "/.cache/saltator/lock-bg-" + (lockCfg["blur" + step] ?? 0) + "-" + (lockCfg["dim" + step] ?? 0) + ".png"; }
    property int lockBgRev: 0
    function lockBgUrl(step) { return "file://" + lockBgPath(step) + "?" + lockBgRev + "-" + wallRev; }
    readonly property string lockBgWant: [1, 2].map(s => (lockCfg["blur" + s] ?? 0) + "/" + (lockCfg["dim" + s] ?? 0)).join(" ") + " " + wallRev
    onLockBgWantChanged: lockBgTimer.restart()
    Timer { id: lockBgTimer; interval: 600; running: true; onTriggered: { if (lockBgProc.running) restart(); else lockBgProc.running = true; } }
    Process {
        id: lockBgProc
        command: ["sh", "-c", 'w="$1"; shift; mkdir -p "${1%/*}"; while [ $# -ge 4 ]; do o=$1; if [ ! "$o" -nt "$w" ]; then magick "$w" -resize "$2%" -blur "0x$3" -resize "1920x1080!" -modulate "$4,80" "$o.$$.png" && mv "$o.$$.png" "$o"; fi; shift 4; done',
            "sh", theme.home + "/.local/state/saltator/wall.png"].concat(...[1, 2].map(s => {
                const b = (theme.lockCfg["blur" + s] ?? 0) / 100;
                return [theme.lockBgPath(s), String(Math.max(3, Math.round(100 * Math.pow(0.12, b)))), String(Math.round(b * 8 * 10) / 10), String(100 - (theme.lockCfg["dim" + s] ?? 0))];
            }))
        onExited: theme.lockBgRev++
    }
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
        const to = light ? 0 : 255;
        return "#" + rgb.map(v => Math.round(v + (to - v) * k).toString(16).padStart(2, "0")).join("");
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

    function set(key, value) { setAll({ [key]: value }); }
    // several keys in one write
    function setAll(patch) {
        const next = Object.assign({}, settings, patch);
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

    // ---- language: settings.lang (auto follows $LANG). GradText runs every label through tr(); lang/ru.json has
    // exact strings ("exact") and regex rewrites for built-up ones ("patterns": [[regex, replacement], ...])
    readonly property string lang: {
        const l = settings.lang;
        if (l === "en" || l === "ru") return l;
        return /^ru/.test(Quickshell.env("LANG") || "") ? "ru" : "en";
    }
    readonly property bool ru: lang === "ru"
    readonly property var loc: Qt.locale(ru ? "ru_RU" : "en_US")
    property var dict: ({ exact: {}, patterns: [] })
    readonly property var dictRe: (dict.patterns || []).map(p => [new RegExp(p[0]), p[1]])
    FileView {
        path: Quickshell.shellDir + "/lang/ru.json"
        watchChanges: true
        onFileChanged: reload()
        onLoaded: { try { theme.dict = JSON.parse(text()); } catch (e) { console.warn("ru.json:", e); } }
    }
    function tr(str) {
        if (!ru || !str) return str;
        const s = String(str);
        const hit = dict.exact[s];
        if (hit !== undefined) return hit;
        for (const [re, rep] of dictRe) if (re.test(s)) return s.replace(re, rep);
        return s;
    }
    // dates in the shell's language (Qt.formatDateTime would use the system locale)
    function fmt(d, f) { return new Date(d).toLocaleString(loc, f); }

    // fun text (settings.fun_text) for the bar + desktop widgets, same windows as the glitch
    readonly property string funText: ["uwu", "leet", "backwards"].includes(settings.fun_text) ? settings.fun_text : "off"
    function funnyText(str) {
        if (funText === "uwu")
            return str.replace(/[rl]/g, "w").replace(/[RL]/g, "W").replace(/[рл]/g, "в").replace(/[РЛ]/g, "В")
                .replace(/n([aeiou])/g, "ny$1").replace(/N([AEIOU])/g, "NY$1");
        if (funText === "leet") {
            const m = { a: "4", e: "3", i: "1", o: "0", s: "5", t: "7", A: "4", E: "3", I: "1", O: "0", S: "5", T: "7",
                        "а": "4", "е": "3", "о": "0", "з": "3", "А": "4", "Е": "3", "О": "0", "З": "3", "ч": "4", "Ч": "4" };
            return Array.from(str).map(ch => m[ch] ?? ch).join("");
        }
        if (funText === "backwards") return Array.from(str).reverse().join("");
        return str;
    }
    // distro name for the fun watermark / panic (NAME= in /etc/os-release)
    property string distro: ""
    FileView {
        path: "/etc/os-release"
        onLoaded: { const m = text().match(/^NAME="?([^"\n]+)"?/m); if (m) theme.distro = m[1]; }
    }
    // cursor over the desktop (Desktop.qml reports it; Wayland only tells us while it's over our own surfaces):
    // { out: output name, x, y (screen-local), t: ms }. Fun.qml's pet and trail follow it
    property var pointer: ({ out: "", x: -1, y: -1, t: 0 })
    function pointerAt(out, x, y) { pointer = { out: out, x: x, y: y, t: Date.now() }; }


    // ================= fun (settings > Fun; drawn by Fun*.qml)

    // pranks: "" | "panic" | "bsod" | "update" (FunPrank.qml, every screen, any key / click ends it)
    property string prank: ""
    function startPrank(kind) { prank = kind; achieve("prank"); collect("prank", kind, ["panic", "bsod", "update"], "allpranks"); }

    // the bar's rect per output, screen-local { "DP-1": {x, y, w, h} }: rain lands on it (FunWeather.qml)
    property var barRects: ({})
    function setBarRect(out, r) {
        const o = barRects[out];
        if (o && o.x === r.x && o.y === r.y && o.w === r.w && o.h === r.h) return;
        barRects = Object.assign({}, barRects, { [out]: r });
    }

    // weather for fun_rain "weather": "clear" | "rain" | "snow" | "thunder", every 30 min from wttr.in
    property string weather: "clear"
    Process {
        id: weatherProc
        command: ["curl", "-s", "-m", "10", "https://wttr.in/?format=%C"]
        stdout: StdioCollector {
            onStreamFinished: {
                const t = text.toLowerCase();
                theme.weather = /thunder|storm/.test(t) ? "thunder" : /snow|sleet|blizzard|ice/.test(t) ? "snow"
                    : /rain|drizzle|shower/.test(t) ? "rain" : "clear";
            }
        }
    }
    Timer {
        running: theme.settings.fun_rain === "weather"
        interval: 30 * 60000
        repeat: true
        triggeredOnStart: true
        onTriggered: weatherProc.running = true
    }
    readonly property bool raining: settings.fun_rain === "on" || (settings.fun_rain === "weather" && (weather === "rain" || weather === "thunder"))
    readonly property bool thunder: settings.fun_rain === "on" || (settings.fun_rain === "weather" && weather === "thunder")
    readonly property bool weatherSnow: settings.fun_rain === "weather" && weather === "snow"

    // season for fun_season: winter (snow) | spring (petals) | summer (fireflies at night) | autumn (leaves),
    // halloween (bats, Oct 31), newyear (fireworks, Dec 31 23:55 .. Jan 1 01:00)
    property date now: new Date()
    Timer { interval: 30000; running: true; repeat: true; onTriggered: theme.now = new Date() }
    readonly property string season: {
        const m = now.getMonth(), d = now.getDate(), h = now.getHours();
        if ((m === 11 && d === 31 && h === 23 && now.getMinutes() >= 55) || (m === 0 && d === 1 && h < 1)) return "newyear";
        if (m === 9 && d === 31) return "halloween";
        if (m === 11 || m <= 1) return "winter";
        if (m <= 4) return "spring";
        if (m <= 7) return h >= 21 || h < 5 ? "summer" : "";
        return "autumn";
    }

    // haunted bar (fun_haunt): every few minutes, for ~4 s, haunt = "clock" (runs backwards) | "vol" (counts to 666)
    // | "ws" (workspace numbers shuffle); hauntText is what the haunted widget shows meanwhile
    property string haunt: ""
    property string hauntText: ""
    property int hauntStep: 0
    Timer {
        running: theme.settings.fun_haunt === true
        interval: 60000
        repeat: true
        onTriggered: {
            interval = (3 + Math.random() * 7) * 60000;
            theme.startHaunt(["clock", "vol", "ws"][Math.floor(Math.random() * 3)]);
        }
    }
    // "try it": the three in turn, so a few presses show all of them
    property int hauntNext: 0
    function tryHaunt() { startHaunt(["clock", "vol", "ws"][hauntNext]); hauntNext = (hauntNext + 1) % 3; }
    function startHaunt(kind) { haunt = kind; hauntStep = 0; hauntTick.restart(); achieve("haunted"); }
    Timer {
        id: hauntTick
        interval: 90
        repeat: true
        onTriggered: {
            const n = ++theme.hauntStep;
            if (theme.haunt === "clock") {
                theme.hauntText = theme.fmt(new Date(Date.now() - n * n * 7300), "HH:mm:ss");
            } else if (theme.haunt === "vol") {
                const v = n < 30 ? 80 + (666 - 80) * n / 30 : n < 38 ? 666 : 666 - (666 - 80) * (n - 38) / 6;
                theme.hauntText = "VOL " + Math.max(80, Math.round(v)) + "%";
                if (v >= 666) theme.achieve("666");
            } else {
                theme.hauntText = String(Math.floor(Math.random() * 6));
            }
            if (n > 44) { stop(); theme.haunt = ""; }
        }
    }

    // the compositor saltator runs on: umbriel | hyprland | niri | sway
    readonly property string compositor: Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE") ? "hyprland"
        : Quickshell.env("NIRI_SOCKET") ? "niri" : Quickshell.env("SWAYSOCK") ? "sway" : "umbriel"

    // upside down (fun_flip): once a day at a random time every screen turns over for 30 s; flip() to try.
    // Umbriel: `saltator flip` (a screen effect, so apps turn too); elsewhere only the bar + desktop turn
    property bool flipped: false
    function flip() {
        achieve("flip");
        if (compositor !== "umbriel") { flipped = true; flipBack.restart(); }
        else Quickshell.execDetached(["saltator", "flip"]);
    }
    Timer { id: flipBack; interval: 30000; onTriggered: theme.flipped = false }
    Timer {
        running: theme.settings.fun_flip === true && !theme.lockMode
        interval: (2 + Math.random() * 18) * 3600000
        repeat: true
        onTriggered: { theme.flip(); interval = (20 + Math.random() * 8) * 3600000; }
    }

    // screensaver (fun_saver): Idle.qml sets saverOn, FunSaver.qml draws it
    property bool saverOn: false

    // party mode (secret): the palette's hue goes round
    readonly property bool partyOn: settings.fun_party === true && settings.fun_secret === true
    property real partyHue: 0
    Timer { running: theme.partyOn; interval: 250; repeat: true; onTriggered: theme.partyHue = (theme.partyHue + 12) % 360 }
    readonly property var partyColors: {
        const out = {};
        for (const k in cFile) out[k] = hueShift(cFile[k], partyHue);
        return out;
    }
    function hueShift(hex, deg) {
        const col = Qt.color(hex);
        if (col.hslSaturation <= 0.02) return hex;
        const h = col.hslHue < 0 ? 0 : col.hslHue;
        const c2 = Qt.hsla(((h * 360 + deg) % 360) / 360, col.hslSaturation, col.hslLightness, 1);
        return "#" + [c2.r, c2.g, c2.b].map(v => Math.round(v * 255).toString(16).padStart(2, "0")).join("");
    }

    // secret screen filter (fun_filter): an Umbriel screen effect on every output, off in game mode
    // (a screen effect redraws every frame, which costs games their direct scanout)
    property bool gameMode: false
    readonly property string filterWanted: settings.fun_secret === true && !gameMode && ["crt", "drunk", "film", "pixel"].includes(settings.fun_filter) ? settings.fun_filter : "off"
    property string filterApplied: ""
    onFilterWantedChanged: filterApply.restart()
    Timer {
        id: filterApply
        interval: 400
        running: true
        onTriggered: {
            if (theme.lockMode || theme.filterWanted === theme.filterApplied || theme.compositor !== "umbriel") return;
            // a fresh start with nothing to undo: leave the compositor alone
            if (theme.filterApplied === "" && theme.filterWanted === "off") { theme.filterApplied = "off"; return; }
            theme.filterApplied = theme.filterWanted;
            Quickshell.execDetached(["saltator", "fx", theme.filterWanted]);
            if (theme.filterWanted !== "off") theme.achieve(theme.filterWanted === "drunk" ? "drunk" : "filter");
        }
    }
    // saltator roll / mirror (secret section, launcher words)
    function screenFx(what) {
        Quickshell.execDetached(["saltator", what]);
        if (what === "mirror") achieve("mirror");
        if (what === "roll") achieve("barrelroll");
    }
    // the launcher's matrix word plays the screensaver whatever it's set to
    property string saverOverride: ""
    function unlockSecret() { if (settings.fun_secret !== true) set("fun_secret", true); }

    // konami code (launcher): ↑↑↓↓←→←→BA unlocks the secret section on the Fun page
    property int konamiAt: 0
    function konamiKey(key) {
        const seq = [Qt.Key_Up, Qt.Key_Up, Qt.Key_Down, Qt.Key_Down, Qt.Key_Left, Qt.Key_Right, Qt.Key_Left, Qt.Key_Right, Qt.Key_B, Qt.Key_A];
        konamiAt = key === seq[konamiAt] ? konamiAt + 1 : key === seq[0] ? 1 : 0;
        if (konamiAt < seq.length) return false;
        konamiAt = 0;
        unlockSecret();
        achieve("konami");
        return true;
    }

    // trophies: bronze (most), gold (long grinds, the right moment), diamond (the longest grinds + every secret);
    // locked ones show a silhouette. trophytint.py draws them in the palette as ~/.cache/saltator/trophies/<tier>-<colors>.png
    readonly property var goldAch: ["uptime", "settings", "corner", "newyear", "glitch_max", "666", "corner10", "allpranks", "savers",
        "poke", "themes", "launch100", "shot50", "notifs500", "uptime1", "hot", "friday13", "birthday", "midnight", "owl", "early"]
    readonly property var diamondAch: ["all", "uptime30", "themes50", "launch1000"]
    function achTier(id) {
        const a = achievementList.find(x => x.id === id);
        return a && a.secret || diamondAch.includes(id) ? "diamond" : goldAch.includes(id) ? "gold" : "bronze";
    }
    // from the file's colors, not party mode's spinning ones (a new file every quarter second otherwise)
    readonly property string trophyKey: (light ? [cFile.bright, cFile.fg, cFile.bg_alt, cFile.dim] : [cFile.outer, cFile.fg, cFile.bright, cFile.dim]).map(x => String(x).replace("#", "").toLowerCase()).join("")
    readonly property string trophyDir: home + "/.cache/saltator/trophies"
    readonly property var trophyArgs: [home + "/.config/saltator/trophytint.py", Qt.resolvedUrl("trophy-gold.png").toString().replace("file://", "").replace(/\/[^/]*$/, ""),
        trophyDir, ...(light ? [cFile.bright, cFile.fg, cFile.bg_alt] : [cFile.outer, cFile.fg, cFile.bright]), cFile.dim]
    function achIcon(id, got) { return trophyDir + "/" + (got ? achTier(id) : "locked") + "-" + trophyKey + ".png"; }
    // bumped once the files for this palette exist, so the achievements page reloads its images
    property int trophyGen: 0
    Process {
        id: trophyProc
        command: ["python3", "-I"].concat(theme.trophyArgs)
        onExited: theme.trophyGen++
    }
    onTrophyKeyChanged: trophyTimer.restart()
    Timer { id: trophyTimer; interval: 500; running: !theme.lockMode; onTriggered: if (!trophyProc.running) trophyProc.running = true; else restart() }

    // achievements: ~/.local/state/saltator/achievements.json { got: {id: ms}, count: {name: n} };
    // a new one pops up as a notification
    readonly property var achievementList: [
        { id: "prank", name: "Gotcha", desc: "set off a prank" },
        { id: "konami", name: "Up up down down", desc: "typed the konami code in the launcher" },
        { id: "corner", name: "It hit the corner!", desc: "the bouncing logo hit a corner" },
        { id: "uptime", name: "Never sleeps", desc: "7 days of uptime" },
        { id: "settings", name: "Tinkerer", desc: "opened settings 100 times" },
        { id: "owl", name: "Night owl", desc: "at the computer at 3 am" },
        { id: "saver", name: "Mesmerized", desc: "watched the screensaver for a minute" },
        { id: "flip", name: "Australia", desc: "saw the desktop upside down" },
        { id: "lightning", name: "Shocking", desc: "saw lightning on the desktop" },
        { id: "newyear", name: "Happy New Year", desc: "here for the fireworks at midnight" },
        { id: "party", name: "Party animal", desc: "turned on party mode" },
        // fun page
        { id: "glitch", name: "Corrupted", desc: "turned on the glitches" },
        { id: "glitch_max", name: "Total meltdown", desc: "glitches at 100%" },
        { id: "uwu", name: "OwO what's this", desc: "made the bar talk uwu" },
        { id: "haunted", name: "Ghost in the shell", desc: "saw the bar haunted" },
        { id: "666", name: "Turn it up to 666", desc: "watched the volume climb to 666%" },
        { id: "watermark", name: "Genuine advantage", desc: "put up the Activate Linux watermark" },
        { id: "weather", name: "Weatherman", desc: "made it rain or snow on the desktop" },
        { id: "seasons", name: "Four seasons", desc: "turned on the seasons" },
        { id: "dvd", name: "Waiting for the corner", desc: "turned on the bouncing logo" },
        { id: "corner10", name: "Corner collector", desc: "the logo hit 10 corners in one go" },
        { id: "trail", name: "Leave a mark", desc: "turned on the cursor trail" },
        { id: "allpranks", name: "Prankster", desc: "tried all three pranks" },
        { id: "savers", name: "Screensaver connoisseur", desc: "watched pipes, stars and matrix" },
        { id: "guestbook", name: "Was here", desc: "scribbled in the guestbook" },
        { id: "mood", name: "How are you", desc: "put the mood face in the bar" },
        { id: "poke", name: "Stop poking me", desc: "poked the mood face 15 times" },
        // the shell
        { id: "russian", name: "Привет", desc: "switched the shell to Russian" },
        { id: "sideways", name: "Sideways", desc: "moved the bar to a side" },
        { id: "hoarder", name: "Hoarder", desc: "8 desktop cards on screen" },
        { id: "rebind", name: "Rebinder", desc: "changed a keybind" },
        { id: "themes", name: "Interior designer", desc: "changed the theme 10 times" },
        { id: "themes50", name: "Chameleon", desc: "changed the theme 50 times" },
        { id: "launch100", name: "Power user", desc: "started 100 apps from the launcher" },
        { id: "launch1000", name: "Launch control", desc: "started 1000 apps from the launcher" },
        { id: "calc", name: "Math nerd", desc: "used the launcher calculator" },
        { id: "timer", name: "Egg timer", desc: "set a timer or a reminder" },
        { id: "shot", name: "Say cheese", desc: "took a screenshot" },
        { id: "shot50", name: "Paparazzi", desc: "took 50 screenshots" },
        { id: "rec", name: "Director", desc: "recorded the screen" },
        { id: "night", name: "Easy on the eyes", desc: "turned on night light" },
        { id: "awake", name: "Insomnia", desc: "kept the screen awake" },
        { id: "game", name: "Gamer", desc: "turned on game mode" },
        { id: "dnd", name: "Leave me alone", desc: "turned on do not disturb" },
        { id: "notifs500", name: "Popular", desc: "got 500 notifications" },
        // the machine and the clock
        { id: "uptime1", name: "Marathon", desc: "24 hours of uptime" },
        { id: "uptime30", name: "Server mode", desc: "30 days of uptime" },
        { id: "cpu", name: "Flatline", desc: "CPU at 100%" },
        { id: "hot", name: "Toasty", desc: "CPU at 90°C" },
        { id: "ram", name: "Out of memory", desc: "RAM over 95% full" },
        { id: "early", name: "Early bird", desc: "at the computer at 6 am" },
        { id: "midnight", name: "Witching hour", desc: "here when the clock struck midnight" },
        { id: "friday13", name: "Unlucky", desc: "at the computer on Friday the 13th" },
        { id: "birthday", name: "Happy birthday", desc: "here on December 18, saltator's birthday" },
        { id: "all", name: "Completionist", desc: "every other achievement (secret ones don't count)" },
        // secret: hidden on the Fun page until found
        { id: "developer", secret: true, name: "You are now a developer", desc: "tapped SETTINGS seven times" },
        { id: "barrelroll", secret: true, name: "Do a barrel roll", desc: "asked the launcher for a barrel roll" },
        { id: "sandwich", secret: true, name: "Okay.", desc: "sudo make me a sandwich" },
        { id: "nicetry", secret: true, name: "Nice try", desc: "tried rm -rf / in the launcher" },
        { id: "answer", secret: true, name: "Don't panic", desc: "asked the launcher for the answer" },
        { id: "hello", secret: true, name: "Hello, bird", desc: "said hi to the launcher" },
        { id: "rabbit", secret: true, name: "Follow the white rabbit", desc: "typed matrix in the launcher" },
        { id: "xyzzy", secret: true, name: "Nothing happens", desc: "typed a magic word from 1976" },
        { id: "curious", secret: true, name: "Curious", desc: "searched the launcher for secrets" },
        { id: "mirror", secret: true, name: "Through the looking glass", desc: "turned the screens into a mirror" },
        { id: "filter", secret: true, name: "Retro", desc: "put a filter on the screens" },
        { id: "drunk", secret: true, name: "One too many", desc: "made the screens drunk" },
        { id: "stillhere", secret: true, name: "Still here?", desc: "had the achievements page open for 5 minutes" },
    ]
    property var ach: ({ got: {}, count: {} })
    FileView {
        id: achFile
        path: theme.home + "/.local/state/saltator/achievements.json"
        __printErrors: false
        onLoaded: { try { const d = JSON.parse(text()); theme.ach = { got: d.got || {}, count: d.count || {} }; } catch (e) {} theme.achReady = true; }
        onLoadFailed: theme.achReady = true
    }
    // nothing is awarded before the file is read (else a restart would award everything again)
    property bool achReady: false
    property var achWaiting: []
    onAchReadyChanged: { const w = achWaiting; achWaiting = []; for (const id of w) achieve(id); }
    function achieve(id) {
        if (lockMode) return;
        if (!achReady) { if (!achWaiting.includes(id)) achWaiting = achWaiting.concat([id]); return; }
        if (ach.got[id]) return;
        const a = achievementList.find(x => x.id === id);
        if (!a) return;
        ach = { got: Object.assign({}, ach.got, { [id]: Date.now() }), count: ach.count };
        achFile.setText(JSON.stringify(ach, null, 1) + "\n");
        if (id !== "all" && achievementList.every(x => x.id === "all" || x.secret || ach.got[x.id])) Qt.callLater(() => achieve("all"));
        // the tier's trophy in this palette (made first if the palette is new), then the toast shows it
        Quickshell.execDetached(["sh", "-c", 'python3 -I "$@" >/dev/null 2>&1; shift 7; exec notify-send -a saltator -h "string:image-path:$1" "$2" "$3"', "sh",
            ...trophyArgs, achIcon(id, true), tr("Achievement unlocked") + ": " + tr(a.name), tr(a.desc)]);
    }
    // counts toward an achievement (settings opens); reaching goal -> achieve(id)
    function bump(name, by, goal, id) {
        if (lockMode) return;
        if (!achReady) return;
        const n = (ach.count[name] || 0) + by;
        ach = { got: ach.got, count: Object.assign({}, ach.count, { [name]: n }) };
        if (n >= goal) achieve(id);
        else if (Math.floor(n * 10 / goal) !== Math.floor((n - by) * 10 / goal))
            achFile.setText(JSON.stringify(ach, null, 1) + "\n");
    }
    function count(name) { return ach.count[name] || 0; }
    // marks one of a set (pranks tried, screensavers watched): all of them -> achieve(id)
    function collect(set, item, all, id) {
        if (lockMode) return;
        if (!achReady) return;
        const key = set + ":" + item;
        if (!ach.count[key]) ach = { got: ach.got, count: Object.assign({}, ach.count, { [key]: 1 }) };
        if (all.every(x => ach.count[set + ":" + x])) achieve(id);
        else achFile.setText(JSON.stringify(ach, null, 1) + "\n");
    }
    onSettingsOpenChanged: if (settingsOpen) bump("settings", 1, 100, "settings")
    // switches on the fun page / in settings
    onSettingsChanged: {
        const s = settings;
        if (s.glitch === true) achieve("glitch");
        if (s.glitch === true && (s.glitch_amount ?? 40) >= 100) achieve("glitch_max");
        if (s.fun_text === "uwu") achieve("uwu");
        if (s.fun_activate === true) achieve("watermark");
        if (s.fun_rain === "on" || s.fun_snow === true) achieve("weather");
        if (s.fun_season === true) achieve("seasons");
        if (s.fun_dvd === true) achieve("dvd");
        if (s.fun_trail === true) achieve("trail");
        if (lang === "ru") achieve("russian");
        if (vertical) achieve("sideways");
        if (s.dnd === true) achieve("dnd");
        if (widget("mood")) achieve("mood");
        if ((s.desktop_widgets || []).length >= 8) achieve("hoarder");
    }
    // the first colors.json read is the shell starting, not a new theme
    property bool colorsSeen: false
    onCFileChanged: {
        if (!colorsSeen) { colorsSeen = true; return; }
        bump("themes", 1, 10, "themes");
        if (count("themes") >= 50) achieve("themes50");
    }
    onLaunchCountsChanged: {
        let n = 0;
        for (const k in launchCounts) n += launchCounts[k];
        if (n >= 100) achieve("launch100");
        if (n >= 1000) achieve("launch1000");
    }
    onShotSerialChanged: { bump("shots", 1, 1, "shot"); if (count("shots") >= 50) achieve("shot50"); }
    onSaverOnChanged: {
        if (!saverOn) saverOverride = "";
        else if (settings.fun_saver && settings.fun_saver !== "off" && !saverOverride) collect("saver", settings.fun_saver, ["pipes", "stars", "matrix"], "savers");
    }
    onPartyOnChanged: if (partyOn) achieve("party")
    onSeasonChanged: if (season === "newyear" && now.getMonth() === 0) achieve("newyear")
    Timer {
        interval: 60000; running: true; repeat: true
        onTriggered: {
            const n = new Date(), h = n.getHours();
            if (h === 3 && !theme.saverOn) theme.achieve("owl");
            if (h === 6 && !theme.saverOn) theme.achieve("early");
            if (h === 0 && n.getMinutes() === 0) theme.achieve("midnight");
            if (n.getDay() === 5 && n.getDate() === 13) theme.achieve("friday13");
            if (n.getMonth() === 11 && n.getDate() === 18) theme.achieve("birthday");
            const up = SysInfo.upSec;
            if (up >= 86400) theme.achieve("uptime1");
            if (up >= 7 * 86400) theme.achieve("uptime");
            if (up >= 30 * 86400) theme.achieve("uptime30");
            if (SysInfo.active) {
                if (SysInfo.cpu >= 99) theme.achieve("cpu");
                if (SysInfo.temp >= 90) theme.achieve("hot");
                if (SysInfo.ramTotal > 0 && SysInfo.ramUsed / SysInfo.ramTotal > 0.95) theme.achieve("ram");
            }
        }
    }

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
        if (value && ["night", "awake", "rec"].includes(key)) achieve(key);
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
            try { theme.cFile = JSON.parse(text()); } catch (e) {}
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
