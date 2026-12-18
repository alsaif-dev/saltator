// cpu / ram / temp / disk / battery / uptime for the bar widgets; polls only while one of them is shown
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: sys

    property int cpu: 0          // %
    property real ramUsed: 0     // GiB
    property real ramTotal: 0
    property int temp: 0         // °C, coretemp package
    property int disk: 0         // % of /
    property int battery: -1     // % or -1 without a battery
    property bool charging: false
    property string uptime: ""
    property real upSec: 0       // seconds since boot (achievements)

    readonly property bool active: ["cpu", "ram", "temp", "battery", "uptime", "mood"].some(k => Theme.widget(k)) || Theme.desk("stats")

    property var lastCpu: [0, 0]

    Process {
        id: fast
        // one shell round trip: /proc/stat line, meminfo, coretemp, battery, uptime
        command: ["sh", "-c", "head -1 /proc/stat; grep -E '^(MemTotal|MemAvailable):' /proc/meminfo;"
            + " for h in /sys/class/hwmon/hwmon*; do [ \"$(cat $h/name)\" = coretemp ] && cat $h/temp1_input && break; done;"
            + " b=$(ls -d /sys/class/power_supply/BAT* 2>/dev/null | head -1); [ -n \"$b\" ] && echo bat $(cat $b/capacity) $(cat $b/status);"
            + " cut -d' ' -f1 /proc/uptime"]
        stdout: StdioCollector {
            onStreamFinished: {
                let bat = -1;
                for (const line of text.trim().split("\n")) {
                    const f = line.trim().split(/\s+/);
                    if (f[0] === "cpu") {
                        const n = f.slice(1).map(Number);
                        const idle = n[3] + n[4];
                        const total = n.reduce((a, b) => a + b, 0);
                        const dt = total - sys.lastCpu[0], di = idle - sys.lastCpu[1];
                        if (sys.lastCpu[0] && dt > 0) sys.cpu = Math.round(100 * (1 - di / dt));
                        sys.lastCpu = [total, idle];
                    } else if (f[0] === "MemTotal:") {
                        sys.ramTotal = f[1] / 1048576;
                    } else if (f[0] === "MemAvailable:") {
                        sys.ramUsed = sys.ramTotal - f[1] / 1048576;
                    } else if (f[0] === "bat") {
                        bat = parseInt(f[1]);
                        sys.charging = f[2] === "Charging" || f[2] === "Full";
                    } else if (/^\d+$/.test(f[0]) && f[0].length >= 4) {
                        sys.temp = Math.round(parseInt(f[0]) / 1000);
                    } else if (/^\d+\.\d+$/.test(f[0])) {
                        const s = parseFloat(f[0]);
                        const d = Math.floor(s / 86400), h = Math.floor(s % 86400 / 3600), m = Math.floor(s % 3600 / 60);
                        sys.uptime = (d ? d + "d " : "") + h + "h " + m + "m";
                        sys.upSec = s;
                    }
                }
                sys.battery = bat;
            }
        }
    }
    Timer { interval: 2000; running: sys.active; repeat: true; triggeredOnStart: true; onTriggered: fast.running = true }

    Process {
        id: df
        command: ["sh", "-c", "df --output=pcent / | tail -1"]
        stdout: StdioCollector { onStreamFinished: sys.disk = parseInt(text) || 0 }
    }
    Timer { interval: 60000; running: Theme.widget("disk") || Theme.desk("stats"); repeat: true; triggeredOnStart: true; onTriggered: df.running = true }
}
