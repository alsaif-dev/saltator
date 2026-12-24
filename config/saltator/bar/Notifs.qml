// notification daemon (replaces swaync while saltator runs): keeps history, feeds the popups and the center
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Notifications

Singleton {
    id: notifs

    readonly property var list: server.trackedNotifications.values   // oldest first
    property var popups: []      // newest first, shown on the focused output
    property int unread: 0
    property var times: ({})     // id -> arrival ms, for "5m ago"
    readonly property bool dnd: !!Theme.settings.dnd

    SystemClock { id: clock; precision: SystemClock.Minutes }
    readonly property date now: clock.date

    function ago(n) {
        const s = Math.max(0, (now.getTime() - (times[n.id] ?? now.getTime())) / 1000);
        return s < 60 ? "now" : s < 3600 ? Math.floor(s / 60) + "m" : s < 86400 ? Math.floor(s / 3600) + "h" : Math.floor(s / 86400) + "d";
    }

    // Discord private messages and calls for the desktop widget, newest first: { name, call, group, ringing, count, at }.
    // Names only, in memory only: the message text is never kept. Server messages are titled "name (#channel, ...)"
    property var dms: []
    readonly property int ringMax: 60000
    function agoMs(t) {
        const s = Math.max(0, (now.getTime() - t) / 1000);
        return s < 60 ? "now" : s < 3600 ? Math.floor(s / 60) + "m" : s < 86400 ? Math.floor(s / 3600) + "h" : Math.floor(s / 86400) + "d";
    }
    function noteDm(n) {
        if (!/discord|vesktop/i.test((n.appName || "") + " " + (n.desktopEntry || ""))) return;
        // Discord wraps each part of a title in invisible isolates (U+2068/9). A server message is titled
        // "name (#channel, category)": two parts in the brackets, or one that starts with #
        const plain = s => String(s || "").replace(/[\u2066-\u2069\u200e\u200f]/g, "").trim();
        const raw = String(n.summary || "").trim(), title = plain(raw), body = plain(n.body);
        const server = /\(#/.test(title) || /\(\u2068[^\u2069]*\u2069, \u2068[^\u2069]*\u2069\)$/.test(raw);
        // a group chat has one part: "name (group)"
        const group = !server && / \(\u2068[^\u2069]*\u2069\)$/.test(raw);
        if (!title || server) return;
        // the whole text has to match: "started a call that lasted ..." is over, and people type about calls
        const call = /^(incoming (video |voice )?call|.{1,40} started a (video |voice )?call)\W*$/i.test(body);
        const same = dms.find(d => d.name === title && d.call === call);
        const at = Date.now();
        // a call rings until Discord closes its notification (or ringMax)
        if (call) n.closed.connect(() => notifs.endRing(d => d.at === at));
        dms = [{ name: title, call: call, group: group, ringing: call, count: (same?.count ?? 0) + 1, at: at }].concat(dms.filter(d => d !== same)).slice(0, 8);
    }
    function endRing(match) {
        if (dms.some(d => d.ringing && match(d)))
            dms = dms.map(d => d.ringing && match(d) ? Object.assign({}, d, { ringing: false }) : d);
    }
    Timer {
        interval: 1000; repeat: true
        running: notifs.dms.some(d => d.ringing)
        onTriggered: notifs.endRing(d => Date.now() - d.at > notifs.ringMax)
    }

    // popup timed out / clicked away: transient ones leave, the rest stay in history
    function hide(n) {
        popups = popups.filter(p => p && p !== n);
        if (n && n.transient) n.expire();
    }
    function dismiss(n) {
        popups = popups.filter(p => p && p !== n);
        n.dismiss();
    }
    function clear() {
        popups = [];
        for (const n of list.slice()) n.dismiss();
        unread = 0;
    }
    function toggleDnd() { Theme.set("dnd", !dnd); }

    // DND also silences messaging apps (not during their calls) and event sounds: dndmute.py runs while it's on
    readonly property bool muteSounds: dnd && Theme.settings.dnd_mute !== false
    Process {
        running: notifs.muteSounds
        command: ["python3", "-I", Theme.home + "/.config/saltator/dndmute.py"]
    }
    // a bar that was killed during DND can leave apps muted: give them back their sound on start
    Process {
        running: !notifs.muteSounds
        command: ["python3", "-I", Theme.home + "/.config/saltator/dndmute.py", "--undo"]
    }

    // click on a card: run its default action if it has one
    function activate(n) {
        const def = n.actions.find(a => a.identifier === "default");
        const resident = n.resident;
        if (def) def.invoke();
        if (!resident) dismiss(n); else hide(n);
    }

    NotificationServer {
        id: server
        keepOnReload: true
        persistenceSupported: true
        actionsSupported: true
        imageSupported: true
        bodyMarkupSupported: true
        bodyHyperlinksSupported: true

        onNotification: n => {
            n.tracked = true;
            Theme.bump("notifs", 1, 500, "notifs500");
            const t = Object.assign({}, notifs.times);
            t[n.id] = Date.now();
            notifs.times = t;
            notifs.unread++;
            notifs.noteDm(n);
            n.closed.connect(() => { notifs.popups = notifs.popups.filter(p => p && p !== n); });
            if (!notifs.dnd || n.urgency === NotificationUrgency.Critical)
                notifs.popups = [n].concat(notifs.popups.filter(p => p && p.id !== n.id)).slice(0, 5);
        }
    }
}
