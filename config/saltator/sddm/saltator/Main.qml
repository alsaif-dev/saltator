// saltator login screen (sddm, Qt6), drawn like the saltator lock (~/.config/saltator/lock/LockView.qml):
// blurred wallpaper, big clock, blocky password field, pixel-icon buttons, footer line.
// colors/wallpaper come from theme.conf + bg.png, rewritten by `saltator sddm` on every `saltator theme`
import QtQuick

Rectangle {
    id: root

    readonly property var c: ({
        bg: config.bg || "#151218", bg_alt: config.bg_alt || "#2c292f", outer: config.outer || "#0f0d12",
        mid: config.mid || "#cec2db", dim: config.dim || "#958e99", fg: config.fg || "#d4bbfc",
        bright: config.bright || "#ecdcff", text: config.text || "#e7e0e8"
    })
    readonly property string font: config.font || "Noto Sans Mono"
    readonly property bool seconds: config.clock_seconds === "true"

    property string pw: ""
    property string status: ""    // "" | "checking" | "wrong"
    property int fails: 0
    property string confirm: ""   // power actions need a second click
    property int userIdx: userModel.lastIndex >= 0 ? userModel.lastIndex : 0
    property int sessionIdx: sessionModel.lastIndex >= 0 ? sessionModel.lastIndex : 0
    property string userName: ""
    property string userLabel: ""
    property string sessionLabel: ""
    property date now: new Date()

    width: 1920; height: 1080
    color: c.outer

    Timer { interval: 1000; running: true; repeat: true; onTriggered: root.now = new Date() }

    Connections {
        target: sddm
        function onLoginFailed() {
            root.status = "wrong";
            root.fails++;
            root.pw = "";
            shake.start();
        }
        function onLoginSucceeded() { root.status = ""; }
    }

    function login() {
        if (!pw || status === "checking") return;
        status = "checking";
        sddm.login(userName, pw, sessionIdx);
    }

    function power(action) {
        if (confirm !== action) { confirm = action; return; }
        confirm = "";
        if (action === "off") sddm.powerOff(); else if (action === "reboot") sddm.reboot(); else sddm.suspend();
    }

    // pixel-art glyphs ('#' = filled cell), same ones as the lock's media buttons
    readonly property var glyphs: ({
        prev:   ["...#", "..##", ".###", "####", ".###", "..##", "...#"],
        next:   ["#...", "##..", "###.", "####", "###.", "##..", "#..."],
        sleep:  ["..###..", ".##....", "##.....", "##.....", "##.....", ".##...#", "..####."],
        reboot: ["..###.#", ".#...##", "#...###", "#......", "#.....#", ".#...#.", "..###.."],
        off:    ["...#...", ".#.#.#.", "#..#..#", "#..#..#", "#.....#", ".#...#.", "..###.."]
    })
    component Pix: Column {
        id: pix
        property var rows: []
        property int cell: 2
        property color color
        Repeater {
            model: pix.rows
            Row {
                required property string modelData
                Repeater {
                    model: modelData.split("")
                    Rectangle {
                        required property string modelData
                        width: pix.cell; height: pix.cell
                        color: modelData === "#" ? pix.color : "transparent"
                    }
                }
            }
        }
    }

    // bordered button, inverts on hover / when on; shows a glyph or a short label
    component Btn: Rectangle {
        id: btn
        property string icon
        property string label
        property bool on: false
        signal clicked()
        readonly property bool lit: on || ma.containsMouse
        width: label ? t.implicitWidth + 20 : 34
        height: 28
        color: lit ? root.c.fg : root.c.bg
        border.width: 1
        border.color: root.c.fg
        Pix {
            visible: !btn.label
            anchors.centerIn: parent
            rows: root.glyphs[btn.icon] ?? []
            color: btn.lit ? root.c.bg : root.c.fg
        }
        Text {
            id: t
            visible: !!btn.label
            anchors.centerIn: parent
            text: btn.label
            font.family: root.font; font.pixelSize: 12; font.letterSpacing: 2
            color: btn.lit ? root.c.bg : root.c.fg
        }
        MouseArea { id: ma; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: btn.clicked() }
    }

    // "[<] value [>]" cycler for users and sessions
    component Cycler: Row {
        id: cyc
        property int count: 0
        property string value
        signal step(int d)
        spacing: 6
        Btn { visible: cyc.count > 1; icon: "prev"; onClicked: cyc.step(-1) }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            leftPadding: 6; rightPadding: 6
            width: Math.min(implicitWidth, 260)
            elide: Text.ElideRight
            text: cyc.value
            font.family: root.font; font.pixelSize: 13
            color: root.c.fg
        }
        Btn { visible: cyc.count > 1; icon: "next"; onClicked: cyc.step(1) }
    }

    // models only hand out their roles to delegates: mirror the selected entries into root
    Repeater {
        model: userModel
        Item {
            required property int index
            required property string name
            required property string realName
            readonly property bool sel: index === root.userIdx
            onSelChanged: if (sel) { root.userName = name; root.userLabel = (realName || name).toLowerCase(); }
            Component.onCompleted: if (sel) { root.userName = name; root.userLabel = (realName || name).toLowerCase(); }
        }
    }
    Repeater {
        model: sessionModel
        Item {
            required property int index
            required property string name
            readonly property bool sel: index === root.sessionIdx
            onSelChanged: if (sel) root.sessionLabel = name.toLowerCase()
            Component.onCompleted: if (sel) root.sessionLabel = name.toLowerCase()
        }
    }

    // ---- background: bg.png comes pre-blurred + darkened from `saltator sddm` (lock blur strength)
    Image {
        anchors.fill: parent
        source: "bg.png"
        fillMode: Image.PreserveAspectCrop
        cache: false
    }

    // ---- keyboard: type anywhere, like the lock
    focus: true
    Keys.onPressed: e => {
        if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) root.login();
        else if (e.key === Qt.Key_Escape) { root.pw = ""; root.confirm = ""; }
        else if (e.key === Qt.Key_Backspace) root.pw = (e.modifiers & Qt.ControlModifier) ? "" : root.pw.slice(0, -1);
        else if (e.key === Qt.Key_Tab || e.key === Qt.Key_Backtab) {
            if (userModel.count > 1) root.userIdx = (root.userIdx + (e.key === Qt.Key_Backtab ? -1 : 1) + userModel.count) % userModel.count;
        }
        else if (e.text && e.text.charCodeAt(0) >= 32 && !(e.modifiers & Qt.ControlModifier)) {
            root.pw += e.text;
            if (root.status === "wrong") root.status = "";
        }
        e.accepted = true;
    }
    MouseArea {
        anchors.fill: parent
        onClicked: { root.confirm = ""; root.forceActiveFocus(); }
    }

    Column {
        anchors.centerIn: parent
        anchors.verticalCenterOffset: -40
        spacing: 18

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: Qt.formatDateTime(root.now, root.seconds ? "HH:mm:ss" : "HH:mm")
            font.family: root.font; font.pixelSize: 120; font.bold: true
            color: root.c.bright
        }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: Qt.formatDateTime(root.now, "dddd, d MMMM").toUpperCase()
            font.family: root.font; font.pixelSize: 15; font.letterSpacing: 4
            color: root.c.fg
        }

        Item { width: 1; height: 26 }

        // password: one block per character, inverted + shaking on a wrong one
        Rectangle {
            id: box
            anchors.horizontalCenter: parent.horizontalCenter
            width: 380
            height: 52
            color: root.c.outer
            Rectangle {
                anchors.fill: parent
                anchors.margins: 2
                color: root.status === "wrong" ? root.c.fg : root.c.bg
                border.width: 2
                border.color: root.c.fg

                Row {
                    anchors.centerIn: parent
                    spacing: 5
                    Repeater {
                        model: Math.min(root.pw.length, 22)
                        Rectangle { width: 10; height: 14; color: root.c.bright }
                    }
                }
                Text {
                    visible: !root.pw
                    anchors.centerIn: parent
                    text: root.status === "wrong" ? "wrong password" + (root.fails > 1 ? "  ·  " + root.fails + " tries" : "")
                        : root.status === "checking" ? "logging in..."
                        : keyboard.capsLock ? "caps lock is on"
                        : "type your password"
                    font.family: root.font; font.pixelSize: 14
                    color: root.status === "wrong" ? root.c.bg : root.c.dim
                }
            }
            SequentialAnimation {
                id: shake
                NumberAnimation { target: box; property: "anchors.horizontalCenterOffset"; to: -12; duration: 50 }
                NumberAnimation { target: box; property: "anchors.horizontalCenterOffset"; to: 12; duration: 70 }
                NumberAnimation { target: box; property: "anchors.horizontalCenterOffset"; to: -6; duration: 60 }
                NumberAnimation { target: box; property: "anchors.horizontalCenterOffset"; to: 0; duration: 50 }
            }
        }

        // who logs in (sits where the lock shows now playing)
        Cycler {
            anchors.horizontalCenter: parent.horizontalCenter
            count: userModel.count
            value: root.userLabel
            onStep: d => root.userIdx = (root.userIdx + d + userModel.count) % userModel.count
        }
    }

    // ---- bottom: session left, footer line center, power right
    Cycler {
        anchors.left: parent.left; anchors.leftMargin: 24
        anchors.bottom: parent.bottom; anchors.bottomMargin: 20
        count: sessionModel.count
        value: root.sessionLabel
        onStep: d => root.sessionIdx = (root.sessionIdx + d + sessionModel.count) % sessionModel.count
    }

    Text {
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 28
        anchors.horizontalCenter: parent.horizontalCenter
        text: "login  ·  " + (sddm.hostName || "saltator")
        font.family: root.font; font.pixelSize: 11; font.letterSpacing: 3
        color: root.c.dim
    }

    Row {
        anchors.right: parent.right; anchors.rightMargin: 24
        anchors.bottom: parent.bottom; anchors.bottomMargin: 20
        spacing: 6
        Text {
            visible: !!root.confirm
            anchors.verticalCenter: parent.verticalCenter
            rightPadding: 6
            text: "click again to " + (root.confirm === "off" ? "power off" : root.confirm)
            font.family: root.font; font.pixelSize: 11; font.letterSpacing: 2
            color: root.c.fg
        }
        Btn { visible: sddm.canSuspend; icon: "sleep"; on: root.confirm === "sleep"; onClicked: root.power("sleep") }
        Btn { visible: sddm.canReboot; icon: "reboot"; on: root.confirm === "reboot"; onClicked: root.power("reboot") }
        Btn { visible: sddm.canPowerOff; icon: "off"; on: root.confirm === "off"; onClicked: root.power("off") }
    }

    Component.onCompleted: forceActiveFocus()
}
