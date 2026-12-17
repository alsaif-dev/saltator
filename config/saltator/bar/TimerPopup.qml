// timers & reminders popup, opened by clicking the desktop clock (or `saltator timer`), sits beside the desktop cards
import QtQuick
import Quickshell
import Quickshell.Wayland

PanelWindow {
    id: win

    required property var modelData
    screen: modelData
    visible: Theme.open === "timer" && Theme.output === modelData.name

    // beside the desktop clock card
    readonly property var beside: Theme.deskBeside("clock")
    anchors.top: true
    anchors.left: beside.left
    anchors.right: !beside.left
    margins.top: beside.top
    margins.left: beside.margin
    margins.right: beside.margin
    implicitWidth: 400
    implicitHeight: frame.implicitHeight
    color: "transparent"
    exclusiveZone: 0
    WlrLayershell.namespace: "saltator-timer"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: visible ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    onVisibleChanged: if (visible) { what.clear(); when.clear(); when.focusIn(); error = ""; }
    property string error: ""

    function submit() {
        if (!when.text.trim()) { when.focusIn(); return; }
        if (!Agenda.addReminder(what.text.trim(), when.text)) { error = "can't read \"" + when.text + "\""; return; }
        error = "";
        what.clear(); when.clear();
        when.focusIn();
    }

    component Heading: GradText {
        font.family: Theme.font
        font.pixelSize: 13
        font.letterSpacing: 2
        color: Theme.c.mid
    }

    Rectangle {
        id: frame
        anchors.fill: parent
        implicitHeight: body.implicitHeight + 32
        color: Theme.c.outer
        Keys.onEscapePressed: Theme.open = ""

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

                Item {
                    width: parent.width; height: 22
                    Heading { anchors.verticalCenter: parent.verticalCenter; raw: "TIMERS & REMINDERS" }
                    Block { anchors.right: parent.right; text: "x"; pad: 5; onClicked: Theme.open = "" }
                }

                // ---- quick timers (label from the "what" field if filled)
                Row {
                    width: parent.width; spacing: 4
                    Repeater {
                        model: [1, 5, 10, 15, 25, 30, 60]
                        Block {
                            required property int modelData
                            width: (body.width - 24) / 7
                            text: modelData < 60 ? modelData + "m" : modelData / 60 + "h"
                            onClicked: { Agenda.addTimer(modelData, what.text.trim()); what.clear(); }
                        }
                    }
                }

                // ---- custom: what + when
                Row {
                    width: parent.width; spacing: 4
                    Field {
                        id: what
                        width: parent.width - 120 - 8 - 44
                        placeholder: "what (optional)"
                        onAccepted: win.submit()
                        onEscaped: Theme.open = ""
                    }
                    Field {
                        id: when
                        width: 120
                        placeholder: "when"
                        onAccepted: win.submit()
                        onEscaped: Theme.open = ""
                    }
                    Block { width: 44; text: "ADD"; onClicked: win.submit() }
                }
                GradText {
                    width: parent.width
                    wrapMode: Text.WordWrap
                    raw: win.error || "when: 25 · 1h30 · 90s · 18:30 · tmr 9:00 · 3.12 14:00"
                    font.family: Theme.font; font.pixelSize: 13
                    color: win.error ? Theme.c.bright : Theme.c.dim
                }

                // ---- ringing (fired, still listed): snooze / dismiss
                Item { width: 1; height: 2; visible: Agenda.rung.length > 0 }
                Item {
                    visible: Agenda.rung.length > 0
                    width: parent.width; height: 18
                    Heading { raw: "DONE" }
                    Block { anchors.right: parent.right; text: "CLEAR"; onClicked: Agenda.clearRung() }
                }
                Repeater {
                    model: Agenda.rung
                    Row {
                        required property var modelData
                        width: body.width; spacing: 4
                        GradText {
                            width: parent.width - 4 * 2 - 40 - 24
                            anchors.verticalCenter: parent.verticalCenter
                            elide: Text.ElideRight
                            raw: Agenda.clock(modelData.due) + "  " + modelData.text
                            font.family: Theme.font; font.pixelSize: 13; color: Theme.c.dim
                            font.strikeout: true
                        }
                        Block { width: 40; text: "+5"; onClicked: Agenda.snooze(modelData.id, 5) }
                        Block { width: 24; text: "x"; pad: 5; onClicked: Agenda.remove(modelData.id) }
                    }
                }

                // ---- running, soonest first
                Item { width: 1; height: 2 }
                Heading { raw: Agenda.running.length ? "RUNNING" : "NOTHING RUNNING" }
                Repeater {
                    model: Agenda.running
                    Row {
                        required property var modelData
                        width: body.width; spacing: 8
                        GradText {
                            width: 84
                            anchors.verticalCenter: parent.verticalCenter
                            raw: Agenda.left(modelData.due)
                            font.family: Theme.font; font.pixelSize: 13; font.bold: true; color: Theme.c.bright
                        }
                        GradText {
                            width: parent.width - 84 - 8 * 2 - 24
                            anchors.verticalCenter: parent.verticalCenter
                            elide: Text.ElideRight
                            raw: modelData.text + "  ·  " + Agenda.clock(modelData.due)
                            font.family: Theme.font; font.pixelSize: 13; color: Theme.c.fg
                        }
                        Block { width: 24; text: "x"; pad: 5; onClicked: Agenda.remove(modelData.id) }
                    }
                }
            }
        }
    }
}
