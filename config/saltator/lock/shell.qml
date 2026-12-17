// saltator lock screen (`saltator lock`, Mod+L, idle): its own quickshell process so a bar reload can't drop the lock.
// ext-session-lock + PAM (lock/pam/password.conf); if this process dies while locked, Umbriel keeps a blank
// locked screen. SALTATOR_LOCK_PREVIEW=1 (`saltator lock preview`) draws it as a normal overlay instead; any key closes it.
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Services.Pam

ShellRoot {
    id: root

    readonly property bool preview: Quickshell.env("SALTATOR_LOCK_PREVIEW") === "1"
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
        locked: !root.preview
        WlSessionLockSurface {
            color: root.c.outer
            LockView { anchors.fill: parent; shell: root }
        }
    }

    Variants {
        model: root.preview ? Quickshell.screens : []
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
