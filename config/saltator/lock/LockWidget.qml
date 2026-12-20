// one step-1 widget of the lock screen; w = its lock.json entry, size step w.s
import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Services.Mpris

Item {
    id: lw

    required property var host
    required property var w
    readonly property var c: host.c
    readonly property int s: Math.max(1, w.s || 1)
    readonly property var player: host.player
    readonly property bool playing: !!player && !!player.trackTitle
    // nothing to show (no music): hidden, the editor keeps a placeholder
    readonly property bool empty: (w.key === "media" || w.key === "disc") && !playing

    implicitWidth: loader.item ? loader.item.implicitWidth : 0
    implicitHeight: loader.item ? loader.item.implicitHeight : 0

    Loader {
        id: loader
        sourceComponent: lw.empty ? cEmpty : ({ clock: cClock, date: cDate, tall: cTall, text: cText, hint: cHint, media: cMedia, disc: cDisc })[lw.w.key] ?? null
    }

    component T: Text {
        font.family: lw.host.font
        font.pixelSize: 13
        color: lw.c.fg
    }

    Component {
        id: cClock
        T {
            text: lw.host.time
            font.pixelSize: 13 * lw.s; font.bold: true
            color: lw.c.bright
        }
    }
    Component {
        id: cDate
        T {
            text: lw.host.now.toLocaleString(lw.host.loc, "dddd, d MMMM").toUpperCase()
            font.pixelSize: 13 * lw.s; font.letterSpacing: 4 * lw.s
        }
    }
    Component {
        id: cTall
        LockTall {
            implicitHeight: 40 * lw.s
            implicitWidth: Math.round(implicitHeight * 0.5)
            width: implicitWidth; height: implicitHeight
            time: lw.host.now.toLocaleString(lw.host.loc, "HH:mm")
            tint: lw.c.fg
            tint2: lw.c.bright
            faded: true
        }
    }
    Component {
        id: cText
        T {
            text: lw.w.text || (lw.host.editing ? "your text (select, then type below)" : "")
            font.pixelSize: 13 * lw.s
            color: lw.w.text ? lw.c.fg : lw.c.dim
        }
    }
    Component {
        id: cHint
        T {
            text: (lw.host.ru ? "заблокировано  ·  " : "locked  ·  ") + Quickshell.env("USER") + (lw.host.ru ? "  ·  любая клавиша" : "  ·  press any key")
            font.pixelSize: 13 * lw.s; font.letterSpacing: 3
            color: lw.c.dim
        }
    }
    Component {
        id: cEmpty
        Rectangle {
            visible: lw.host.editing
            implicitWidth: 220; implicitHeight: 60
            color: "transparent"
            border.width: 1; border.color: lw.c.dim
            T { anchors.centerIn: parent; text: lw.w.key + " · nothing playing"; color: lw.c.dim }
        }
    }
    // cover, title, artist, prev / play / next; s = 4 is 100%
    Component {
        id: cMedia
        Item {
            implicitWidth: row.implicitWidth * lw.s / 4
            implicitHeight: row.implicitHeight * lw.s / 4
            Row {
                id: row
                scale: lw.s / 4
                transformOrigin: Item.TopLeft
                spacing: 14
                Rectangle {
                    width: 84; height: 84
                    color: lw.c.bg_alt
                    border.width: 2; border.color: lw.c.fg
                    Image {
                        anchors.fill: parent; anchors.margins: 2
                        source: lw.player?.trackArtUrl ?? ""
                        fillMode: Image.PreserveAspectCrop
                        sourceSize.width: 168
                        asynchronous: true
                    }
                }
                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 6
                    T {
                        width: Math.min(implicitWidth, 360); elide: Text.ElideRight
                        text: lw.player?.trackTitle ?? ""
                        font.bold: true; color: lw.c.bright
                    }
                    T {
                        width: Math.min(implicitWidth, 360); elide: Text.ElideRight
                        text: lw.player?.trackArtist ?? ""
                    }
                    Row {
                        spacing: 6
                        LockBtn { c: lw.c; icon: "prev"; onClicked: if (lw.player?.canGoPrevious) lw.player.previous() }
                        LockBtn { c: lw.c; icon: lw.player?.isPlaying ? "pause" : "play"; onClicked: if (lw.player?.canTogglePlaying) lw.player.togglePlaying() }
                        LockBtn { c: lw.c; icon: "next"; onClicked: if (lw.player?.canGoNext) lw.player.next() }
                    }
                }
            }
        }
    }
    // spinning round cover in a thick ring; click = play / pause
    Component {
        id: cDisc
        Item {
            id: disc
            readonly property int side: 40 * lw.s
            implicitWidth: side; implicitHeight: side
            Rectangle {
                anchors.fill: parent
                radius: width / 2
                color: lw.c.outer
                border.width: Math.max(4, Math.round(disc.side * 0.05))
                border.color: lw.c.fg
            }
            Image {
                id: art
                anchors.centerIn: parent
                width: disc.side - 2 * Math.max(8, Math.round(disc.side * 0.08)); height: width
                visible: false
                source: lw.player?.trackArtUrl ?? ""
                fillMode: Image.PreserveAspectCrop
                sourceSize.width: 2 * width
                asynchronous: true
            }
            Rectangle {
                id: round
                anchors.fill: art
                radius: width / 2
                visible: false
                layer.enabled: true
            }
            MultiEffect {
                id: spin
                anchors.fill: art
                source: art
                maskEnabled: true
                maskSource: round
                RotationAnimation on rotation {
                    running: !!lw.player?.isPlaying
                    loops: Animation.Infinite
                    from: spin.rotation; to: spin.rotation + 360
                    duration: 12000
                }
            }
            Rectangle {
                anchors.centerIn: parent
                width: disc.side * 0.12; height: width; radius: width / 2
                color: lw.c.outer
                Rectangle { anchors.centerIn: parent; width: parent.width * 0.4; height: width; radius: width / 2; color: lw.c.fg }
            }
            MouseArea {
                anchors.fill: parent
                enabled: !lw.host.editing
                onClicked: if (lw.player?.canTogglePlaying) lw.player.togglePlaying()
            }
        }
    }
}
