// pixel-art glyph ('#' = filled cell), drawn with rectangles so it stays crisp
import QtQuick

Column {
    id: pix
    property var rows: []
    property int cell: 2
    property color color
    Repeater {
        model: pix.rows
        Row {
            required property string modelData
            Repeater {
                model: modelData.split("")
                Rectangle {
                    required property string modelData
                    width: pix.cell; height: pix.cell
                    color: modelData === "#" ? pix.color : "transparent"
                }
            }
        }
    }
}
