// app launcher (Mod+R / `saltator launcher [mode]` / Apps bar widget): blocky box in the middle of the focused output
// query prefixes: "=" calculator, ">" shell command (Shift+Enter in foot), "/" clipboard history (cliphist),
// "!" emoji + kaomoji (emoji.json, Enter copies), "#" color picker / a hex code to copy, "@" spotify search (spotify_player);
// plain math without "=" also shows a result row. apps rank by match quality + how often you open them
// (~/.local/state/saltator/launcher.json)
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Widgets

PanelWindow {
    id: win

    required property var modelData
    screen: modelData
    visible: Theme.open === "launcher" && Theme.output === modelData.name

    anchors.top: true
    margins.top: Math.round(modelData.height * 0.22)
    implicitWidth: 600
    implicitHeight: frame.implicitHeight
    color: "transparent"
    exclusiveZone: 0
    WlrLayershell.namespace: "saltator-launcher"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: visible ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    readonly property int maxRows: 8
    property int sel: 0
    property var clips: []         // cliphist lines "id\ttext"

    // created by a LazyLoader in shell.qml when opened, so set up once here
    Component.onCompleted: {
        field.text = Theme.launcherMode ? Theme.launcherMode + " " : "";
        if (Theme.launcherMode === "/") clipProc.running = true;
        sel = 0;
        field.focusIn();
    }

    Process {
        id: clipProc
        command: ["cliphist", "list"]
        stdout: StdioCollector {
            onStreamFinished: win.clips = text.split("\n").filter(l => l.includes("\t")).slice(0, 200)
        }
    }

    // ---- query -> rows [{kind, title, sub, icon, run}]
    readonly property string query: field.text
    readonly property string mode: query.startsWith("=") ? "calc" : query.startsWith(">") ? "cmd" : query.startsWith("/") ? "clip"
        : query.startsWith("!") ? "emoji" : query.startsWith("#") ? "color" : query.startsWith("@") ? "music" : "apps"
    readonly property string term: (mode === "apps" ? query : query.slice(1)).trim()

    onModeChanged: if (mode === "clip" && visible) clipProc.running = true

    // ---- "@": search spotify through the running spotify_player (its CLI asks the app); a pause in typing searches
    property var music: null        // { q, data } or { q, error }
    property string musicWant: ""
    // "@@name" = creators only: artists to open, each with their top songs, albums and similar artists
    readonly property bool creators: mode === "music" && term.startsWith("@")
    readonly property string musicQ: creators ? term.slice(1).trim() : term
    onTermChanged: if (mode === "music") { win.artist = null; musicWait.restart(); }
    // the opened artist: { id, name, data | error }
    property var artist: null
    function openArtist(a) {
        win.artist = { id: bareId(a.id), name: a.name };
        artistProc.running = false;
        artistProc.asked = bareId(a.id);
        artistProc.running = true;
    }
    Process {
        id: artistProc
        property string asked: ""
        command: ["spotify_player", "get", "item", "--id", asked, "artist"]
        stdout: StdioCollector { id: artistOut }
        onExited: code => {
            if (!win.artist || win.artist.id !== artistProc.asked) return;
            let data = null;
            try { data = JSON.parse(artistOut.text); } catch (e) {}
            win.artist = Object.assign({}, win.artist, data ? { data: data } : { error: "couldn't load them" });
        }
    }
    Timer {
        id: musicWait
        interval: 450
        onTriggered: {
            const q = win.musicQ;
            if (!q || q === win.music?.q) return;
            win.musicWant = q;
            if (!musicProc.running) { musicProc.asked = q; musicProc.running = true; }
        }
    }
    Process {
        id: musicProc
        property string asked: ""
        command: ["spotify_player", "search", asked]
        stdout: StdioCollector { id: musicOut }
        stderr: StdioCollector { id: musicErr }
        onExited: code => {
            const q = musicProc.asked;
            let data = null;
            try { data = JSON.parse(musicOut.text); } catch (e) {}
            win.music = data ? { q: q, data: data } : { q: q, error: (musicErr.text || musicOut.text || "no answer").trim().split("\n")[0] };
            // typed on while it searched: once more for the newest words
            if (win.mode === "music" && win.musicWant && win.musicWant !== q) Qt.callLater(() => { musicProc.asked = win.musicWant; musicProc.running = true; });
        }
    }
    function playMusic(args) { Quickshell.execDetached(["spotify_player", "playback", "start"].concat(args)); }
    function bareId(id) { return String(id).split(":").pop(); }
    function names(list) { return (list || []).map(a => a.name).join(", "); }

    // emoji.json: { emoji: [[char, name, group]], kaomoji: [[face, tags]] }, read the first time "!" is typed
    property var emojiData: null
    FileView {
        path: win.mode === "emoji" || win.emojiData ? Qt.resolvedUrl("emoji.json").toString().replace("file://", "") : ""
        onLoaded: { try { win.emojiData = JSON.parse(text()); } catch (e) {} }
    }
    function copy(text) { Quickshell.execDetached(["wl-copy", "--", text]); }

    // safe-ish math: digits, operators, parens, a few names from Math
    function calc(expr) {
        const e = expr.replace(/\^/g, "**").replace(/,/g, ".").replace(/×/g, "*").replace(/÷/g, "/");
        if (!e || !/^[\d\s.+\-*/%()a-z]*$/i.test(e)) return null;
        const names = e.match(/[a-z]+/gi) || [];
        const ok = ["pi", "e", "sqrt", "sin", "cos", "tan", "log", "ln", "abs", "round", "floor", "ceil", "pow", "min", "max", "exp"];
        if (names.some(n => !ok.includes(n.toLowerCase()))) return null;
        try {
            const f = new Function("pi", "e", "sqrt", "sin", "cos", "tan", "log", "ln", "abs", "round", "floor", "ceil", "pow", "min", "max", "exp",
                "return (" + e.toLowerCase() + ");");
            const v = f(Math.PI, Math.E, Math.sqrt, Math.sin, Math.cos, Math.tan, Math.log10, Math.log, Math.abs,
                Math.round, Math.floor, Math.ceil, Math.pow, Math.min, Math.max, Math.exp);
            if (typeof v !== "number" || !isFinite(v)) return null;
            return String(Math.round(v * 1e10) / 1e10);
        } catch (err) {
            return null;
        }
    }

    // 0 = no match; prefix > word start > substring > letters in order
    function score(text, q) {
        if (!text) return 0;
        const t = text.toLowerCase();
        if (t === q) return 120;
        if (t.startsWith(q)) return 100;
        if (t.split(/[\s\-_.]+/).some(w => w.startsWith(q))) return 80;
        if (t.includes(q)) return 60;
        let i = 0;
        for (const ch of t) if (ch === q[i]) i++;
        return i === q.length ? 20 : 0;
    }

    // some apps ship two .desktop files for the same thing: keep one per name + command
    readonly property var apps: {
        const seen = {};
        return DesktopEntries.applications.values.filter(a => {
            if (a.noDisplay) return false;
            const k = a.name + "\n" + a.execString;
            if (seen[k]) return false;
            return seen[k] = true;
        });
    }

    // category tabs: "all" + settings.launcher_categories; only narrow the list while the query is empty
    readonly property var cats: ["all"].concat(Theme.categories.map(c => c.name))
    readonly property string cat: cats.includes(Theme.launcherCat) ? Theme.launcherCat : "all"
    function switchCat(d) {
        Theme.launcherCat = cats[(cats.indexOf(cat) + d + cats.length) % cats.length];
    }

    // the bar runs with QT_QUICK_BACKEND=software (saltator bar_start); keep that out of launched apps,
    // Qt Quick apps like Swiftify lose their shader-drawn icons/artwork under it
    function clean(cmd) { return ["env", "-u", "QT_QUICK_BACKEND"].concat(cmd); }

    function launch(entry) {
        Theme.bumpLaunch(entry.id);
        if (entry.runInTerminal) Quickshell.execDetached(clean(["foot"].concat(entry.command)));
        else Quickshell.execDetached({ command: clean(entry.command), workingDirectory: entry.workingDirectory });
    }

    // magic words: typed exactly, they come before everything else (and stop "rm -rf /" from ever running)
    function egg(q) {
        const t = q.trim().replace(/\s+/g, " ");
        const done = (id, f) => () => { Theme.achieve(id); if (f) f(); };
        if (/^(sudo )?rm -rf (\/|\/\*|~|--no-preserve-root \/)$/.test(t))
            return { title: "rm -rf /", sub: "Enter: delete everything. what could go wrong", run: done("nicetry", () => Theme.startPrank(Math.random() < 0.5 ? "panic" : "bsod")) };
        if (t === "sudo make me a sandwich") return { title: "okay.", sub: "[=====]  one sandwich, coming up", run: done("sandwich") };
        if (t === "make me a sandwich") return { title: "what? make it yourself.", sub: "(maybe ask nicer)", run: null };
        if (t === "do a barrel roll" || t === "barrel roll") return { title: "do a barrel roll", sub: "Enter, and hold on", run: done("barrelroll", () => Theme.screenFx("roll")) };
        if (t === "42" || t === "the answer" || t === "answer to life the universe and everything")
            return { title: "42", sub: "the answer to life, the universe and everything", run: done("answer") };
        if (["hello", "hi", "hey", "привет", "hello bird"].includes(t)) return { title: "hi! ( ^v^)", sub: "the bird says hello back", run: done("hello") };
        if (t === "matrix" || t === "the matrix" || t === "follow the white rabbit")
            return { title: "follow the white rabbit", sub: "Enter: wake up, " + (Quickshell.env("USER") || "neo"), run: done("rabbit", () => { Theme.saverOverride = "matrix"; Theme.saverOn = true; }) };
        if (t === "xyzzy" || t === "plugh") return { title: "Nothing happens.", sub: "", run: done("xyzzy") };
        if (t === "secret" || t === "secrets" || t === "easter egg")
            return { title: "there are no secrets here", sub: Theme.settings.fun_secret === true ? "...you already know that isn't true" : "...or are there? ↑↑↓↓", run: done("curious") };
        if (t === "mirror" || t === "mirror mirror") return { title: "mirror, mirror", sub: "Enter: 20 seconds through the looking glass", run: done("mirror", () => Quickshell.execDetached(["saltator", "mirror", "20"])) };
        if (t === "flip" || t === "australia") return { title: "g'day", sub: "Enter: upside down for 30 seconds", run: () => Theme.flip() };
        if (t === "party" && Theme.settings.fun_secret === true) return { title: Theme.partyOn ? "party's over" : "party time", sub: "", run: () => Theme.set("fun_party", !Theme.partyOn) };
        return null;
    }

    readonly property var rows: {
        const q = term.toLowerCase();
        const out = [];
        const magic = mode === "apps" || mode === "cmd" ? egg(q) : null;
        if (magic) return [Object.assign({ kind: "cmd", icon: "" }, magic)];
        if (mode === "calc" || (mode === "apps" && /[\d)]\s*[-+*/^%]\s*[\d(.]/.test(q))) {
            const v = calc(term);
            if (v !== null) out.push({ kind: "calc", title: "= " + v, sub: term + "  ·  Enter copies", icon: "", run: () => { Theme.achieve("calc"); Quickshell.execDetached(["wl-copy", v]); } });
            else if (mode === "calc") out.push({ kind: "calc", title: term ? "can't work that out" : "type some math", sub: "+ - * / ^ % ( )  sqrt sin cos log ln pi", icon: "", run: null });
        }
        if (mode === "cmd") {
            out.push({
                kind: "cmd", title: term ? "run  " + term : "type a command", sub: "Enter runs it in the background  ·  Shift+Enter in foot", icon: "",
                run: term ? (shift => Quickshell.execDetached(clean(shift ? ["foot", "--hold", "sh", "-c", term] : ["sh", "-c", term]))) : null,
            });
        }
        if (mode === "emoji") {
            if (!emojiData) return [{ kind: "emoji", title: "loading...", sub: "", icon: "", run: null }];
            const words = q.split(/\s+/).filter(w => w);
            const hit = text => words.every(w => text.includes(w));
            // kaomoji first while browsing (they're the rarer thing to find elsewhere), best matches first while searching
            const kao = emojiData.kaomoji.filter(k => hit(k[1] + " " + k[0].toLowerCase()))
                .map(k => ({ kind: "kao", title: k[0], sub: k[1], icon: "", run: () => win.copy(k[0]) }));
            const emo = [];
            for (const e of emojiData.emoji) {
                if (!hit(e[1] + " " + e[2])) continue;
                emo.push({ kind: "emoji", glyph: e[0], title: e[1], sub: e[2], icon: "", run: () => win.copy(e[0]),
                    s: !q ? 0 : e[1] === q ? 3 : e[1].startsWith(q) ? 2 : e[1].split(" ").some(w => w.startsWith(words[0])) ? 1 : 0 });
                if (emo.length >= 400) break;
            }
            emo.sort((a, b) => b.s - a.s);
            const both = q ? emo.slice(0, 60).concat(kao) : kao.concat(emo.slice(0, 60));
            if (!both.length) both.push({ kind: "emoji", title: "nothing matches", sub: "try a word like cat, heart, shrug", icon: "", run: null });
            return both;
        }
        if (mode === "color") {
            // a hex code typed after "#" gets a copy row with its swatch; the picker is always there
            const hex = /^([0-9a-f]{3}|[0-9a-f]{6}|[0-9a-f]{8})$/i.test(term) ? "#" + term.toLowerCase() : "";
            if (hex) out.push({ kind: "color", swatch: hex, title: hex, sub: "Enter copies", icon: "", run: () => win.copy(hex) });
            out.push({ kind: "color", title: "pick a color from the screen", sub: "click anywhere  ·  the hex code is copied", icon: "",
                run: () => Quickshell.execDetached(["sh", "-c", "sleep 0.25; exec saltator pick"]) });
            return out;
        }
        if (mode === "music") {
            const mmss = t => { const s = Math.round(t?.secs ?? 0); return Math.floor(s / 60) + ":" + String(s % 60).padStart(2, "0"); };
            // an opened artist: back, all their songs, top songs, albums, similar artists
            if (artist) {
                const a = artist;
                out.push({ kind: "music", title: "← back", sub: "to the search results", icon: "", stay: true, run: () => { win.artist = null; } });
                out.push({ kind: "music", title: a.name, sub: "artist  ·  Enter plays their songs", icon: "", run: () => playMusic(["context", "--id", a.id, "artist"]) });
                if (!a.data) { out.push({ kind: "music", title: a.error ?? "loading...", sub: "", icon: "", run: null }); return out; }
                for (const t of (a.data.top_tracks || []).slice(0, 10))
                    out.push({ kind: "music", title: t.name, sub: "top song  ·  " + (t.album ? t.album.name + "  ·  " : "") + mmss(t.duration),
                        icon: "", run: () => playMusic(["track", "--id", bareId(t.id)]) });
                for (const al of (a.data.albums || []).slice(0, 12))
                    out.push({ kind: "music", title: al.name, sub: "album" + (al.release_date ? "  ·  " + al.release_date.slice(0, 4) : ""), icon: "", run: () => playMusic(["context", "--id", bareId(al.id), "album"]) });
                for (const ra of (a.data.related_artists || []).slice(0, 6))
                    out.push({ kind: "music", title: ra.name, sub: "similar artist  ·  Enter opens", icon: "", stay: true, run: () => openArtist(ra) });
                return out;
            }
            if (!musicQ) return [creators
                ? { kind: "music", title: "type an artist or creator", sub: "Enter opens them: top songs, albums, similar artists", icon: "", run: null }
                : { kind: "music", title: "type a song, artist, album or playlist", sub: "spotify, through spotify_player  ·  Enter plays  ·  @@ = artists only", icon: "", run: null }];
            const m = music;
            if (!m || (m.q !== musicQ && !m.data)) return [{ kind: "music", title: "searching...", sub: musicQ, icon: "", run: null }];
            if (m.error) {
                const down = /connect|refused|timed out|os error/i.test(m.error);
                return [down ? { kind: "music", title: "spotify_player isn't running", sub: "Enter opens it (Mod+Shift+M), then search again", icon: "", run: () => Quickshell.execDetached(["saltator", "music"]) }
                    : { kind: "music", title: "search failed", sub: m.error.slice(0, 120), icon: "", run: null }];
            }
            const d = m.data;
            if (creators) {
                for (const a of (d.artists || []).slice(0, 10))
                    out.push({ kind: "music", title: a.name, sub: "artist  ·  Enter opens  ·  Shift+Enter plays their songs", icon: "", stay: true,
                        run: shift => shift ? playMusic(["context", "--id", bareId(a.id), "artist"]) : openArtist(a) });
                if (!out.length) out.push({ kind: "music", title: "no artists found", sub: musicQ, icon: "", run: null });
                return out;
            }
            for (const t of (d.tracks || []).slice(0, 8))
                out.push({ kind: "music", title: t.name, sub: names(t.artists) + (t.album ? "  ·  " + t.album.name : "") + "  ·  " + mmss(t.duration),
                    icon: "", run: () => playMusic(["track", "--id", bareId(t.id)]) });
            for (const a of (d.artists || []).slice(0, 2))
                out.push({ kind: "music", title: a.name, sub: "artist  ·  Enter opens  ·  Shift+Enter plays their songs", icon: "", stay: true,
                    run: shift => shift ? playMusic(["context", "--id", bareId(a.id), "artist"]) : openArtist(a) });
            for (const a of (d.albums || []).slice(0, 3))
                out.push({ kind: "music", title: a.name, sub: "album  ·  " + names(a.artists) + (a.release_date ? "  ·  " + a.release_date.slice(0, 4) : ""), icon: "", run: () => playMusic(["context", "--id", bareId(a.id), "album"]) });
            for (const p of (d.playlists || []).slice(0, 3))
                out.push({ kind: "music", title: p.name, sub: "playlist" + (p.owner?.[0] && p.owner[0] !== "*" ? "  ·  by " + p.owner[0] : ""), icon: "", run: () => playMusic(["context", "--id", bareId(p.id), "playlist"]) });
            if (!out.length) out.push({ kind: "music", title: "nothing found", sub: term, icon: "", run: null });
            return out;
        }
        if (mode === "clip") {
            for (const line of clips) {
                const text = line.slice(line.indexOf("\t") + 1);
                if (q && !text.toLowerCase().includes(q)) continue;
                out.push({
                    kind: "clip", title: text.replace(/\s+/g, " ").slice(0, 120), sub: "", icon: "",
                    run: () => Quickshell.execDetached(["sh", "-c", 'printf "%s" "$1" | cliphist decode | wl-copy', "sh", line]),
                });
                if (out.length >= 50) break;
            }
            if (!out.length) out.push({ kind: "clip", title: clips.length ? "nothing matches" : "clipboard history is empty", sub: "", icon: "", run: null });
        }
        if (mode === "apps") {
            const scored = [];
            const inCat = !q && cat !== "all" ? (Theme.categories.find(c => c.name === cat)?.apps || []) : null;
            for (const a of apps) {
                if (inCat && !inCat.includes(a.id)) continue;
                const used = Theme.launchCounts[a.id] || 0;
                let s = 0;
                if (!q) {
                    s = 1;
                } else {
                    s = Math.max(score(a.name, q), score(a.genericName, q) * 0.7, score(a.id, q) * 0.6,
                        (a.keywords || []).reduce((m, k) => Math.max(m, score(k, q) * 0.6), 0),
                        score((a.execString || "").split(" ")[0].split("/").pop(), q) * 0.6);
                }
                if (s > 0) scored.push({ a: a, s: s + Math.log(used + 1) * 12 });
            }
            scored.sort((x, y) => y.s - x.s || x.a.name.localeCompare(y.a.name));
            // most used first (ties by name); the whole list while browsing, the best 40 while searching
            for (const it of (q ? scored.slice(0, 40) : scored)) {
                const a = it.a;
                out.push({ kind: "app", title: a.name, sub: a.genericName || a.comment || "", icon: a.icon, run: () => win.launch(a) });
            }
            if (q.length >= 4 && ["color picker", "colour picker", "pick color", "eyedropper"].some(w => w.startsWith(q) || q.startsWith(w.split(" ")[0]) && w.includes(q)))
                out.unshift({ kind: "color", title: "pick a color from the screen", sub: "or type # in the launcher", icon: "",
                    run: () => Quickshell.execDetached(["sh", "-c", "sleep 0.25; exec saltator pick"]) });
            if (!out.length && inCat) out.push({ kind: "app", title: "nothing in " + cat + " yet", sub: "add apps in settings > launcher", icon: "", run: () => { Theme.settingsPage = "launcher"; Theme.settingsOpen = true; } });
            if (!out.length && q) out.push({ kind: "cmd", title: "run  " + term, sub: "no app matches  ·  Enter runs it as a command", icon: "", run: shift => Quickshell.execDetached(shift ? ["foot", "--hold", "sh", "-c", term] : ["sh", "-c", term]) });
        }
        return out;
    }
    onRowsChanged: sel = 0

    function activate(i, shift) {
        const r = rows[i];
        if (!r || !r.run) return;
        r.run(shift);
        // opening an artist / going back keeps the launcher (Shift+Enter on an artist plays and closes)
        if (!r.stay || shift) Theme.open = "";
    }
    function move(d) {
        if (!rows.length) return;
        sel = (sel + d + rows.length) % rows.length;
        list.positionViewAtIndex(sel, ListView.Contain);
    }

    Rectangle {
        id: frame
        anchors.fill: parent
        implicitHeight: body.implicitHeight + 32
        color: Theme.c.outer

        Rectangle {
            anchors.fill: parent
            anchors.margins: 2
            color: Theme.c.bg
            border.width: 2
            border.color: Theme.c.fg

            Column {
                id: body
                x: 14; y: 14
                width: parent.width - 28
                spacing: 10

                Item {
                    width: parent.width; height: 18
                    GradText {
                        raw: ({ apps: "APPS", calc: "CALCULATOR", cmd: "RUN", clip: "CLIPBOARD", emoji: "EMOJI", color: "COLOR", music: "SPOTIFY" })[win.mode]
                        font.family: Theme.font; font.pixelSize: 13; font.letterSpacing: 2
                        color: Theme.c.mid
                    }
                    GradText {
                        anchors.right: parent.right
                        raw: "=  calc   >  run   /  clip   !  emoji   #  color   @  music"
                        font.family: Theme.font; font.pixelSize: 13
                        color: Theme.c.dim
                    }
                }

                Field {
                    id: field
                    width: parent.width
                    implicitHeight: 32
                    placeholder: "search apps..."
                    onEscaped: Theme.open = ""
                    // arrows / tab / ctrl+j k move, enter runs
                    onKeyPressed: e => {
                        // ↑↑↓↓←→←→BA: the secret part of settings > Fun
                        if (Theme.konamiKey(e.key)) {
                            field.clear();
                            Theme.open = "";
                            Theme.settingsPage = "fun";
                            Theme.settingsOpen = true;
                            e.accepted = true;
                            return;
                        }
                        const shift = !!(e.modifiers & Qt.ShiftModifier);
                        const ctrl = !!(e.modifiers & Qt.ControlModifier);
                        if (e.key === Qt.Key_Down || (e.key === Qt.Key_Tab && !shift) || (ctrl && (e.key === Qt.Key_J || e.key === Qt.Key_N))) {
                            win.move(1); e.accepted = true;
                        } else if (e.key === Qt.Key_Up || e.key === Qt.Key_Backtab || (ctrl && (e.key === Qt.Key_K || e.key === Qt.Key_P))) {
                            win.move(-1); e.accepted = true;
                        } else if ((e.key === Qt.Key_Left || e.key === Qt.Key_Right) && !field.text && win.cats.length > 1) {
                            win.switchCat(e.key === Qt.Key_Left ? -1 : 1); e.accepted = true;
                        } else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) {
                            win.activate(win.sel, shift); e.accepted = true;
                        }
                    }
                }

                // category tabs (settings > launcher); dimmed while searching, since search covers every app
                Flow {
                    visible: win.mode === "apps" && win.cats.length > 1
                    width: parent.width
                    spacing: 4
                    Repeater {
                        model: win.cats
                        Block {
                            required property string modelData
                            text: modelData
                            on: modelData === win.cat && !win.term
                            dimmed: !!win.term
                            onClicked: { Theme.launcherCat = modelData; field.clear(); field.focusIn(); }
                        }
                    }
                }

                ListView {
                    id: list
                    width: parent.width
                    height: Math.min(win.rows.length, win.maxRows) * 40
                    visible: win.rows.length > 0
                    clip: true
                    interactive: win.rows.length > win.maxRows
                    boundsBehavior: Flickable.StopAtBounds
                    model: win.rows
                    currentIndex: win.sel

                    delegate: Rectangle {
                        id: row
                        required property var modelData
                        required property int index
                        readonly property bool current: index === win.sel
                        readonly property string iconStyle: Theme.settings.launcher_icons || "letters"
                        readonly property bool showIcon: modelData.kind === "app" && ["tinted", "color"].includes(iconStyle)
                        // "Advanced Network Configuration" -> AN, "Alacritty" -> AL
                        readonly property string initials: {
                            const w = (modelData.title || "").split(/[\s\-_.]+/).filter(x => /^[A-Za-z0-9\u00C0-\uFFFF]/.test(x));
                            return (w.length > 1 ? w[0][0] + w[1][0] : (w[0] || "?").slice(0, 2)).toUpperCase();
                        }
                        width: list.width
                        height: 40
                        color: current ? Theme.c.fg : rowArea.containsMouse ? Theme.c.bg_alt : "transparent"

                        IconImage {
                            visible: row.showIcon && row.iconStyle === "color"
                            x: 10
                            anchors.verticalCenter: parent.verticalCenter
                            implicitSize: 24
                            source: visible ? Quickshell.iconPath(row.modelData.icon, "application-x-executable") : ""
                        }
                        TintIcon {
                            visible: row.showIcon && row.iconStyle === "tinted"
                            x: 10
                            anchors.verticalCenter: parent.verticalCenter
                            size: 24
                            source: visible ? (row.modelData.icon || "application-x-executable") : ""
                            color: row.current ? Theme.c.bg : Theme.c.fg
                            shade: row.current ? Theme.c.bg_alt : Theme.c.dim
                        }
                        // letters style: initials in a bordered square, same blocks as the rest of the bar
                        Rectangle {
                            visible: row.modelData.kind === "app" && row.iconStyle === "letters"
                            x: 10
                            width: 26; height: 26
                            anchors.verticalCenter: parent.verticalCenter
                            color: "transparent"
                            border.width: 1
                            border.color: row.current ? Theme.c.bg : Theme.c.mid
                            GradText {
                                anchors.centerIn: parent
                                raw: row.initials
                                font.family: Theme.font; font.pixelSize: 13; font.bold: true
                                color: row.current ? Theme.c.bg : Theme.c.fg
                            }
                        }
                        Text {
                            visible: !!row.modelData.glyph
                            x: 10
                            width: 26
                            anchors.verticalCenter: parent.verticalCenter
                            horizontalAlignment: Text.AlignHCenter
                            text: row.modelData.glyph ?? ""
                            font.pixelSize: 20
                        }
                        Rectangle {
                            visible: !!row.modelData.swatch
                            x: 10
                            width: 26; height: 26
                            anchors.verticalCenter: parent.verticalCenter
                            color: row.modelData.swatch ?? "transparent"
                            border.width: 1
                            border.color: row.current ? Theme.c.bg : Theme.c.mid
                        }
                        GradText {
                            visible: !row.showIcon && !(row.modelData.kind === "app" && row.iconStyle === "letters") && !row.modelData.glyph && !row.modelData.swatch
                            x: 10
                            width: 24
                            anchors.verticalCenter: parent.verticalCenter
                            horizontalAlignment: Text.AlignHCenter
                            raw: ({ app: "·", calc: "=", cmd: ">", clip: "/", kao: "!", emoji: "!", color: "#", music: "♪" })[row.modelData.kind]
                            font.family: Theme.font; font.pixelSize: 13; font.bold: true
                            color: row.current ? Theme.c.bg : Theme.c.mid
                        }
                        Column {
                            x: 46
                            width: parent.width - 56
                            anchors.verticalCenter: parent.verticalCenter
                            GradText {
                                width: parent.width
                                elide: Text.ElideRight
                                raw: row.modelData.title
                                font.family: Theme.font; font.pixelSize: 13
                                color: row.current ? Theme.c.bg : Theme.c.bright
                            }
                            GradText {
                                visible: !!row.modelData.sub
                                width: parent.width
                                elide: Text.ElideRight
                                raw: row.modelData.sub
                                font.family: Theme.font; font.pixelSize: 13
                                color: row.current ? Theme.c.bg_alt : Theme.c.dim
                            }
                        }
                        MouseArea {
                            id: rowArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: m => win.activate(row.index, !!(m.modifiers & Qt.ShiftModifier))
                        }
                    }
                }

                GradText {
                    visible: win.rows.length === 0
                    raw: "no apps match"
                    font.family: Theme.font; font.pixelSize: 13; color: Theme.c.dim
                }
            }
        }
    }
}
