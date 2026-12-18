// one screen of the lock: blurred wallpaper, big clock, blocky password field, now playing
import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Services.Mpris

Item {
    id: view

    required property var shell
    readonly property var c: shell.c
    readonly property string font: "CozetteVector"
    readonly property bool seconds: !!shell.settings.clock_seconds
    // settings.lang: auto ($LANG) | en | ru, same as the bar
    readonly property bool ru: shell.settings.lang === "ru" || (shell.settings.lang !== "en" && /^ru/.test(Quickshell.env("LANG") || ""))
    readonly property var loc: Qt.locale(ru ? "ru_RU" : "en_US")
    readonly property real blurStrength: (shell.settings.lock_blur_strength ?? 65) / 100
    readonly property var player: Mpris.players.values.find(p => p.isPlaying) ?? Mpris.players.values[0] ?? null

    // pixel-art glyphs ('#' = filled cell), drawn with rectangles so they stay crisp under software rendering
    readonly property var glyphs: ({
        prev:  ["#....#", "#...##", "#..###", "#.####", "#..###", "#...##", "#....#"],
        next:  ["#....#", "##...#", "###..#", "####.#", "###..#", "##...#", "#....#"],
        play:  ["#...", "##..", "###.", "####", "###.", "##..", "#..."],
        pause: ["##.##", "##.##", "##.##", "##.##", "##.##", "##.##", "##.##"]
    })
    component Pix: Column {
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

    // small media button
    component Btn: Rectangle {
        id: btn
        property string icon
        signal clicked()
        width: 34; height: 28
        color: ma.containsMouse ? view.c.fg : view.c.bg
        border.width: 1
        border.color: view.c.fg
        Pix {
            anchors.centerIn: parent
            rows: view.glyphs[btn.icon] ?? []
            color: ma.containsMouse ? view.c.bg : view.c.fg
        }
        MouseArea { id: ma; anchors.fill: parent; hoverEnabled: true; onClicked: btn.clicked() }
    }

    SystemClock { id: clock; precision: view.seconds ? SystemClock.Seconds : SystemClock.Minutes }

    // ---- background
    Image {
        id: wall
        anchors.fill: parent
        visible: false
        source: view.shell.settings.lock_blur === false ? "" : "file://" + view.shell.home + "/.local/state/saltator/wall.png"
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        cache: false
        // MultiEffect's blur radius tops out at 64px: decode the wall smaller the stronger the blur, so that
        // radius covers more of the picture (scaling back up smooths it further). 65% -> ~480px wide
        sourceSize.width: Math.round(1920 * Math.pow(0.12, view.blurStrength))
    }
    MultiEffect {
        anchors.fill: parent
        visible: wall.status === Image.Ready
        source: wall
        blurEnabled: view.blurStrength > 0
        blur: Math.min(1, view.blurStrength * 2.5)
        blurMax: 64
        blurMultiplier: 1.5
        brightness: -0.35
        saturation: -0.2
    }

    // ---- keyboard: type anywhere
    focus: true
    Component.onCompleted: forceActiveFocus()
    Keys.onPressed: e => {
        const s = view.shell;
        if (s.preview && e.key !== Qt.Key_Shift) { Qt.quit(); return; }
        if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) s.submit();
        else if (e.key === Qt.Key_Escape) s.pw = "";
        else if (e.key === Qt.Key_Backspace) s.pw = (e.modifiers & Qt.ControlModifier) ? "" : s.pw.slice(0, -1);
        else if (e.text && e.text.charCodeAt(0) >= 32 && !(e.modifiers & Qt.ControlModifier)) {
            s.pw += e.text;
            if (s.status === "wrong") s.status = "";
        }
        e.accepted = true;
    }
    MouseArea {
        anchors.fill: parent
        onClicked: view.shell.preview ? Qt.quit() : view.forceActiveFocus()
    }

    Column {
        anchors.centerIn: parent
        anchors.verticalCenterOffset: -40
        spacing: 18

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: clock.date.toLocaleString(view.loc, view.seconds ? "HH:mm:ss" : "HH:mm")
            font.family: view.font; font.pixelSize: 117; font.bold: true
            color: view.c.bright
        }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: clock.date.toLocaleString(view.loc, "dddd, d MMMM").toUpperCase()
            font.family: view.font; font.pixelSize: 13; font.letterSpacing: 4
            color: view.c.fg
        }

        Item { width: 1; height: 26 }

        // password: one block per character, inverted + shaking on a wrong one
        Rectangle {
            id: box
            anchors.horizontalCenter: parent.horizontalCenter
            width: 380
            height: 52
            color: view.c.outer
            Rectangle {
                anchors.fill: parent
                anchors.margins: 2
                color: view.shell.status === "wrong" ? view.c.fg : view.c.bg
                border.width: 2
                border.color: view.c.fg

                Row {
                    anchors.centerIn: parent
                    spacing: 5
                    Repeater {
                        model: Math.min(view.shell.pw.length, 22)
                        Rectangle { width: 10; height: 14; color: view.c.bright }
                    }
                }
                Text {
                    visible: !view.shell.pw
                    anchors.centerIn: parent
                    text: view.shell.preview ? (view.ru ? "просмотр  ·  любая клавиша закроет" : "preview  ·  any key closes")
                        : view.shell.status === "wrong" ? (view.ru ? "неверный пароль" : "wrong password") + (view.shell.fails > 1 ? "  ·  " + view.shell.fails + (view.ru ? " попыт." : " tries") : "")
                        : view.shell.status === "checking" ? (view.ru ? "проверяю..." : "checking...")
                        : view.shell.status === "pam error" && view.ru ? "ошибка pam"
                        : view.shell.status || (view.ru ? "введите пароль" : "type your password")
                    font.family: view.font; font.pixelSize: 13
                    color: view.shell.status === "wrong" ? view.c.bg : view.c.dim
                }
            }
            SequentialAnimation {
                id: shake
                NumberAnimation { target: box; property: "anchors.horizontalCenterOffset"; to: -12; duration: 50 }
                NumberAnimation { target: box; property: "anchors.horizontalCenterOffset"; to: 12; duration: 70 }
                NumberAnimation { target: box; property: "anchors.horizontalCenterOffset"; to: -6; duration: 60 }
                NumberAnimation { target: box; property: "anchors.horizontalCenterOffset"; to: 0; duration: 50 }
            }
            Connections {
                target: view.shell
                function onFailsChanged() { shake.start(); }
            }
        }

        // now playing + controls (media keys work too)
        Row {
            visible: view.shell.settings.lock_media !== false && view.player !== null && !!view.player.trackTitle
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 6

            Btn { icon: "prev"; onClicked: if (view.player?.canGoPrevious) view.player.previous() }
            Btn { icon: view.player?.isPlaying ? "pause" : "play"; onClicked: if (view.player?.canTogglePlaying) view.player.togglePlaying() }
            Btn { icon: "next"; onClicked: if (view.player?.canGoNext) view.player.next() }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                leftPadding: 8
                width: Math.min(implicitWidth, 420)
                elide: Text.ElideRight
                text: (view.player?.trackTitle ?? "") + (view.player?.trackArtist ? "  -  " + view.player.trackArtist : "")
                font.family: view.font; font.pixelSize: 13
                color: view.c.fg
            }
        }
    }

    Text {
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 28
        anchors.horizontalCenter: parent.horizontalCenter
        text: (view.ru ? "заблокировано  ·  " : "locked  ·  ") + Quickshell.env("USER")
        font.family: view.font; font.pixelSize: 13; font.letterSpacing: 3
        color: view.c.dim
    }
}
