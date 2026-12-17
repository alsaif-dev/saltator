// capture bar (Mod+Shift+S / `saltator capture`): pick a screenshot or a recording, area or whole screen.
// keys 1-5, Esc closes. it closes before capturing, so it's never in the picture
import QtQuick
import Quickshell
import Quickshell.Wayland

PanelWindow {
    id: bar

    required property var modelData
    screen: modelData

    anchors.top: true
    margins.top: Math.round(modelData.height * 0.08)
    implicitWidth: box.width
    implicitHeight: box.height
    color: "transparent"
    exclusiveZone: 0
    WlrLayershell.namespace: "saltator-capture"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

    readonly property bool recording: !!Theme.states.rec
    // [label, saltator args]; a running recording turns the record items into STOP
    readonly property var items: recording
        ? [["stop recording", ["rec"]]]
        : [["area", ["shot", "area"]], ["screen", ["shot", "full"]], ["area → edit", ["shot", "edit"]],
           ["record area", ["rec", "area"]], ["record screen", ["rec", "full"]]]

    function run(args) {
        Theme.open = "";
        // let the bar's surface go away before grim / slurp see the screen
        Quickshell.execDetached(["sh", "-c", "sleep 0.25; exec saltator \"$@\"", "_"].concat(args));
    }

    Rectangle {
        id: box
        width: col.implicitWidth + 28
        height: col.implicitHeight + 28
        color: Theme.c.outer
        focus: true
        Keys.onEscapePressed: Theme.open = ""
        Keys.onPressed: e => {
            const i = e.key - Qt.Key_1;
            if (i >= 0 && i < bar.items.length) { bar.run(bar.items[i][1]); e.accepted = true; }
        }

        Rectangle {
            anchors.fill: parent
            anchors.margins: 2
            color: Theme.c.bg
            border.width: 2
            border.color: Theme.c.fg
        }

        Column {
            id: col
            x: 14; y: 14
            spacing: 10

            GradText {
                raw: bar.recording ? "RECORDING" : "CAPTURE"
                gradAny: true
                font.family: Theme.font; font.pixelSize: 13; font.letterSpacing: 2
                color: Theme.c.mid
            }
            Row {
                spacing: 6
                Repeater {
                    model: bar.items
                    Block {
                        required property var modelData
                        required property int index
                        text: (index + 1) + "  " + modelData[0]
                        on: index === 0
                        onClicked: bar.run(modelData[1])
                    }
                }
            }
            GradText {
                raw: bar.recording ? "1 stop · esc close · the REC badge in the bar stops it too"
                    : "1-5 pick · esc close · shots and recordings pop up bottom right"
                font.family: Theme.font; font.pixelSize: 13
                color: Theme.c.dim
            }
        }
    }
}
