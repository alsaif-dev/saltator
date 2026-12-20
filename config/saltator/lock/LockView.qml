// one screen of the lock. step 1: wallpaper + your widgets (lock.json); any key / click -> step 2: less or more
// blurred wallpaper (each step has its own blur + dim), the time and the password field. Editor: LockEdit.qml
import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Services.Mpris

Item {
    id: view

    required property var shell
    readonly property var c: shell.c
    readonly property var cfg: shell.cfg
    readonly property bool editing: shell.editing
    readonly property int step: shell.step
    readonly property string font: "CozetteVector"
    readonly property bool seconds: !!shell.settings.clock_seconds
    // settings.lang: auto ($LANG) | en | ru, same as the bar
    readonly property bool ru: shell.settings.lang === "ru" || (shell.settings.lang !== "en" && /^ru/.test(Quickshell.env("LANG") || ""))
    readonly property var loc: Qt.locale(ru ? "ru_RU" : "en_US")
    readonly property var player: Mpris.players.values.find(p => p.isPlaying) ?? Mpris.players.values[0] ?? null
    readonly property var now: clock.date
    readonly property string time: now.toLocaleString(loc, seconds ? "HH:mm:ss" : "HH:mm")
    property string selected: ""     // editor

    SystemClock { id: clock; precision: view.seconds ? SystemClock.Seconds : SystemClock.Minutes }

    // ---- background: one blurred copy per step, crossfaded
    component Blurred: Item {
        id: bl
        property real strength: 0       // 0..1
        property real dim: 0            // 0..1
        anchors.fill: parent
        Image {
            id: wall
            anchors.fill: parent
            visible: false
            source: view.shell.settings.lock_blur === false ? "" : "file://" + view.shell.home + "/.local/state/saltator/wall.png"
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            cache: false
            // MultiEffect's blur radius tops out at 64px: decode the wall smaller the stronger the blur, so that
            // radius covers more of the picture (scaling back up smooths it further). 65% -> ~480px wide
            sourceSize.width: Math.round(1920 * Math.pow(0.12, bl.strength))
        }
        MultiEffect {
            anchors.fill: parent
            visible: wall.status === Image.Ready
            source: wall
            blurEnabled: bl.strength > 0
            blur: Math.min(1, bl.strength * 2.5)
            blurMax: 64
            blurMultiplier: 1.5
            brightness: -bl.dim
            saturation: -0.2
        }
    }
    Blurred {
        strength: (view.cfg.blur1 ?? 0) / 100
        dim: (view.cfg.dim1 ?? 0) / 100
    }
    Blurred {
        strength: (view.cfg.blur2 ?? 0) / 100
        dim: (view.cfg.dim2 ?? 0) / 100
        opacity: view.step === 2 ? 1 : 0
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
    }

    // ---- keyboard: type anywhere
    focus: true
    Component.onCompleted: forceActiveFocus()
    Keys.onPressed: e => {
        const s = view.shell;
        e.accepted = true;
        if (s.editing) {
            if (e.key === Qt.Key_Escape) { if (view.selected) view.selected = ""; else Qt.callLater(Qt.quit); }
            else if ((e.key === Qt.Key_Delete || e.key === Qt.Key_Backspace) && view.selected) editor.remove(view.selected);
            else if (e.key === Qt.Key_G) s.patch({ grid: !(s.cfg.grid ?? true) });
            return;
        }
        if (e.key === Qt.Key_Shift || e.key === Qt.Key_Control || e.key === Qt.Key_Alt || e.key === Qt.Key_Meta || e.key === Qt.Key_Super_L) return;
        const typed = e.text && e.text.charCodeAt(0) > 32 && !(e.modifiers & Qt.ControlModifier);
        if (s.step === 1) {
            // the first key opens the password step; a typed letter already counts
            s.wake();
            if (typed && !s.preview) s.pw += e.text;
            return;
        }
        s.back.restart();
        if (s.preview) { Qt.callLater(Qt.quit); return; }
        if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) s.submit();
        else if (e.key === Qt.Key_Escape) { if (s.pw) s.pw = ""; else s.rest(); }
        else if (e.key === Qt.Key_Backspace) s.pw = (e.modifiers & Qt.ControlModifier) ? "" : s.pw.slice(0, -1);
        else if (e.text && e.text.charCodeAt(0) >= 32 && !(e.modifiers & Qt.ControlModifier)) {
            s.pw += e.text;
            if (s.status === "wrong") s.status = "";
        }
    }
    MouseArea {
        anchors.fill: parent
        onClicked: {
            view.forceActiveFocus();
            if (view.editing) view.selected = "";
            else if (view.step === 1) view.shell.wake();
            else if (view.shell.preview) Qt.callLater(Qt.quit);
        }
    }

    // editor grid: a dot every 20px
    Canvas {
        anchors.fill: parent
        visible: view.editing && view.step === 1 && (view.cfg.grid ?? true)
        readonly property color dot: view.c.fg
        onDotChanged: requestPaint()
        onVisibleChanged: requestPaint()
        onPaint: {
            const g = getContext("2d");
            g.reset();
            g.fillStyle = dot;
            g.globalAlpha = 0.3;
            for (let x = 20; x < width; x += 20)
                for (let y = 20; y < height; y += 20)
                    g.fillRect(x - 1, y - 1, 2, 2);
        }
    }

    // ---- step 1: the widgets
    Item {
        id: widgets
        anchors.fill: parent
        opacity: view.step === 1 ? 1 : 0
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: 220 } }
        Repeater {
            model: view.cfg.widgets
            LockWidget {
                id: lw
                required property var modelData
                required property int index
                host: view
                w: modelData
                // while dragging in the editor: a local spot, saved on release
                property real dx: NaN
                property real dy: NaN
                x: Math.max(0, Math.min(view.width - width, (isNaN(dx) ? modelData.x : dx) * view.width - width / 2))
                y: Math.max(0, Math.min(view.height - height, (isNaN(dy) ? modelData.y : dy) * view.height - height / 2))
                width: implicitWidth; height: implicitHeight
                Rectangle {
                    visible: view.editing
                    anchors.fill: parent; anchors.margins: -6
                    color: "transparent"
                    border.width: 2
                    border.color: view.selected === lw.modelData.id ? view.c.bright : drag.containsMouse ? view.c.fg : view.c.dim
                }
                MouseArea {
                    id: drag
                    visible: view.editing
                    anchors.fill: parent; anchors.margins: -6
                    hoverEnabled: true
                    cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                    property point grab
                    onPressed: m => {
                        view.selected = lw.modelData.id;
                        view.forceActiveFocus();
                        const p = mapToItem(view, m.x, m.y);
                        grab = Qt.point(p.x - (lw.x + lw.width / 2), p.y - (lw.y + lw.height / 2));
                    }
                    onPositionChanged: m => {
                        if (!pressed) return;
                        const p = mapToItem(view, m.x, m.y);
                        // grid: the widget's middle on a 20px dot; always snaps to the screen's middle
                        const snap = v => (view.cfg.grid ?? true) ? Math.round(v / 20) * 20 : v;
                        let fx = snap(p.x - grab.x) / view.width;
                        if (Math.abs(fx - 0.5) < 0.01) fx = 0.5;
                        lw.dx = Math.max(0, Math.min(1, fx));
                        lw.dy = Math.max(0, Math.min(1, snap(p.y - grab.y) / view.height));
                    }
                    onReleased: {
                        if (!isNaN(lw.dx)) editor.edit(lw.modelData.id, { x: Math.round(lw.dx * 1000) / 1000, y: Math.round(lw.dy * 1000) / 1000 });
                        lw.dx = NaN;
                        lw.dy = NaN;
                    }
                    onWheel: e => editor.resize(lw.modelData.id, e.angleDelta.y > 0 ? 1 : -1)
                }
            }
        }
    }

    // ---- step 2: the time and the password
    Column {
        anchors.centerIn: parent
        anchors.verticalCenterOffset: view.step === 2 ? -40 : 0
        Behavior on anchors.verticalCenterOffset { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
        opacity: view.step === 2 ? 1 : 0
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: 260 } }
        spacing: 18

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: view.time
            font.family: view.font; font.pixelSize: 117; font.bold: true
            color: view.c.bright
        }

        Item { width: 1; height: 26 }

        // password: one block per character, inverted + shaking on a wrong one
        Rectangle {
            id: box
            anchors.horizontalCenter: parent.horizontalCenter
            width: 380
            height: 52
            color: view.c.outer
            Rectangle {
                anchors.fill: parent
                anchors.margins: 2
                color: view.shell.status === "wrong" ? view.c.fg : view.c.bg
                border.width: 2
                border.color: view.c.fg

                Row {
                    anchors.centerIn: parent
                    spacing: 5
                    Repeater {
                        model: Math.min(view.shell.pw.length, 22)
                        Rectangle { width: 10; height: 14; color: view.c.bright }
                    }
                }
                Text {
                    visible: !view.shell.pw
                    anchors.centerIn: parent
                    text: view.editing ? (view.ru ? "так выглядит шаг 2" : "this is step 2")
                        : view.shell.preview ? (view.ru ? "просмотр  ·  любая клавиша закроет" : "preview  ·  any key closes")
                        : view.shell.status === "wrong" ? (view.ru ? "неверный пароль" : "wrong password") + (view.shell.fails > 1 ? "  ·  " + view.shell.fails + (view.ru ? " попыт." : " tries") : "")
                        : view.shell.status === "checking" ? (view.ru ? "проверяю..." : "checking...")
                        : view.shell.status === "pam error" && view.ru ? "ошибка pam"
                        : view.shell.status || (view.ru ? "введите пароль" : "type your password")
                    font.family: view.font; font.pixelSize: 13
                    color: view.shell.status === "wrong" ? view.c.bg : view.c.dim
                }
            }
            SequentialAnimation {
                id: shake
                NumberAnimation { target: box; property: "anchors.horizontalCenterOffset"; to: -12; duration: 50 }
                NumberAnimation { target: box; property: "anchors.horizontalCenterOffset"; to: 12; duration: 70 }
                NumberAnimation { target: box; property: "anchors.horizontalCenterOffset"; to: -6; duration: 60 }
                NumberAnimation { target: box; property: "anchors.horizontalCenterOffset"; to: 0; duration: 50 }
            }
            Connections {
                target: view.shell
                function onFailsChanged() { shake.start(); }
            }
        }
    }

    // ---- the editor's bars (only with SALTATOR_LOCK_EDIT)
    Loader {
        id: editLoader
        anchors.fill: parent
        active: view.editing
        sourceComponent: LockEdit { host: view }
    }
    readonly property var editor: editLoader.item
}
