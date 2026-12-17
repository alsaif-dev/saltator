// notification popups, top right of the focused output, newest on top
import QtQuick
import Quickshell
import Quickshell.Wayland

PanelWindow {
    id: win

    required property var modelData
    property bool focused: false
    screen: modelData
    visible: focused && Notifs.popups.length > 0 && Theme.open !== "notifs"

    anchors.top: true
    anchors.right: true
    margins.top: 12
    margins.right: 12
    implicitWidth: 380
    implicitHeight: Math.max(1, col.implicitHeight)
    color: "transparent"
    exclusiveZone: 0
    WlrLayershell.namespace: "saltator-notifications"
    WlrLayershell.layer: WlrLayer.Overlay

    Column {
        id: col
        width: parent.width
        spacing: 8
        Repeater {
            model: Notifs.popups
            NotifCard {
                required property var modelData
                notif: modelData
                popup: true
                width: col.width
            }
        }
    }
}
