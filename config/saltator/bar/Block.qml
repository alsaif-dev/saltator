// blocky clickable label: inverted when `on`, outlined on hover
import QtQuick

Rectangle {
    id: block

    property string text: ""
    property bool on: false
    property bool dimmed: false
    property int pad: 8
    signal clicked()
    signal wheel(int delta)

    implicitWidth: label.implicitWidth + pad * 2
    implicitHeight: label.implicitHeight + 6
    color: on ? Theme.c.fg : "transparent"
    border.width: area.containsMouse && !on ? 1 : 0
    border.color: Theme.c.fg

    GradText {
        id: label
        anchors.verticalCenter: parent.verticalCenter
        x: block.pad
        width: block.width - block.pad * 2
        elide: Text.ElideRight
        raw: block.text
        font.family: Theme.font
        font.pixelSize: 13
        color: block.on ? Theme.c.bg : (block.dimmed ? Theme.c.dim : Theme.c.fg)
    }

    MouseArea {
        id: area
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: block.clicked()
        onWheel: w => block.wheel(w.angleDelta.y)
    }
}
