// idle + sleep handling (replaces hypridle): lock after settings.idle_lock minutes, screens off after
// settings.idle_off (0 = never), lock before suspend and on `loginctl lock-session`.
// paused while `saltator awake` is on or in game mode (controller input doesn't count as activity)
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

Scope {
    id: idle

    property bool paused: false
    readonly property int lockMin: Theme.settings.idle_lock ?? 15
    readonly property int offMin: Theme.settings.idle_off ?? 20

    IdleMonitor {
        enabled: !idle.paused && idle.lockMin > 0
        timeout: Math.max(1, idle.lockMin) * 60
        respectInhibitors: true   // video players etc. keep the session awake
        onIsIdleChanged: if (isIdle) Quickshell.execDetached(["saltator", "idle", "lock"])
    }

    // screensaver (settings > Fun): Theme.saverOn while idle; any input clears it
    IdleMonitor {
        enabled: !idle.paused && (Theme.settings.fun_saver ?? "off") !== "off"
        timeout: Math.max(1, Theme.settings.fun_saver_after ?? 5) * 60
        respectInhibitors: true
        onIsIdleChanged: Theme.saverOn = isIdle
    }

    IdleMonitor {
        id: offMon
        property bool turnedOff: false
        enabled: !idle.paused && idle.offMin > 0
        timeout: Math.max(1, idle.offMin) * 60
        respectInhibitors: true
        onIsIdleChanged: {
            if (isIdle) {
                turnedOff = true;
                Quickshell.execDetached(["saltator", "idle", "off"]);
            } else if (turnedOff) {
                turnedOff = false;
                Quickshell.execDetached(["saltator", "dpms", "on"]);
            }
        }
    }

    // logind: lock before suspend, screens back on after it, honour `loginctl lock-session`
    Process {
        id: logind
        running: true
        command: ["gdbus", "monitor", "--system", "--dest", "org.freedesktop.login1"]
        stdout: SplitParser {
            onRead: line => {
                if (line.includes(".PrepareForSleep (true")) Quickshell.execDetached(["saltator", "lock"]);
                else if (line.includes(".PrepareForSleep (false")) Quickshell.execDetached(["saltator", "dpms", "on"]);
                else if (/\.Session\.Lock \(\)/.test(line)) Quickshell.execDetached(["saltator", "lock"]);
            }
        }
        onExited: logindRestart.start()
    }
    Timer { id: logindRestart; interval: 5000; onTriggered: logind.running = true }
}
