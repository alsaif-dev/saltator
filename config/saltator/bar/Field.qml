// blocky one-line text input with a placeholder; Enter -> accepted()
import QtQuick

Rectangle {
    id: field

    property alias text: input.text
    property string placeholder: ""
    signal accepted()
    signal escaped()
    signal keyPressed(var event)   // every key before the input sees it; set event.accepted to swallow it

    function focusIn() { input.forceActiveFocus(); }
    function clear() { input.text = ""; }

    implicitHeight: 26
    color: Theme.c.bg_alt
    border.width: input.activeFocus ? 2 : 1
    border.color: Theme.c.fg

    TextInput {
        id: input
        anchors.fill: parent
        anchors.leftMargin: 8
        anchors.rightMargin: 8
        verticalAlignment: TextInput.AlignVCenter
        clip: true
        font.family: Theme.font; font.pixelSize: 13
        color: Theme.c.fg
        selectionColor: Theme.c.fg; selectedTextColor: Theme.c.bg
        selectByMouse: true
        onAccepted: field.accepted()
        Keys.onPressed: e => field.keyPressed(e)
        Keys.onEscapePressed: field.escaped()

        GradText {
            visible: !input.text
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width
            elide: Text.ElideRight
            raw: field.placeholder
            font: input.font
            color: Theme.c.dim
        }
    }
}
