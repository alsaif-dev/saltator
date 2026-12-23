// saltator bar (+ desktop widgets, Desktop.qml): thin strip with left / center / right zones, filled from
// settings.bar_layout (settings app > BAR, or right-click empty bar space for quick toggles);
// `saltator panel` / `saltator wall` / `saltator settings` / `saltator launcher` toggle popups over IPC
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import Quickshell.Services.Pipewire
import Quickshell.Services.SystemTray
import Quickshell.Services.Mpris
import Quickshell.Bluetooth

ShellRoot {
    id: root

    property var workspaces: []
    readonly property bool hypr: Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE") !== null && Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE") !== ""
    property string net: ""
    property bool gameMode: false
    onGameModeChanged: { Theme.gameMode = gameMode; if (gameMode) Theme.achieve("game"); }
    readonly property string focusedOutput: (workspaces.find(w => w.focused) || {}).output || ""

    readonly property var sink: Pipewire.defaultAudioSink
    PwObjectTracker { objects: [root.sink] }
    readonly property string vol: !sink?.audio ? "--" : sink.audio.muted ? "MUTE" : Math.round(sink.audio.volume * 100) + "%"
    readonly property int btConnected: Bluetooth.devices.values.filter(d => d.connected).length

    // ---- privacy: who's using the mic, the camera, the screen (bar widget "privacy")
    // mic: an app recording audio that isn't just what's playing (cava, recorders of desktop sound listen to a sink)
    // screen: a screen-cast stream from the portal (cameras are video sources too, but they name a device.api)
    // camera: anything holding /dev/video* open (apps often skip PipeWire for it), checked every 5 s
    readonly property bool privacyOn: Theme.widget("privacy")
    readonly property var streams: privacyOn ? Pipewire.nodes.values.filter(n => n.isStream || (n.properties ?? {})["media.class"] === "Video/Source") : []
    PwObjectTracker { objects: root.streams }
    function appOf(n) {
        const p = n.properties ?? {};
        return p["application.name"] || p["application.process.binary"] || p["node.description"] || n.name || "?";
    }
    readonly property var micApps: streams.filter(n => {
        const p = n.properties ?? {};
        return p["media.class"] === "Stream/Input/Audio" && p["stream.capture.sink"] !== "true" && !String(p["target.object"] ?? "").endsWith(".monitor");
    }).map(appOf).filter((a, i, all) => all.indexOf(a) === i)
    readonly property var screenApps: streams.filter(n => {
        const p = n.properties ?? {};
        return ["Video/Source", "Stream/Output/Video"].includes(p["media.class"]) && !p["device.api"];
    }).map(appOf).filter((a, i, all) => all.indexOf(a) === i)
    property var camApps: []
    Process {
        id: camProc
        command: ["sh", "-c", 'set -- /dev/video*; [ -e "$1" ] || exit 0; for p in $(fuser "$@" 2>/dev/null); do c=$(cat /proc/$p/comm 2>/dev/null); [ "$c" = wireplumber ] || echo "$c"; done | sort -u']
        stdout: StdioCollector { onStreamFinished: root.camApps = text.split("\n").filter(l => l) }
    }
    Timer { running: root.privacyOn; interval: 5000; repeat: true; triggeredOnStart: true; onTriggered: if (!camProc.running) camProc.running = true }

    // ---- pending package updates (bar widget "updates"): ~/.config/saltator/updates.sh, 10 s after start then hourly;
    // clicking runs the update in foot and counts again when it closes
    readonly property string updatesSh: Theme.home + "/.config/saltator/updates.sh"
    property int updates: 0
    Process {
        id: updCount
        command: ["bash", root.updatesSh, "count"]
        stdout: StdioCollector { onStreamFinished: root.updates = parseInt(text) || 0 }
    }
    property bool updChecked: false
    Timer { running: Theme.widget("updates"); interval: root.updChecked ? 3600000 : 10000; repeat: true; onTriggered: { root.updChecked = true; if (!updCount.running) updCount.running = true; } }
    Process {
        id: updRun
        command: ["env", "-u", "QT_QUICK_BACKEND", "foot", "--app-id", "saltator-update", "--title", "updates", "bash", root.updatesSh, "run"]
        onExited: updCount.running = true
    }

    // auto-lock / screens off / lock on suspend
    Idle { paused: !!Theme.states.awake || root.gameMode }

    // settings app: one window, wherever the compositor puts it
    SettingsApp {}
    // screenshot popup + editor (both lazy, like the settings window)
    ShotPopup {}
    ShotEditor {}
    readonly property var player: Mpris.players.values.find(p => p.isPlaying) ?? Mpris.players.values[0] ?? null

    IpcHandler {
        target: "saltator"
        function panel(): void { Theme.toggle("panel", root.focusedOutput); }
        // jump straight to a panel tab: sound screen wifi bt tools
        // timers / calendar popups (desktop clock + calendar clicks); `saltator remind 25m tea`
        function timer(): void { Theme.toggle("timer", root.focusedOutput); }
        // every device with a battery (same popup as the bar's battery widget)
        function batteries(): void { Theme.batteryReq = root.focusedOutput + "|" + Date.now(); }
        function cal(date: string): void {
            Theme.calDate = date || Agenda.iso(new Date());
            Theme.output = root.focusedOutput;
            Theme.open = "cal";
        }
        function remind(when: string, text: string): string { return Agenda.addReminder(text, when) ? "ok" : "can't read: " + when; }
        function panelTab(tab: string): void { Theme.panelTab = tab; Theme.output = root.focusedOutput; Theme.open = "panel"; }
        function wall(): void { Theme.toggle("wall", root.focusedOutput); }
        function settings(): void { Theme.toggle("settings", root.focusedOutput); }
        function settingsPage(page: string): void { Theme.settingsPage = page; Theme.settingsOpen = true; }
        function widgets(): void { Theme.deskEdit = !Theme.deskEdit; }
        // settings > Fun: fake kernel panic on / off
        function panic(): void { if (Theme.prank) Theme.prank = ""; else Theme.startPrank("panic"); }
        // panic | bsod | update
        function prank(kind: string): void { if (Theme.prank) Theme.prank = ""; else Theme.startPrank(kind || "panic"); }
        // `saltator shot`: popup with the shot (edit / text / qr / folder); edit = straight into the editor
        function shot(path: string): void {
            Theme.shot = path;
            Theme.shotOutput = root.focusedOutput || Quickshell.screens[0]?.name || "";
            Theme.shotEdit = false;
            Theme.shotSerial++;
        }
        function shotEdit(path: string): void { Theme.shot = path; Theme.shotEdit = true; }
        // capture bar: screenshot / record, area or screen
        function capture(): void { Theme.toggle("capture", root.focusedOutput || Quickshell.screens[0]?.name || ""); }
        // app launcher; mode prefills the query: "=" calculator, ">" command, "/" clipboard
        function launcher(mode: string): void {
            if (Theme.open === "launcher") { Theme.open = ""; return; }
            Theme.launcherMode = mode;
            Theme.output = root.focusedOutput || Quickshell.screens[0]?.name || "";
            Theme.open = "launcher";
        }
        function notifs(): void { Theme.toggle("notifs", root.focusedOutput); }
        function dnd(): void { Notifs.toggleDnd(); }
        function clearNotifs(): void { Notifs.clear(); }
        function close(): void { Theme.open = ""; }
        // same, on a named output: `quickshell ipc ... call saltator openOn settings HDMI-A-1`
        function openOn(name: string, output: string): void { Theme.toggle(name, output); }
        function barMenu(output: string): void { Theme.barMenuOn = output || root.focusedOutput; }
        // date popup: pfp + activity grid
        function activity(output: string): void { Theme.activityOn = output || root.focusedOutput; }
        // `saltator night|awake|rec` report their state; `saltator bright +5` shows the OSD
        function state(key: string, on: string): void { Theme.setState(key, on === "1"); }
        function osd(kind: string, value: int): void { Theme.osd(kind, value, false); }
    }

    // volume OSD on any change (keys, other apps) — not while the panel's own slider is in view
    Connections {
        target: root.sink?.audio ?? null
        function onVolumeChanged() { root.volOsd(); }
        function onMutedChanged() { root.volOsd(); }
    }
    function volOsd() {
        if (Theme.open === "panel" || !sink?.audio) return;
        Theme.osd("volume", Math.round(sink.audio.volume * 100), sink.audio.muted);
    }

    function feed(kind) {
        return ({ hyprland: ["saltator-hypr", kind], niri: ["saltator-wm", kind], sway: ["saltator-wm", kind] })[Theme.compositor]
            ?? ["umbriel", "subscribe", kind];
    }
    // umbriel pushes a full workspace snapshot on every change
    Process {
        id: wsProc
        running: true
        // Hyprland: saltator-hypr turns its event socket into the same snapshots; niri / sway: saltator-wm
        command: root.feed("workspaces")
        stdout: SplitParser {
            onRead: line => {
                try { root.workspaces = JSON.parse(line).data; } catch (e) {}
            }
        }
        onExited: wsRestart.start()
    }
    Timer { id: wsRestart; interval: 2000; onTriggered: wsProc.running = true }

    // windows for the dock: Umbriel streams them; niri / sway / Hyprland give the dock their foreign-toplevel list
    property var windows: []
    Process {
        id: winProc
        running: Theme.compositor === "umbriel" && (Theme.settings.dock ?? "auto") !== "off"
        command: ["umbriel", "subscribe", "windows"]
        stdout: SplitParser {
            onRead: line => {
                try { const d = JSON.parse(line); if (d.event === "windows" || Array.isArray(d.data)) root.windows = d.data; } catch (e) {}
            }
        }
        onExited: if (running === false && Theme.compositor === "umbriel") winRestart.start()
    }
    Timer { id: winRestart; interval: 2000; onTriggered: winProc.running = Theme.compositor === "umbriel" && (Theme.settings.dock ?? "auto") !== "off" }

    // gaming mode = umbriel "game" submap (Mod+Shift+G / `saltator game`)
    Process {
        id: submapProc
        running: true
        command: root.feed("submap")
        stdout: SplitParser {
            onRead: line => {
                try { root.gameMode = JSON.parse(line).data === "game"; } catch (e) {}
            }
        }
        onExited: submapRestart.start()
    }
    Timer { id: submapRestart; interval: 2000; onTriggered: submapProc.running = true }

    Process {
        id: netProc
        command: ["sh", "-c", "nmcli -t -f NAME,TYPE con show --active | grep -m1 -E 'wireless|ethernet' | cut -d: -f1"]
        stdout: StdioCollector {
            onStreamFinished: root.net = text.trim() || "offline"
        }
    }
    Timer { interval: 3000; running: Theme.widget("net"); repeat: true; triggeredOnStart: true; onTriggered: netProc.running = true }

    SystemClock { id: clock; precision: Theme.settings.clock_seconds ? SystemClock.Seconds : SystemClock.Minutes }

    // plain text widget; `action` runs on click
    component Label: GradText {
        property var action: null
        // side bar: no wider than the bar, cut with …
        // side bar: words stacked, centered in the bar's width
        stack: Theme.vertical
        horizontalAlignment: Text.AlignHCenter
        width: implicitWidth
        elide: Text.ElideNone
        font.family: Theme.font
        font.pixelSize: 13
        color: Theme.c.fg
        // wide = a big button: the hit area reaches 12px out along the bar and the bar's full thickness
        property bool wide: false
        readonly property real padAlong: wide ? 12 : 3
        readonly property real padAcross: wide ? Math.max(3, ((Theme.vertical ? Theme.barThick : 26) - (Theme.vertical ? width : height)) / 2) : 3
        Rectangle {
            visible: parent.wide && hitArea.containsMouse
            anchors.top: parent.bottom
            anchors.horizontalCenter: parent.horizontalCenter
            width: parent.width + 4
            height: 2
            color: Theme.c.bright
        }
        MouseArea {
            id: hitArea
            anchors.fill: parent
            anchors.leftMargin: -(Theme.vertical ? parent.padAcross : parent.padAlong)
            anchors.rightMargin: -(Theme.vertical ? parent.padAcross : parent.padAlong)
            anchors.topMargin: -(Theme.vertical ? parent.padAlong : parent.padAcross)
            anchors.bottomMargin: -(Theme.vertical ? parent.padAlong : parent.padAcross)
            enabled: parent.action !== null
            hoverEnabled: parent.wide
            cursorShape: Qt.PointingHandCursor
            onClicked: parent.action()
        }
    }

    Variants {
        model: Quickshell.screens

        Scope {
            id: scope
            required property var modelData
            readonly property real barFrac: ({ narrow: 0.45, normal: 0.62, full: 1 })[Theme.settings.bar_width] ?? 0.62
            readonly property int barWidth: Math.min(modelData.width - 2 * Theme.barGap, Math.round(modelData.width * barFrac))
            // side bar length (bar_width works along the screen height there)
            readonly property int barLength: Math.min(modelData.height - 2 * Theme.barGap, Math.round(modelData.height * barFrac))

            ControlPanel { modelData: scope.modelData; barWidth: scope.barWidth }
            ActivityPopup { id: actPopup; modelData: scope.modelData }
            BatteryPopup { id: batPopup; modelData: scope.modelData }
            // launcher + picker hold lots of icons/thumbnails: built only while open on this output, freed on close
            LazyLoader {
                active: Theme.open === "wall" && Theme.output === scope.modelData.name
                WallPicker { modelData: scope.modelData }
            }
            Desktop { modelData: scope.modelData }
            Dock { modelData: scope.modelData; wins: root.windows; paused: root.gameMode }
            Fun { modelData: scope.modelData; paused: root.gameMode }
            NotifCenter { modelData: scope.modelData; barWidth: scope.barWidth }
            TimerPopup { modelData: scope.modelData }
            CalPopup { modelData: scope.modelData }
            LazyLoader {
                active: Theme.open === "capture" && Theme.output === scope.modelData.name
                CaptureBar { modelData: scope.modelData }
            }
            LazyLoader {
                active: Theme.open === "launcher" && Theme.output === scope.modelData.name
                Launcher { modelData: scope.modelData }
            }
            Osd {
                modelData: scope.modelData
                focused: scope.modelData.name === (root.focusedOutput || Quickshell.screens[0]?.name)
            }
            NotifPopups {
                modelData: scope.modelData
                focused: scope.modelData.name === (root.focusedOutput || Quickshell.screens[0]?.name)
            }

            // the bar itself, only on the monitors picked in settings (bar_output)
            LazyLoader {
                active: Theme.barOn(scope.modelData.name)

                PanelWindow {
                    id: bar
                    screen: scope.modelData
                    anchors.bottom: Theme.barPos === "bottom"
                    anchors.top: Theme.barPos === "top"
                    anchors.left: Theme.barPos === "left"
                    anchors.right: Theme.barPos === "right"
                    margins.bottom: Theme.barGap
                    margins.top: Theme.barGap
                    margins.left: Theme.barGap
                    margins.right: Theme.barGap
                    // side bar: at least as long as its widgets need
                    implicitWidth: Theme.vertical ? Theme.barThick
                        : Math.min(scope.modelData.width - 2 * Theme.barGap, Math.max(scope.barWidth, content.needH))
                    implicitHeight: Theme.vertical
                        ? Math.min(scope.modelData.height - 2 * Theme.barGap, Math.max(scope.barLength, content.need))
                        : Theme.barThick
                    // windows already keep the compositor gap (18) from the zone edge; pull the zone in so
                    // the window-to-bar distance matches barGap instead of stacking both
                    exclusiveZone: (Theme.floating ? Theme.barThick - (18 - Theme.barGap) : Theme.barThick) + (Theme.barPos === Theme.dockPos ? Theme.dockRoom : 0)
                    color: "transparent"
                    readonly property bool glitchZone: true   // glitch effect (GradText)
                    // islands / pills: the space between the boxes lets clicks through to the windows below
                    mask: Theme.barStyle === "strip" ? null : boxMask
                    Region {
                        id: boxMask
                        Region { item: leftBox }
                        Region { item: centerBox }
                        Region { item: rightBox }
                    }

                    // where the bar is on its screen, for the rain to land on (FunWeather.qml)
                    readonly property var snowRect: {
                        const W = scope.modelData.width, H = scope.modelData.height, g = Theme.barGap;
                        const p = Theme.barPos;
                        return p === "bottom" ? { x: Math.round((W - width) / 2), y: H - g - height, w: width, h: height }
                            : p === "top" ? { x: Math.round((W - width) / 2), y: g, w: width, h: height }
                            : p === "left" ? { x: g, y: Math.round((H - height) / 2), w: width, h: height }
                            : { x: W - g - width, y: Math.round((H - height) / 2), w: width, h: height };
                    }
                    onSnowRectChanged: Theme.setBarRect(scope.modelData.name, snowRect)
                    Component.onCompleted: Theme.setBarRect(scope.modelData.name, snowRect)

                    TrayMenu { id: trayMenu }
                    BarMenu { id: barMenu }
                    Connections {
                        target: Theme
                        function onBarMenuOnChanged() {
                            if (Theme.barMenuOn !== scope.modelData.name) return;
                            Theme.barMenuOn = "";
                            barMenu.openAt(bar, Theme.vertical ? bar.height / 2 - 200 : bar.width / 2 - 165, false);
                        }
                        function onActivityOnChanged() {
                            if (Theme.activityOn !== scope.modelData.name) return;
                            Theme.activityOn = "";
                            actPopup.openAt(bar, Theme.vertical ? bar.height / 2 : bar.width / 2);
                        }
                    }

                    readonly property var mine: root.workspaces.filter(w => w.output === scope.modelData.name)
                    readonly property int count: Math.max(5, ...mine.map(w => w.index))
                    // date right before clock (horizontal bar) = one "datetime" button: one hover, one click
                    readonly property var zones: {
                        const l = Theme.layout("bar_layout"), out = {};
                        for (const z of Object.keys(l)) {
                            const list = (l[z] || []).slice();
                            const i = list.indexOf("date");
                            if (!Theme.vertical && i >= 0 && list[i + 1] === "clock") list.splice(i, 2, "datetime");
                            out[z] = list;
                        }
                        return out;
                    }
                    // status blocks fill the bar's height themselves (no padding around them)
                    readonly property var flush: ["vol", "net", "bt", "panel", "launcher", "lock"]
                    readonly property bool pills: Theme.barStyle === "pills"
                    // room the media title may take: what's left of the left zone (up to the center zone, which
                    // itself is held off the right zone) after the workspace numbers
                    // (from the configured length, not the actual one: the bar grows for its zones, and a long title
                    // mustn't keep stretching it)
                    readonly property int mediaRoom: Math.max(60, Math.min((scope.barWidth - centerRow.width) / 2,
                        scope.barWidth - rightRow.width - content.edge - centerRow.width - centerRow.gap) - centerRow.gap - content.edge - count * 19 - 30)

                    // control panel on a given tab; same tab again closes it
                    function panelTab(tab) {
                        if (Theme.open === "panel" && Theme.output === scope.modelData.name && Theme.panelTab === tab) {
                            Theme.open = "";
                            return;
                        }
                        Theme.panelTab = tab;
                        Theme.output = scope.modelData.name;
                        Theme.open = "panel";
                    }
                    // widgets with nothing to show drop out of their zone (no empty gap)
                    function shown(key) {
                        if (key === "media") return Theme.settings.show_media !== false && root.player !== null && !!root.player.trackTitle;
                        if (key === "battery") return Batteries.devices.length > 0 || Batteries.denied.length > 0;
                        if (key === "privacy") return root.micApps.length + root.camApps.length + root.screenApps.length > 0;
                        if (key === "updates") return root.updates > 0;
                        return true;
                    }
                    function widget(key) {
                        return ({
                            workspaces: cWorkspaces, media: cMedia, date: cDate, clock: cClock, datetime: cDateTime,
                            cpu: cCpu, ram: cRam, temp: cTemp, disk: cDisk, battery: cBattery, uptime: cUptime,
                            tray: cTray, notifs: cNotifs, vol: cVol, net: cNet, bt: cBt,
                            launcher: cLauncher, lock: cLock, panel: cPanel, mood: cMood,
                            privacy: cPrivacy, updates: cUpdates,
                        })[key] ?? null;
                    }

                    // ---- widgets (one Component per bar_layout key)
                    Component {
                        id: cWorkspaces
                        Grid {
                            columns: Theme.vertical ? 1 : Math.max(1, bar.count)
                            columnSpacing: 12
                            rowSpacing: 6
                            horizontalItemAlignment: Grid.AlignHCenter
                            Repeater {
                                model: bar.count
                                GradText {
                                    required property int index
                                    readonly property var ws: bar.mine.find(w => w.index === index + 1)
                                    raw: Theme.haunt === "ws" ? (index + 1 + Theme.hauntStep * 7) % 10 : index + 1
                                    font.family: Theme.font
                                    font.pixelSize: 13
                                    color: ws && ws.active ? Theme.c.bright : (ws && ws.occupied ? Theme.c.fg : Theme.c.dim)

                                    Rectangle {
                                        visible: !!(parent.ws && parent.ws.active)
                                        anchors.top: parent.bottom
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        width: parent.width + 4
                                        height: 2
                                        color: Theme.c.bright
                                    }
                                    MouseArea {
                                        anchors.fill: parent
                                        anchors.margins: -4
                                        onClicked: Quickshell.execDetached(["saltator", "ws", String(index + 1), scope.modelData.name])
                                    }
                                }
                            }
                        }
                    }

                    // now playing: click play/pause, scroll next/previous
                    Component {
                        id: cMedia
                        GradText {
                            width: Math.min(implicitWidth, Theme.vertical ? Theme.barThick - 6 : Math.min(320, bar.mediaRoom))
                            elide: Text.ElideRight
                            // side bar: only the play state (scroll / click still work)
                            raw: Theme.vertical ? (root.player?.isPlaying ? ">" : "||")
                                : (root.player?.isPlaying ? "> " : "|| ") + (root.player?.trackTitle ?? "")
                                + (root.player?.trackArtist ? " - " + root.player.trackArtist : "")
                            font.family: Theme.font
                            font.pixelSize: 13
                            color: root.player?.isPlaying ? Theme.c.fg : Theme.c.dim
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: if (root.player?.canTogglePlaying) root.player.togglePlaying()
                                onWheel: w => {
                                    if (w.angleDelta.y < 0 && root.player?.canGoNext) root.player.next();
                                    else if (w.angleDelta.y > 0 && root.player?.canGoPrevious) root.player.previous();
                                }
                            }
                        }
                    }

                    Component {
                        id: cDate
                        Label {
                            id: dateLbl
                            raw: Theme.fmt(clock.date, Theme.vertical ? "dd.MM" : Theme.settings.date_format || "dd.MM.yyyy")
                            wide: true
                            // pfp + activity grid (ActivityPopup)
                            action: () => {
                                const p = dateLbl.mapToItem(null, dateLbl.width / 2, dateLbl.height / 2);
                                actPopup.openAt(bar, Theme.vertical ? p.y : p.x);
                            }
                        }
                    }
                    // date | clock as one button; in the center zone the popup opens from the bar's middle
                    Component {
                        id: cDateTime
                        Label {
                            id: dtLbl
                            raw: Theme.fmt(clock.date, Theme.settings.date_format || "dd.MM.yyyy")
                                + (Theme.barStyle === "strip" ? "   |   " : "  ")
                                + (Theme.haunt === "clock" ? Theme.hauntText : Theme.fmt(clock.date, Theme.settings.clock_seconds ? "HH:mm:ss" : "HH:mm"))
                            wide: true
                            action: () => {
                                const p = dtLbl.mapToItem(null, dtLbl.width / 2, dtLbl.height / 2);
                                actPopup.openAt(bar, p.x);
                            }
                        }
                    }
                    Component {
                        id: cClock
                        Label {
                            id: clockLbl
                            raw: Theme.haunt === "clock" ? Theme.hauntText
                                : Theme.fmt(clock.date, Theme.settings.clock_seconds && !Theme.vertical ? "HH:mm:ss" : "HH:mm")
                            wide: true
                            // same popup as the date
                            action: () => {
                                const p = clockLbl.mapToItem(null, clockLbl.width / 2, clockLbl.height / 2);
                                actPopup.openAt(bar, Theme.vertical ? p.y : p.x);
                            }
                        }
                    }
                    // a face that feels the machine: sleepy idle, sweating hot, dead at 100%; click it
                    Component {
                        id: cMood
                        Label {
                            id: moodLbl
                            property bool poked: false
                            raw: poked ? "(^o^)/"
                                : SysInfo.cpu >= 97 ? "(x_x)"
                                : SysInfo.temp >= 85 ? "(>_<;)"
                                : SysInfo.cpu >= 70 ? "(O_O;)"
                                : SysInfo.ramTotal && SysInfo.ramUsed / SysInfo.ramTotal > 0.9 ? "(@_@)"
                                : SysInfo.cpu >= 30 ? "(o_o)"
                                : SysInfo.cpu < 4 ? "(-_-)zz" : "(^_^)"
                            action: () => { moodLbl.poked = true; pokeEnd.restart(); Theme.bump("pokes", 1, 15, "poke"); }
                            Timer { id: pokeEnd; interval: 1500; onTriggered: moodLbl.poked = false }
                        }
                    }
                    Component { id: cCpu; Label { raw: "CPU " + SysInfo.cpu + "%"; action: () => Quickshell.execDetached(["foot", "--app-id", "saltator-btop", "btop"]) } }
                    Component { id: cRam; Label { raw: "RAM " + SysInfo.ramUsed.toFixed(1) + "G"; action: () => Quickshell.execDetached(["foot", "--app-id", "saltator-btop", "btop"]) } }
                    Component {
                        id: cTemp
                        Label {
                            raw: "TMP " + SysInfo.temp + "°"
                            color: SysInfo.temp >= 90 ? Theme.c.bright : Theme.c.fg
                            font.bold: SysInfo.temp >= 90
                        }
                    }
                    Component { id: cDisk; Label { raw: "DSK " + SysInfo.disk + "%" } }
                    // the device that matters most (a dying mouse beats the laptop), + how many more; click for all
                    Component {
                        id: cBattery
                        Label {
                            id: batLbl
                            readonly property var d: Batteries.primary
                            readonly property int more: Batteries.devices.length - 1
                            raw: !d ? (Batteries.denied.length ? "BAT ?" : "") : (d.laptop ? "BAT" : d.kind) + " " + d.pct + "%" + (d.charging ? "+" : "")
                                 + (more > 0 ? " ·" + more : "")
                            color: Batteries.low.length ? Theme.c.bright : Theme.c.fg
                            font.bold: Batteries.low.length > 0
                            wide: true
                            action: () => {
                                const p = batLbl.mapToItem(null, batLbl.width / 2, batLbl.height / 2);
                                batPopup.openAt(bar, Theme.vertical ? p.y : p.x);
                            }
                        }
                    }
                    Component { id: cUptime; Label { raw: "UP " + SysInfo.uptime } }
                    // MIC / CAM / SCR while something uses them (bold, bright); click names the apps
                    Component {
                        id: cPrivacy
                        Label {
                            raw: [root.micApps.length ? "MIC" : "", root.camApps.length ? "CAM" : "", root.screenApps.length ? "SCR" : ""]
                                .filter(x => x).join(" ")
                            color: Theme.c.bright
                            font.bold: true
                            action: () => Quickshell.execDetached(["notify-send", "-a", "saltator", "-t", "5000", "in use",
                                [root.micApps.length ? "mic: " + root.micApps.join(", ") : "", root.camApps.length ? "camera: " + root.camApps.join(", ") : "",
                                 root.screenApps.length ? "screen: " + root.screenApps.join(", ") : ""].filter(x => x).join("\n")])
                        }
                    }
                    Component {
                        id: cUpdates
                        Label {
                            raw: "UPD " + root.updates
                            action: () => { if (!updRun.running) updRun.running = true; }
                        }
                    }

                    // tray: icons tinted to the palette; left click activates, right click opens the menu
                    Component {
                        id: cTray
                        Grid {
                            columns: Theme.vertical ? 1 : Math.max(1, trayRep.count)
                            spacing: 4
                            Repeater {
                                id: trayRep
                                model: SystemTray.items
                                Rectangle {
                                    id: trayItem
                                    required property var modelData
                                    width: 22; height: 22
                                    color: trayArea.containsMouse ? Theme.c.bg_alt : "transparent"

                                    TintIcon {
                                        anchors.centerIn: parent
                                        size: 16
                                        source: trayItem.modelData.icon
                                    }
                                    MouseArea {
                                        id: trayArea
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: m => {
                                            const item = trayItem.modelData;
                                            if (m.button === Qt.MiddleButton) {
                                                item.secondaryActivate();
                                            } else if (m.button === Qt.RightButton || item.onlyMenu) {
                                                if (trayMenu.visible && trayMenu.item === item) trayMenu.close();
                                                else trayMenu.open(item, trayItem);
                                            } else {
                                                item.activate();
                                            }
                                        }
                                        onWheel: w => trayItem.modelData.scroll(w.angleDelta.y, false)
                                    }
                                }
                            }
                        }
                    }

                    // notifications: count, bold while unread; click for the center
                    Component {
                        id: cNotifs
                        Label {
                            raw: (Notifs.dnd ? "DND" : "MSG") + (Notifs.list.length ? " " + Notifs.list.length : "")
                            font.bold: Notifs.unread > 0
                            color: Notifs.unread > 0 ? Theme.c.bright : Notifs.list.length ? Theme.c.fg : Theme.c.dim
                            action: () => Theme.toggle("notifs", scope.modelData.name)
                        }
                    }

                    // full-height status block: inverted while the control panel shows its tab
                    component Status: Rectangle {
                        id: status
                        property string text
                        property string tab
                        property bool dimmed: false
                        signal wheel(int delta)
                        readonly property bool active: Theme.open === "panel" && Theme.output === scope.modelData.name
                            && (tab === "" || Theme.panelTab === tab)
                        height: Theme.vertical ? statusText.implicitHeight + 8 : Theme.barThick
                        width: Theme.vertical ? Theme.barThick - (bar.pills ? 4 : 0) : statusText.implicitWidth + 20
                        color: active ? Theme.c.fg : "transparent"
                        GradText {
                            id: statusText
                            anchors.centerIn: parent
                            width: implicitWidth
                            stack: Theme.vertical
                            horizontalAlignment: Text.AlignHCenter
                            raw: status.text
                            font.family: Theme.font
                            font.pixelSize: 13
                            color: status.active ? Theme.c.bg : status.dimmed ? Theme.c.dim : Theme.c.fg
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: status.tab ? bar.panelTab(status.tab) : Theme.toggle("panel", scope.modelData.name)
                            onWheel: w => status.wheel(w.angleDelta.y)
                        }
                    }
                    Component {
                        id: cVol
                        Status {
                            text: Theme.haunt === "vol" ? Theme.hauntText : "VOL " + root.vol
                            tab: "sound"
                            onWheel: d => {
                                if (root.sink?.audio)
                                    root.sink.audio.volume = Math.max(0, Math.min(1.5, root.sink.audio.volume + (d > 0 ? 0.05 : -0.05)));
                            }
                        }
                    }
                    Component { id: cNet; Status { text: Theme.vertical ? "NET" : "NET " + root.net; dimmed: root.net === "offline"; tab: "wifi" } }
                    Component { id: cBt; Status { text: root.btConnected ? "BT " + root.btConnected : "BT"; dimmed: !root.btConnected; tab: "bt" } }
                    Component { id: cPanel; Status { text: "≡"; tab: "" } }
                    Component {
                        id: cLauncher
                        Status {
                            text: "APPS"
                            tab: "-"
                            color: Theme.open === "launcher" && Theme.output === scope.modelData.name ? Theme.c.fg : "transparent"
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    Theme.launcherMode = "";
                                    Theme.toggle("launcher", scope.modelData.name);
                                }
                            }
                        }
                    }
                    Component {
                        id: cLock
                        Status {
                            text: "LOCK"
                            tab: "-"
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: Quickshell.execDetached(["saltator", "lock"])
                            }
                        }
                    }

                    Item {
                        id: content
                        anchors.fill: parent
                        // settings > Fun > upside down
                        rotation: Theme.flipped ? 180 : 0
                        Behavior on rotation { NumberAnimation { duration: 2200; easing.type: Easing.InOutBack } }
                        // side bar length its zones need
                        readonly property int need: leftBox.height + centerBox.height + rightBox.height + 60
                        // top / bottom bar: room for all three zones side by side
                        readonly property int needH: leftRow.width + centerRow.width + rightRow.width + 2 * centerRow.gap + 2 * edge + 8
                        readonly property bool boxes: Theme.barStyle === "islands"
                        // room between a zone and its box edge / the bar's ends (pills sit right at the ends)
                        readonly property int edge: bar.pills ? 0 : Theme.vertical ? 8 : 14
                        // a status block last in a zone goes flush to the end, like the strip always did
                        function endPad(zone) {
                            const z = bar.zones[zone] || [];
                            return z.length && bar.flush.includes(z[z.length - 1]) ? 0 : edge;
                        }

                        // strip: one band under everything
                        Rectangle {
                            anchors.fill: parent
                            visible: Theme.barStyle === "strip"
                            color: Theme.c.bg
                        }

                        // right-click anywhere not covered by a widget: bar menu
                        MouseArea {
                            anchors.fill: parent
                            acceptedButtons: Qt.RightButton
                            onClicked: m => barMenu.visible ? barMenu.visible = false : barMenu.openAt(bar, Theme.vertical ? m.y : m.x)
                        }

                        // ---- zones: left / center / right along the bar (top / middle / bottom on a side bar).
                        // each sits in a box: invisible for strip, a framed island for islands; pills frame every widget
                        Rectangle {
                            id: leftBox
                            width: Theme.vertical ? parent.width : (leftRow.width ? leftRow.x + leftRow.width + content.edge : 0)
                            height: Theme.vertical ? (leftRow.height ? leftRow.y + leftRow.height + content.edge : 0) : parent.height
                            color: content.boxes ? Theme.c.bg : "transparent"
                            border.width: content.boxes ? 1 : 0
                            border.color: Theme.c.dim
                        }
                        Rectangle {
                            id: centerBox
                            x: Theme.vertical ? 0 : centerRow.x - content.edge
                            y: Theme.vertical ? centerRow.y - content.edge : 0
                            width: Theme.vertical ? parent.width : (centerRow.width ? centerRow.width + 2 * content.edge : 0)
                            height: Theme.vertical ? (centerRow.height ? centerRow.height + 2 * content.edge : 0) : parent.height
                            color: content.boxes ? Theme.c.bg : "transparent"
                            border.width: content.boxes ? 1 : 0
                            border.color: Theme.c.dim
                        }
                        Rectangle {
                            id: rightBox
                            x: Theme.vertical ? 0 : rightRow.x - content.edge
                            y: Theme.vertical ? rightRow.y - content.edge : 0
                            width: Theme.vertical ? parent.width : (rightRow.width ? parent.width - x : 0)
                            height: Theme.vertical ? (rightRow.height ? parent.height - y : 0) : parent.height
                            color: content.boxes ? Theme.c.bg : "transparent"
                            border.width: content.boxes ? 1 : 0
                            border.color: Theme.c.dim
                        }

                        // ---- left zone (top on a side bar), after the GAME / REC badges
                        Grid {
                            id: leftRow
                            x: Theme.vertical ? (parent.width - width) / 2 : content.edge
                            y: Theme.vertical ? content.edge : (parent.height - height) / 2
                            columns: Theme.vertical ? 1 : Math.max(1, (bar.zones.left || []).length + 2)
                            columnSpacing: bar.pills ? 6 : 18
                            rowSpacing: bar.pills ? 6 : 12
                            horizontalItemAlignment: Grid.AlignHCenter
                            verticalItemAlignment: Grid.AlignVCenter

                            // gaming mode badge; click to leave
                            GradText {
                                visible: root.gameMode
                                raw: "GAME"
                                font.family: Theme.font
                                font.pixelSize: 13
                                font.bold: true
                                color: Theme.c.bright
                                MouseArea {
                                    anchors.fill: parent
                                    anchors.margins: -4
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: Quickshell.execDetached(["saltator", "game", "off"])
                                }
                            }

                            // screen recording badge; click to stop
                            GradText {
                                visible: !!Theme.states.rec
                                raw: "● REC"
                                font.family: Theme.font
                                font.pixelSize: 13
                                font.bold: true
                                color: Theme.c.bright
                                SequentialAnimation on opacity {
                                    running: !!Theme.states.rec
                                    loops: Animation.Infinite
                                    NumberAnimation { to: 0.35; duration: 700 }
                                    NumberAnimation { to: 1; duration: 700 }
                                }
                                MouseArea {
                                    anchors.fill: parent
                                    anchors.margins: -4
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: Quickshell.execDetached(["saltator", "rec"])
                                }
                            }

                            Repeater {
                                model: bar.zones.left || []
                                delegate: pill
                            }
                        }

                        // ---- center zone: centered, but pushed aside when the left or right zone grows into it
                        Grid {
                            id: centerRow
                            readonly property int gap: 28
                            x: Theme.vertical ? (parent.width - width) / 2
                                : Math.max(leftRow.x + leftRow.width + gap, Math.min((parent.width - width) / 2, rightRow.x - width - gap))
                            y: Theme.vertical
                                ? Math.max(leftRow.y + leftRow.height + gap, Math.min((parent.height - height) / 2, rightRow.y - height - gap))
                                : (parent.height - height) / 2
                            columns: Theme.vertical ? 1 : Math.max(1, (bar.zones.center || []).length)
                            // strip keeps the " | " between them; boxes space out instead
                            columnSpacing: Theme.barStyle === "strip" ? 0 : bar.pills ? 6 : 18
                            rowSpacing: bar.pills ? 6 : 12
                            horizontalItemAlignment: Grid.AlignHCenter
                            verticalItemAlignment: Grid.AlignVCenter

                            Repeater {
                                model: bar.zones.center || []
                                delegate: pill
                            }
                        }

                        // ---- right zone (bottom on a side bar)
                        Grid {
                            id: rightRow
                            x: Theme.vertical ? (parent.width - width) / 2 : parent.width - width - content.endPad("right")
                            y: Theme.vertical ? parent.height - height - content.endPad("right") : (parent.height - height) / 2
                            columns: Theme.vertical ? 1 : Math.max(1, (bar.zones.right || []).length)
                            columnSpacing: bar.pills ? 6 : 14
                            rowSpacing: bar.pills ? 6 : 10
                            horizontalItemAlignment: Grid.AlignHCenter
                            verticalItemAlignment: Grid.AlignVCenter

                            Repeater {
                                model: bar.zones.right || []
                                delegate: pill
                            }
                        }
                    }

                    // one bar widget; for pills it gets its own framed box. in the strip's center zone a " | "
                    // goes before every widget but the first
                    Component {
                        id: pill
                        Rectangle {
                            id: pillBox
                            required property string modelData
                            required property int index
                            readonly property bool fl: bar.flush.includes(modelData)
                            readonly property int padH: bar.pills && !fl ? 10 : 0
                            readonly property bool sep: parent === centerRow && index > 0 && Theme.barStyle === "strip" && !Theme.vertical
                            visible: bar.shown(modelData)
                            width: Theme.vertical ? (bar.pills ? Theme.barThick : ld.width) : (sep ? sepText.width : 0) + ld.width + 2 * padH
                            height: Theme.vertical ? ld.height + (bar.pills ? (fl ? 4 : 10) : 0) : (bar.pills ? Theme.barThick : ld.height)
                            color: bar.pills ? Theme.c.bg : "transparent"
                            border.width: bar.pills ? 1 : 0
                            border.color: Theme.c.dim
                            GradText {
                                id: sepText
                                visible: pillBox.sep
                                anchors.verticalCenter: parent.verticalCenter
                                raw: "   |   "
                                font.family: Theme.font
                                font.pixelSize: 13
                                color: Theme.c.fg
                            }
                            Loader {
                                id: ld
                                anchors.verticalCenter: parent.verticalCenter
                                x: Theme.vertical ? (parent.width - width) / 2 : (pillBox.sep ? sepText.width : 0) + pillBox.padH
                                sourceComponent: bar.widget(pillBox.modelData)
                            }
                        }
                    }
                }
            }
        }
    }
}
