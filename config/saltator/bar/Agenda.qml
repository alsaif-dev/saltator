// timers, reminders and dated tasks (~/.local/state/saltator/agenda.json) + calendar data (cal.py -> events.json)
// due items ring from here: critical notification (never expires) + alarm sound; missed ones ring on start
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: agenda

    // [{id, kind: "timer"|"reminder"|"task", text, due (ms, 0 = none), date ("YYYY-MM-DD", tasks), done, fired}]
    property var items: []
    property real now: Date.now()

    // ---- calendar data: {days: {date: [{kind, title, sub, hot}]}, hebdate: {date: str}}
    property var cal: ({ days: {}, hebdate: {} })
    function dayItems(date) { return cal.days?.[date] ?? []; }
    function tasksOn(date) { return items.filter(i => i.kind === "task" && i.date === date).sort((a, b) => (a.due || 9e15) - (b.due || 9e15)); }
    function hasHoliday(date) { return dayItems(date).some(i => i.hot); }

    readonly property var running: items.filter(i => i.kind !== "task" && !i.fired).sort((a, b) => a.due - b.due)
    readonly property var rung: items.filter(i => i.kind !== "task" && i.fired)

    // ---- dates
    function iso(d) {
        return d.getFullYear() + "-" + String(d.getMonth() + 1).padStart(2, "0") + "-" + String(d.getDate()).padStart(2, "0");
    }
    function fromIso(s) { const [y, m, d] = s.split("-").map(Number); return new Date(y, m - 1, d); }

    // "25" / "25m" / "1h30" / "90s" -> from now; "18:30" (today, else tomorrow) / "tmr 9" / "3.12 14:00" / "2026-12-03 14:00"
    function parseWhen(str, base) {
        const s = (str || "").trim().toLowerCase().replace(/^in\s+/, "");
        if (!s) return 0;
        let m = s.match(/^(\d+)$/);
        if (m) return Date.now() + Number(m[1]) * 60000;
        m = s.match(/^(\d+)h(\d+)$/);
        if (m) return Date.now() + (Number(m[1]) * 60 + Number(m[2])) * 60000;
        m = s.match(/^(?:(\d+)\s*h(?:ours?)?)?\s*(?:(\d+)\s*m(?:in)?)?\s*(?:(\d+)\s*s(?:ec)?)?$/);
        if (m && (m[1] || m[2] || m[3]))
            return Date.now() + ((Number(m[1] || 0) * 60 + Number(m[2] || 0)) * 60 + Number(m[3] || 0)) * 1000;
        m = s.match(/^(?:(today|tomorrow|tmr|tom)\s+)?(\d{1,2})(?::(\d{2}))?$/);
        if (m && (m[1] || m[3] !== undefined)) {
            const d = base ? fromIso(base) : new Date();
            d.setHours(Number(m[2]), Number(m[3] || 0), 0, 0);
            if (m[1] && m[1] !== "today") d.setDate(d.getDate() + 1);
            else if (!m[1] && !base && d.getTime() <= Date.now()) d.setDate(d.getDate() + 1);
            return d.getTime();
        }
        m = s.match(/^(\d{1,2})[./](\d{1,2})(?:[./](\d{2,4}))?\s+(\d{1,2})(?::(\d{2}))?$/);
        if (m) {
            const y = m[3] ? (m[3].length === 2 ? 2000 + Number(m[3]) : Number(m[3])) : new Date().getFullYear();
            return new Date(y, Number(m[2]) - 1, Number(m[1]), Number(m[4]), Number(m[5] || 0)).getTime();
        }
        m = s.match(/^(\d{4})-(\d{2})-(\d{2})\s+(\d{1,2})(?::(\d{2}))?$/);
        if (m) return new Date(Number(m[1]), Number(m[2]) - 1, Number(m[3]), Number(m[4]), Number(m[5] || 0)).getTime();
        return 0;
    }

    // 4:59 / 1:02:03 / 2d 3h
    function left(due) {
        let s = Math.max(0, Math.round((due - now) / 1000));
        if (s >= 86400) return Math.floor(s / 86400) + "d " + Math.floor(s % 86400 / 3600) + "h";
        const h = Math.floor(s / 3600), mm = Math.floor(s % 3600 / 60), ss = s % 60;
        return (h ? h + ":" + String(mm).padStart(2, "0") : mm) + ":" + String(ss).padStart(2, "0");
    }
    function clock(due) { return Theme.fmt(new Date(due), new Date(due).toDateString() === new Date().toDateString() ? "HH:mm" : "ddd dd.MM HH:mm"); }

    // ---- edits
    function add(item) {
        if (item.kind === "timer" || item.kind === "reminder") Theme.achieve("timer");
        item.id = Date.now().toString(36) + Math.random().toString(36).slice(2, 6);
        item.done = false;
        item.fired = false;
        save(items.concat([item]));
        return item;
    }
    function addTimer(minutes, text) { return add({ kind: "timer", text: text || minutes + " min timer", due: Date.now() + minutes * 60000 }); }
    // clock times / dates make a reminder, durations a timer
    function addReminder(text, when) {
        const due = parseWhen(when);
        if (!due) return null;
        const isClock = /:|^(today|tomorrow|tmr|tom)\b|\d[./-]\d/.test(when.trim().toLowerCase());
        return add({ kind: isClock ? "reminder" : "timer", text: text || (isClock ? "reminder" : "timer"), due: due });
    }
    // time is optional: "18:30" or "9" (o'clock) on that date
    function addTask(date, text, time) {
        let t = (time || "").trim();
        if (/^\d{1,2}$/.test(t)) t += ":00";
        return add({ kind: "task", text: text, date: date, due: t ? parseWhen(t, date) : 0 });
    }
    function update(id, patch) { save(items.map(i => i.id === id ? Object.assign({}, i, patch) : i)); }
    function remove(id) { save(items.filter(i => i.id !== id)); }
    function toggleDone(id) { const i = items.find(x => x.id === id); if (i) update(id, { done: !i.done }); }
    function snooze(id, minutes) { update(id, { due: Date.now() + minutes * 60000, fired: false }); }
    function clearRung() { save(items.filter(i => i.kind === "task" || !i.fired)); }

    function save(next) {
        items = next;
        file.setText(JSON.stringify(next, null, 1) + "\n");
    }

    function ring(i) {
        const title = i.kind === "timer" ? "timer done" : i.kind === "task" ? "task" : "reminder";
        Quickshell.execDetached(["notify-send", "-a", "saltator", "-u", "critical", "-i", "alarm-symbolic", title, i.text]);
        Quickshell.execDetached(["paplay", "/usr/share/sounds/freedesktop/stereo/alarm-clock-elapsed.oga"]);
    }

    Timer {
        interval: 1000
        running: true
        repeat: true
        onTriggered: {
            agenda.now = Date.now();
            // the lock screen process (SALTATOR_LOCK) only shows timers: the bar rings and saves them
            if (agenda.guest) return;
            const due = agenda.items.filter(i => i.due && !i.fired && i.due <= agenda.now && !(i.kind === "task" && i.done));
            if (!due.length) return;
            due.forEach(agenda.ring);
            // fired timers/reminders stay listed (dismiss / snooze) for 12h
            const ids = due.map(i => i.id);
            agenda.save(agenda.items
                .map(i => ids.includes(i.id) ? Object.assign({}, i, { fired: true }) : i)
                .filter(i => i.kind === "task" || !i.fired || agenda.now - i.due < 12 * 3600000));
        }
    }

    FileView {
        id: file
        path: Quickshell.env("HOME") + "/.local/state/saltator/agenda.json"
        watchChanges: true
        onFileChanged: reload()
        onLoaded: { try { agenda.items = JSON.parse(text()) || []; } catch (e) {} }
    }

    FileView {
        path: Quickshell.env("HOME") + "/.cache/saltator/cal/events.json"
        watchChanges: true
        onFileChanged: reload()
        onLoaded: { try { agenda.cal = JSON.parse(text()); } catch (e) {} }
    }

    // refresh holidays at start and every 3h
    Process { id: sync; command: ["python3", "-I", Quickshell.env("HOME") + "/.config/saltator/cal.py", "sync"] }
    function refresh() { sync.running = true; }
    readonly property bool guest: Quickshell.env("SALTATOR_LOCK") === "1"
    Timer { interval: 3 * 3600000; running: !agenda.guest; repeat: true; triggeredOnStart: true; onTriggered: sync.running = true }
}
