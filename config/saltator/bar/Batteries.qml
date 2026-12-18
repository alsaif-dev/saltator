// every battery the system knows: the laptop's, wireless mice / keyboards / gamepads / headsets (UPower),
// plus Bluetooth devices that report a battery UPower doesn't list. Bar "battery" widget, its popup and the
// "batteries" desktop card read this. UPower pushes changes; the minute tick re-reads everything anyway.
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Services.UPower
import Quickshell.Bluetooth
import Quickshell.Io

Singleton {
    id: bat

    property int tick: 0
    Timer { interval: 60000; running: true; repeat: true; triggeredOnStart: true; onTriggered: { bat.tick++; hid.running = true; } }

    // wireless devices that only tell their own apps (MCHOSE mice / headsets, 2.4G keyboard dongles):
    // ~/.config/saltator/hidbattery.py asks them the way those apps do
    property var hidDevices: []
    property var denied: []          // found, but the udev rule isn't installed yet
    Process {
        id: hid
        command: ["python3", "-I", Theme.home + "/.config/saltator/hidbattery.py"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const d = JSON.parse(text);
                    bat.hidDevices = d.devices || [];
                    bat.denied = d.denied || [];
                } catch (e) {}
            }
        }
    }
    function refresh() { hid.running = true; }

    // short tag per device kind (UPower's type names)
    function kindOf(type, laptop) {
        if (laptop) return "PC";
        const T = UPowerDeviceType;
        const map = [[T.Mouse, "MOUSE"], [T.Keyboard, "KBD"], [T.GamingInput, "PAD"], [T.Headset, "HEAD"],
                     [T.Headphones, "HEAD"], [T.Phone, "PHONE"], [T.Tablet, "TAB"], [T.Pen, "PEN"],
                     [T.Touchpad, "TPAD"], [T.Speakers, "SPKR"], [T.Ups, "UPS"], [T.Wearable, "WATCH"],
                     [T.RemoteControl, "REMOTE"], [T.Computer, "PC"]];
        return (map.find(m => m[0] === type) ?? [0, "DEV"])[1];
    }
    function pctOf(p) { return Math.round(p > 1 ? p : p * 100); }   // quickshell gives 0..1
    function hm(sec) {
        const m = Math.round(sec / 60), h = Math.floor(m / 60);
        return h ? h + "h " + (m % 60) + "m" : m + "m";
    }

    // [{ id, name, kind, pct, charging, full, time }], the laptop first, then lowest first
    readonly property var devices: {
        tick;
        const out = [];
        const seen = [];
        for (const d of UPower.devices.values) {
            if (!d || !d.ready) continue;
            if (d.type === UPowerDeviceType.LinePower || d.type === UPowerDeviceType.Unknown) continue;
            if (d.isLaptopBattery ? !d.isPresent : d.percentage <= 0) continue;
            const charging = d.state === UPowerDeviceState.Charging || d.state === UPowerDeviceState.PendingCharge;
            const full = d.state === UPowerDeviceState.FullyCharged;
            out.push({
                id: d.nativePath,
                name: d.isLaptopBattery ? "battery" : (d.model || bat.kindOf(d.type, false).toLowerCase()),
                kind: bat.kindOf(d.type, d.isLaptopBattery),
                laptop: d.isLaptopBattery,
                pct: bat.pctOf(d.percentage),
                charging: charging,
                full: full,
                time: charging && d.timeToFull > 0 ? bat.hm(d.timeToFull) + " to full"
                    : !charging && !full && d.timeToEmpty > 0 ? bat.hm(d.timeToEmpty) + " left" : "",
            });
            seen.push(d.nativePath.toLowerCase(), (d.model || "").toLowerCase());
        }
        // Bluetooth battery levels UPower didn't pick up (it lists bluez ones as /org/bluez/.../dev_AA_BB_..)
        for (const d of Bluetooth.devices.values) {
            if (!d || !d.connected || !d.batteryAvailable) continue;
            const addr = (d.address || "").replace(/:/g, "_").toLowerCase();
            if (seen.some(s => s && (s === (d.name || "").toLowerCase() || (addr && s.includes(addr))))) continue;
            const icon = (d.icon || "").toLowerCase();
            out.push({
                id: "bt-" + d.address,
                name: d.name || d.address,
                kind: icon.includes("mouse") ? "MOUSE" : icon.includes("keyboard") ? "KBD"
                    : icon.includes("headset") || icon.includes("audio") ? "HEAD" : icon.includes("game") ? "PAD" : "BT",
                laptop: false,
                pct: bat.pctOf(d.battery),
                charging: false, full: false, time: "",
            });
        }
        for (const h of bat.hidDevices) {
            if (h.pct === undefined || out.some(o => o.name.toLowerCase() === h.name.toLowerCase())) continue;
            out.push({ id: h.id, name: h.name, kind: h.kind, laptop: false, pct: h.pct,
                       charging: !!h.charging, full: !!h.full, time: h.asleep ? "asleep, last reading" : "" });
        }
        // test devices for screenshots: SALTATOR_FAKE_BATTERIES='[{"name":"MX Master","kind":"MOUSE","pct":12}]'
        try {
            for (const f of JSON.parse(Quickshell.env("SALTATOR_FAKE_BATTERIES") || "[]"))
                out.push(Object.assign({ id: "fake-" + f.name, laptop: false, charging: false, full: false, time: "" }, f));
        } catch (e) {}
        // no UPower (no daemon): the laptop battery straight from /sys, as SysInfo reads it
        if (!out.some(d => d.laptop) && SysInfo.battery >= 0)
            out.push({ id: "sys", name: "battery", kind: "PC", laptop: true, pct: SysInfo.battery,
                       charging: SysInfo.charging, full: false, time: "" });
        return out.sort((a, b) => (b.laptop - a.laptop) || (a.pct - b.pct));
    }

    // what the bar shows: a device about to die beats the laptop, the laptop beats the rest
    readonly property var low: devices.filter(d => d.pct <= 15 && !d.charging)
    readonly property var primary: low.length ? low[0] : devices.find(d => d.laptop) ?? devices[0] ?? null
}
