// screenshot popup (`saltator shot`): the shot, already in the clipboard, bottom right of the output it was
// taken on, like a message. click the picture or EDIT for the editor; TEXT copies the text in it (tesseract),
// a QR code in it is found on its own and copied with QR. hides after a while unless hovered.
// a recording (`saltator rec` stopping) shows here too: first-frame preview, copied as a file, PLAY / GIF
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

// created only while there's a shot (LazyLoader): windows that turn visible later crashed quickshell
LazyLoader {
    active: Theme.shot !== "" && !Theme.shotEdit

PanelWindow {
    id: win

    screen: Quickshell.screens.find(s => s.name === Theme.shotOutput) ?? Quickshell.screens[0]
    anchors.bottom: true
    anchors.right: true
    margins.bottom: 12
    margins.right: 12
    implicitWidth: 360
    implicitHeight: box.height
    color: "transparent"
    exclusiveZone: 0
    WlrLayershell.namespace: "saltator-shot"
    WlrLayershell.layer: WlrLayer.Overlay

    readonly property string file: Theme.shot
    readonly property string name: file.split("/").pop()
    readonly property bool video: /\.(mp4|webm|mkv)$/i.test(file)
    readonly property string firstStatus: video ? "copied as a file · paste it into a chat" : "copied to clipboard"
    property string status: firstStatus
    property string qr: ""          // decoded QR content, if the shot has one
    readonly property bool qrUrl: /^[a-z][a-z0-9+.-]*:\/\/\S+$/i.test(qr)

    function close() { Theme.shot = ""; }
    function copy(text) { Quickshell.execDetached(["wl-copy", "--", text]); }

    // a new shot while this one shows: start over
    Connections {
        target: Theme
        function onShotSerialChanged() {
            win.status = win.firstStatus;
            win.qr = "";
            if (!win.video) qrProc.running = true;
            hide.restart();
        }
    }
    Timer { id: hide; interval: 8000; running: !hover.hovered && !textProc.running && !gifProc.running; onTriggered: win.close() }

    Process {
        id: qrProc
        running: !win.video
        command: ["saltator", "scan", "qr", win.file]
        stdout: StdioCollector { onStreamFinished: win.qr = text.trim() }
    }
    Process {
        id: textProc
        command: ["saltator", "scan", "text", win.file]
        stdout: StdioCollector {
            onStreamFinished: {
                const t = text.trim();
                if (!t) { win.status = "no text found"; return; }
                win.copy(t);
                win.status = "text copied: " + t.replace(/\s+/g, " ");
            }
        }
    }

    // recording -> GIF next to it, copied as a file
    Process {
        id: gifProc
        command: ["saltator", "rec", "gif", win.file]
        stdout: StdioCollector {
            onStreamFinished: {
                const g = text.trim();
                win.status = g ? "GIF copied as a file: " + g.split("/").pop() : "GIF failed";
            }
        }
    }

    Rectangle {
        id: box
        width: parent.width
        height: col.implicitHeight + 28
        color: Theme.c.outer
        HoverHandler { id: hover }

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
            width: parent.width - 28
            spacing: 8

            Row {
                width: parent.width
                GradText {
                    width: parent.width - shut.width
                    raw: win.video ? "VIDEO SAVED" : "SCREENSHOT"
                    gradAny: true
                    font.family: Theme.font; font.pixelSize: 13; font.letterSpacing: 2
                    color: Theme.c.mid
                }
                Block { id: shut; text: "x"; pad: 6; onClicked: win.close() }
            }

            // the shot; click to edit
            Rectangle {
                width: parent.width
                height: thumb.implicitWidth > 0 ? Math.min(220, Math.max(60, Math.round(width * thumb.implicitHeight / thumb.implicitWidth))) : 120
                color: Theme.c.bg_alt
                border.width: thumbArea.containsMouse ? 2 : 1
                border.color: Theme.c.fg
                Image {
                    id: thumb
                    anchors.fill: parent
                    anchors.margins: 2
                    source: !win.file ? "" : win.video ? "file://" + Theme.home + "/.cache/saltator/rec/" + win.name + ".jpg" : "file://" + win.file
                    cache: false
                    asynchronous: true
                    fillMode: Image.PreserveAspectFit
                    sourceSize.width: 640
                }
                MouseArea {
                    id: thumbArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (!win.video) { Theme.shotEdit = true; return; }
                        Quickshell.execDetached(["xdg-open", win.file]);
                        win.close();
                    }
                }
                // play mark over a recording's preview
                Rectangle {
                    visible: win.video
                    anchors.centerIn: parent
                    width: playMark.implicitWidth + 20; height: 28
                    color: Theme.c.bg
                    border.width: 2; border.color: Theme.c.fg
                    GradText {
                        id: playMark
                        anchors.centerIn: parent
                        raw: "▶ PLAY"
                        font.family: Theme.font; font.pixelSize: 13; font.letterSpacing: 1
                        color: Theme.c.bright
                    }
                }
            }

            GradText {
                width: parent.width
                elide: Text.ElideMiddle
                raw: win.name
                font.family: Theme.font; font.pixelSize: 13; color: Theme.c.dim
            }

            // found a QR code: show it, copy / open
            Row {
                visible: win.qr !== ""
                width: parent.width
                spacing: 6
                GradText {
                    width: parent.width - qrCopy.width - (qrOpen.visible ? qrOpen.width + 6 : 0) - 6
                    anchors.verticalCenter: parent.verticalCenter
                    elide: Text.ElideRight
                    raw: "QR  " + win.qr.replace(/\s+/g, " ")
                    font.family: Theme.font; font.pixelSize: 13; color: Theme.c.bright
                }
                Block { id: qrCopy; text: "copy"; onClicked: { win.copy(win.qr); win.status = "QR copied"; } }
                Block {
                    id: qrOpen
                    visible: win.qrUrl
                    text: "open"
                    onClicked: { Quickshell.execDetached(["xdg-open", win.qr]); win.close(); }
                }
            }

            Row {
                spacing: 6
                Block { visible: !win.video; text: "edit"; on: true; onClicked: Theme.shotEdit = true }
                Block {
                    visible: !win.video
                    text: textProc.running ? "reading..." : "text"
                    onClicked: if (!textProc.running) textProc.running = true
                }
                Block { visible: win.video; text: "play"; on: true; onClicked: { Quickshell.execDetached(["xdg-open", win.file]); win.close(); } }
                Block {
                    visible: win.video
                    text: gifProc.running ? "making gif..." : "gif"
                    onClicked: if (!gifProc.running) { win.status = "making a GIF..."; gifProc.running = true; }
                }
                Block { text: "folder"; onClicked: { Quickshell.execDetached(["xdg-open", win.file.replace(/\/[^/]*$/, "")]); win.close(); } }
                Block {
                    property bool armed: false
                    text: armed ? "sure?" : "delete"
                    on: armed
                    onClicked: {
                        if (!armed) { armed = true; return; }
                        Quickshell.execDetached(["rm", "-f", "--", win.file, Theme.home + "/.cache/saltator/rec/" + win.name + ".jpg"]);
                        Quickshell.execDetached(["wl-copy", "--clear"]);
                        win.close();
                    }
                }
            }

            GradText {
                width: parent.width
                elide: Text.ElideRight
                raw: win.status
                font.family: Theme.font; font.pixelSize: 13; color: Theme.c.fg
            }
        }
    }
}
}
