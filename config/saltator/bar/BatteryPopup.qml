// click the bar battery: every device with a battery (Batteries.qml), a meter each
import QtQuick
import Quickshell
import Quickshell.Wayland

PanelWindow {
    id: pop

    required property var modelData
    screen: modelData

    property int along: 0   // popup centre along the bar, in screen px

    // win = the bar window, pos = where along it (x, or y on a side bar); clicking again closes
    function openAt(win, pos) {
        if (visible) { visible = false; return; }
        along = Theme.vertical ? (modelData.height - win.height) / 2 + pos : (modelData.width - win.width) / 2 + pos;
        visible = true;
    }

    visible: false
    anchors.top: Theme.top || Theme.vertical
    anchors.bottom: !Theme.top && !Theme.vertical
    anchors.left: !Theme.vertical || Theme.barPos === "left"
    anchors.right: Theme.barPos === "right"
    margins.top: Theme.vertical ? Math.max(8, Math.min(modelData.height - implicitHeight - 8, Math.round(along - implicitHeight / 2))) : 6
    margins.bottom: 6
    margins.left: Theme.vertical ? 6 : Math.max(8, Math.min(modelData.width - implicitWidth - 8, Math.round(along - implicitWidth / 2)))
    margins.right: 6
    exclusionMode: ExclusionMode.Normal
    color: "transparent"
    implicitWidth: frame.implicitWidth
    implicitHeight: frame.implicitHeight
    WlrLayershell.namespace: "saltator-battery"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: visible ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
    Connections {
        target: Theme
        function onOpenChanged() { if (Theme.open !== "") pop.visible = false; }   // another popup took over
        // `saltator batteries`: centered on the bar of that output
        function onBatteryReqChanged() {
            if (Theme.batteryReq.split("|")[0] !== pop.modelData.name) return;
            if (pop.visible) { pop.visible = false; return; }
            pop.along = (Theme.vertical ? pop.modelData.height : pop.modelData.width) / 2;
            pop.visible = true;
        }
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
        implicitWidth: 360
        implicitHeight: col.implicitHeight + 24
        color: Theme.c.outer

        Rectangle {
            anchors.fill: parent
            anchors.margins: 2
            color: Theme.c.bg
            border.width: 2
            border.color: Theme.c.fg
        }

        Column {
            id: col
            x: 18; y: 16
            width: parent.width - 36
            spacing: 10

            Item {
                width: parent.width
                height: 18
                T {
                    raw: "BATTERIES"
                    font.bold: true; font.letterSpacing: 3
                    color: Theme.c.bright
                }
                T {
                    anchors.right: parent.right
                    raw: Batteries.devices.length + (Batteries.devices.length === 1 ? " device" : " devices")
                    color: Theme.c.dim
                }
            }

            T {
                visible: Batteries.devices.length === 0 && Batteries.denied.length === 0
                width: parent.width
                wrapMode: Text.WordWrap
                raw: "no batteries found. wireless mice, keyboards, gamepads and headsets show up here once they report one."
                color: Theme.c.dim
            }
            // found, but not allowed to ask them yet
            T {
                visible: Batteries.denied.length > 0
                width: parent.width
                wrapMode: Text.WordWrap
                raw: "found " + Batteries.denied.join(", ") + ". run `saltator battery-access` once (asks for your password) to read their batteries."
                color: Theme.c.bright
            }

            Repeater {
                model: Batteries.devices
                Column {
                    id: dev
                    required property var modelData
                    readonly property bool low: modelData.pct <= 15 && !modelData.charging
                    width: col.width
                    spacing: 4

                    Item {
                        width: parent.width
                        height: 20
                        // kind tag, inverted like a placed chip
                        Rectangle {
                            id: tag
                            width: Math.max(52, tagText.implicitWidth + 12)
                            height: 18
                            anchors.verticalCenter: parent.verticalCenter
                            color: dev.low ? Theme.c.bright : Theme.c.fg
                            T {
                                id: tagText
                                anchors.centerIn: parent
                                raw: dev.modelData.kind
                                grad: false
                                color: Theme.c.bg
                            }
                        }
                        T {
                            anchors.left: tag.right
                            anchors.leftMargin: 10
                            anchors.right: pctText.left
                            anchors.rightMargin: 10
                            anchors.verticalCenter: parent.verticalCenter
                            elide: Text.ElideRight
                            raw: dev.modelData.name
                            color: Theme.c.bright
                        }
                        T {
                            id: pctText
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            raw: dev.modelData.pct + "%" + (dev.modelData.charging ? "+" : "")
                            font.bold: dev.low
                            color: dev.low ? Theme.c.bright : Theme.c.fg
                        }
                    }
                    Meter {
                        width: parent.width
                        height: 8
                        cells: 20
                        value: dev.modelData.pct / 100
                        enabled: false
                    }
                    T {
                        visible: !!text
                        raw: dev.modelData.charging ? "charging" + (dev.modelData.time ? "  ·  " + dev.modelData.time : "")
                           : dev.modelData.full ? "full"
                           : dev.low ? "low, charge it soon" + (dev.modelData.time ? "  ·  " + dev.modelData.time : "")
                           : dev.modelData.time
                        color: Theme.c.dim
                    }
                }
            }
        }
    }
}
