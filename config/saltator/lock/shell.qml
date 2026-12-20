// saltator lock screen (`saltator lock`, Mod+L, idle): its own quickshell process so a bar reload can't drop the lock.
// ext-session-lock + PAM (lock/pam/password.conf); if this process dies while locked, Umbriel keeps a blank
// locked screen. Two steps: 1 = wallpaper + your widgets (lock.json), any key / click -> 2 = password + time.
// SALTATOR_LOCK_PREVIEW=1 (`saltator lock preview`) draws it as a normal overlay instead; a key past step 2 closes it.
// SALTATOR_LOCK_EDIT=1 (`saltator lock edit [output]`) = the layout editor on one screen, saves ~/.config/saltator/lock.json
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Services.Pam

ShellRoot {
    id: root

    readonly property bool preview: Quickshell.env("SALTATOR_LOCK_PREVIEW") === "1"
    readonly property bool editing: Quickshell.env("SALTATOR_LOCK_EDIT") === "1"
    readonly property string home: Quickshell.env("HOME")

    // palette + settings, same files the bar uses
    property var c: ({ bg: "#221838", bg_alt: "#2e2150", fg: "#cfc6ee", bright: "#ece8f7", mid: "#6e5fa8", dim: "#5d5677", outer: "#130e22" })
    property var settings: ({})
    FileView {
        path: root.home + "/.config/saltator/colors.json"
        onLoaded: { try { root.c = JSON.parse(text()); } catch (e) {} }
    }
    FileView {
        path: root.home + "/.config/saltator/settings.json"
        onLoaded: { try { root.settings = JSON.parse(text()); } catch (e) {} }
    }

    // ---- layout of step 1 + both steps' blur / dim (lock.json; missing or broken = the defaults)
    // widgets: [{id, key, x, y (center, share of the screen), s (size step), text}]
    property var saved: null
    FileView {
        id: lockFile
        path: root.home + "/.config/saltator/lock.json"
        printErrors: false
        // read before the first frame, so the lock never flashes the defaults
        blockLoading: true
        onLoaded: {
            try {
                const j = JSON.parse(text());
                if (j && Array.isArray(j.widgets)) root.saved = j;
            } catch (e) {}
        }
    }
    readonly property var defaults: ({
        // the old single blur is now the password step's; the widgets step starts blurrier
        blur1: Math.min(100, (settings.lock_blur_strength ?? 65) + 40),
        blur2: settings.lock_blur_strength ?? 65,
        dim1: 25,
        dim2: 40,
        steps: true,            // false = straight to the password, no widgets step
        back: 20,               // seconds without typing until step 1 again, 0 = never
        grid: true,             // editor: snap to a 20px grid
        widgets: [
            { id: "clock", key: "clock", x: 0.5, y: 0.4, s: 9 },
            { id: "date", key: "date", x: 0.5, y: 0.49, s: 1 },
        ].concat(settings.lock_media === false ? [] : [{ id: "media", key: "media", x: 0.5, y: 0.6, s: 4 }])
         .concat([{ id: "hint", key: "hint", x: 0.5, y: 0.955, s: 1 }])
    })
    readonly property var cfg: Object.assign({}, defaults, saved ?? {})
    function save(next) {
        if (!editing) return;
        saved = next;
        lockFile.setText(JSON.stringify(next, null, 1) + "\n");
    }
    function patch(p) { save(Object.assign({}, cfg, p)); }

    // ---- steps: 1 = widgets, 2 = password + time
    readonly property int restStep: cfg.steps === false ? 2 : 1
    property int step: editing ? 1 : restStep
    onRestStepChanged: if (!editing) step = restStep
    function wake() { step = 2; back.restart(); }
    function rest() { step = restStep; }
    // nothing typed for a while: back to the widgets
    property alias back: backTimer
    Timer {
        id: backTimer
        interval: Math.max(1, root.cfg.back ?? 20) * 1000
        onTriggered: if (!root.editing && (root.cfg.back ?? 20) > 0 && !root.pw && root.status !== "checking") root.rest()
    }

    // typed password, shared by every screen's surface
    property string pw: ""
    property string status: ""      // "" | "checking" | "wrong" | PAM message
    property int fails: 0

    function submit() {
        if (preview) { Qt.quit(); return; }
        if (pam.active || !pw) return;
        status = "checking";
        pam.start();
    }

    PamContext {
        id: pam
        // lock/pam/password.conf: plain pam_unix check of your own password
        configDirectory: Quickshell.shellDir + "/pam"
        config: "password.conf"
        onPamMessage: {
            if (responseRequired) respond(root.pw);
            else if (message) root.status = message;
        }
        onCompleted: result => {
            if (result === PamResult.Success) {
                root.status = "";
                lock.locked = false;
                quitTimer.start();
            } else {
                root.status = "wrong";
                root.fails++;
                root.pw = "";
            }
        }
        onError: err => {
            root.status = "pam error";
            root.pw = "";
        }
    }
    // let the compositor take the unlock before the process goes away
    Timer { id: quitTimer; interval: 300; onTriggered: Qt.quit() }

    WlSessionLock {
        id: lock
        locked: !root.preview && !root.editing
        WlSessionLockSurface {
            color: root.c.outer
            LockView { anchors.fill: parent; shell: root }
        }
    }

    // preview: every screen; editor: just the one it was opened from
    Variants {
        model: root.preview ? Quickshell.screens
            : root.editing ? [Quickshell.screens.find(s => s.name === Quickshell.env("SALTATOR_LOCK_OUTPUT")) ?? Quickshell.screens[0]] : []
        PanelWindow {
            required property var modelData
            screen: modelData
            anchors { top: true; bottom: true; left: true; right: true }
            exclusiveZone: -1
            color: root.c.outer
            WlrLayershell.namespace: "saltator-lock-preview"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
            LockView { anchors.fill: parent; shell: root }
        }
    }
}
