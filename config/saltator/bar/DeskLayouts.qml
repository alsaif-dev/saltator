// the edit mode's presets list: which widget setup this wallpaper shows; pick / copy / delete
import QtQuick

Column {
    id: lay
    property string confirm: ""     // preset waiting for its second delete click
    signal leave()                  // the name field is done with the keyboard
    width: 300
    spacing: 4

    GradText {
        raw: "PRESET FOR THIS WALLPAPER"
        font.family: Theme.font; font.pixelSize: 13; font.letterSpacing: 2
        color: Theme.c.mid
    }
    GradText {
        width: parent.width
        wrapMode: Text.WordWrap
        raw: Theme.deskOwn ? "this wallpaper has its own preset" : "change any widget and this wallpaper gets its own preset"
        font.family: Theme.font; font.pixelSize: 13
        color: Theme.c.fg
    }
    // one per wallpaper adds up: the list scrolls
    ListView {
        id: list
        width: parent.width
        height: Math.min(contentHeight, 9 * 30)
        clip: true
        spacing: 4
        boundsBehavior: Flickable.StopAtBounds
        model: [""].concat(Theme.deskLayouts.map(l => l.name))
        // the model is rebuilt on every edit: stay on the current preset
        readonly property string current: Theme.deskLayout
        onModelChanged: Qt.callLater(show)
        onCurrentChanged: Qt.callLater(show)
        Component.onCompleted: Qt.callLater(show)
        function show() { positionViewAtIndex(Math.max(0, model.indexOf(Theme.deskLayout)), ListView.Contain); }
        delegate: Row {
            id: row
            required property string modelData
            spacing: 4
            Block {
                width: lay.width - (row.modelData ? del.width + 4 : 0)
                text: (row.modelData || "main") + (row.modelData === Theme.deskDefault ? "  *" : "")
                on: row.modelData === Theme.deskLayout
                onClicked: { lay.confirm = ""; Theme.useLayout(row.modelData); }
            }
            Block {
                id: del
                visible: !!row.modelData
                text: lay.confirm === row.modelData ? "sure?" : "x"
                on: lay.confirm === row.modelData
                onClicked: {
                    if (lay.confirm !== row.modelData) { lay.confirm = row.modelData; return; }
                    lay.confirm = "";
                    Theme.removeLayout(row.modelData);
                }
            }
        }
    }
    Row {
        spacing: 4
        Field {
            id: nameField
            width: lay.width - addB.width - 4
            placeholder: "new preset name"
            onAccepted: addB.clicked()
            onEscaped: lay.leave()
        }
        Block {
            id: addB
            height: nameField.height
            text: "+ copy"
            onClicked: { Theme.addLayout(nameField.text); nameField.clear(); lay.leave(); }
        }
    }
    Rectangle { width: parent.width; height: 1; color: Theme.c.dim }
    Block {
        width: parent.width
        text: (on ? "[x]" : "[ ]") + " new wallpapers start from this"
        on: Theme.deskDefault === Theme.deskLayout
        onClicked: Theme.startLayout(Theme.deskLayout)
    }
}
