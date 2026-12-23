// desktop widgets on the wallpaper (bottom layer, under windows): clock, calendar, system meters, now playing,
// synced lyrics (lrclib.net), a blocky cava visualizer, text (cards in DeskWidget.qml)
// cards sit wherever settings.desktop_widgets puts them; edit mode (DeskEditor.qml) drags / resizes them
// one full-screen window per screen: the cards plus the right-click catcher for the desktop menu
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Services.Mpris

Scope {
    id: win

    required property var modelData

    readonly property var player: Mpris.players.values.find(p => p.isPlaying) ?? Mpris.players.values[0] ?? null

    SystemClock { id: clock; precision: SystemClock.Seconds }
    readonly property var now: clock.date

    // this screen's cards; the Repeaters only rebuild when one is added / removed, moves just rebind
    // lock screen (bar/lock.qml): no window of its own, the lock surface shows the cards of `step`
    property bool headless: false
    property int step: 0
    readonly property var mine: (step ? Theme.lockCards(step) : Theme.deskList).filter(w => !w.out || w.out === modelData?.name)
    // what erased card parts show: the wallpaper, on the lock its blurred step background
    readonly property string eraseSrc: Theme.lockMode ? Theme.lockBgUrl(step || Theme.lockStep)
        : "file://" + Theme.home + "/.local/state/saltator/wall.png?" + Theme.wallRev
    readonly property string ids: mine.map(w => w.id).join(",")
    function inst(id) { return mine.find(w => w.id === id) ?? null; }
    // stored edge distances -> top-left corner inside a W x H area, kept on screen
    // b: the card's drawn bounds (turned / tilted cards reach outside their box, or don't fill it)
    function placeX(w, vw, W, b) { const x = w.x + Theme.sideOff(w.ax); return Math.max(-b.x0, Math.min(W - b.x1, w.ax ? W - x - vw : x)); }
    // cava's 64 bars -> n (averaged down, interpolated up)
    function resample(src, n) {
        const N = src.length;
        const out = [];
        for (let i = 0; i < n; i++) {
            if (!N) { out.push(0); continue; }
            const a = i * N / n, b = (i + 1) * N / n;
            if (b - a <= 1) {
                const p = Math.max(0, (a + b) / 2 - 0.5);
                const i0 = Math.min(N - 1, Math.floor(p)), i1 = Math.min(N - 1, i0 + 1), t = p - i0;
                out.push(src[i0] * (1 - t) + src[i1] * t);
            } else {
                let sum = 0, c = 0;
                for (let j = Math.floor(a); j < Math.min(N, Math.ceil(b)); j++) { sum += src[j]; c++; }
                out.push(c ? sum / c : 0);
            }
        }
        return out;
    }
    function placeY(w, vh, H, b) { return Math.max(-b.y0, Math.min(H - b.y1, w.ay ? H - w.y - vh : w.y)); }

    // ---- lyrics: fetched from lrclib.net per track, cached for the session
    // lines: [{t: seconds or -1 when unsynced, text}]
    property var lyrics: []
    property string lyricsState: ""   // "" | "loading" | "none"
    property var lyricsCache: ({})
    readonly property string trackKey: player ? (player.trackArtist ?? "") + "\n" + (player.trackTitle ?? "") : ""
    property real pos: 0

    onTrackKeyChanged: { fetchLyrics(); sync = null; seen = null; Qt.callLater(askPos); }

    function parseLrc(synced, plain) {
        if (synced) {
            const out = [];
            for (const line of synced.split("\n")) {
                const m = line.match(/^((?:\[\d+:\d+(?:[.:]\d+)?\])+)(.*)$/);
                if (!m) continue;
                const text = m[2].replace(/<\d+:\d+(?:[.:]\d+)?>/g, "").replace(/ +/g, " ").trim();   // some have a time per word
                for (const tag of m[1].match(/\d+:\d+(?:[.:]\d+)?/g)) {
                    const [mm, rest] = tag.split(":");
                    out.push({ t: parseInt(mm) * 60 + parseFloat(rest.replace(":", ".")), text: text || "·" });
                }
            }
            if (out.length) return out.sort((a, b) => a.t - b.t);
        }
        return plain ? plain.split("\n").map(l => ({ t: -1, text: l.trim() })) : [];
    }

    // a lookup that fails (offline, slow or busy server) is not "no lyrics": try again, waiting longer each time
    property int lyricsTries: 0
    property int lyricsJob: 0   // only the newest lookup may answer
    property var lyricsXhr: null
    Timer { id: lyricsRetry; onTriggered: win.fetchLyrics(true) }
    Timer { id: lyricsTimeout; interval: 15000; onTriggered: win.lyricsFailed() }
    function lyricsFailed() {
        lyricsJob++;
        lyricsTimeout.stop();
        if (lyricsXhr) { lyricsXhr.abort(); lyricsXhr = null; }
        lyricsRetry.interval = Math.min(60000, 2000 * Math.pow(2, lyricsTries++));
        lyricsRetry.restart();
    }

    function fetchLyrics(again) {
        lyricsJob++;
        lyricsRetry.stop();
        lyricsTimeout.stop();
        if (!again) lyricsTries = 0;
        lyrics = [];
        const key = trackKey;
        if (!player?.trackTitle || !Theme.desk("lyrics")) { lyricsState = ""; return; }
        if (lyricsCache[key]) { lyrics = lyricsCache[key]; lyricsState = lyrics.length ? "" : "none"; return; }
        lyricsState = "loading";
        const len = player.length > 0 ? player.length : 0;
        // exact title + artist first, then the first of several artists, then a loose search
        const title = encodeURIComponent(player.trackTitle);
        const artist = player.trackArtist ?? "";
        const first = artist.split(/,| & | feat\.? | ft\.? /i)[0].trim();
        const queries = ["track_name=" + title + (artist ? "&artist_name=" + encodeURIComponent(artist) : "")];
        if (first && first !== artist) queries.push("track_name=" + title + "&artist_name=" + encodeURIComponent(first));
        queries.push("q=" + encodeURIComponent(player.trackTitle + (first ? " " + first : "")));
        searchLyrics(key, queries, len);
    }

    function searchLyrics(key, queries, len) {
        const q = queries.shift();
        const job = lyricsJob;
        const xhr = new XMLHttpRequest();
        lyricsXhr = xhr;
        lyricsTimeout.restart();
        xhr.onreadystatechange = () => {
            if (xhr.readyState !== XMLHttpRequest.DONE || job !== win.lyricsJob) return;
            lyricsTimeout.stop();
            if (xhr.status !== 200) { win.lyricsFailed(); return; }
            let lines = [];
            try {
                // prefer synced results whose duration matches the player's
                const hits = JSON.parse(xhr.responseText) || [];
                const score = h => (h.syncedLyrics ? 0 : 1000) + (len ? Math.abs((h.duration || 0) - len) : 0);
                hits.sort((a, b) => score(a) - score(b));
                if (hits.length) lines = win.parseLrc(hits[0].syncedLyrics, hits[0].plainLyrics);
            } catch (e) {}
            if (key !== win.trackKey) return;
            if (!lines.length && queries.length) { win.searchLyrics(key, queries, len); return; }
            win.lyricsCache[key] = lines;
            win.lyrics = lines;
            win.lyricsState = lines.length ? "" : "none";
        };
        xhr.open("GET", "https://lrclib.net/api/search?" + q);
        xhr.send();
    }

    // current line: last synced line already reached, or for plain lyrics the share of the track played
    readonly property int lyricIndex: {
        if (!lyrics.length) return -1;
        if (lyrics[0].t < 0)
            return player && player.length > 0 ? Math.floor(Math.min(0.999, pos / player.length) * lyrics.length) : 0;
        let i = -1;
        while (i + 1 < lyrics.length && lyrics[i + 1].t <= pos + 0.2) i++;
        return i;
    }

    // mpris position isn't pushed; poll it while something on the desktop shows it
    readonly property bool wantPos: !!player && (Theme.desk("lyrics") || Theme.desk("media") || Theme.desk("disc"))
    Timer {
        interval: 100
        running: win.wantPos && win.player.isPlaying
        repeat: true
        triggeredOnStart: true
        onTriggered: win.tick()
    }
    // spotify_player tells mpris a time 1.5 - 2.5 s behind the music (lyrics came late), but its own cli knows the
    // right one: ask that now and then, count on from there
    readonly property bool spt: String(player?.dbusName ?? "").includes("spotify_player")
    property var sync: null         // {title, p: seconds, at: ms} from the last answer
    property var seen: null         // mpris time at the last tick, to notice seeking
    function tick() {
        player.positionChanged();
        const now = Date.now(), m = player.position;
        if (spt && seen && Math.abs(m - seen.p - (now - seen.at) / 1000) > 1.6) askPos();
        seen = { p: m, at: now };
        pos = spt && sync && sync.title === player.trackTitle ? sync.p + (now - sync.at) / 1000 : m;
    }
    function askPos() { if (spt && wantPos && player.isPlaying && !sptProc.running) sptProc.running = true; }
    Connections { target: win.player; function onIsPlayingChanged() { win.sync = null; win.seen = null; win.askPos(); } }
    Timer { interval: win.sync ? 3000 : 700; running: win.spt && win.wantPos && win.player.isPlaying; repeat: true; triggeredOnStart: true; onTriggered: win.askPos() }
    Process {
        id: sptProc
        command: ["spotify_player", "get", "key", "playback"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const r = JSON.parse(text);
                    if (r?.is_playing && r.item?.name === win.player?.trackTitle)
                        win.sync = { title: r.item.name, p: r.progress_ms / 1000, at: Date.now() };
                } catch (e) {}
            }
        }
    }

    // ---- cava: raw ascii frames ("12;40;...;") from ~/.config/saltator/cava-desktop.conf
    property var bars: []
    Process {
        running: Theme.desk("cava")
        command: ["cava", "-p", Theme.home + "/.config/saltator/cava-desktop.conf"]
        stdout: SplitParser {
            onRead: line => win.bars = line.split(";").filter(x => x !== "").map(Number)
        }
        onRunningChanged: if (!running) win.bars = []
    }

    PanelWindow {
        id: deskWin
        screen: win.modelData
        visible: !win.headless

        anchors.top: true
        anchors.bottom: true
        anchors.left: true
        anchors.right: true
        color: "transparent"
        // the whole screen, bar strip included: cards may sit right under / behind the bar
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.namespace: "saltator-desktop"
        readonly property bool glitchZone: true   // glitch effect (GradText)
        WlrLayershell.layer: WlrLayer.Bottom

        // where the cursor is, for the fun cursor trail (only while it's over the desktop: Wayland won't say more)
        HoverHandler {
            enabled: Theme.settings.fun_trail === true
            onPointChanged: if (hovered) Theme.pointerAt(win.modelData.name, point.position.x, point.position.y)
        }
        // bare wallpaper: right-click for the desktop menu (cards above take their own clicks)
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.RightButton | Qt.LeftButton
            onClicked: m => {
                if (m.button === Qt.RightButton) menu.popupAt(m.x, m.y);
                else menu.visible = false;
            }
        }

        // settings > Fun > upside down: the whole desktop layer turns over
        NumberAnimation { id: flipAnim; target: deskWin.contentItem; property: "rotation"; duration: 2200; easing.type: Easing.InOutBack }
        Connections {
            target: Theme
            function onFlippedChanged() { flipAnim.to = Theme.flipped ? 180 : 0; flipAnim.restart(); }
        }

        Repeater {
            id: deskRep
            model: win.ids ? win.ids.split(",") : []
            DeskWidget {
                required property string modelData
                ctx: win
                inst: win.inst(modelData) ?? {}
                // auto erased cards sit under the rest: the wallpaper's subject they draw over themselves
                // would otherwise also cover the cards below them
                z: inst.auto ? 0 : 1
                // the editor shows its own copies
                visible: shown && !Theme.deskEdit
                x: win.placeX(inst, width * scale, deskWin.width, bounds)
                y: win.placeY(inst, height * scale, deskWin.height, bounds)
            }
        }

        DesktopMenu {
            id: menu
            host: deskWin
            output: win.modelData?.name ?? ""
        }
    }

    // first start after the old left / right columns: Theme guessed the stacking, so measure the real cards,
    // stack them 14px apart like the columns did and save that as desktop_widgets (once, on the first screen)
    Timer {
        interval: 1500
        running: !Theme.lockMode && !Theme.settings.desktop_widgets && win.modelData === Quickshell.screens[0]
        onTriggered: {
            const heights = {};
            for (let i = 0; i < deskRep.count; i++) {
                const it = deskRep.itemAt(i);
                if (it?.shown) heights[it.inst.id] = Math.round(it.height * it.scale);
            }
            const est = { clock: 140, calendar: 182, stats: 128, batteries: 120, media: 165, lyrics: 302, cava: 162, text: 80, activity: 190 };
            const y = [40, 40];
            Theme.set("desktop_widgets", Theme.deskList.map(w => {
                const out = Object.assign({}, w, { y: y[w.ax] });
                y[w.ax] += (heights[w.id] ?? est[w.key] ?? 120) + 14;
                return out;
            }));
        }
    }

    // edit mode: drag / resize / add cards, over everything on every screen
    LazyLoader {
        active: Theme.deskEdit && !win.headless
        DeskEditor { ctx: win; modelData: win.modelData }
    }
}
