// calendar day popup, opened by clicking a day on the desktop calendar (or `saltator cal [YYYY-MM-DD]`):
// tasks for that day (optional time -> rings like a reminder), jewish + international holidays (cal.py)
import QtQuick
import Quickshell
import Quickshell.Wayland

PanelWindow {
    id: win

    required property var modelData
    screen: modelData
    visible: Theme.open === "cal" && Theme.output === modelData.name

    // beside the desktop calendar card
    readonly property var beside: Theme.deskBeside("calendar")
    anchors.top: true
    anchors.left: beside.left
    anchors.right: !beside.left
    margins.top: beside.top
    margins.left: beside.margin
    margins.right: beside.margin
    implicitWidth: 440
    implicitHeight: frame.implicitHeight
    color: "transparent"
    exclusiveZone: 0
    WlrLayershell.namespace: "saltator-cal"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: visible ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    readonly property string date: Theme.calDate || Agenda.iso(new Date())
    readonly property var day: Agenda.fromIso(date)
    readonly property var all: Agenda.dayItems(date)
    readonly property var holidays: all
    readonly property var tasks: { Agenda.items; return Agenda.tasksOn(date); }

    onVisibleChanged: if (visible) { task.clear(); time.clear(); task.focusIn(); }

    function step(d) {
        const n = Agenda.fromIso(date);
        n.setDate(n.getDate() + d);
        Theme.calDate = Agenda.iso(n);
    }
    function submit() {
        if (!task.text.trim()) return;
        Agenda.addTask(date, task.text.trim(), time.text);
        task.clear(); time.clear();
        task.focusIn();
    }

    component Heading: GradText {
        font.family: Theme.font
        font.pixelSize: 13
        font.letterSpacing: 2
        color: Theme.c.mid
    }
    component Small: GradText {
        font.family: Theme.font; font.pixelSize: 13; color: Theme.c.dim
    }

    Rectangle {
        id: frame
        anchors.fill: parent
        implicitHeight: body.implicitHeight + 32
        color: Theme.c.outer

        Rectangle {
            anchors.fill: parent
            anchors.margins: 2
            color: Theme.c.bg
            border.width: 2
            border.color: Theme.c.fg

            Column {
                id: body
                x: 14; y: 14
                width: parent.width - 28
                spacing: 8

                // ---- header: day navigation
                Item {
                    width: parent.width; height: 22
                    Row {
                        spacing: 4
                        Block { text: "<"; pad: 6; onClicked: win.step(-1) }
                        GradText {
                            width: 230
                            anchors.verticalCenter: parent.verticalCenter
                            horizontalAlignment: Text.AlignHCenter
                            raw: Qt.formatDate(win.day, "dddd dd.MM.yyyy").toUpperCase()
                            font.family: Theme.font; font.pixelSize: 13; font.bold: true; color: Theme.c.bright
                        }
                        Block { text: ">"; pad: 6; onClicked: win.step(1) }
                    }
                    Row {
                        anchors.right: parent.right
                        spacing: 4
                        Block {
                            text: "TODAY"
                            dimmed: win.date === Agenda.iso(new Date())
                            onClicked: Theme.calDate = Agenda.iso(new Date())
                        }
                        Block { text: "x"; pad: 5; onClicked: Theme.open = "" }
                    }
                }
                Small { raw: Agenda.cal.hebdate?.[win.date] ?? ""; visible: !!text }

                // ---- tasks
                Item { width: 1; height: 2 }
                Heading { raw: "TASKS" }
                Repeater {
                    model: win.tasks
                    Row {
                        required property var modelData
                        width: body.width; spacing: 6
                        Block {
                            width: 40; pad: 8
                            text: modelData.done ? "[x]" : "[ ]"
                            on: modelData.done
                            onClicked: Agenda.toggleDone(modelData.id)
                        }
                        GradText {
                            width: parent.width - 40 - 24 - 12
                            anchors.verticalCenter: parent.verticalCenter
                            elide: Text.ElideRight
                            raw: (modelData.due ? Qt.formatDateTime(new Date(modelData.due), "HH:mm") + "  " : "") + modelData.text
                            font.family: Theme.font; font.pixelSize: 13
                            font.strikeout: modelData.done
                            color: modelData.done ? Theme.c.dim : Theme.c.fg
                        }
                        Block { width: 24; text: "x"; pad: 5; onClicked: Agenda.remove(modelData.id) }
                    }
                }
                Row {
                    width: parent.width; spacing: 4
                    Field {
                        id: task
                        width: parent.width - 70 - 44 - 8
                        placeholder: "add a task..."
                        onAccepted: win.submit()
                        onEscaped: Theme.open = ""
                        Keys.onUpPressed: win.step(-1)
                        Keys.onDownPressed: win.step(1)
                    }
                    Field {
                        id: time
                        width: 70
                        placeholder: "18:30"
                        onAccepted: win.submit()
                        onEscaped: Theme.open = ""
                    }
                    Block { width: 44; text: "ADD"; onClicked: win.submit() }
                }

                // ---- holidays
                Item { width: 1; height: 2; visible: win.holidays.length > 0 }
                Heading { raw: "HOLIDAYS"; visible: win.holidays.length > 0 }
                Repeater {
                    model: win.holidays
                    Item {
                        required property var modelData
                        width: body.width; height: 18
                        GradText {
                            width: parent.width * 0.62
                            anchors.verticalCenter: parent.verticalCenter
                            elide: Text.ElideRight
                            raw: (modelData.kind === "jewish" ? "✡ " : "◆ ") + modelData.title
                            font.family: Theme.font; font.pixelSize: 13
                            font.bold: !!modelData.hot
                            color: modelData.hot ? Theme.c.bright : Theme.c.fg
                        }
                        GradText {
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            raw: modelData.sub || ""
                            font.pixelSize: 13; color: Theme.c.mid
                        }
                    }
                }
            }
        }
    }
}
