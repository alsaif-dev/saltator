// section title with a hairline running to the right edge
import QtQuick

Item {
    property string label: ""
    width: parent?.width ?? 0; height: 16
    GradText {
        id: hdrText
        anchors.verticalCenter: parent.verticalCenter
        raw: parent.label
        font.family: Theme.font; font.pixelSize: 13; font.letterSpacing: 2
        color: Theme.c.mid
    }
    Rectangle {
        anchors.left: hdrText.right; anchors.leftMargin: 10; anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        height: 1; color: Theme.c.dim; opacity: 0.6
    }
}
