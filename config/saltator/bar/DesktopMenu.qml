// right-click on empty desktop -> small menu (wallpaper, settings, edit widgets) at the cursor
// opened by Desktop.qml's full-screen bottom window, which only gets clicks that land on bare wallpaper
import QtQuick
import Quickshell

PopupWindow {
    id: menu

    required property var host
    property string output: ""

    function popupAt(x, y) {
        // keep the menu on screen near the edges
        anchor.rect.x = Math.min(x, host.width - implicitWidth - 4);
        anchor.rect.y = Math.min(y, host.height - implicitHeight - 4);
        visible = true;
    }
    function run(f) { visible = false; f(); }

    anchor.window: host
    anchor.edges: Edges.Top | Edges.Left
    anchor.gravity: Edges.Bottom | Edges.Right
    grabFocus: true
    color: "transparent"
    implicitWidth: 200
    implicitHeight: frame.implicitHeight

    Rectangle {
        id: frame
        anchors.fill: parent
        implicitHeight: col.implicitHeight + 24
        color: Theme.c.outer

        Rectangle {
            anchors.fill: parent
            anchors.margins: 2
            color: Theme.c.bg
            border.width: 2
            border.color: Theme.c.fg

            Column {
                id: col
                x: 10; y: 10
                width: parent.width - 20
                spacing: 4

                GradText {
                    raw: "DESKTOP"
                    font.family: Theme.font
                    font.pixelSize: 13
                    font.letterSpacing: 2
                    color: Theme.c.mid
                    bottomPadding: 2
                }
                Block {
                    width: parent.width
                    text: "edit widgets"
                    onClicked: menu.run(() => Theme.deskEdit = true)
                }
                Block {
                    width: parent.width
                    text: "wallpaper"
                    onClicked: menu.run(() => Theme.toggle("wall", menu.output))
                }
                Block {
                    width: parent.width
                    text: "settings"
                    onClicked: menu.run(() => { Theme.settingsPage = "bar"; Theme.settingsOpen = true; })
                }
                Block {
                    width: parent.width
                    text: "apps"
                    onClicked: menu.run(() => { Theme.launcherMode = ""; Theme.toggle("launcher", menu.output); })
                }
            }
        }
    }
}
