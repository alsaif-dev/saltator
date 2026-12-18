// pranks from settings > Fun (Theme.prank, `saltator panic`): a Linux kernel panic, a blue screen, an endless
// "working on updates". Fullscreen on every screen; nothing really happens, any key or click ends it
// (after a short delay, so the click that started it doesn't).
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

Scope {
    id: prank
    required property var modelData

    LazyLoader {
        active: Theme.prank !== ""

        PanelWindow {
            id: win
            screen: prank.modelData
            anchors { top: true; bottom: true; left: true; right: true }
            exclusionMode: ExclusionMode.Ignore
            color: kind === "panic" ? "#000000" : "#0067b8"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "saltator-prank"
            // only one screen can take the keyboard; the others end on click (or with it)
            WlrLayershell.keyboardFocus: prank.modelData === Quickshell.screens[0] ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

            readonly property string kind: Theme.prank
            readonly property bool ru: Theme.ru
            property bool armed: false
            Timer { running: true; interval: 700; onTriggered: win.armed = true }
            function end() { if (armed) Theme.prank = ""; }

            property string kernel: "6.0.0"
            Process {
                running: win.kind === "panic"
                command: ["uname", "-r"]
                stdout: StdioCollector { onStreamFinished: win.kernel = text.trim() }
            }
            property bool blink: true
            Timer { running: true; repeat: true; interval: 500; onTriggered: win.blink = !win.blink }
            // blue screen / update progress: creeps up, the update one never gets past 99
            property real pct: 0
            Timer {
                running: win.kind !== "panic"
                repeat: true
                interval: 900
                onTriggered: win.pct = win.kind === "bsod" ? Math.min(100, win.pct + Math.random() * 9)
                    : Math.min(99, win.pct + (win.pct < 90 ? Math.random() * 6 : Math.random() < 0.15 ? 1 : 0))
            }

            Item {
                anchors.fill: parent
                focus: true
                Keys.onPressed: e => { win.end(); e.accepted = true; }

                // ---- kernel panic
                Text {
                    visible: win.kind === "panic"
                    x: 12; y: 10
                    width: parent.width - 24
                    wrapMode: Text.WrapAnywhere
                    font.family: Theme.font; font.pixelSize: 16
                    color: "#c8c8c8"
                    text: {
                        const t = s => "[ 1337." + String(420000 + s).padStart(6, "0") + "] ";
                        const lines = [
                            "Kernel panic - not syncing: Attempted to kill init! exitcode=0x0000000b",
                            "CPU: 3 UID: 0 PID: 1 Comm: saltator Tainted: G     U  O       " + win.kernel + " #1",
                            "Tainted: [U]=USER, [O]=OOT_MODULE, [R]=RICED",
                            "Hardware name: " + (Theme.distro || "Linux") + " Desktop, BIOS 1.0 04/01/2026",
                            "Call Trace:",
                            " <TASK>",
                            " dump_stack_lvl+0x5d/0x80",
                            " panic+0x118/0x2f0",
                            " do_exit.cold+0x15/0x15",
                            " too_much_rice+0x42/0x69 [saltator]",
                            " quickshell_glitch_storm+0x1c4/0x2a0 [saltator]",
                            " vibe_check_failed+0xde/0xad",
                            " do_group_exit+0x33/0xa0",
                            " __x64_sys_exit_group+0x18/0x20",
                            " do_syscall_64+0x82/0x190",
                            " entry_SYSCALL_64_after_hwframe+0x76/0x7e",
                            " </TASK>",
                            "Kernel Offset: 0x2c000000 from 0xffffffff81000000 (relocation range: 0xffffffff80000000-0xffffffffbfffffff)",
                            "---[ end Kernel panic - not syncing: Attempted to kill init! exitcode=0x0000000b ]---",
                        ];
                        return lines.map((l, i) => t(i * 7) + l).join("\n") + (win.blink ? "\n_" : "\n ");
                    }
                }

                // ---- blue screen
                Column {
                    visible: win.kind === "bsod"
                    x: Math.round(parent.width * 0.1)
                    y: Math.round(parent.height * 0.18)
                    width: parent.width * 0.75
                    spacing: 26
                    Text { text: ":("; color: "white"; font.family: "Noto Sans"; font.pixelSize: 150; font.weight: Font.Light }
                    Text {
                        width: parent.width
                        wrapMode: Text.WordWrap
                        color: "white"; font.family: "Noto Sans"; font.pixelSize: 30; font.weight: Font.Light
                        text: win.ru ? "На вашем ПК возникла проблема, и его необходимо перезагрузить. Мы лишь собираем некоторые сведения об ошибке, а затем будет автоматически выполнена перезагрузка."
                            : "Your PC ran into a problem and needs to restart. We're just collecting some error info, and then we'll restart for you."
                    }
                    Text {
                        color: "white"; font.family: "Noto Sans"; font.pixelSize: 30; font.weight: Font.Light
                        text: Math.floor(win.pct) + (win.ru ? "% завершено" : "% complete")
                    }
                    Row {
                        spacing: 22
                        // a QR code made of nothing
                        Grid {
                            columns: 21
                            Repeater {
                                model: 441
                                Rectangle {
                                    required property int index
                                    readonly property int cx: index % 21
                                    readonly property int cy: Math.floor(index / 21)
                                    // finder squares in three corners, noise elsewhere
                                    readonly property bool finder: (cx < 7 && cy < 7) || (cx > 13 && cy < 7) || (cx < 7 && cy > 13)
                                    readonly property int fx: cx > 13 ? cx - 14 : cx
                                    readonly property int fy: cy > 13 ? cy - 14 : cy
                                    width: 5; height: 5
                                    color: (finder ? (fx === 0 || fx === 6 || fy === 0 || fy === 6 || (fx > 1 && fx < 5 && fy > 1 && fy < 5))
                                                   : ((index * 2654435761) >>> 0) % 7 < 3) ? "#0067b8" : "white"
                                }
                            }
                        }
                        Column {
                            spacing: 10
                            Text {
                                color: "white"; font.family: "Noto Sans"; font.pixelSize: 15
                                text: win.ru ? "Подробнее об этой проблеме и возможных способах её устранения см. на странице\nhttps://saltator.invalid/stopcode"
                                    : "For more information about this issue and possible fixes, visit\nhttps://saltator.invalid/stopcode"
                            }
                            Text {
                                color: "white"; font.family: "Noto Sans"; font.pixelSize: 13
                                text: win.ru ? "При обращении в службу поддержки предоставьте им следующие сведения:\nКод остановки: CRITICAL_RICE_OVERFLOW"
                                    : "If you call a support person, give them this info:\nStop code: CRITICAL_RICE_OVERFLOW"
                            }
                        }
                    }
                }

                // ---- endless update
                Column {
                    visible: win.kind === "update"
                    anchors.centerIn: parent
                    spacing: 30
                    // spinner: five dots chasing round a circle
                    Item {
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: 64; height: 64
                        property real a: 0
                        NumberAnimation on a { from: 0; to: 360; duration: 1800; loops: Animation.Infinite; running: win.kind === "update" }
                        Repeater {
                            model: 5
                            Rectangle {
                                required property int index
                                readonly property real ang: (parent.a - index * 14) * Math.PI / 180
                                x: 32 + Math.cos(ang) * 26 - 3
                                y: 32 + Math.sin(ang) * 26 - 3
                                width: 6; height: 6; radius: 3
                                color: "white"
                            }
                        }
                    }
                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        horizontalAlignment: Text.AlignHCenter
                        color: "white"; font.family: "Noto Sans"; font.pixelSize: 26; font.weight: Font.Light
                        text: (win.ru ? "Работа с обновлениями  " : "Working on updates  ") + Math.floor(win.pct)
                            + (win.ru ? "% завершено.\nНе выключайте компьютер. Это займёт некоторое время."
                                      : "% complete.\nDon't turn off your computer. This will take a while.")
                    }
                }
                Text {
                    visible: win.kind === "update"
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 60
                    anchors.horizontalCenter: parent.horizontalCenter
                    color: "white"; font.family: "Noto Sans"; font.pixelSize: 18; font.weight: Font.Light
                    text: win.ru ? "Компьютер может перезагрузиться несколько раз." : "Your computer might restart a few times."
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: win.kind === "panic" ? Qt.BlankCursor : Qt.ArrowCursor
                    onClicked: win.end()
                }
            }
        }
    }
}
