// one notification as a blocky card; `popup` adds a timeout bar (paused on hover) and shorter body
import QtQuick
import Quickshell
import Quickshell.Widgets
import Quickshell.Services.Notifications

Rectangle {
    id: card

    required property var notif
    property bool popup: false

    readonly property bool critical: notif?.urgency === NotificationUrgency.Critical
    readonly property int timeout: critical ? 0
        : notif?.expireTimeout > 0 ? notif.expireTimeout * 1000
        : notif?.urgency === NotificationUrgency.Low ? 3000 : 6000
    readonly property var actions: (notif?.actions ?? []).filter(a => a.identifier !== "default" && a.text)

    implicitHeight: body.implicitHeight + 24 + (popup && timeout ? 3 : 0)
    color: Theme.c.outer

    Rectangle {
        anchors.fill: parent
        anchors.margins: 2
        color: card.critical ? Theme.c.bg_alt : Theme.c.bg
        border.width: 2
        border.color: card.critical ? Theme.c.bright : Theme.c.fg

        // counts hover over the buttons too, so the timeout stays paused
        HoverHandler { id: hover }
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
            cursorShape: Qt.PointingHandCursor
            // left: default action, middle/right: get rid of it
            onClicked: m => m.button === Qt.LeftButton ? Notifs.activate(card.notif)
                : card.popup && m.button === Qt.RightButton ? Notifs.hide(card.notif)
                : Notifs.dismiss(card.notif)
        }

        Column {
            id: body
            x: 12; y: 10
            width: parent.width - 24
            spacing: 6

            // app line: icon, NAME, age, x
            Item {
                width: parent.width
                height: 16
                Row {
                    spacing: 6
                    anchors.verticalCenter: parent.verticalCenter
                    IconImage {
                        visible: !!card.notif?.appIcon
                        implicitSize: 14
                        source: card.notif?.appIcon ? Quickshell.iconPath(card.notif.appIcon, true) : ""
                        anchors.verticalCenter: parent.verticalCenter
                    }
                    GradText {
                        raw: (card.notif?.appName || "notification").toUpperCase() + (card.critical ? "  !" : "")
                        font.family: Theme.font; font.pixelSize: 13; font.letterSpacing: 2
                        color: card.critical ? Theme.c.bright : Theme.c.mid
                    }
                }
                Row {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 6
                    GradText {
                        anchors.verticalCenter: parent.verticalCenter
                        raw: card.notif ? Notifs.ago(card.notif) : ""
                        font.family: Theme.font; font.pixelSize: 13; color: Theme.c.dim
                    }
                    Block { text: "x"; pad: 5; onClicked: Notifs.dismiss(card.notif) }
                }
            }

            Row {
                width: parent.width
                spacing: 10
                Rectangle {
                    id: imgBox
                    visible: !!card.notif?.image
                    width: 48; height: 48
                    color: Theme.c.bg_alt
                    border.width: 1
                    border.color: Theme.c.fg
                    Image {
                        anchors.fill: parent
                        anchors.margins: 1
                        source: card.notif?.image ?? ""
                        fillMode: Image.PreserveAspectCrop
                        sourceSize.width: 96
                        sourceSize.height: 96
                        asynchronous: true
                    }
                }
                Column {
                    width: parent.width - (imgBox.visible ? 58 : 0)
                    spacing: 3
                    GradText {
                        width: parent.width
                        elide: Text.ElideRight
                        raw: card.notif?.summary ?? ""
                        font.family: Theme.font; font.pixelSize: 13; font.bold: true
                        color: Theme.c.bright
                    }
                    GradText {
                        visible: !!text
                        width: parent.width
                        wrapMode: Text.Wrap
                        maximumLineCount: card.popup ? 4 : 8
                        elide: Text.ElideRight
                        textFormat: Text.StyledText
                        linkColor: Theme.c.bright
                        onLinkActivated: l => Qt.openUrlExternally(l)
                        raw: (card.notif?.body ?? "").replace(/\n/g, "<br>")
                        font.family: Theme.font; font.pixelSize: 13
                        color: Theme.c.fg
                    }
                }
            }

            Flow {
                visible: card.actions.length > 0
                width: parent.width
                spacing: 4
                Repeater {
                    model: card.actions
                    Block {
                        required property var modelData
                        text: modelData.text
                        onClicked: {
                            // invoking can close the notification and destroy this card, so grab it first
                            const n = card.notif;
                            modelData.invoke();
                            if (n && !n.resident) Notifs.dismiss(n);
                        }
                    }
                }
            }
        }

        // time left; runs out -> back into history
        Rectangle {
            id: bar
            visible: card.popup && card.timeout > 0
            anchors.bottom: parent.bottom
            anchors.left: parent.left
            anchors.margins: 2
            height: 3
            color: Theme.c.fg
            width: parent.width - 4
            NumberAnimation on width {
                running: bar.visible
                paused: running && hover.hovered
                from: card.width - 8
                to: 0
                duration: card.timeout
                onFinished: Notifs.hide(card.notif)
            }
        }
    }
}
