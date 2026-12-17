// click the bar date: pfp + a year of activity as a contribution grid.
// source = settings.activity_source: "local" (hours the PC was on, from wtmp/journal)
// or "github" (settings.activity_github user's public graph + avatar). Data: ~/.config/saltator/activity.py
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

// a layer-shell panel, not a PopupWindow: xdg popups get no keyboard on umbriel (username field)
PanelWindow {
    id: pop

    required property var modelData
    screen: modelData

    readonly property string source: Theme.settings.activity_source === "github" ? "github" : "local"
    readonly property string ghUser: Theme.settings.activity_github || ""
    property var act: null
    property bool loading: false
    property string hover: ""
    property bool editUser: false
    property int along: 0   // popup centre along the bar, in screen px

    // win = the bar window, pos = where along it (x, or y on a side bar); clicking again closes
    function openAt(win, pos) {
        if (visible) { visible = false; return; }
        along = Theme.vertical ? (modelData.height - win.height) / 2 + pos : (modelData.width - win.width) / 2 + pos;
        hover = "";
        editUser = source === "github" && !ghUser;
        visible = true;
        reload();
    }
    function reload() {
        if (source === "github" && !ghUser) { act = null; return; }
        loading = true;
        proc.command = ["python3", "-I", Theme.home + "/.config/saltator/activity.py", source, ghUser];
        proc.running = true;
    }
    onSourceChanged: if (visible) { act = null; editUser = source === "github" && !ghUser; reload(); }
    onGhUserChanged: if (visible && source === "github") { act = null; editUser = !ghUser; reload(); }

    Process {
        id: proc
        stdout: StdioCollector {
            onStreamFinished: {
                pop.loading = false;
                try { pop.act = JSON.parse(text); } catch (e) { pop.act = { error: "bad data" }; }
            }
        }
    }
    // local pfp: pick any image
    Process {
        id: pick
        command: ["zenity", "--file-selection", "--title=saltator pfp",
                  "--file-filter=images | *.png *.jpg *.jpeg *.webp *.gif *.bmp"]
        stdout: StdioCollector {
            onStreamFinished: { const p = text.trim(); if (p) Theme.set("activity_avatar", p); }
        }
    }

    visible: false
    anchors.top: Theme.top || Theme.vertical
    anchors.bottom: !Theme.top && !Theme.vertical
    anchors.left: !Theme.vertical || Theme.barPos === "left"
    anchors.right: Theme.barPos === "right"
    // the bar's exclusive zone already keeps us off it; 6px more
    margins.top: Theme.vertical ? Math.max(8, Math.min(modelData.height - implicitHeight - 8, Math.round(along - implicitHeight / 2))) : 6
    margins.bottom: 6
    margins.left: Theme.vertical ? 6 : Math.max(8, Math.min(modelData.width - implicitWidth - 8, Math.round(along - implicitWidth / 2)))
    margins.right: 6
    exclusionMode: ExclusionMode.Normal
    color: "transparent"
    implicitWidth: frame.implicitWidth
    implicitHeight: frame.implicitHeight
    WlrLayershell.namespace: "saltator-activity"
    WlrLayershell.layer: WlrLayer.Overlay
    // typing a username needs the keyboard; otherwise only when clicked into (Esc closes)
    WlrLayershell.keyboardFocus: !visible ? WlrKeyboardFocus.None : editUser ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.OnDemand
    Connections {
        target: Theme
        function onOpenChanged() { if (Theme.open !== "") pop.visible = false; }   // another popup took over
    }

    readonly property int cell: 11
    readonly property int gap: 3
    readonly property int step: cell + gap
    readonly property var weeks: act?.weeks ?? []
    readonly property string avatar: source === "github" ? (act?.avatar ?? "") : (Theme.settings.activity_avatar || "")
    readonly property string name: source === "github" ? (ghUser || "github") : (Quickshell.env("USER") || "me")

    function mix(a, b, t) { a = Qt.color(a); b = Qt.color(b); return Qt.rgba(a.r + (b.r - a.r) * t, a.g + (b.g - a.g) * t, a.b + (b.b - a.b) * t, 1); }
    function levelColor(l) {
        return l <= 0 ? Theme.c.bg_alt : mix(Theme.c.dim, l >= 4 ? Theme.c.bright : Theme.c.fg, (l - 1) / 3 * 0.85 + 0.15);
    }
    function hm(min) {
        const h = Math.floor(min / 60), m = min % 60;
        return h ? h + "h" + (m ? " " + m + "m" : "") : m + "m";
    }
    function amount(n) {
        return source === "local" ? (n ? hm(n) + " on" : "off")
                                  : (n ? n : "no") + " contribution" + (n === 1 ? "" : "s");
    }
    function dayName(iso) { return Qt.formatDate(new Date(iso + "T12:00:00"), "ddd d MMM yyyy"); }
    readonly property string summary: !act || act.error ? "" : source === "local"
        ? Math.round(act.total / 60) + "h of PC time in the last year"
        : act.total + " contributions in the last year"
    // month label at the first column whose Sunday starts a new month
    readonly property var months: {
        const out = [];
        let prev = -1, lastCol = -9;
        for (let w = 0; w < weeks.length; w++) {
            const c = weeks[w][0];
            if (!c) continue;
            const m = Number(c.d.slice(5, 7));
            if (m !== prev && w - lastCol >= 3) { out.push({ col: w, name: Qt.locale("en_US").monthName(m - 1, Locale.ShortFormat) }); lastCol = w; }
            prev = m;
        }
        return out;
    }

    component T: GradText {
        font.family: Theme.font
        font.pixelSize: 13
        color: Theme.c.fg
    }

    Rectangle {
        id: frame
        focus: true
        Keys.onEscapePressed: pop.visible = false
        implicitWidth: col.implicitWidth + 24
        implicitHeight: col.implicitHeight + 24
        color: Theme.c.outer

        Rectangle {
            anchors.fill: parent
            anchors.margins: 2
            color: Theme.c.bg
            border.width: 2
            border.color: Theme.c.fg

            Column {
                id: col
                x: 10; y: 10
                spacing: 10

                // ---- header: pfp, name, total, source switch
                Item {
                    width: graph.width
                    height: 56

                    Rectangle {
                        id: pfp
                        width: 56; height: 56
                        color: Theme.c.bg_alt
                        border.width: 2
                        border.color: Theme.c.fg
                        Image {
                            id: img
                            anchors.fill: parent
                            anchors.margins: 2
                            source: pop.avatar ? "file://" + pop.avatar : ""
                            sourceSize.width: 104
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                            cache: false
                        }
                        T {
                            visible: img.status !== Image.Ready
                            anchors.centerIn: parent
                            raw: pop.name.charAt(0).toUpperCase()
                            font.pixelSize: 26
                            font.bold: true
                        }
                        MouseArea {
                            id: pfpArea
                            anchors.fill: parent
                            enabled: pop.source === "local"
                            hoverEnabled: true
                            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                            onClicked: pick.running = true
                        }
                        Rectangle {
                            visible: pfpArea.containsMouse
                            anchors.bottom: parent.bottom; anchors.left: parent.left; anchors.right: parent.right
                            anchors.margins: 2
                            height: 15
                            color: Theme.c.fg
                            GradText { anchors.centerIn: parent; raw: "pick"; font.family: Theme.font; font.pixelSize: 13; color: Theme.c.bg }
                        }
                    }

                    Column {
                        anchors.left: pfp.right; anchors.leftMargin: 12
                        anchors.verticalCenter: pfp.verticalCenter
                        spacing: 4
                        T { raw: pop.name; font.bold: true; font.pixelSize: 26 }
                        T {
                            raw: pop.loading && !pop.act ? "loading..." : pop.act?.error ? pop.act.error : pop.summary
                            color: pop.act?.error ? Theme.c.bright : Theme.c.mid
                        }
                    }

                    Row {
                        anchors.right: parent.right
                        anchors.top: parent.top
                        spacing: 4
                        Block { text: "LOCAL"; on: pop.source === "local"; onClicked: Theme.set("activity_source", "local") }
                        Block { text: "GITHUB"; on: pop.source === "github"; onClicked: Theme.set("activity_source", "github") }
                        Block { text: "x"; pad: 5; onClicked: pop.visible = false }
                    }
                    Row {
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        spacing: 4
                        visible: pop.source === "github"
                        Field {
                            id: userField
                            visible: pop.editUser
                            width: 180
                            placeholder: "github username"
                            onAccepted: { Theme.set("activity_github", text.trim()); pop.editUser = false; }
                            onEscaped: { if (pop.ghUser) pop.editUser = false; else pop.visible = false; }
                            onVisibleChanged: if (visible) { text = pop.ghUser; focusIn(); }
                        }
                        Block {
                            text: pop.editUser ? "ok" : "user..."
                            onClicked: {
                                if (pop.editUser) { Theme.set("activity_github", userField.text.trim()); pop.editUser = false; }
                                else pop.editUser = true;
                            }
                        }
                    }
                }

                // ---- the grid: month labels on top, Mon/Wed/Fri on the left
                Item {
                    id: graph
                    readonly property int lpad: 34
                    width: lpad + 53 * pop.step - pop.gap
                    height: 18 + 7 * pop.step - pop.gap

                    Repeater {
                        model: pop.months
                        T { required property var modelData; x: graph.lpad + modelData.col * pop.step; y: 0; raw: modelData.name; color: Theme.c.mid }
                    }
                    Repeater {
                        model: [[1, "Mon"], [3, "Wed"], [5, "Fri"]]
                        T {
                            required property var modelData
                            y: 18 + modelData[0] * pop.step + (pop.cell - height) / 2
                            raw: modelData[1]; color: Theme.c.mid
                        }
                    }
                    Repeater {
                        model: pop.weeks.length
                        Column {
                            id: wk
                            required property int index
                            x: graph.lpad + index * pop.step
                            y: 18
                            spacing: pop.gap
                            Repeater {
                                model: pop.weeks[wk.index]
                                Rectangle {
                                    required property var modelData
                                    width: pop.cell; height: pop.cell
                                    visible: modelData !== null
                                    color: pop.levelColor(modelData?.l ?? 0)
                                    border.width: dayArea.containsMouse ? 1 : 0
                                    border.color: Theme.c.bright
                                    MouseArea {
                                        id: dayArea
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        onContainsMouseChanged: if (containsMouse && parent.modelData)
                                            pop.hover = pop.amount(parent.modelData.n) + " on " + pop.dayName(parent.modelData.d)
                                    }
                                }
                            }
                        }
                    }
                    T {
                        visible: !pop.weeks.length
                        anchors.centerIn: parent
                        raw: pop.source === "github" && !pop.ghUser ? "type a github username above" : pop.loading ? "loading..." : ""
                        color: Theme.c.mid
                    }
                }

                // ---- footer: hovered day, legend
                Item {
                    width: graph.width
                    height: 16
                    T { x: graph.lpad; raw: pop.hover || (pop.source === "local" ? "hover a day · click pfp to change it" : "hover a day"); color: Theme.c.mid }
                    Row {
                        anchors.right: parent.right
                        spacing: pop.gap
                        T { raw: "less "; color: Theme.c.mid }
                        Repeater {
                            model: 5
                            Rectangle {
                                required property int index
                                anchors.verticalCenter: parent.verticalCenter
                                width: pop.cell; height: pop.cell
                                color: pop.levelColor(index)
                            }
                        }
                        T { raw: " more"; color: Theme.c.mid }
                    }
                }
            }
        }
    }
}
