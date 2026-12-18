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
            n.closed.connect(() => { notifs.popups = notifs.popups.filter(p => p && p !== n); });
            if (!notifs.dnd || n.urgency === NotificationUrgency.Critical)
                notifs.popups = [n].concat(notifs.popups.filter(p => p && p.id !== n.id)).slice(0, 5);
        }
    }
}
