// volume / brightness OSD above the bar on the focused output (Theme.osd, fed by shell.qml + `saltator bright`)
import QtQuick
import Quickshell
import Quickshell.Wayland

PanelWindow {
    id: osd

    required property var modelData
    required property bool focused
    screen: modelData
    visible: shown && focused

    property bool shown: false
    Connections {
        target: Theme
        function onOsdSerialChanged() { osd.shown = true; hide.restart(); }
    }
    Timer { id: hide; interval: 1400; onTriggered: osd.shown = false }

    anchors.bottom: !Theme.top
    anchors.top: Theme.top
    margins.bottom: Theme.vertical ? 40 : Theme.barGap + Theme.barThick + 12
    margins.top: Theme.vertical ? 40 : Theme.barGap + Theme.barThick + 12
    implicitWidth: 320
    implicitHeight: 40
    color: "transparent"
    exclusiveZone: 0
    WlrLayershell.namespace: "saltator-osd"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    mask: Region {}   // click-through

    // dark outer ring + light inner border, same as windows
    Rectangle {
        anchors.fill: parent
        color: Theme.c.outer
        Rectangle {
            anchors.fill: parent
            anchors.margins: 2
            color: Theme.c.bg
            border.width: 2
            border.color: Theme.c.fg

            Row {
                anchors.fill: parent
                anchors.leftMargin: 14
                anchors.rightMargin: 14
                spacing: 10
                GradText {
                    width: 44
                    anchors.verticalCenter: parent.verticalCenter
                    raw: Theme.osdKind === "bright" ? "BRT" : Theme.osdMuted ? "MUTE" : "VOL"
                    font.family: Theme.font; font.pixelSize: 13; font.bold: true; color: Theme.c.fg
                }
                Meter {
                    width: parent.width - 44 - 44 - 20
                    height: 12
                    anchors.verticalCenter: parent.verticalCenter
                    value: Math.min(1, Theme.osdValue / 100)
                    muted: Theme.osdMuted
                    enabled: false
                }
                GradText {
                    width: 44
                    anchors.verticalCenter: parent.verticalCenter
                    horizontalAlignment: Text.AlignRight
                    raw: Theme.osdValue + "%"
                    font.family: Theme.font; font.pixelSize: 13; color: Theme.c.fg
                }
            }
        }
    }
}
