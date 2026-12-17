// blocky right-click menu for a tray item: the app's own entries (submenus navigable) + RESTART / CLOSE
import QtQuick
import Quickshell

PopupWindow {
    id: menu

    property var item: null       // SystemTrayItem
    property var stack: []        // submenu handles we descended into

    function open(trayItem, anchorItem) {
        item = trayItem;
        stack = [];
        anchor.item = anchorItem;
        // side bar: clear the bar (the item sits somewhere inside it)
        const p = anchorItem.mapToItem(null, 0, 0);
        anchor.rect.x = Theme.barPos === "left" ? Theme.barThick - p.x + 6 : Theme.barPos === "right" ? -p.x - 6 : 0;
        anchor.rect.y = Theme.vertical ? 0 : Theme.top ? 28 : -6;
        visible = true;
    }
    function close() { visible = false; item = null; }

    // opens away from the bar
    readonly property int away: ({ top: Edges.Bottom, left: Edges.Right, right: Edges.Left })[Theme.barPos] ?? Edges.Top
    anchor.edges: away
    anchor.gravity: away
    grabFocus: true
    color: "transparent"
    implicitWidth: 240
    implicitHeight: frame.implicitHeight

    QsMenuOpener {
        id: opener
        menu: menu.stack.length ? menu.stack[menu.stack.length - 1] : (menu.item?.hasMenu ? menu.item.menu : null)
    }

    Rectangle {
        id: frame
        anchors.fill: parent
        implicitHeight: col.implicitHeight + 16
        color: Theme.c.outer

        Rectangle {
            anchors.fill: parent
            anchors.margins: 2
            color: Theme.c.bg
            border.width: 2
            border.color: Theme.c.fg

            Column {
                id: col
                x: 6; y: 6
                width: parent.width - 12
                spacing: 1

                GradText {
                    x: 8
                    width: parent.width - 16
                    elide: Text.ElideRight
                    raw: (menu.item?.tooltipTitle || menu.item?.title || menu.item?.id || "").toUpperCase()
                    font.family: Theme.font; font.pixelSize: 13; font.letterSpacing: 2
                    color: Theme.c.mid
                    bottomPadding: 4
                }

                Block {
                    visible: menu.stack.length > 0
                    width: parent.width
                    text: "< back"
                    dimmed: true
                    onClicked: menu.stack = menu.stack.slice(0, -1)
                }

                Repeater {
                    model: opener.children
                    Item {
                        id: row
                        required property var modelData
                        width: col.width
                        height: modelData.isSeparator ? 7 : entry.implicitHeight

                        Rectangle {
                            visible: row.modelData.isSeparator
                            anchors.centerIn: parent
                            width: parent.width - 16; height: 1
                            color: Theme.c.dim
                        }
                        Block {
                            id: entry
                            visible: !row.modelData.isSeparator
                            width: parent.width
                            dimmed: !row.modelData.enabled
                            text: row.modelData.text.replace(/_(?!_)/g, "") + (row.modelData.hasChildren ? "  >" : "")
                            onClicked: {
                                const e = row.modelData;
                                if (!e.enabled) return;
                                if (e.hasChildren) {
                                    menu.stack = menu.stack.concat([e]);
                                } else {
                                    e.triggered();
                                    menu.close();
                                }
                            }
                        }
                    }
                }

                Rectangle {
                    visible: opener.children.values.length > 0
                    x: 8; width: parent.width - 16; height: 1
                    color: Theme.c.dim
                }
                Item { width: 1; height: 2 }

                Block {
                    width: parent.width
                    text: "RESTART"
                    onClicked: {
                        Quickshell.execDetached(["saltator", "app", "restart", menu.item.id]);
                        menu.close();
                    }
                }
                Block {
                    width: parent.width
                    text: "CLOSE"
                    onClicked: {
                        Quickshell.execDetached(["saltator", "app", "close", menu.item.id]);
                        menu.close();
                    }
                }
            }
        }
    }
}
