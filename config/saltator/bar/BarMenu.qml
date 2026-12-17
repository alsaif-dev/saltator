// right-click menu on empty bar space: quick widget toggles + bar layout options
// (placing widgets in zones / reordering is in the settings app, "edit layout...")
import QtQuick
import Quickshell

PopupWindow {
    id: menu

    // grab = close on outside click; needs a real input event, so IPC opens it without
    // pos: where along the bar (x, or y on a side bar)
    function openAt(win, pos, grab = true) {
        grabFocus = grab;
        anchor.window = win;
        if (Theme.vertical) {
            anchor.rect.x = Theme.barPos === "left" ? win.width + 6 : -6;
            anchor.rect.y = pos;
        } else {
            anchor.rect.x = pos;
            anchor.rect.y = Theme.top ? win.height + 6 : -6;
        }
        visible = true;
    }

    // opens away from the bar
    readonly property int away: ({ top: Edges.Bottom, left: Edges.Right, right: Edges.Left })[Theme.barPos] ?? Edges.Top
    anchor.edges: away
    anchor.gravity: away
    grabFocus: true
    color: "transparent"
    implicitWidth: 330
    implicitHeight: frame.implicitHeight

    readonly property var groups: [
        { name: "MAIN", keys: ["workspaces", "media", "date", "clock", "tray", "notifs"] },
        { name: "SYSTEM", keys: ["cpu", "ram", "temp", "disk", "battery", "uptime"] },
        { name: "STATUS", keys: ["vol", "net", "bt", "panel", "launcher", "lock"] },
    ]

    component Heading: GradText {
        font.family: Theme.font
        font.pixelSize: 13
        font.letterSpacing: 2
        color: Theme.c.mid
    }

    component Choice: Row {
        id: choice
        property string label
        property string key
        property var options: []
        property var labels: options
        spacing: 4
        GradText {
            width: 74; anchors.verticalCenter: parent.verticalCenter
            raw: choice.label; font.family: Theme.font; font.pixelSize: 13; color: Theme.c.fg
        }
        Repeater {
            model: choice.options.length
            Block {
                required property int index
                text: choice.labels[index]
                on: (Theme.settings[choice.key] ?? choice.options[0]) === choice.options[index]
                onClicked: Theme.set(choice.key, choice.options[index])
            }
        }
    }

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
                spacing: 6

                Item {
                    width: parent.width; height: 18
                    Heading { anchors.verticalCenter: parent.verticalCenter; raw: "BAR" }
                    Block { anchors.right: parent.right; text: "x"; pad: 5; onClicked: menu.visible = false }
                }

                Repeater {
                    model: menu.groups
                    Column {
                        required property var modelData
                        width: col.width
                        spacing: 4
                        Heading { raw: modelData.name }
                        Flow {
                            width: parent.width
                            spacing: 4
                            Repeater {
                                model: modelData.keys
                                Block {
                                    required property string modelData
                                    width: Math.floor((col.width - 8) / 3)
                                    text: modelData
                                    on: Theme.widget(modelData)
                                    onClicked: Theme.setWidget(modelData, !Theme.widget(modelData))
                                }
                            }
                        }
                    }
                }

                Item { width: 1; height: 2 }
                Heading { raw: "LAYOUT" }
                Choice { label: "position"; key: "bar_position"; options: ["bottom", "top", "left", "right"] }
                Choice { label: "shape"; key: "bar_style"; options: ["strip", "islands", "pills"] }
                Choice { label: "length"; key: "bar_width"; options: ["narrow", "normal", "full"] }
                Choice { label: "gap"; key: "bar_floating"; options: [false, true]; labels: ["docked", "floating"] }
                Choice { label: "date"; key: "date_format"; options: ["dd.MM.yyyy", "ddd d MMM", "yyyy-MM-dd"]; labels: ["25.11", "Wed 25", "ISO"] }
                Choice { label: "seconds"; key: "clock_seconds"; options: [false, true]; labels: ["off", "on"] }

                Item { width: 1; height: 2 }
                Row {
                    spacing: 4
                    Block { text: "edit layout..."; onClicked: { menu.visible = false; Theme.settingsPage = "bar"; Theme.settingsOpen = true; } }
                    Block { text: "wallpaper..."; onClicked: { menu.visible = false; Theme.toggle("wall", menu.anchor.window.screen.name); } }
                }
            }
        }
    }
}
