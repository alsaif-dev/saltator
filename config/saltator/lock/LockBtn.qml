// small blocky button: a pixel glyph (icon) or a word (label)
import QtQuick

Rectangle {
    id: btn
    required property var c
    property string icon
    property string label
    property bool on: false
    signal clicked()
    readonly property var glyphs: ({
        prev:  ["#....#", "#...##", "#..###", "#.####", "#..###", "#...##", "#....#"],
        next:  ["#....#", "##...#", "###..#", "####.#", "###..#", "##...#", "#....#"],
        play:  ["#...", "##..", "###.", "####", "###.", "##..", "#..."],
        pause: ["##.##", "##.##", "##.##", "##.##", "##.##", "##.##", "##.##"]
    })
    readonly property bool lit: on !== ma.containsMouse
    width: label ? txt.implicitWidth + 18 : 34
    height: 28
    color: lit ? c.fg : c.bg
    border.width: 1
    border.color: c.fg
    LockPix {
        visible: !btn.label
        anchors.centerIn: parent
        rows: btn.glyphs[btn.icon] ?? []
        color: btn.lit ? btn.c.bg : btn.c.fg
    }
    Text {
        id: txt
        visible: !!btn.label
        anchors.centerIn: parent
        text: btn.label
        font.family: "CozetteVector"; font.pixelSize: 13
        color: btn.lit ? btn.c.bg : btn.c.fg
    }
    MouseArea { id: ma; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: btn.clicked() }
}
