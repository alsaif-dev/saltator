// saltator lock screen (`saltator lock`, Mod+L, idle): its own quickshell process (SALTATOR_LOCK=1) so a bar reload
// can't drop the lock, but from the bar's folder so it shows the same cards as the desktop (DeskWidget) and is
// edited with the same editor (DeskEditor). ext-session-lock + PAM (lock/pam/password.conf); if this process dies
// while locked, Umbriel keeps a blank locked screen, and `saltator lock` falls back to the old lock/shell.qml.
// Two steps, each its own cards in lock.json (cards1 / cards2): 1 = your widgets, any key / click -> 2 = password.
// SALTATOR_LOCK_PREVIEW=1 (`saltator lock preview`) draws it as a normal overlay; a key past step 2 closes it.
// SALTATOR_LOCK_EDIT=1 (`saltator lock edit`) = the desktop editor on the lock's cards, done quits
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Services.Pam

ShellRoot {
    id: root

    readonly property bool preview: Quickshell.env("SALTATOR_LOCK_PREVIEW") === "1"
    readonly property bool editing: Theme.lockEditing

    // ---- steps: 1 = widgets, 2 = password
    readonly property int restStep: Theme.lockCfg.steps === false ? 2 : 1
    Component.onCompleted: {
        // a locked screen never reloads itself because a bar file was saved
        if (!editing) Quickshell.watchFiles = false;
        if (editing) Theme.deskEdit = true;
    }
    function wake() { Theme.lockStep = 2; backTimer.restart(); }
    function rest() { Theme.lockStep = restStep; }
    // nothing typed for a while: back to the widgets
    Timer {
        id: backTimer
        interval: Math.max(1, Theme.lockCfg.back ?? 20) * 1000
        onTriggered: if (!root.editing && (Theme.lockCfg.back ?? 20) > 0 && !Theme.lockPw && Theme.lockStatus !== "checking") root.rest()
    }
    function typed() { backTimer.restart(); }

    function submit() {
        if (preview) { Qt.quit(); return; }
        if (pam.active || !Theme.lockPw) return;
        Theme.lockStatus = "checking";
        pam.start();
    }

    PamContext {
        id: pam
        // lock/pam/password.conf: plain pam_unix check of your own password
        configDirectory: Theme.home + "/.config/saltator/lock/pam"
        config: "password.conf"
        onPamMessage: {
            if (responseRequired) respond(Theme.lockPw);
            else if (message) Theme.lockStatus = message;
        }
        onCompleted: result => {
            if (result === PamResult.Success) {
                Theme.lockStatus = "";
                lock.locked = false;
                quitTimer.start();
            } else {
                Theme.lockStatus = "wrong";
                Theme.lockFails++;
                Theme.lockPw = "";
            }
        }
        onError: err => {
            Theme.lockStatus = "pam error";
            Theme.lockPw = "";
        }
    }
    // let the compositor take the unlock before the process goes away
    Timer { id: quitTimer; interval: 300; onTriggered: Qt.quit() }

    WlSessionLock {
        id: lock
        locked: !root.preview && !root.editing
        WlSessionLockSurface {
            id: surf
            color: Theme.c.outer
            LockScreen { anchors.fill: parent; shell: root; output: surf.screen }
        }
    }

    // preview: every screen as an overlay
    Variants {
        model: root.preview ? Quickshell.screens : []
        PanelWindow {
            id: pw
            required property var modelData
            screen: modelData
            anchors { top: true; bottom: true; left: true; right: true }
            exclusiveZone: -1
            color: Theme.c.outer
            WlrLayershell.namespace: "saltator-lock-preview"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
            LockScreen { anchors.fill: parent; shell: root; output: pw.modelData }
        }
    }

    // editor: the desktop editor (Desktop's own LazyLoader) on the screen it was opened from; done = quit
    Variants {
        model: root.editing ? [Quickshell.screens.find(s => s.name === Quickshell.env("SALTATOR_LOCK_OUTPUT")) ?? Quickshell.screens[0]] : []
        Desktop {}
    }
    Connections {
        target: Theme
        function onDeskEditChanged() { if (root.editing && !Theme.deskEdit) quitCheck.restart(); }
    }
    // picking a photo closes the editor for a moment (zenity under an overlay): only quit when it stays closed
    Timer { id: quitCheck; interval: 400; onTriggered: if (!Theme.deskEdit && !Theme.picking) Qt.quit() }
}
