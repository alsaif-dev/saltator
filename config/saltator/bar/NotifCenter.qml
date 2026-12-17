// notification history next to the bar: DND, clear, every card (Mod+N / `saltator notifs` / bar NOTE widget)
import QtQuick
import Quickshell
import Quickshell.Wayland

PanelWindow {
    id: win

    required property var modelData
    required property int barWidth
    screen: modelData
    visible: Theme.open === "notifs" && Theme.output === modelData.name
    onVisibleChanged: if (visible) Notifs.unread = 0

    // next to the bar's right end; with a side bar, at the bottom beside it
    anchors.bottom: !Theme.top
    anchors.top: Theme.top
    anchors.right: Theme.barPos !== "left"
    anchors.left: Theme.barPos === "left"
    margins.bottom: 8
    margins.top: 8
    margins.left: 8
    margins.right: Theme.vertical ? 8 : Math.max(8, Math.round((modelData.width - barWidth) / 2))
    implicitWidth: 400
    implicitHeight: Math.min(Math.round(modelData.height * 0.75), Math.max(list.contentHeight, 24) + 56)
    color: "transparent"
    exclusiveZone: 0
    WlrLayershell.namespace: "saltator-notifcenter"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: visible ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

    Rectangle {
        anchors.fill: parent
        color: Theme.c.outer
        focus: true
        Keys.onEscapePressed: Theme.open = ""

        Rectangle {
            anchors.fill: parent
            anchors.margins: 2
            color: Theme.c.bg
            border.width: 2
            border.color: Theme.c.fg

            Item {
                id: head
                x: 14; y: 12
                width: parent.width - 28
                height: 22
                GradText {
                    anchors.verticalCenter: parent.verticalCenter
                    raw: "NOTIFICATIONS" + (Notifs.list.length ? "  (" + Notifs.list.length + ")" : "")
                    font.family: Theme.font; font.pixelSize: 13; font.letterSpacing: 2
                    color: Theme.c.mid
                }
                Row {
                    anchors.right: parent.right
                    spacing: 4
                    Block { text: Notifs.dnd ? "DND ON" : "DND"; on: Notifs.dnd; onClicked: Notifs.toggleDnd() }
                    Block { text: "CLEAR"; dimmed: !Notifs.list.length; onClicked: Notifs.clear() }
                    Block { text: "x"; pad: 5; onClicked: Theme.open = "" }
                }
            }

            ListView {
                id: list
                x: 10
                anchors.top: head.bottom
                anchors.topMargin: 10
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 10
                width: parent.width - 20
                clip: true
                spacing: 6
                boundsBehavior: Flickable.StopAtBounds
                model: Notifs.list.slice().reverse()
                delegate: NotifCard {
                    required property var modelData
                    notif: modelData
                    width: list.width
                }
                GradText {
                    visible: list.count === 0
                    x: 4
                    raw: Notifs.dnd ? "nothing here. do not disturb is on." : "nothing here."
                    font.family: Theme.font; font.pixelSize: 13; color: Theme.c.dim
                }
            }
        }
    }
}
