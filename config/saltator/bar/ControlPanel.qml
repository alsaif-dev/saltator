// blocky control panel above the bar: power row, then one tab at a time —
// SOUND (media, volume / mic / output) · SCREEN (brightness, night, awake) · WIFI · BT · TOOLS (capture, notifications)
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Services.Mpris
import Quickshell.Services.Pipewire
import Quickshell.Networking
import Quickshell.Bluetooth

PanelWindow {
    id: panel

    required property var modelData
    required property int barWidth
    screen: modelData
    visible: Theme.open === "panel" && Theme.output === modelData.name

    // next to the bar's right end; with a side bar, at the bottom beside it
    anchors.bottom: !Theme.top
    anchors.top: Theme.top
    anchors.right: Theme.barPos !== "left"
    anchors.left: Theme.barPos === "left"
    margins.bottom: 8
    margins.top: 8
    margins.left: 8
    margins.right: Theme.vertical ? 8 : Math.max(8, Math.round((modelData.width - barWidth) / 2))
    implicitWidth: 400
    implicitHeight: frame.implicitHeight
    color: "transparent"
    exclusiveZone: 0
    WlrLayershell.namespace: "saltator-panel"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand

    readonly property var sink: Pipewire.defaultAudioSink
    readonly property var source: Pipewire.defaultAudioSource
    readonly property var sinks: Pipewire.nodes.values.filter(n => n.isSink && !n.isStream && n.audio)
    PwObjectTracker { objects: [panel.sink, panel.source] }

    readonly property var wifi: Networking.devices.values.find(d => d.type === DeviceType.Wifi) ?? null
    readonly property var networks: wifi
        ? wifi.networks.values.filter(n => n.name).sort((a, b) => (b.connected - a.connected) || (b.signalStrength - a.signalStrength)).slice(0, 8)
        : []
    property string askPsk: ""
    property bool sinkList: false  // output device list expanded   // ssid currently asking for a password

    readonly property var adapter: Bluetooth.defaultAdapter
    readonly property var btDevices: Bluetooth.devices.values
        .filter(d => d.paired || d.connected || (adapter && adapter.discovering && d.deviceName))
        .sort((a, b) => (b.connected - a.connected) || (b.paired - a.paired))
        .slice(0, 8)

    // monitor brightness over DDC/CI (`saltator bright`): output name -> 0..100, re-read on every open
    property var bright: ({})
    property var brightPending: ({})
    property bool brightLink: true
    readonly property var brightOutputs: Object.keys(bright).sort((a, b) => a === modelData.name ? -1 : b === modelData.name ? 1 : a.localeCompare(b))
    Process {
        id: brightGet
        command: ["saltator", "bright", "get"]
        stdout: StdioCollector {
            onStreamFinished: {
                const m = {};
                for (const l of text.trim().split("\n")) {
                    const [o, v] = l.split(" ");
                    if (o) m[o] = Number(v);
                }
                panel.bright = m;
            }
        }
    }
    function setBright(out, v) {
        v = Math.round(v * 100);
        const m = Object.assign({}, bright), p = Object.assign({}, brightPending);
        for (const o of brightLink ? Object.keys(m) : [out]) { m[o] = v; p[o] = v; }
        bright = m; brightPending = p;
        brightTimer.restart();
    }
    // DDC writes take ~60ms, so coalesce drags/scrolls
    Timer {
        id: brightTimer
        interval: 80
        onTriggered: {
            for (const o in panel.brightPending) Quickshell.execDetached(["saltator", "bright", String(panel.brightPending[o]), o]);
            panel.brightPending = {};
        }
    }

    // the player to show: whatever is playing, else the first one
    readonly property var player: Mpris.players.values.find(p => p.isPlaying) ?? Mpris.players.values[0] ?? null

    function tool(cmd) {
        Theme.open = "";
        Quickshell.execDetached(["sh", "-c", "sleep 0.25; exec \"$@\"", "sh", ...cmd]);
    }

    // power actions need a second click ("sure?")
    property string confirm: ""
    function power(action, cmd) {
        if (confirm !== action) { confirm = action; return; }
        confirm = "";
        Theme.open = "";
        Quickshell.execDetached(cmd);
    }

    // one category at a time (Theme.panelTab, kept between opens; `saltator panel <tab>`)
    readonly property var tabs: ["sound", "screen", "wifi", "bt", "tools"]
    readonly property string tab: tabs.includes(Theme.panelTab) ? Theme.panelTab : "sound"
    function stepTab(d) { Theme.panelTab = tabs[(tabs.indexOf(tab) + d + tabs.length) % tabs.length]; }
    onTabChanged: {
        if (wifi) wifi.scannerEnabled = visible && tab === "wifi";
        if (tab !== "bt" && adapter && adapter.discovering) adapter.discovering = false;
        askPsk = "";
    }

    // scan only while the wifi tab is open
    onVisibleChanged: {
        if (wifi) wifi.scannerEnabled = visible && tab === "wifi";
        confirm = "";
        if (visible) brightGet.running = true;
        sinkList = false;
        if (!visible) {
            askPsk = "";
            if (adapter && adapter.discovering) adapter.discovering = false;
        }
    }

    // "Alder Lake PCH-P High Definition Audio Controller HDMI / DisplayPort 3 Output" -> "HDMI / DisplayPort 3 Output"
    function sinkLabel(n) {
        const d = n.description || n.nickname || n.name;
        return d.replace(/^.*High Definition Audio( Controller)?\s+/, "") || d;
    }

    function bars(s) {
        const v = s > 1 ? s / 100 : s;
        return ["▂   ", "▂▄  ", "▂▄▆ ", "▂▄▆█"][Math.min(3, Math.floor(v * 4))];
    }

    component Heading: GradText {
        font.family: Theme.font
        font.pixelSize: 13
        font.letterSpacing: 2
        color: Theme.c.mid
    }

    // dark outer ring + light inner border, same as windows
    Rectangle {
        id: frame
        anchors.fill: parent
        implicitHeight: body.implicitHeight + 32
        color: Theme.c.outer
        focus: true
        Keys.onEscapePressed: Theme.open = ""
        Keys.onLeftPressed: panel.stepTab(-1)
        Keys.onRightPressed: panel.stepTab(1)
        Keys.onTabPressed: panel.stepTab(1)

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
                spacing: 8

                // ---- header: power + settings
                Item {
                    width: parent.width; height: 22
                    Row {
                        spacing: 4
                        Block { text: panel.confirm === "lock" ? "sure?" : "LOCK"; on: panel.confirm === "lock"; onClicked: panel.power("lock", ["saltator", "lock"]) }
                        Block { text: panel.confirm === "out" ? "sure?" : "LOGOUT"; on: panel.confirm === "out"; onClicked: panel.power("out", ["saltator", "quit"]) }
                        Block { text: panel.confirm === "reboot" ? "sure?" : "REBOOT"; on: panel.confirm === "reboot"; onClicked: panel.power("reboot", ["systemctl", "reboot"]) }
                        Block { text: panel.confirm === "off" ? "sure?" : "OFF"; on: panel.confirm === "off"; onClicked: panel.power("off", ["systemctl", "poweroff"]) }
                    }
                    Row {
                        anchors.right: parent.right
                        spacing: 4
                        Block { text: "SET"; onClicked: Theme.toggle("settings", panel.modelData.name) }
                        Block { text: "x"; pad: 5; onClicked: Theme.open = "" }
                    }
                }

                // ---- category tabs (click, scroll, or left/right/tab keys)
                Row {
                    width: parent.width; spacing: 4
                    Repeater {
                        model: panel.tabs
                        Block {
                            required property string modelData
                            width: (body.width - 16) / 5
                            text: modelData.toUpperCase()
                            on: panel.tab === modelData
                            dimmed: panel.tab !== modelData
                            onClicked: Theme.panelTab = modelData
                            onWheel: d => panel.stepTab(d > 0 ? -1 : 1)
                        }
                    }
                }
                Rectangle { width: parent.width; height: 1; color: Theme.c.mid }

                Column {
                    visible: panel.tab === "sound"
                    width: parent.width
                    spacing: 8

                    // ---- media
                    Column {
                        visible: panel.player !== null
                        width: parent.width
                        spacing: 6
                        Heading { raw: "NOW PLAYING" + (panel.player?.identity ? "  ·  " + panel.player.identity.toUpperCase() : "") }
                        GradText {
                            width: parent.width
                            elide: Text.ElideRight
                            raw: (panel.player?.trackTitle || "nothing") + (panel.player?.trackArtist ? "  —  " + panel.player.trackArtist : "")
                            font.family: Theme.font; font.pixelSize: 13; color: Theme.c.fg
                        }
                        Row {
                            spacing: 4
                            Block { text: "|<"; dimmed: !panel.player?.canGoPrevious; onClicked: if (panel.player?.canGoPrevious) panel.player.previous() }
                            Block { width: 70; text: panel.player?.isPlaying ? "PAUSE" : "PLAY"; on: panel.player?.isPlaying ?? false; onClicked: if (panel.player?.canTogglePlaying) panel.player.togglePlaying() }
                            Block { text: ">|"; dimmed: !panel.player?.canGoNext; onClicked: if (panel.player?.canGoNext) panel.player.next() }
                            Block { text: "lyrics"; onClicked: { Theme.open = ""; Quickshell.execDetached(["saltator", "lyrics"]); } }
                        }
                    }

                    // ---- audio
                    Heading { raw: "VOLUME" }
                    Row {
                        width: parent.width; spacing: 10
                        Block {
                            width: 52
                            text: "OUT"
                            on: !(panel.sink?.audio?.muted ?? true)
                            onClicked: if (panel.sink) panel.sink.audio.muted = !panel.sink.audio.muted
                        }
                        Meter {
                            width: parent.width - 52 - 48 - 20
                            anchors.verticalCenter: parent.verticalCenter
                            value: Math.min(1, panel.sink?.audio?.volume ?? 0)
                            muted: panel.sink?.audio?.muted ?? false
                            onMoved: v => { if (panel.sink) { panel.sink.audio.muted = false; panel.sink.audio.volume = v; } }
                        }
                        GradText {
                            width: 48
                            anchors.verticalCenter: parent.verticalCenter
                            horizontalAlignment: Text.AlignRight
                            raw: Math.round((panel.sink?.audio?.volume ?? 0) * 100) + "%"
                            font.family: Theme.font; font.pixelSize: 13; color: Theme.c.fg
                        }
                    }
                    Row {
                        width: parent.width; spacing: 10
                        Block {
                            width: 52
                            text: "MIC"
                            on: !(panel.source?.audio?.muted ?? true)
                            onClicked: if (panel.source) panel.source.audio.muted = !panel.source.audio.muted
                        }
                        Meter {
                            width: parent.width - 52 - 48 - 20
                            anchors.verticalCenter: parent.verticalCenter
                            value: Math.min(1, panel.source?.audio?.volume ?? 0)
                            muted: panel.source?.audio?.muted ?? false
                            onMoved: v => { if (panel.source) { panel.source.audio.muted = false; panel.source.audio.volume = v; } }
                        }
                        GradText {
                            width: 48
                            anchors.verticalCenter: parent.verticalCenter
                            horizontalAlignment: Text.AlignRight
                            raw: Math.round((panel.source?.audio?.volume ?? 0) * 100) + "%"
                            font.family: Theme.font; font.pixelSize: 13; color: Theme.c.fg
                        }
                    }
                    // current output; click to pick another
                    Block {
                        width: body.width
                        text: (panel.sinkList ? "v " : "> ") + (panel.sink ? panel.sinkLabel(panel.sink) : "no output")
                        on: panel.sinkList
                        onClicked: panel.sinkList = !panel.sinkList
                    }
                    Repeater {
                        model: panel.sinkList ? panel.sinks.filter(n => n !== panel.sink) : []
                        Block {
                            required property var modelData
                            width: body.width
                            text: "  " + panel.sinkLabel(modelData)
                            dimmed: true
                            onClicked: { Pipewire.preferredDefaultAudioSink = modelData; panel.sinkList = false; }
                        }
                    }
                }

                Column {
                    visible: panel.tab === "screen"
                    width: parent.width
                    spacing: 8

                    // ---- brightness
                    Item {
                        width: parent.width; height: 18
                        visible: panel.brightOutputs.length > 0
                        Heading { raw: "BRIGHTNESS" }
                        Block {
                            anchors.right: parent.right
                            text: "LINK"
                            on: panel.brightLink
                            visible: panel.brightOutputs.length > 1
                            onClicked: panel.brightLink = !panel.brightLink
                        }
                    }
                    Repeater {
                        model: panel.brightOutputs
                        Row {
                            required property string modelData
                            width: body.width; spacing: 10
                            Block {
                                width: 52
                                text: modelData.split("-")[0]
                                on: modelData === panel.modelData.name
                                onClicked: panel.setBright(modelData, (panel.bright[modelData] ?? 0) > 50 ? 0.3 : 1)
                            }
                            Meter {
                                width: parent.width - 52 - 48 - 20
                                anchors.verticalCenter: parent.verticalCenter
                                value: (panel.bright[modelData] ?? 0) / 100
                                onMoved: v => panel.setBright(modelData, v)
                            }
                            GradText {
                                width: 48
                                anchors.verticalCenter: parent.verticalCenter
                                horizontalAlignment: Text.AlignRight
                                raw: (panel.bright[modelData] ?? 0) + "%"
                                font.family: Theme.font; font.pixelSize: 13; color: Theme.c.fg
                            }
                        }
                    }

                    // ---- night light / keep awake
                    Heading { raw: "DISPLAY" }
                    Row {
                        width: parent.width; spacing: 4
                        Block { width: (parent.width - 4) / 2; text: Theme.states.night ? "NIGHT ON" : "NIGHT"; on: !!Theme.states.night; onClicked: Quickshell.execDetached(["saltator", "night"]) }
                        Block { width: (parent.width - 4) / 2; text: Theme.states.awake ? "AWAKE ON" : "AWAKE"; on: !!Theme.states.awake; onClicked: Quickshell.execDetached(["saltator", "awake"]) }
                    }
                }

                Column {
                    visible: panel.tab === "wifi"
                    width: parent.width
                    spacing: 8

                    // ---- wifi
                    Item {
                        width: parent.width; height: 18
                        Heading { raw: "WIFI" }
                        Block {
                            anchors.right: parent.right
                            text: Networking.wifiEnabled ? "ON" : "OFF"
                            on: Networking.wifiEnabled
                            onClicked: Networking.wifiEnabled = !Networking.wifiEnabled
                        }
                    }
                    Repeater {
                        model: Networking.wifiEnabled ? panel.networks : []
                        Column {
                            id: netRow
                            required property var modelData
                            width: body.width
                            spacing: 4
                            Block {
                                width: parent.width
                                on: netRow.modelData.connected
                                text: panel.bars(netRow.modelData.signalStrength) + " " + netRow.modelData.name
                                    + (netRow.modelData.stateChanging ? "  ..." : "")
                                    + (netRow.modelData.security !== WifiSecurityType.Open && !netRow.modelData.known ? "  [key]" : "")
                                onClicked: {
                                    const n = netRow.modelData;
                                    if (n.connected) n.disconnect();
                                    else if (n.known || n.security === WifiSecurityType.Open) n.connect();
                                    else panel.askPsk = panel.askPsk === n.name ? "" : n.name;
                                }
                            }
                            Rectangle {
                                visible: panel.askPsk === netRow.modelData.name
                                width: parent.width; height: 26
                                color: Theme.c.bg_alt
                                border.width: 1; border.color: Theme.c.fg
                                TextInput {
                                    id: psk
                                    anchors.fill: parent
                                    anchors.leftMargin: 8
                                    verticalAlignment: TextInput.AlignVCenter
                                    echoMode: TextInput.Password
                                    font.family: Theme.font; font.pixelSize: 13
                                    color: Theme.c.fg
                                    selectionColor: Theme.c.fg; selectedTextColor: Theme.c.bg
                                    onVisibleChanged: if (visible) { text = ""; forceActiveFocus(); }
                                    Keys.onEscapePressed: panel.askPsk = ""
                                    onAccepted: { netRow.modelData.connectWithPsk(text); panel.askPsk = ""; }
                                    GradText {
                                        visible: !psk.text
                                        anchors.verticalCenter: parent.verticalCenter
                                        raw: "password, enter to connect"
                                        font: psk.font; color: Theme.c.dim
                                    }
                                }
                            }
                        }
                    }
                }

                Column {
                    visible: panel.tab === "bt"
                    width: parent.width
                    spacing: 8

                    // ---- bluetooth
                    Item {
                        width: parent.width; height: 18
                        Heading { raw: "BLUETOOTH" }
                        Row {
                            anchors.right: parent.right
                            spacing: 6
                            Block {
                                visible: panel.adapter?.enabled ?? false
                                text: panel.adapter?.discovering ? "SCANNING" : "SCAN"
                                on: panel.adapter?.discovering ?? false
                                onClicked: panel.adapter.discovering = !panel.adapter.discovering
                            }
                            Block {
                                text: panel.adapter ? (panel.adapter.enabled ? "ON" : "OFF") : "N/A"
                                on: panel.adapter?.enabled ?? false
                                onClicked: if (panel.adapter) panel.adapter.enabled = !panel.adapter.enabled
                            }
                        }
                    }
                    Repeater {
                        model: panel.adapter?.enabled ? panel.btDevices : []
                        Block {
                            required property var modelData
                            width: body.width
                            on: modelData.connected
                            dimmed: !modelData.paired
                            text: modelData.name
                                + (modelData.batteryAvailable ? "  " + Math.round(modelData.battery * 100) + "%" : "")
                                + (modelData.pairing || modelData.state === BluetoothDeviceState.Connecting ? "  ..." : "")
                                + (!modelData.paired ? "  [pair]" : "")
                            onClicked: {
                                if (modelData.connected) modelData.disconnect();
                                else if (modelData.paired) modelData.connect();
                                else { modelData.trusted = true; modelData.pair(); }
                            }
                        }
                    }
                    GradText {
                        visible: (panel.adapter?.enabled ?? false) && panel.btDevices.length === 0
                        raw: "  no devices, hit SCAN"
                        font.family: Theme.font; font.pixelSize: 13; color: Theme.c.dim
                    }
                }

                Column {
                    visible: panel.tab === "tools"
                    width: parent.width
                    spacing: 8

                    // ---- screen tools (close the panel first so it isn't captured)
                    Heading { raw: "CAPTURE" }
                    Row {
                        width: parent.width; spacing: 4
                        Block { width: (parent.width - 12) / 4; text: "SHOT"; onClicked: panel.tool(["saltator", "shot", "area"]) }
                        Block { width: (parent.width - 12) / 4; text: "FULL"; onClicked: panel.tool(["saltator", "shot", "full"]) }
                        Block { width: (parent.width - 12) / 4; text: "EDIT"; onClicked: panel.tool(["saltator", "shot", "edit"]) }
                        Block { width: (parent.width - 12) / 4; text: Theme.states.rec ? "STOP" : "REC"; on: !!Theme.states.rec; onClicked: panel.tool(["saltator", "rec"]) }
                    }
                    Row {
                        width: parent.width; spacing: 4
                        Block { width: (parent.width - 12) / 4; text: "PICK"; onClicked: panel.tool(["saltator", "pick"]) }
                        Block { width: (parent.width - 12) / 4; text: "OCR"; onClicked: panel.tool(["saltator", "ocr"]) }
                        Block { width: (parent.width - 12) / 4; text: "CLIP"; onClicked: panel.tool(["saltator", "clip"]) }
                        Block { width: (parent.width - 12) / 4; text: "WALL"; onClicked: Theme.toggle("wall", panel.modelData.name) }
                    }

                    // ---- notifications (Notifs.qml)
                    Item {
                        width: parent.width; height: 22
                        Heading { anchors.verticalCenter: parent.verticalCenter; raw: "NOTIFICATIONS" + (Notifs.list.length ? "  (" + Notifs.list.length + ")" : "") }
                        Row {
                            anchors.right: parent.right
                            spacing: 4
                            Block {
                                text: Notifs.dnd ? "DND ON" : "DND"
                                on: Notifs.dnd
                                onClicked: Notifs.toggleDnd()
                            }
                            Block { text: "OPEN"; onClicked: Theme.toggle("notifs", panel.modelData.name) }
                            Block {
                                text: "CLEAR"
                                dimmed: !Notifs.list.length
                                onClicked: Notifs.clear()
                            }
                        }
                    }
                }
            }
        }
    }
}
