// an icon recolored in two palette tones (lightness -> shade..color), without GPU effects (the bar renders in
// software, where MultiEffect colorization doesn't run): icontint.py makes it once per icon + tones into ~/.cache/saltator/icons
// source: icon name, file path, or image://icon/<name>[?path=dir] (tray); anything else (raw tray pixmaps) shows as is
import QtQuick
import Quickshell
import Quickshell.Widgets

Item {
    id: tint

    property string source
    property color color: Theme.c.fg     // light parts
    property color shade: Theme.c.dim    // dark parts
    property int size: 24

    // what icontint.py resolves: a file path or an icon name (with ?path= for apps shipping their own icons)
    readonly property string spec: {
        if (!source) return "";
        if (source.startsWith("file://")) return source.slice(7);
        if (source.startsWith("image://icon/")) return decodeURIComponent(source.slice(13));
        return source.includes("://") ? "" : source;
    }
    readonly property string hex: String(shade).slice(1) + "-" + String(color).slice(1)
    readonly property string out: spec ? Theme.home + "/.cache/saltator/icons/" + hex + "/" + Qt.md5(spec) + ".png" : ""

    implicitWidth: size
    implicitHeight: size

    // a missing file can fail during creation, before onStatusChanged is hooked up: check once on completion too
    function check() { if (img.status === Image.Error) Theme.requestTint(spec, hex, out); }
    Component.onCompleted: check()

    Image {
        id: img
        anchors.fill: parent
        visible: !!tint.out
        source: tint.out ? "file://" + tint.out + "?" + Theme.tintSerial : ""
        sourceSize.width: tint.size * 2
        sourceSize.height: tint.size * 2
        asynchronous: true
        cache: false
        onStatusChanged: tint.check()
    }
    IconImage {
        anchors.fill: parent
        visible: !tint.out
        source: tint.out || !tint.source ? "" : tint.source
        implicitSize: tint.size
    }
}
