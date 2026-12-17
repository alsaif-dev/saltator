// keyboard hint: [key] label
import QtQuick

Row {
    property string k: ""
    property string label: ""
    spacing: 5
    Rectangle {
        width: keyText.implicitWidth + 8; height: 18
        color: "transparent"; border.width: 1; border.color: Theme.c.dim
        Text { id: keyText; anchors.centerIn: parent; text: parent.parent.k; font.family: Theme.font; font.pixelSize: 11; color: Theme.c.fg }
    }
    Text { anchors.verticalCenter: parent.verticalCenter; text: parent.label; font.family: Theme.font; font.pixelSize: 12; color: Theme.c.dim }
}
