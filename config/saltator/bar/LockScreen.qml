// one screen of the lock (bar/lock.qml): the step's blurred background (Theme.lockBgUrl, made by magick, the same
// picture erased card parts show) and its cards, the same DeskWidget cards as the desktop: step 1 = lock.json
// cards1, step 2 = cards2 (the password card is one of them). Type anywhere: the first key opens step 2
import QtQuick
import Quickshell

Item {
    id: view

    required property var shell
    required property var output
    readonly property int step: Theme.lockStep

    // the cards' context (player, lyrics, clock, placing) per step, without a window of their own
    Desktop { id: ctx1; modelData: view.output; headless: true; step: 1 }
    Desktop { id: ctx2; modelData: view.output; headless: true; step: 2 }

    // ---- background: each step's picture, crossfaded. Until magick has made it: the wallpaper, dimmed
    component Back: Item {
        id: bk
        property int which: 1
        anchors.fill: parent
        Image {
            id: plain
            anchors.fill: parent
            visible: made.status !== Image.Ready
            source: "file://" + Theme.home + "/.local/state/saltator/wall.png"
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            cache: false
            Rectangle { anchors.fill: parent; color: "black"; opacity: (Theme.lockCfg["dim" + bk.which] ?? 0) / 100 }
        }
        Image {
            id: made
            anchors.fill: parent
            source: Theme.lockBgUrl(bk.which)
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            cache: false
            retainWhileLoading: true
        }
    }
    Back { which: 1 }
    Back {
        which: 2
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
        if (e.key === Qt.Key_Shift || e.key === Qt.Key_Control || e.key === Qt.Key_Alt || e.key === Qt.Key_Meta || e.key === Qt.Key_Super_L) return;
        const typed = e.text && e.text.charCodeAt(0) > 32 && !(e.modifiers & Qt.ControlModifier);
        if (view.step === 1) {
            // the first key opens the password step; a typed letter already counts
            s.wake();
            if (typed && !s.preview) Theme.lockPw += e.text;
            return;
        }
        s.typed();
        if (s.preview) { Qt.callLater(Qt.quit); return; }
        if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) s.submit();
        else if (e.key === Qt.Key_Escape) { if (Theme.lockPw) Theme.lockPw = ""; else s.rest(); }
        else if (e.key === Qt.Key_Backspace) Theme.lockPw = (e.modifiers & Qt.ControlModifier) ? "" : Theme.lockPw.slice(0, -1);
        else if (e.text && e.text.charCodeAt(0) >= 32 && !(e.modifiers & Qt.ControlModifier)) {
            Theme.lockPw += e.text;
            if (Theme.lockStatus === "wrong") Theme.lockStatus = "";
        }
    }
    MouseArea {
        anchors.fill: parent
        onClicked: {
            view.forceActiveFocus();
            if (view.step === 1) view.shell.wake();
            else if (view.shell.preview) Qt.callLater(Qt.quit);
        }
    }

    // ---- the cards of both steps, the shown step's fade in
    component Cards: Item {
        id: cs
        property var ctx
        property int which: 1
        anchors.fill: parent
        opacity: view.step === which ? 1 : 0
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: 240 } }
        Repeater {
            model: cs.ctx.ids ? cs.ctx.ids.split(",") : []
            DeskWidget {
                required property string modelData
                ctx: cs.ctx
                inst: cs.ctx.inst(modelData) ?? {}
                z: inst.auto ? 0 : 1
                visible: shown
                x: cs.ctx.placeX(inst, width * scale, view.width, bounds)
                y: cs.ctx.placeY(inst, height * scale, view.height, bounds)
            }
        }
    }
    Cards { ctx: ctx1; which: 1 }
    Cards { ctx: ctx2; which: 2 }
}
