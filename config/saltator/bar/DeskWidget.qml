// one desktop card (Desktop.qml places them, DeskEditor.qml shows live copies while editing)
// ctx = the screen's Desktop scope (player, lyrics, cava bars, clock), inst = its desktop_widgets entry
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Mpris
import "warp.js" as Warp

Item {
    id: dw

    required property var ctx
    property var inst: ({})
    property bool editing: false
    readonly property string key: inst.key ?? ""
    readonly property bool frame: inst.frame ?? true
    readonly property int h: inst.h ? Math.max(inst.h, Theme.deskInfo(key).minH ?? 0) : (Theme.deskInfo(key).h ?? 0)
    // bare clocks: only the time itself
    readonly property bool bare: inst.bare ?? false
    // another look for the card, drawn by its Look*.qml (weather draws its own, it owns the forecast)
    readonly property string look: inst.look ?? ""
    readonly property bool lookKind: !!look && ["clock", "calendar", "stats", "media", "cava", "batteries", "countdown", "discord"].includes(key)
    // cards with nothing to show (no player, no lyrics) hide; the editor keeps a placeholder
    readonly property bool shown: !!loader.item && loader.item.shown

    // some cards break below a size (activity grid): never narrower than minW
    width: Math.max(inst.w || 300, Theme.deskInfo(key).minW ?? 0)
    implicitHeight: loader.item ? loader.item.implicitHeight : 0
    scale: inst.scale || 1
    transformOrigin: Item.TopLeft
    // "opacity" in the editor fades only the card's background; text, meters and bars stay solid (the disc fades as a whole)
    readonly property real bg: inst.opacity ?? 1

    // a visualizer without a frame has no background to fade: the slider fades the drawing
    readonly property real cavaInk: frame ? 1 : Math.max(0.05, bg)

    // turned / tilted (editor): only the drawing moves, the card's own box stays straight
    readonly property var hom: Warp.active(inst) ? Warp.hom(width, height, inst) : null
    readonly property var bounds: Warp.bounds(width, height, inst, scale)
    // the bare clock draws itself tilted (sharper than bending its picture)
    readonly property bool ownTilt: key === "clock" && bare

    Loader {
        id: loader
        width: parent.width
        transform: Matrix4x4 {
            matrix: {
                const m = dw.ownTilt ? null : dw.hom;
                return m ? Qt.matrix4x4(m[0], m[1], 0, m[2], m[3], m[4], 0, m[5], 0, 0, 1, 0, m[6], m[7], 0, 1) : Qt.matrix4x4();
            }
        }
        sourceComponent: dw.lookKind ? cLook : ({ clock: cClock, calendar: cCalendar, stats: cStats, batteries: cBatteries, discord: cDiscord, media: cMedia, lyrics: cLyrics, cava: cCava, text: cText, activity: cActivity, guestbook: cGuestbook, weather: cWeather,
            blobclock: cBlobClock, disc: cDisc,
            photo: cPhoto, note: cNote, countdown: cCountdown, quote: cQuote, pass: cPass, avatar: cAvatar, hint: cHint, date: cDate })[dw.key] ?? null
    }

    function openDiscord() {
        // the client the newest one came from, else whichever is open
        const first = Notifs.dms[0]?.app === "yapfast" ? "yapfast" : "discord|vesktop";
        Quickshell.execDetached(["sh", "-c", "id=$(umbriel windows --json | jq -r --arg a \"$1\" '[.[] | select((.app_id // \"\") | test(\"discord|vesktop|yapfast\"; \"i\"))] | sort_by(.app_id | test($a; \"i\") | not) | .[0].id // empty'); [ -n \"$id\" ] && umbriel msg window-focus \"$id\"", "sh", first]);
        Notifs.dms = [];
    }

    // erased parts (editor > erase)
    property real originX: x
    property real originY: y
    property var strokeNow: null
    Loader {
        // auto: also the wallpaper's subject (Theme.cutReady), once it's cut out
        readonly property string cut: dw.inst.auto && Theme.cutReady && Theme.cutReady === Theme.cutFile ? Theme.cutReady : ""
        active: !Theme.wallMoves && (!!dw.inst.erase?.length || !!dw.strokeNow || !!cut)
        id: eraseLoader
        sourceComponent: EraseLayer {
            width: dw.width; height: dw.height
            strokes: dw.inst.erase ?? []
            now: dw.strokeNow
            ox: dw.originX; oy: dw.originY
            k: dw.scale
            hom: dw.hom
            box: dw.bounds
            screenW: dw.ctx.modelData.width; screenH: dw.ctx.modelData.height
            dim: dw.editing
            stretch: dw.bare && dw.key === "clock"
            cut: eraseLoader.cut
            wallSrc: dw.ctx.eraseSrc ?? ""
        }
    }

    // bordered card like the popups, with a spaced heading
    component Card: Rectangle {
        id: card
        property string title: ""
        property bool clickable: false
        property bool shown: true
        property bool framed: true
        property bool editing: false
        property real bg: 1
        // own picture behind the content (editor > picture), dark = how much of the card color lies over it
        property string pic: ""
        readonly property int corner: pic ? 0 : Theme.round      // a picture can't be cut round here
        property real dark: 0.55
        // free height from the editor (0 = as tall as the content); availH = room for the content below the title
        property int boxH: 0
        // frameless cards drop the padding too, so bare content (cava bars) reaches the card's edges
        readonly property int pad: framed ? 14 : 0
        readonly property int padTop: title ? (framed ? 32 : 20) : pad
        readonly property int chrome: framed ? (title ? 46 : 32) : padTop
        readonly property real availH: boxH > 0 ? Math.max(8, boxH - chrome) : 0
        // content taller than the box shrinks to fit; shorter content is centered (cards stretch their own rows)
        readonly property real fit: availH > 0 && inner.implicitHeight > availH ? availH / inner.implicitHeight : 1
        signal clicked()
        signal wheel(int delta)
        default property alias content: inner.data
        width: parent ? parent.width : 0
        implicitHeight: boxH > 0 ? boxH : inner.implicitHeight + chrome
        color: "transparent"

        Rectangle { anchors.fill: parent; radius: card.corner; color: Theme.c.outer; opacity: card.framed ? card.bg : 0 }
        Rectangle { anchors.fill: parent; anchors.margins: 2; radius: Math.max(0, card.corner - 2); color: Theme.c.bg; opacity: card.framed ? card.bg : 0 }
        Image {
            id: back
            anchors.fill: parent
            anchors.margins: 2
            visible: card.framed && status === Image.Ready
            opacity: card.bg
            source: card.framed && card.pic ? "file://" + card.pic.split("/").map(encodeURIComponent).join("/") : ""
            fillMode: Image.PreserveAspectCrop
            sourceSize.width: 1000
            autoTransform: true
            asynchronous: true
            mipmap: true
            Rectangle { anchors.fill: parent; color: Theme.c.bg; opacity: card.dark }
        }
        Rectangle {
            anchors.fill: parent
            anchors.margins: card.framed ? 2 : 0
            color: "transparent"
            radius: Math.max(0, card.corner - 2)
            border.width: card.framed ? 2 : 0
            border.color: area.containsMouse ? Theme.c.bright : Theme.line

            // under the content, so day cells etc. can take their own clicks
            MouseArea {
                id: area
                anchors.fill: parent
                enabled: card.clickable && !card.editing
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: card.clicked()
                onWheel: w => card.wheel(w.angleDelta.y)
            }

            GradText {
                visible: !!card.title
                x: card.pad; y: card.framed ? 12 : 0
                width: card.width - 2 * card.pad
                elide: Text.ElideRight
                raw: card.title
                font.family: Theme.font
                font.pixelSize: 13
                font.letterSpacing: 2
                color: Theme.c.mid
                gradAny: true
            }
            Column {
                id: inner
                x: card.pad
                y: card.padTop + (card.availH > 0 ? Math.max(0, (card.availH - implicitHeight * card.fit) / 2) : 0)
                width: (parent.width - 2 * card.pad) / card.fit
                scale: card.fit
                transformOrigin: Item.TopLeft
                spacing: 6
            }
        }
    }

    component Stat: Item {
        property string label: ""
        property string value: ""
        property real fill: 0
        property real rowH: 16
        width: parent.width
        height: rowH
        GradText {
            width: 40
            anchors.verticalCenter: parent.verticalCenter
            raw: parent.label
            grad: false
            // the row's fade starts here (theme color), runs along the meter, ends white at the value
            font.family: Theme.font; font.pixelSize: 13
            color: Theme.gradText || Theme.barGrad ? Theme.c.fg : Theme.c.dim
        }
        Meter {
            x: 40
            width: parent.width - 40 - 56
            height: Math.max(6, Math.round(parent.rowH * 0.62))
            anchors.verticalCenter: parent.verticalCenter
            cells: 16
            value: parent.fill
            enabled: false
        }
        GradText {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            raw: parent.value
            grad: false
            // the row reads label -> bar -> value as one fade, so the value sits at the white end
            font.family: Theme.font; font.pixelSize: 13
            color: Theme.gradText || Theme.barGrad ? Theme.shade(Theme.c.fg, 0.85) : Theme.c.fg
        }
    }

    // ---- any card in another look
    Component {
        id: cLook
        Card {
            id: lk
            // a call banner is one red box already
            framed: dw.frame && !(dw.key === "discord" && dw.look === "call")
            bg: dw.bg
            pic: dw.inst.bgFile ?? ""
            dark: dw.inst.bgDark ?? 0.55
            boxH: dw.h
            editing: dw.editing
            title: lookLoad.item?.title ?? ""
            shown: lookLoad.item?.shown ?? true
            clickable: lookLoad.item?.clickable ?? false
            onClicked: lookLoad.item?.clicked()
            onWheel: d => lookLoad.item?.wheel(d)
            Loader {
                id: lookLoad
                width: parent.width
                sourceComponent: ({ clock: lClock, calendar: lCalendar, stats: lStats, media: lMedia, cava: dw.look === "continuum" ? lWave : lCava, batteries: lBatteries, countdown: lCountdown, discord: lDms })[dw.key] ?? null
            }
            Component { id: lClock; LookClock { ctx: dw.ctx; look: dw.look; availH: lk.availH } }
            Component { id: lCalendar; LookCalendar { ctx: dw.ctx; look: dw.look; availH: lk.availH; editing: dw.editing } }
            Component { id: lStats; LookStats { ctx: dw.ctx; look: dw.look; availH: lk.availH } }
            Component { id: lMedia; LookMedia { ctx: dw.ctx; look: dw.look; availH: lk.availH } }
            Component { id: lCava; LookCava { opacity: dw.cavaInk; ctx: dw.ctx; look: dw.look; availH: lk.availH } }
            Component { id: lWave; LookWave { opacity: dw.cavaInk; ctx: dw.ctx; look: dw.look; availH: lk.availH } }
            Component { id: lBatteries; LookBatteries { ctx: dw.ctx; look: dw.look; availH: lk.availH } }
            Component { id: lCountdown; LookCountdown { ctx: dw.ctx; look: dw.look; availH: lk.availH; inst: dw.inst } }
            Component { id: lDms; LookDms { ctx: dw.ctx; look: dw.look; availH: lk.availH; editing: dw.editing; onOpenIt: dw.openDiscord() } }
        }
    }

    Component {
        id: cClock
        Card {
            id: clockCard
            framed: dw.frame
            bg: dw.bg
            pic: dw.inst.bgFile ?? ""
            dark: dw.inst.bgDark ?? 0.55
            boxH: dw.h
            editing: dw.editing
            clickable: true
            onClicked: Theme.toggle("timer", ctx.modelData.name)
            readonly property real px: availH > 0
                ? Math.max(16, Math.min((availH - 24) / 1.2, (width - 2 * pad) / 3.6))
                : 64
            // bare: digits stretched over the whole box, the editor's slider makes them see-through
            TallTime {
                id: tallTime
                visible: dw.bare
                hom: dw.hom
                k: dw.scale
                ox: dw.originX; oy: dw.originY
                off: { let x = 0, y = 0; for (let i = tallTime; i && i !== clockCard; i = i.parent) { x += i.x; y += i.y; } return Qt.point(x, y); }
                width: parent.width
                height: clockCard.availH > 0 ? clockCard.availH : Math.round(width * 0.45)
                opacity: Math.max(0.1, dw.bg)
                time: (Theme.clockTest ? Theme.clockTestTime : Theme.fmt(ctx.now, "HH:mm"))
            }
            GradText {
                visible: !dw.bare
                raw: (Theme.clockTest ? Theme.clockTestTime : Theme.fmt(ctx.now, "HH:mm"))
                font.family: Theme.font
                // whole multiples of cozette's 13px grid stay crisp
                font.pixelSize: Math.max(13, Math.round(clockCard.px / 13) * 13)
                font.bold: true
                color: Theme.c.bright
                GradText {
                    anchors.left: parent.right
                    anchors.leftMargin: 6
                    anchors.baseline: parent.baseline
                    raw: Theme.fmt(ctx.now, "ss")
                    font.family: Theme.font; font.pixelSize: Math.max(13, Math.round(clockCard.px * 0.31 / 13) * 13); color: Theme.c.mid
                }
            }
            GradText {
                visible: !dw.bare
                raw: Theme.fmt(ctx.now, "dddd  dd MMMM yyyy").toUpperCase()
                font.family: Theme.font
                font.pixelSize: 13
                font.letterSpacing: 2
                color: Theme.c.fg
            }
            // next timers / reminders (click the clock to manage them)
            Repeater {
                model: dw.bare ? [] : Agenda.running.slice(0, 3)
                GradText {
                    required property var modelData
                    width: parent.width
                    elide: Text.ElideRight
                    raw: "⏲ " + Agenda.left(modelData.due) + "  " + modelData.text
                    font.family: Theme.font; font.pixelSize: 13; color: Theme.c.bright
                }
            }
            GradText {
                visible: Agenda.rung.length > 0 && !dw.bare
                raw: "⏰ " + Agenda.rung.map(i => i.text).join(", ")
                width: parent.width
                elide: Text.ElideRight
                font.family: Theme.font; font.pixelSize: 13; font.bold: true; color: Theme.c.bright
            }
        }
    }
    // ---- clock

    Component {
        id: cCalendar
        Card {
            id: cal
            framed: dw.frame
            bg: dw.bg
            pic: dw.inst.bgFile ?? ""
            dark: dw.inst.bgDark ?? 0.55
            boxH: dw.h
            editing: dw.editing
            // scroll to page months, click the title area to come back; click a day for its tasks/holidays
            property int offset: 0
            readonly property var page: new Date(ctx.now.getFullYear(), ctx.now.getMonth() + offset, 1)
            title: Theme.fmt(page, "MMMM yyyy").toUpperCase() + (offset ? "  ·  BACK" : "")
            clickable: true
            onClicked: offset = 0
            onWheel: d => offset += d > 0 ? -1 : 1
            readonly property int year: page.getFullYear()
            readonly property int month: page.getMonth()
            readonly property int today: offset === 0 ? ctx.now.getDate() : (offset < 0 ? 99 : 0)
            readonly property int lead: (new Date(year, month, 1).getDay() + 6) % 7
            readonly property int days: new Date(year, month + 1, 0).getDate()
            readonly property int rows: Math.ceil((lead + days) / 7)
            readonly property real cellH: availH > 0 ? Math.max(14, (availH - 15 - 2 * rows) / rows) : 22

            Grid {
                columns: 7
                spacing: 2
                Repeater {
                    model: ["mo", "tu", "we", "th", "fr", "sa", "su"]
                    GradText {
                        required property string modelData
                        required property int index
                        width: Math.floor((cal.width - 32 - 12) / 7)
                        horizontalAlignment: Text.AlignHCenter
                        grad: false
                        raw: modelData
                        font.family: Theme.font; font.pixelSize: 13
                        color: index >= 5 ? Theme.c.mid : Theme.c.dim
                    }
                }
                Repeater {
                    model: cal.lead + cal.days
                    Rectangle {
                        required property int index
                        readonly property int day: index - cal.lead + 1
                        readonly property bool isToday: day === cal.today
                        readonly property string iso: cal.year + "-" + String(cal.month + 1).padStart(2, "0") + "-" + String(day).padStart(2, "0")
                        readonly property bool hasTask: { Agenda.items; return day > 0 && Agenda.tasksOn(iso).some(t => !t.done); }
                        readonly property bool holiday: day > 0 && Agenda.hasHoliday(iso)
                        // gradient runs across the week (monday theme color -> sunday white), one color per number
                        readonly property real t: (index % 7) / 6
                        width: Math.floor((cal.width - 32 - 12) / 7)
                        height: Math.round(cal.cellH)
                        color: isToday ? Theme.c.fg : "transparent"
                        radius: Math.min(height / 2, Theme.roundS)
                        border.width: dayArea.containsMouse && !isToday ? 1 : 0
                        border.color: Theme.c.fg
                        // whole pixels: the bitmap font smears on half-pixel positions
                        Text {
                            x: Math.round((parent.width - width) / 2)
                            y: Math.round((parent.height - height) / 2) - 1
                            visible: parent.day > 0
                            text: parent.day
                            font.family: Theme.font; font.pixelSize: 13
                            font.bold: parent.isToday || parent.holiday
                            font.underline: parent.holiday
                            color: parent.isToday ? Theme.c.bg
                                : parent.day < cal.today ? Theme.c.dim
                                : Theme.gradText ? Theme.shade(parent.holiday ? Theme.c.bright : Theme.c.fg, parent.t * 0.9)
                                : parent.holiday ? Theme.c.bright : Theme.c.fg
                        }
                        // task marker
                        Rectangle {
                            visible: parent.hasTask
                            anchors.horizontalCenter: parent.horizontalCenter
                            anchors.bottom: parent.bottom
                            anchors.bottomMargin: 1
                            width: 4; height: 3
                            color: parent.isToday ? Theme.c.bg : Theme.c.bright
                        }
                        MouseArea {
                            id: dayArea
                            anchors.fill: parent
                            enabled: parent.day > 0 && !dw.editing
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                Theme.calDate = parent.iso;
                                Theme.output = ctx.modelData.name;
                                Theme.open = "cal";
                            }
                            onWheel: w => cal.offset += w.angleDelta.y > 0 ? -1 : 1
                        }
                    }
                }
            }
        }
    }
    // ---- calendar: current month, monday first, today inverted

    Component {
        id: cStats
        Card {
            id: statsCard
            framed: dw.frame
            bg: dw.bg
            pic: dw.inst.bgFile ?? ""
            dark: dw.inst.bgDark ?? 0.55
            boxH: dw.h
            editing: dw.editing
            title: "SYSTEM" + (SysInfo.uptime ? "  ·  UP " + SysInfo.uptime.toUpperCase() : "")
            readonly property int rows: 3 + (SysInfo.temp > 0 ? 1 : 0) + (SysInfo.battery >= 0 ? 1 : 0)
            readonly property real rowH: availH > 0 ? Math.max(12, (availH - 6 * (rows - 1)) / rows) : 16
            Stat { rowH: statsCard.rowH; label: "CPU"; value: SysInfo.cpu + "%"; fill: SysInfo.cpu / 100 }
            Stat {
                rowH: statsCard.rowH
                label: "RAM"
                value: SysInfo.ramUsed.toFixed(1) + "G"
                fill: SysInfo.ramTotal ? SysInfo.ramUsed / SysInfo.ramTotal : 0
            }
            Stat { rowH: statsCard.rowH; visible: SysInfo.temp > 0; label: "TMP"; value: SysInfo.temp + "°"; fill: SysInfo.temp / 100 }
            Stat { rowH: statsCard.rowH; label: "DSK"; value: SysInfo.disk + "%"; fill: SysInfo.disk / 100 }
            Stat { rowH: statsCard.rowH; visible: SysInfo.battery >= 0; label: "BAT"; value: SysInfo.battery + "%"; fill: SysInfo.battery / 100 }
        }
    }
    // ---- system meters

    // ---- every battery (Batteries.qml): name + percent over a meter per device
    Component {
        id: cBatteries
        Card {
            id: batCard
            framed: dw.frame
            bg: dw.bg
            pic: dw.inst.bgFile ?? ""
            dark: dw.inst.bgDark ?? 0.55
            boxH: dw.h
            editing: dw.editing
            title: "BATTERIES"
            readonly property var devs: Batteries.devices
            GradText {
                visible: batCard.devs.length === 0 || Batteries.denied.length > 0
                width: parent.width
                wrapMode: Text.WordWrap
                raw: Batteries.denied.length
                    ? "found " + Batteries.denied.join(", ") + ": run `saltator battery-access` once to read them"
                    : "nothing with a battery right now"
                font.family: Theme.font; font.pixelSize: 13; color: Theme.c.dim
            }
            Repeater {
                model: batCard.devs
                Column {
                    id: bdev
                    required property var modelData
                    readonly property bool low: modelData.pct <= 15 && !modelData.charging
                    width: parent.width
                    spacing: 3
                    Item {
                        width: parent.width
                        height: 16
                        GradText {
                            anchors.left: parent.left
                            anchors.right: bpct.left
                            anchors.rightMargin: 8
                            elide: Text.ElideRight
                            raw: bdev.modelData.kind + "  " + bdev.modelData.name
                            font.family: Theme.font; font.pixelSize: 13
                            color: bdev.low ? Theme.c.bright : Theme.c.fg
                        }
                        GradText {
                            id: bpct
                            anchors.right: parent.right
                            raw: bdev.modelData.pct + "%" + (bdev.modelData.charging ? "+" : "")
                            font.family: Theme.font; font.pixelSize: 13; font.bold: bdev.low
                            color: Theme.c.bright
                        }
                    }
                    Meter {
                        width: parent.width
                        height: 7
                        cells: 16
                        value: bdev.modelData.pct / 100
                        enabled: false
                    }
                }
            }
        }
    }

    Component {
        id: cMedia
        Card {
            id: media
            framed: dw.frame
            bg: dw.bg
            pic: dw.inst.bgFile ?? ""
            dark: dw.inst.bgDark ?? 0.55
            boxH: dw.h
            editing: dw.editing
            shown: ctx.player !== null && !!ctx.player.trackTitle
            readonly property real art: availH > 0 ? Math.max(32, Math.min(availH - 44, width * 0.45)) : 64
            title: "NOW PLAYING" + (ctx.player?.identity ? "  ·  " + ctx.player.identity.toUpperCase() : "")

            Row {
                width: parent.width
                spacing: 12
                Rectangle {
                    visible: !!ctx.player?.trackArtUrl
                    width: media.art; height: media.art
                    color: Theme.c.bg_alt
                    border.width: 1
                    border.color: Theme.c.fg
                    Image {
                        anchors.fill: parent
                        anchors.margins: 1
                        source: ctx.player?.trackArtUrl ?? ""
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                        sourceSize.width: 128
                        sourceSize.height: 128
                    }
                }
                Column {
                    width: parent.width - (ctx.player?.trackArtUrl ? media.art + 12 : 0)
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 4
                    GradText {
                        width: parent.width
                        elide: Text.ElideRight
                        raw: ctx.player?.trackTitle ?? ""
                        font.family: Theme.font; font.pixelSize: 13; font.bold: true; color: Theme.c.bright
                    }
                    GradText {
                        width: parent.width
                        elide: Text.ElideRight
                        raw: ctx.player?.trackArtist ?? ""
                        font.family: Theme.font; font.pixelSize: 13; color: Theme.c.fg
                    }
                }
            }
            Meter {
                visible: !!ctx.player?.lengthSupported && ctx.player.length > 0
                width: parent.width
                height: 6
                cells: 30
                value: ctx.player && ctx.player.length > 0 ? ctx.player.position / ctx.player.length : 0
                onMoved: v => { if (ctx.player?.canSeek) ctx.player.position = v * ctx.player.length; }
            }
            Row {
                spacing: 6
                Block { text: "<<"; onClicked: if (ctx.player?.canGoPrevious) ctx.player.previous() }
                Block {
                    width: 70
                    text: ctx.player?.isPlaying ? "pause" : "play"
                    on: !!ctx.player?.isPlaying
                    onClicked: if (ctx.player?.canTogglePlaying) ctx.player.togglePlaying()
                }
                Block { text: ">>"; onClicked: if (ctx.player?.canGoNext) ctx.player.next() }
            }
        }
    }
    // ---- now playing: art, title/artist, position, controls

    Component {
        id: cLyrics
        Card {
            id: lyrCard
            framed: dw.frame
            bg: dw.bg
            pic: dw.inst.bgFile ?? ""
            dark: dw.inst.bgDark ?? 0.55
            boxH: dw.h
            editing: dw.editing
            // hidden for tracks without lyrics (instrumentals), cava stays
            shown: !!ctx.player?.trackTitle && ctx.lyricsState !== "none"

            Item {
                id: lyrBox
                // see-through card: every letter gets a dark outline and sung lines stay light, so it reads on any wallpaper
                readonly property bool clear: !dw.frame || dw.bg < 0.6
                width: parent.width
                height: lyrCard.availH > 0 ? lyrCard.availH : 270
                clip: true

                GradText {
                    visible: ctx.lyrics.length === 0
                    anchors.centerIn: parent
                    raw: ctx.player?.trackTitle ? "looking up lyrics..." : "lyrics"
                    font.family: Theme.font; font.pixelSize: 13; color: lyrBox.clear ? (Theme.c.text ?? Theme.c.bright) : Theme.c.dim
                    style: lyrBox.clear ? Text.Outline : Text.Normal
                    styleColor: Theme.c.outer
                }

                Column {
                    id: lyrCol
                    width: parent.width
                    spacing: lyrBox.clear ? 6 : 2
                    readonly property Item cur: ctx.lyricIndex >= 0 ? lyrRep.itemAt(ctx.lyricIndex) : null
                    y: cur ? Math.round(lyrBox.height / 2 - cur.y - cur.height / 2) : 0
                    Behavior on y { NumberAnimation { duration: 280; easing.type: Easing.OutCubic } }

                    Repeater {
                        id: lyrRep
                        model: ctx.lyrics
                        GradText {
                            required property var modelData
                            required property int index
                            readonly property bool current: index === ctx.lyricIndex
                            width: lyrCol.width
                            horizontalAlignment: Text.AlignHCenter
                            wrapMode: Text.WordWrap
                            raw: modelData.text
                            font.family: Theme.font
                            font.pixelSize: 13
                            font.bold: current
                            // fg comes from the wallpaper and melts into it, so see-through lines use the near-white text color
                            color: current ? Theme.c.bright : lyrBox.clear ? (Theme.c.text ?? Theme.c.bright) : index < ctx.lyricIndex ? Theme.c.dim : Theme.c.fg
                            // one color for the waiting lines there, the fade to white gets lost in a busy picture
                            grad: current || !lyrBox.clear
                            style: lyrBox.clear ? Text.Outline : Text.Normal
                            styleColor: Theme.c.outer
                            // lines fade by themselves toward the card's edges (works without a background too)
                            readonly property real mid: lyrCol.y + y + height / 2
                            opacity: Math.max(0, Math.min(1, (Math.min(mid, lyrBox.height - mid) - 4) / 60))
                                * (current ? 1 : lyrBox.clear ? (index < ctx.lyricIndex ? 0.7 : 0.95) : 1)
                        }
                    }
                }
            }
        }
    }
    // ---- lyrics: current line centered and bright, the rest scrolls past

    Component {
        id: cCava
        Card {
            id: cavaCard
            framed: dw.frame
            bg: dw.bg
            pic: dw.inst.bgFile ?? ""
            dark: dw.inst.bgDark ?? 0.55
            boxH: dw.h
            editing: dw.editing
            Item {
                id: cavaBox
                opacity: dw.cavaInk
                width: parent.width
                height: cavaCard.availH > 0 ? cavaCard.availH : 130
                // wider card = more bars (about 15px each), resampled from cava's 64
                readonly property int n: Math.max(3, Math.round(width / 15))
                readonly property real bw: width / n
                readonly property var vals: ctx.resample(ctx.bars, n)
                readonly property int rows: Math.max(1, Math.round(height / 6))

                Row {
                    anchors.bottom: parent.bottom
                    Repeater {
                        model: cavaBox.n
                        Rectangle {
                            required property int index
                            readonly property real v: (cavaBox.vals[index] ?? 0) / 100
                            anchors.bottom: parent.bottom
                            width: cavaBox.bw
                            // quantized to 6px steps for the blocky look; always a 2px floor
                            height: Math.max(2, Math.round(v * cavaBox.height / 6) * 6)
                            color: Theme.c.fg
                            clip: true
                            // gradient on: 6px bands, fg at the bottom -> white at the top of the card,
                            // fixed to the card's height so a band is the same color in every bar
                            Column {
                                visible: Theme.barGrad
                                anchors.bottom: parent.bottom
                                width: parent.width
                                Repeater {
                                    model: Theme.barGrad ? cavaBox.rows : 0
                                    Rectangle {
                                        required property int index
                                        width: parent.width
                                        height: 6
                                        color: Theme.shade(Theme.c.fg, (cavaBox.rows - 1 - index) / Math.max(1, cavaBox.rows - 1))
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
    // ---- cava: square-stepped bars rising from the bottom

    Component {
        id: cText
        Card {
            id: textCard
            framed: dw.frame
            bg: dw.bg
            pic: dw.inst.bgFile ?? ""
            dark: dw.inst.bgDark ?? 0.55
            boxH: dw.h
            editing: dw.editing
            GradText {
                width: parent.width
                // with a set height the words grow / shrink to fill it
                height: textCard.availH > 0 ? textCard.availH : implicitHeight
                fontSizeMode: textCard.availH > 0 ? Text.Fit : Text.FixedSize
                minimumPixelSize: 8
                verticalAlignment: Text.AlignVCenter
                wrapMode: Text.WordWrap
                raw: dw.inst.text || "text"
                font.family: Theme.font
                font.pixelSize: textCard.availH > 0 ? 403 : 26
                font.bold: true
                color: dw.inst.text ? Theme.c.bright : Theme.c.dim
            }
        }
    }
    // ---- text: one line (wraps) of the user's own words, edited in the edit toolbar

    // ---- photo frame: inst.file, its corners rounded (inst.round px), fills the box (cropped) or shows whole
    // (inst.fit "whole"). Drawn on a Canvas: the software renderer can't clip to round corners. gifs show still
    Component {
        id: cPhoto
        Card {
            id: ph
            framed: dw.frame
            bg: dw.bg
            pic: dw.inst.bgFile ?? ""
            dark: dw.inst.bgDark ?? 0.55
            boxH: dw.h
            editing: dw.editing
            readonly property string file: dw.inst.file ?? ""
            Canvas {
                id: phc
                width: parent.width
                height: ph.availH > 0 ? ph.availH : width
                opacity: Math.max(0.1, dw.inst.photoOpacity ?? 1)
                readonly property string src: ph.file ? "file://" + ph.file.split("/").map(encodeURIComponent).join("/") : ""
                readonly property real r: Math.min(dw.inst.round ?? 18, width / 2, height / 2)
                readonly property bool whole: dw.inst.fit === "whole"
                property string held: ""
                property bool failed: false
                function grab() {
                    if (held && held !== src) unloadImage(held);
                    held = src;
                    failed = false;
                    if (src) loadImage(src);
                    requestPaint();
                }
                onSrcChanged: if (available) grab()
                onAvailableChanged: if (available) grab()
                onImageLoaded: requestPaint()
                onRChanged: requestPaint()
                onWholeChanged: requestPaint()
                onWidthChanged: requestPaint()
                onHeightChanged: requestPaint()
                onPaint: {
                    const g = getContext("2d");
                    g.reset();
                    const w = width, h = height, r = Math.max(0, phc.r);
                    g.beginPath();
                    g.moveTo(r, 0); g.arcTo(w, 0, w, h, r); g.arcTo(w, h, 0, h, r); g.arcTo(0, h, 0, 0, r); g.arcTo(0, 0, w, 0, r);
                    g.closePath();
                    if (!src || !isImageLoaded(src)) {
                        g.fillStyle = String(Theme.c.bg_alt);
                        g.fill();
                        return;
                    }
                    const im = g.createImageData(src);
                    const iw = im.width, ih = im.height;
                    if (!iw || !ih) { failed = true; return; }
                    const k = whole ? Math.min(w / iw, h / ih) : Math.max(w / iw, h / ih);
                    const dw_ = iw * k, dh = ih * k, x = (w - dw_) / 2, y = (h - dh) / 2;
                    if (whole) {
                        // round the picture's own corners, not the empty box
                        const rr = Math.min(r, dw_ / 2, dh / 2);
                        g.beginPath();
                        g.moveTo(x + rr, y); g.arcTo(x + dw_, y, x + dw_, y + dh, rr); g.arcTo(x + dw_, y + dh, x, y + dh, rr);
                        g.arcTo(x, y + dh, x, y, rr); g.arcTo(x, y, x + dw_, y, rr);
                        g.closePath();
                    }
                    g.clip();
                    g.drawImage(src, x, y, dw_, dh);
                }
                GradText {
                    visible: !ph.file || phc.failed
                    anchors.centerIn: parent
                    width: parent.width - 16
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.Wrap
                    raw: !ph.file ? "pick a picture in the edit bar" : "can't open " + ph.file.split("/").pop()
                    font.family: Theme.font; font.pixelSize: 13
                    color: Theme.c.fg
                }
            }
        }
    }

    // ---- notes: inst.items [{t, done}], click one to tick it; items are added / removed in the edit bar
    Component {
        id: cNote
        Card {
            id: nc
            framed: dw.frame
            bg: dw.bg
            pic: dw.inst.bgFile ?? ""
            dark: dw.inst.bgDark ?? 0.55
            boxH: dw.h
            editing: dw.editing
            readonly property var items: dw.inst.items ?? []
            title: (dw.inst.text || "NOTES").toUpperCase() + (items.length ? "  ·  " + items.filter(i => i.done).length + "/" + items.length : "")
            Column {
                width: parent.width
                spacing: 4
                GradText {
                    visible: !nc.items.length
                    raw: "nothing yet: add items in the edit bar"
                    font.family: Theme.font; font.pixelSize: 13
                    color: Theme.c.dim
                }
                Repeater {
                    model: nc.items
                    Item {
                        id: row
                        required property var modelData
                        required property int index
                        width: parent.width
                        height: Math.max(18, itemText.implicitHeight)
                        Rectangle {
                            id: box
                            y: 3
                            width: 12; height: 12
                            color: row.modelData.done ? Theme.c.fg : "transparent"
                            border.width: 2
                            border.color: rowArea.containsMouse ? Theme.c.bright : Theme.c.fg
                        }
                        GradText {
                            id: itemText
                            x: 22
                            width: parent.width - 22
                            wrapMode: Text.WordWrap
                            raw: row.modelData.t
                            font.family: Theme.font; font.pixelSize: 13
                            font.strikeout: !!row.modelData.done
                            color: row.modelData.done ? Theme.c.dim : Theme.c.bright
                        }
                        MouseArea {
                            id: rowArea
                            anchors.fill: parent
                            enabled: !dw.editing
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: Theme.editDesk(dw.inst.id, { items: nc.items.map((it, i) => i === row.index ? { t: it.t, done: !it.done } : it) })
                        }
                    }
                }
            }
        }
    }

    // ---- countdown: to inst.when ("2027-01-01" or "2027-01-01 18:30"), inst.text = what for; past dates count up
    Component {
        id: cCountdown
        Card {
            id: cd
            framed: dw.frame
            bg: dw.bg
            pic: dw.inst.bgFile ?? ""
            dark: dw.inst.bgDark ?? 0.55
            boxH: dw.h
            editing: dw.editing
            readonly property var when: {
                const m = /^(\d{4})-(\d{1,2})-(\d{1,2})(?:[ T](\d{1,2}):(\d{2}))?$/.exec((dw.inst.when ?? "").trim());
                return m ? new Date(+m[1], +m[2] - 1, +m[3], +(m[4] ?? 0), +(m[5] ?? 0)) : null;
            }
            readonly property real remain: when ? when.getTime() - ctx.now.getTime() : 0
            readonly property real abs: Math.abs(remain)
            readonly property int days: Math.floor(abs / 86400000)
            readonly property int hours: Math.floor(abs % 86400000 / 3600000)
            readonly property int mins: Math.floor(abs % 3600000 / 60000)
            title: (dw.inst.text || "COUNTDOWN").toUpperCase() + (when && remain < 0 ? "  ·  " + Theme.tr("SINCE") : "")
            Column {
                width: parent.width
                spacing: 4
                Row {
                    visible: !!cd.when
                    spacing: 14
                    Repeater {
                        model: cd.when ? [[cd.days, "days"], [cd.hours, "hours"], [cd.mins, "min"]] : []
                        Column {
                            required property var modelData
                            GradText {
                                raw: String(modelData[0]).padStart(2, "0")
                                font.family: Theme.font; font.pixelSize: 39; font.bold: true
                                color: Theme.c.bright
                            }
                            GradText {
                                raw: modelData[1]
                                font.family: Theme.font; font.pixelSize: 13; font.letterSpacing: 2
                                color: Theme.c.mid
                            }
                        }
                    }
                }
                GradText {
                    visible: !!cd.when
                    raw: cd.when ? Theme.fmt(cd.when, cd.when.getHours() || cd.when.getMinutes() ? "d MMMM yyyy, HH:mm" : "d MMMM yyyy") : ""
                    font.family: Theme.font; font.pixelSize: 13
                    color: Theme.c.fg
                }
                GradText {
                    visible: !cd.when
                    raw: "set a date in the edit bar"
                    font.family: Theme.font; font.pixelSize: 13
                    color: Theme.c.dim
                }
            }
        }
    }

    // ---- quote: a line from ~/.config/saltator/quotes.txt ("words — who"), the same all day; click for another
    Component {
        id: cQuote
        Card {
            id: qc
            framed: dw.frame
            bg: dw.bg
            pic: dw.inst.bgFile ?? ""
            dark: dw.inst.bgDark ?? 0.55
            boxH: dw.h
            editing: dw.editing
            clickable: true
            property int extra: 0
            onClicked: extra++
            FileView {
                id: qf
                path: Theme.quotesFile
                watchChanges: true
                onFileChanged: reload()
                printErrors: false
            }
            readonly property var lines: {
                const own = qf.loaded ? qf.text().split("\n").map(l => l.trim()).filter(l => l && !l.startsWith("#")) : [];
                return own.length ? own : Theme.defaultQuotes;
            }
            readonly property string day: Theme.fmt(ctx.now, "yyyyMMdd")
            readonly property string line: {
                let h = 7;
                for (const ch of day + dw.inst.id) h = (h * 31 + ch.charCodeAt(0)) >>> 0;
                return lines[(h + extra) % lines.length];
            }
            readonly property var parts: line.split(/\s+[—–-]\s+(?=[^—–-]+$)/)
            Column {
                width: parent.width
                spacing: 8
                GradText {
                    width: parent.width
                    wrapMode: Text.WordWrap
                    raw: "“" + qc.parts[0] + "”"
                    font.family: Theme.font; font.pixelSize: 20; font.bold: true
                    color: Theme.c.bright
                }
                GradText {
                    visible: qc.parts.length > 1
                    width: parent.width
                    horizontalAlignment: Text.AlignRight
                    raw: "— " + (qc.parts[1] ?? "")
                    font.family: Theme.font; font.pixelSize: 13; font.letterSpacing: 1
                    color: Theme.c.mid
                }
            }
        }
    }

    // ---- lock screen cards (bar/lock.qml). pass: the typed password as blocks, shakes on a wrong one
    Component {
        id: cPass
        Card {
            id: pc
            framed: dw.frame
            bg: dw.bg
            pic: dw.inst.bgFile ?? ""
            dark: dw.inst.bgDark ?? 0.55
            boxH: dw.h
            editing: dw.editing
            readonly property bool wrong: Theme.lockStatus === "wrong"
            Item {
                width: parent.width
                height: pc.availH > 0 ? pc.availH : 48
                Rectangle {
                    id: pbox
                    width: parent.width
                    height: parent.height
                    color: pc.wrong ? Theme.c.fg : Theme.c.bg
                    border.width: 2
                    border.color: Theme.c.fg
                    Row {
                        anchors.centerIn: parent
                        spacing: 5
                        Repeater {
                            model: Math.min(Theme.lockPw.length, Math.max(1, Math.floor((pbox.width - 20) / 15)))
                            Rectangle { width: 10; height: 14; color: Theme.c.bright }
                        }
                    }
                    GradText {
                        visible: !Theme.lockPw
                        anchors.centerIn: parent
                        raw: dw.editing ? "your password goes here"
                            : pc.wrong ? "wrong password" + (Theme.lockFails > 1 ? "  ·  " + Theme.lockFails + " " + Theme.tr("tries") : "")
                            : Theme.lockStatus === "checking" ? "checking..."
                            : Theme.lockStatus || "type your password"
                        font.family: Theme.font; font.pixelSize: 13
                        color: pc.wrong ? Theme.c.bg : Theme.c.dim
                    }
                }
                SequentialAnimation {
                    id: shake
                    NumberAnimation { target: pbox; property: "x"; to: -12; duration: 50 }
                    NumberAnimation { target: pbox; property: "x"; to: 12; duration: 70 }
                    NumberAnimation { target: pbox; property: "x"; to: -6; duration: 60 }
                    NumberAnimation { target: pbox; property: "x"; to: 0; duration: 50 }
                }
                Connections {
                    target: Theme
                    function onLockFailsChanged() { shake.start(); }
                }
            }
        }
    }

    // avatar: inst.file (else settings.activity_avatar / ~/.face) as a circle, inst.text (else your user name) under it
    Component {
        id: cAvatar
        Card {
            id: av
            framed: dw.frame
            bg: dw.bg
            pic: dw.inst.bgFile ?? ""
            dark: dw.inst.bgDark ?? 0.55
            boxH: dw.h
            editing: dw.editing
            readonly property string file: dw.inst.file || Theme.avatarFile
            Column {
                width: parent.width
                spacing: 10
                Canvas {
                    id: avc
                    readonly property real side: Math.max(24, Math.min(parent.width, av.availH > 0 ? av.availH - 30 : parent.width))
                    width: side; height: side
                    anchors.horizontalCenter: parent.horizontalCenter
                    readonly property string src: "file://" + av.file.split("/").map(encodeURIComponent).join("/")
                    property string held: ""
                    property bool ok: false
                    function grab() {
                        if (held && held !== src) unloadImage(held);
                        held = src;
                        loadImage(src);
                        requestPaint();
                    }
                    onSrcChanged: if (available) grab()
                    onAvailableChanged: if (available) grab()
                    onImageLoaded: requestPaint()
                    onWidthChanged: requestPaint()
                    onPaint: {
                        const g = getContext("2d");
                        g.reset();
                        const w = width;
                        g.beginPath();
                        g.arc(w / 2, w / 2, w / 2 - 2, 0, 2 * Math.PI);
                        g.closePath();
                        g.fillStyle = String(Theme.c.bg_alt);
                        g.fill();
                        const im = isImageLoaded(src) ? g.createImageData(src) : null;
                        ok = !!im && im.width > 0;
                        if (ok) {
                            g.save();
                            g.clip();
                            const k = Math.max(w / im.width, w / im.height);
                            g.drawImage(src, (w - im.width * k) / 2, (w - im.height * k) / 2, im.width * k, im.height * k);
                            g.restore();
                        }
                        g.lineWidth = 3;
                        g.strokeStyle = String(Theme.c.fg);
                        g.beginPath();
                        g.arc(w / 2, w / 2, w / 2 - 2, 0, 2 * Math.PI);
                        g.stroke();
                    }
                    GradText {
                        visible: !avc.ok
                        anchors.centerIn: parent
                        raw: (dw.inst.text || Quickshell.env("USER") || "?").charAt(0).toUpperCase()
                        font.family: Theme.font; font.pixelSize: Math.round(avc.side * 0.4); font.bold: true
                        color: Theme.c.bright
                    }
                }
                GradText {
                    anchors.horizontalCenter: parent.horizontalCenter
                    raw: dw.inst.text || Quickshell.env("USER") || ""
                    font.family: Theme.font; font.pixelSize: 20; font.bold: true
                    color: Theme.c.bright
                }
            }
        }
    }

    // date: one spaced-out line, like the old lock's
    Component {
        id: cDate
        Card {
            framed: dw.frame
            bg: dw.bg
            pic: dw.inst.bgFile ?? ""
            dark: dw.inst.bgDark ?? 0.55
            boxH: dw.h
            editing: dw.editing
            GradText {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                raw: Theme.fmt(ctx.now, "dddd, d MMMM").toUpperCase()
                font.family: Theme.font; font.pixelSize: 13; font.letterSpacing: 4
                color: Theme.c.bright
            }
        }
    }

    // hint: what to do next (inst.text replaces it)
    Component {
        id: cHint
        Card {
            framed: dw.frame
            bg: dw.bg
            pic: dw.inst.bgFile ?? ""
            dark: dw.inst.bgDark ?? 0.55
            boxH: dw.h
            editing: dw.editing
            GradText {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                raw: dw.inst.text || (Theme.lockStep === 2 || ctx.step === 2 ? "enter unlocks  ·  esc goes back" : "press any key to unlock")
                font.family: Theme.font; font.pixelSize: 13; font.letterSpacing: 2
                color: Theme.c.fg
            }
        }
    }

    // ---- weather: now + 3 days from wttr.in (inst.city, empty = where your IP is; inst.units c | f), every 30 min
    Component {
        id: cWeather
        Card {
            id: wc
            framed: dw.frame
            bg: dw.bg
            pic: dw.inst.bgFile ?? ""
            dark: dw.inst.bgDark ?? 0.55
            boxH: dw.h
            editing: dw.editing
            readonly property string city: (dw.inst.city ?? "").trim()
            readonly property bool fahr: dw.inst.units === "f"
            property var data: null
            property bool failed: false
            readonly property var now: data ? data.current_condition[0] : null
            // the place's own time and sun, not this computer's ("2026-12-24 01:10 AM", "06:34 AM")
            readonly property bool night: {
                const min = t => { const m = /(\d+):(\d+) ([AP])M/.exec(t ?? ""); return m ? (m[1] % 12 + (m[3] === "P" ? 12 : 0)) * 60 + Number(m[2]) : -1; };
                const a = data?.weather?.[0]?.astronomy?.[0], t = min(now?.localObsDateTime), up = min(a?.sunrise), down = min(a?.sunset);
                return t >= 0 && up >= 0 && down >= 0 && (t < up || t > down);
            }
            readonly property string place: city || (data?.nearest_area?.[0]?.areaName?.[0]?.value ?? "")
            title: dw.look === "line" || dw.look === "now" ? "" : "WEATHER" + (place ? "  ·  " + place.toUpperCase() : "")
            clickable: true
            onClicked: Qt.openUrlExternally("https://wttr.in/" + encodeURIComponent(city))
            function deg(c, f) { return (fahr ? f : c) + "°"; }
            // a new city: drop the old place's numbers and fetch soon (not at the next 30 min tick)
            onCityChanged: { data = null; failed = false; fetch.interval = 1500; fetch.restart(); }
            Process {
                id: weatherProc
                command: ["curl", "-s", "-m", "15", "https://wttr.in/" + encodeURIComponent(wc.city) + "?format=j1"]
                stdout: StdioCollector {
                    onStreamFinished: {
                        try { wc.data = JSON.parse(text); wc.failed = false; } catch (e) { wc.failed = true; fetch.interval = 5 * 60000; }
                    }
                }
            }
            // a short wait after a city edit (each keystroke would fetch), then every 30 min (5 when it failed)
            Timer {
                id: fetch
                interval: 1500
                running: true
                onTriggered: { if (!weatherProc.running) weatherProc.running = true; interval = 30 * 60000; restart(); }
            }

            GradText {
                visible: !wc.now
                raw: wc.failed ? "can't reach wttr.in" + (wc.city ? " (or it doesn't know " + wc.city + ")" : "") : "looking outside..."
                width: parent.width
                wrapMode: Text.WordWrap
                font.family: Theme.font; font.pixelSize: 13; color: Theme.c.dim
            }
            // the line look: icon, degrees, words, place
            Item {
                visible: !!wc.now && dw.look === "line"
                width: parent.width
                height: 26
                WeatherIcon { anchors.verticalCenter: parent.verticalCenter; size: 24; kind: nowIcon.kind }
                LookText { id: lineDeg; x: 34; anchors.verticalCenter: parent.verticalCenter; raw: wc.now ? wc.deg(wc.now.temp_C, wc.now.temp_F) : ""; tr: false; px: 26; font.bold: true; color: Theme.c.bright }
                LookText { id: linePlace; anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; raw: wc.place; tr: false; color: Theme.c.mid }
                LookText { x: lineDeg.x + lineDeg.width + 10; width: linePlace.x - x - 8; anchors.verticalCenter: parent.verticalCenter; elide: Text.ElideRight; raw: (wc.now?.weatherDesc?.[0]?.value ?? "").trim().toLowerCase() }
            }
            Row {
                visible: !!wc.now && (!dw.look || dw.look === "now")
                spacing: 14
                WeatherIcon {
                    id: nowIcon
                    anchors.verticalCenter: parent.verticalCenter
                    size: 48
                    kind: nowIcon.pick({ code: wc.now?.weatherCode, night: wc.night, wind: Number(wc.now?.windspeedKmph), moon: wc.data?.weather?.[0]?.astronomy?.[0]?.moon_phase })
                }
                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    GradText {
                        raw: wc.now ? wc.deg(wc.now.temp_C, wc.now.temp_F) : ""
                        tr: false
                        font.family: Theme.font; font.pixelSize: 34; font.bold: true
                        color: Theme.c.bright
                    }
                    GradText {
                        raw: (wc.now?.weatherDesc?.[0]?.value ?? "").trim().toLowerCase()
                        font.family: Theme.font; font.pixelSize: 13; color: Theme.c.fg
                    }
                }
            }
            GradText {
                visible: !!wc.now && !dw.look
                width: parent.width
                elide: Text.ElideRight
                raw: wc.now ? "feels " + wc.deg(wc.now.FeelsLikeC, wc.now.FeelsLikeF) + "  ·  wind "
                    + (wc.fahr ? wc.now.windspeedMiles + " mph" : wc.now.windspeedKmph + " km/h") + "  ·  " + wc.now.humidity + "%" : ""
                tr: false
                font.family: Theme.font; font.pixelSize: 13; color: Theme.c.dim
            }
            Row {
                visible: !!wc.data && (!dw.look || dw.look === "days")
                width: parent.width
                Repeater {
                    model: wc.data ? wc.data.weather.slice(0, 3) : []
                    Column {
                        required property var modelData
                        required property int index
                        width: parent.width / 3
                        spacing: 4
                        GradText {
                            raw: index === 0 ? "TODAY" : Theme.fmt(new Date(modelData.date + "T12:00:00"), "ddd").toUpperCase()
                            font.family: Theme.font; font.pixelSize: 13; font.letterSpacing: 1; color: Theme.c.mid
                        }
                        Row {
                            spacing: 6
                            WeatherIcon { id: dayIcon; anchors.verticalCenter: parent.verticalCenter; size: 24; kind: dayIcon.pick({ code: modelData.hourly?.[4]?.weatherCode, wind: Number(modelData.hourly?.[4]?.windspeedKmph) }) }
                            GradText {
                                anchors.verticalCenter: parent.verticalCenter
                                raw: wc.deg(modelData.maxtempC, modelData.maxtempF) + " " + wc.deg(modelData.mintempC, modelData.mintempF)
                                tr: false
                                font.family: Theme.font; font.pixelSize: 13; color: Theme.c.fg
                            }
                        }
                    }
                }
            }
        }
    }

    // ---- guestbook: a sticky note anyone at the desk can scribble on (left-drag), kept as a png per card
    Component {
        id: cGuestbook
        Card {
            id: gb
            title: "GUESTBOOK"
            framed: dw.frame
            bg: dw.bg
            pic: dw.inst.bgFile ?? ""
            dark: dw.inst.bgDark ?? 0.55
            boxH: dw.h
            editing: dw.editing
            readonly property string file: Theme.home + "/.local/state/saltator/guestbook-" + (dw.inst.id || "1") + ".png"
            Item {
                width: parent.width
                height: gb.availH > 0 ? gb.availH : 160
                Rectangle { anchors.fill: parent; color: Theme.c.bg_alt; opacity: 0.6 }
                Canvas {
                    id: ink
                    anchors.fill: parent
                    property var last: null
                    property var stroke: []
                    property bool wipe: false
                    property bool loaded: false
                    Component.onCompleted: loadImage("file://" + gb.file)
                    onImageLoaded: { loaded = true; requestPaint(); }
                    onPaint: {
                        const ctx = getContext("2d");
                        if (wipe) { ctx.clearRect(0, 0, width, height); wipe = false; }
                        if (loaded) { ctx.drawImage("file://" + gb.file, 0, 0); unloadImage("file://" + gb.file); loaded = false; }
                        ctx.strokeStyle = Theme.c.bright;
                        ctx.lineWidth = 2;
                        ctx.lineCap = "square";
                        for (const seg of stroke) {
                            ctx.beginPath();
                            ctx.moveTo(seg[0], seg[1]);
                            ctx.lineTo(seg[2], seg[3]);
                            ctx.stroke();
                        }
                        stroke = [];
                    }
                    MouseArea {
                        anchors.fill: parent
                        enabled: !dw.editing
                        cursorShape: Qt.CrossCursor
                        preventStealing: true
                        onPressed: m => ink.last = [m.x, m.y]
                        onPositionChanged: m => {
                            if (!ink.last) return;
                            ink.stroke = ink.stroke.concat([[ink.last[0], ink.last[1], m.x, m.y]]);
                            ink.last = [m.x, m.y];
                            ink.requestPaint();
                        }
                        onReleased: { ink.last = null; saveLater.restart(); Theme.achieve("guestbook"); }
                    }
                    Timer { id: saveLater; interval: 600; onTriggered: ink.save(gb.file) }
                }
                GradText {
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    anchors.margins: 4
                    raw: "clear"
                    font.family: Theme.font; font.pixelSize: 13
                    color: Theme.c.dim
                    MouseArea {
                        anchors.fill: parent
                        anchors.margins: -4
                        enabled: !dw.editing
                        cursorShape: Qt.PointingHandCursor
                        onClicked: { ink.wipe = true; ink.requestPaint(); saveLater.restart(); }
                    }
                }
            }
        }
    }

    // ---- activity: the date popup's pfp + year grid as a card; cells shrink to the card's width
    Component {
        id: cActivity
        Card {
            id: act
            framed: dw.frame
            bg: dw.bg
            pic: dw.inst.bgFile ?? ""
            dark: dw.inst.bgDark ?? 0.55
            boxH: dw.h
            editing: dw.editing

            readonly property string source: Theme.settings.activity_source === "github" ? "github" : "local"
            readonly property string ghUser: Theme.settings.activity_github || ""
            property var data_: null
            property string hover: ""
            readonly property var weeks: data_?.weeks ?? []
            readonly property string avatar: source === "github" ? (data_?.avatar ?? "") : (Theme.settings.activity_avatar || "")
            readonly property string who: source === "github" ? (ghUser || "github") : (Quickshell.env("USER") || "me")
            // grid geometry from the width: day labels only when there's room for them
            readonly property int lpad: width >= 420 ? 30 : 0
            readonly property real step: Math.max(2, (width - 2 * pad - lpad) / 53)
            readonly property real cell: Math.max(1.5, step * 0.8)

            function reload() {
                if (source === "github" && !ghUser) { data_ = null; return; }
                actProc.command = ["python3", "-I", Theme.home + "/.config/saltator/activity.py", source, ghUser];
                actProc.running = true;
            }
            Component.onCompleted: reload()
            onSourceChanged: { data_ = null; reload(); }
            onGhUserChanged: { data_ = null; reload(); }

            function mix(a, b, t) { a = Qt.color(a); b = Qt.color(b); return Qt.rgba(a.r + (b.r - a.r) * t, a.g + (b.g - a.g) * t, a.b + (b.b - a.b) * t, 1); }
            function levelColor(l) {
                return l <= 0 ? Theme.c.bg_alt : mix(Theme.c.dim, l >= 4 ? Theme.c.bright : Theme.c.fg, (l - 1) / 3 * 0.85 + 0.15);
            }
            function hm(min) { const h = Math.floor(min / 60), m = min % 60; return h ? h + "h" + (m ? " " + m + "m" : "") : m + "m"; }
            function amount(n) {
                return source === "local" ? (n ? hm(n) + " on" : "off") : (n ? n : "no") + " contribution" + (n === 1 ? "" : "s");
            }
            readonly property string summary: !data_ ? (source === "github" && !ghUser ? "set a github user in the date popup" : "loading...")
                : data_.error ? data_.error
                : source === "local" ? Math.round(data_.total / 60) + "h of PC time in the last year"
                : data_.total + " contributions in the last year"
            readonly property var months: {
                const out = [];
                const minCols = Math.ceil(28 / step);
                let prev = -1, lastCol = -99;
                for (let w = 0; w < weeks.length; w++) {
                    const c = weeks[w][0];
                    if (!c) continue;
                    const m = Number(c.d.slice(5, 7));
                    if (m !== prev && w - lastCol >= minCols) { out.push({ col: w, name: Theme.loc.monthName(m - 1, Locale.ShortFormat) }); lastCol = w; }
                    prev = m;
                }
                return out;
            }

            Process {
                id: actProc
                stdout: StdioCollector {
                    onStreamFinished: { try { act.data_ = JSON.parse(text); } catch (e) { act.data_ = { error: "bad data" }; } }
                }
            }
            // PC time grows through the day; github is cached 1h by activity.py
            Timer { interval: 30 * 60 * 1000; running: true; repeat: true; onTriggered: act.reload() }

            // header: pfp, name, total
            Item {
                width: parent.width
                height: 44
                Rectangle {
                    id: actPfp
                    width: 44; height: 44
                    color: Theme.c.bg_alt
                    border.width: 2
                    border.color: Theme.c.fg
                    Image {
                        id: actImg
                        anchors.fill: parent
                        anchors.margins: 2
                        source: act.avatar ? "file://" + act.avatar : ""
                        sourceSize.width: 84
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                        cache: false
                    }
                    GradText {
                        visible: actImg.status !== Image.Ready
                        anchors.centerIn: parent
                        raw: act.who.charAt(0).toUpperCase()
                        font.family: Theme.font; font.pixelSize: 20; font.bold: true
                        color: Theme.c.fg
                    }
                }
                Column {
                    anchors.left: actPfp.right; anchors.leftMargin: 10
                    anchors.right: parent.right
                    anchors.verticalCenter: actPfp.verticalCenter
                    spacing: 3
                    GradText { raw: act.who; font.family: Theme.font; font.pixelSize: 20; font.bold: true; color: Theme.c.fg }
                    GradText {
                        width: parent.width
                        elide: Text.ElideRight
                        raw: act.summary
                        font.family: Theme.font; font.pixelSize: 13
                        color: act.data_?.error ? Theme.c.bright : Theme.c.mid
                    }
                }
            }

            // the grid
            Item {
                id: actGraph
                readonly property int gtop: act.months.length && act.step >= 6 ? 18 : 0
                width: parent.width
                height: gtop + 6 * act.step + act.cell
                Repeater {
                    model: actGraph.gtop ? act.months : []
                    GradText {
                        required property var modelData
                        x: act.lpad + modelData.col * act.step
                        raw: modelData.name
                        font.family: Theme.font; font.pixelSize: 13
                        color: Theme.c.mid
                    }
                }
                Repeater {
                    model: act.lpad ? [[1, "Mon"], [3, "Wed"], [5, "Fri"]] : []
                    GradText {
                        required property var modelData
                        y: actGraph.gtop + modelData[0] * act.step + (act.cell - height) / 2
                        raw: modelData[1]
                        font.family: Theme.font; font.pixelSize: 13
                        color: Theme.c.mid
                    }
                }
                Repeater {
                    model: act.weeks.length
                    Item {
                        id: actWk
                        required property int index
                        x: act.lpad + index * act.step
                        y: actGraph.gtop
                        Repeater {
                            model: act.weeks[actWk.index]
                            Rectangle {
                                required property var modelData
                                required property int index
                                y: index * act.step
                                width: act.cell; height: act.cell; radius: Math.min(width / 3, Theme.round / 5)
                                visible: modelData !== null
                                color: act.levelColor(modelData?.l ?? 0)
                                border.width: dayHover.containsMouse ? 1 : 0
                                border.color: Theme.c.bright
                                MouseArea {
                                    id: dayHover
                                    anchors.fill: parent
                                    enabled: !act.editing
                                    hoverEnabled: true
                                    onContainsMouseChanged: {
                                        if (containsMouse && parent.modelData)
                                            act.hover = act.amount(parent.modelData.n) + " on "
                                                + Theme.fmt(new Date(parent.modelData.d + "T12:00:00"), "ddd d MMM yyyy");
                                        else if (!containsMouse) act.hover = "";
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // footer: hovered day, legend
            Item {
                width: parent.width
                height: 16
                GradText {
                    x: act.lpad
                    width: parent.width - x - legend.width - 8
                    elide: Text.ElideRight
                    raw: act.hover
                    font.family: Theme.font; font.pixelSize: 13
                    color: Theme.c.mid
                }
                Row {
                    id: legend
                    anchors.right: parent.right
                    spacing: 3
                    GradText { raw: "less "; font.family: Theme.font; font.pixelSize: 13; color: Theme.c.mid }
                    Repeater {
                        model: 5
                        Rectangle {
                            required property int index
                            anchors.verticalCenter: parent.verticalCenter
                            width: 11; height: 11
                            color: act.levelColor(index)
                        }
                    }
                    GradText { raw: " more"; font.family: Theme.font; font.pixelSize: 13; color: Theme.c.mid }
                }
            }
        }
    }

    // ---- discord: who sent a private message or is calling (Notifs.dms). click: focus Discord and clear
    Component {
        id: cDiscord
        Card {
            framed: dw.frame
            bg: dw.bg
            pic: dw.inst.bgFile ?? ""
            dark: dw.inst.bgDark ?? 0.55
            boxH: dw.h
            editing: dw.editing
            clickable: true
            title: "DISCORD DMS" + (Notifs.dms.length ? "  ·  " + Notifs.dms.reduce((a, d) => a + d.count, 0) : "")
            onClicked: {
                dw.openDiscord();
            }
            GradText {
                visible: !Notifs.dms.length
                raw: "no new messages"
                font.family: Theme.font; font.pixelSize: 13
                color: Theme.c.dim
            }
            // clear, in the title's row
            Item {
                width: parent.width
                height: 1
                visible: Notifs.dms.length > 0
                Block {
                    x: parent.width - width
                    y: -25
                    width: implicitWidth
                    height: implicitHeight
                    border.width: 1
                    text: "clear"
                    pad: 5
                    onClicked: Notifs.dms = []
                }
            }
            Repeater {
                // calls first
                model: Notifs.dms.filter(d => d.call).concat(Notifs.dms.filter(d => !d.call))
                Rectangle {
                    id: dmRow
                    required property var modelData
                    readonly property bool call: modelData.call
                    readonly property bool ringing: modelData.ringing
                    readonly property color ink: ringing ? "#ffffff" : Theme.c.bg
                    property real glow: 0
                    width: parent.width
                    height: call ? 24 : 18
                    // ringing: a red siren, up and down. a call that stopped: a filled bar. a message: a plain line
                    color: ringing ? Qt.rgba(0.22 + 0.73 * glow, 0.04 + 0.1 * glow, 0.06 + 0.1 * glow, 1) : call ? Theme.c.fg : "transparent"
                    SequentialAnimation on glow {
                        running: dmRow.ringing
                        loops: Animation.Infinite
                        NumberAnimation { from: 0; to: 1; duration: 450; easing.type: Easing.InOutSine }
                        NumberAnimation { from: 1; to: 0; duration: 450; easing.type: Easing.InOutSine }
                    }
                    GradText {
                        x: dmRow.call ? 8 : 0
                        anchors.verticalCenter: parent.verticalCenter
                        raw: dmRow.call ? "CALL" : dmRow.modelData.group ? "group" : "msg"
                        grad: false
                        font.family: Theme.font; font.pixelSize: 13; font.bold: dmRow.call
                        color: dmRow.call ? dmRow.ink : Theme.c.dim
                    }
                    GradText {
                        x: 46
                        width: dmInfo.x - x - 8
                        anchors.verticalCenter: parent.verticalCenter
                        elide: Text.ElideRight
                        textFormat: Text.PlainText
                        raw: dmRow.modelData.name
                        tr: false
                        grad: false
                        font.family: Theme.font; font.pixelSize: 13; font.bold: dmRow.call
                        color: dmRow.call ? dmRow.ink : Theme.c.bright
                    }
                    GradText {
                        id: dmInfo
                        anchors.right: parent.right
                        anchors.rightMargin: dmRow.call ? 8 : 0
                        anchors.verticalCenter: parent.verticalCenter
                        raw: (dmRow.modelData.count > 1 ? "x" + dmRow.modelData.count + "  " : "") + Notifs.agoMs(dmRow.modelData.at)
                        grad: false
                        font.family: Theme.font; font.pixelSize: 13
                        color: dmRow.call ? dmRow.ink : Theme.c.mid
                    }
                }
            }
        }
    }

    // ---- blob clock: two fat hands and a dot for the seconds, click for timers
    Component {
        id: cBlobClock
        Card {
            id: blobCard
            framed: dw.frame
            bg: dw.bg
            pic: dw.inst.bgFile ?? ""
            dark: dw.inst.bgDark ?? 0.55
            boxH: dw.h
            editing: dw.editing
            clickable: true
            onClicked: Theme.toggle("timer", ctx.modelData.name)
            PixBlob {
                readonly property int side: Math.floor((blobCard.availH > 0 ? Math.min(blobCard.availH, parent.width) : parent.width) / 4) * 4
                function hand(turn, len, w, color) {
                    const a = turn * 2 * Math.PI;
                    return { x0: 0, y0: 0, x1: Math.sin(a) * len, y1: -Math.cos(a) * len, w: w, color: color };
                }
                anchors.horizontalCenter: parent.horizontalCenter
                width: side; height: side
                px: 4
                fill: dw.bare ? "transparent" : Theme.c.bg
                opacity: dw.bare ? Math.max(0.1, dw.bg) : 1
                segs: {
                    const h = ctx.now.getHours(), m = ctx.now.getMinutes(), s = ctx.now.getSeconds();
                    const sec = s / 60 * 2 * Math.PI, sx = Math.sin(sec) * 0.74, sy = -Math.cos(sec) * 0.74;
                    // no face behind them: marks at 12 / 3 / 6 / 9 say which way is up
                    const marks = dw.bare ? [0, 1, 2, 3].map(i => {
                        const x = Math.sin(i * Math.PI / 2) * 0.8, y = -Math.cos(i * Math.PI / 2) * 0.8;
                        return { x0: x, y0: y, x1: x, y1: y, w: 0.05, color: Theme.c.bright };
                    }) : [];
                    return [
                        ...marks,
                        hand((h % 12 + m / 60) / 12, 0.34, 0.08, Theme.c.fg),
                        hand((m + s / 60) / 60, 0.58, 0.06, Theme.c.bright),
                        { x0: sx, y0: sy, x1: sx, y1: sy, w: 0.07, color: Theme.c.mid },
                    ];
                }
            }
        }
    }

    // ---- disc: the cover as a round spinning record in a thick frame: rim, progress ring, gap;
    // click = play / pause, scroll = skip
    Component {
        id: cDisc
        Card {
            id: disc
            framed: dw.frame
            bg: dw.bg
            pic: dw.inst.bgFile ?? ""
            dark: dw.inst.bgDark ?? 0.55
            boxH: dw.h
            editing: dw.editing
            // always there: with nothing playing it's an empty record, a click opens the music player
            shown: true
            readonly property bool playing: ctx.player !== null && !!ctx.player.trackTitle
            readonly property int side: Math.floor(Math.max(60, Math.min(width - 2 * pad, availH > 0 ? availH : 9999)) / 2) * 2
            // the frame grows with the disc
            readonly property int rim: Math.max(3, Math.round(side * 0.02))
            readonly property int band: Math.max(8, Math.round(side * 0.055))      // progress ring
            readonly property int gap: Math.max(4, Math.round(side * 0.025))
            readonly property real ringR: side / 2 - rim - band / 2
            // firefox often drops the cover (paused, after a seek): use the youtube thumbnail of the same video then
            readonly property string art: {
                if (!playing) return "";
                if (ctx.player?.trackArtUrl) return ctx.player.trackArtUrl;
                const m = String(ctx.player?.metadata?.["xesam:url"] ?? "").match(/(?:youtube\.com\/(?:watch\?(?:.*&)?v=|shorts\/|live\/)|youtu\.be\/)([\w-]{11})/);
                return m ? "https://i.ytimg.com/vi/" + m[1] + "/mqdefault.jpg" : "";
            }
            Item {
                anchors.horizontalCenter: parent.horizontalCenter
                width: disc.side; height: disc.side
                // the editor's opacity fades the whole record; never fully gone, or it can't be found again
                opacity: Math.max(0.1, dw.bg)
                Canvas {
                    id: ringC
                    // the plate has a hole behind the cover, or it would show through a faded one
                    readonly property real hole: record.width / 2 - 1
                    onHoleChanged: requestPaint()
                    anchors.fill: parent
                    readonly property int steps: disc.playing && ctx.player.length > 0
                        ? Math.round(Math.max(0, Math.min(1, ctx.pos / ctx.player.length)) * 240) : 0
                    readonly property color tint: Theme.c.fg
                    onStepsChanged: requestPaint()
                    onTintChanged: requestPaint()
                    onWidthChanged: requestPaint()
                    onPaint: {
                        const g = getContext("2d"), R = width / 2, top = -Math.PI / 2;
                        g.clearRect(0, 0, width, height);
                        g.fillStyle = String(Theme.c.outer);
                        g.beginPath(); g.arc(R, R, R, 0, 2 * Math.PI); g.fill();
                        if (hole > 0) {
                            g.globalCompositeOperation = "destination-out";
                            g.beginPath(); g.arc(R, R, hole, 0, 2 * Math.PI); g.fill();
                            g.globalCompositeOperation = "source-over";
                        }
                        g.lineWidth = disc.band;
                        g.strokeStyle = String(Theme.c.bg_alt);
                        g.beginPath(); g.arc(R, R, disc.ringR, 0, 2 * Math.PI); g.stroke();
                        // theme color -> white along the ring, like the meters
                        for (let i = 0; i < 24 && i * 10 < steps; i++) {
                            g.strokeStyle = String(Theme.barGrad ? Theme.shade(Theme.c.fg, i / 23) : Theme.c.fg);
                            g.beginPath();
                            // a hair of overlap, or the joints show
                            g.arc(R, R, disc.ringR, top + i / 24 * 2 * Math.PI - (i ? 0.02 : 0), top + Math.min(steps, (i + 1) * 10) / 240 * 2 * Math.PI);
                            g.stroke();
                        }
                    }
                }
                Image {
                    // the cover, shrunk to the record's size while loading. Canvas shrinks roughly (speckled lines), so it
                    // gets a snapshot of this one
                    id: cover
                    visible: false
                    width: record.width; height: record.width
                    source: disc.art
                    sourceSize.height: record.width
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    onStatusChanged: record.grab()
                }
                Canvas {
                    id: record
                    property var snap: null     // the snapshot lives as long as this does
                    property string held: ""
                    readonly property string art: snap ? String(snap.url) : ""
                    property bool ready: false
                    function grab() {
                        if (cover.status === Image.Loading) return;
                        if (cover.status !== Image.Ready || width < 8) { snap = null; requestPaint(); return; }
                        cover.grabToImage(r => { if (cover.status === Image.Ready) record.snap = r; });
                    }
                    function take() {
                        if (held) unloadImage(held);
                        held = art;
                        ready = false;
                        if (art) { loadImage(art); ready = isImageLoaded(art); }
                        requestPaint();
                    }
                    onArtChanged: if (available) take()
                    onAvailableChanged: if (available) take()
                    onImageLoaded: { ready = !!art && isImageLoaded(art); requestPaint(); }
                    anchors.centerIn: parent
                    width: disc.side - 2 * (disc.rim + disc.band + disc.gap); height: width
                    readonly property color tint: Theme.c.fg
                    onTintChanged: requestPaint()
                    onWidthChanged: { requestPaint(); grab(); }
                    onPaint: {
                        const g = getContext("2d"), R = width / 2;
                        const dot = (r, c) => { g.fillStyle = String(c); g.beginPath(); g.arc(R, R, r, 0, 2 * Math.PI); g.fill(); };
                        g.clearRect(0, 0, width, height);
                        if (ready) {
                            g.save();
                            g.beginPath(); g.arc(R, R, R, 0, 2 * Math.PI); g.clip();
                            g.drawImage(art, 0, 0, width, height);
                            g.restore();
                        } else {
                            // no cover: a plain record with a mark, so the spin still shows
                            dot(R, Theme.c.bg_alt);
                            g.fillStyle = String(Theme.c.fg);
                            g.fillRect(R - 3, R * 0.15, 6, R * 0.3);
                        }
                        dot(R * 0.14, Theme.c.outer);
                        dot(R * 0.05, Theme.c.fg);
                    }
                    // 10 steps a second: choppy on purpose, and cheap without a GPU
                    Timer {
                        interval: 100
                        repeat: true
                        running: !!ctx.player?.isPlaying && disc.shown && dw.visible
                        onTriggered: record.rotation = (record.rotation + 4) % 360
                    }
                }
                MouseArea {
                    anchors.fill: parent
                    enabled: !dw.editing
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (disc.playing && ctx.player.canTogglePlaying) ctx.player.togglePlaying();
                        else if (!disc.playing) Quickshell.execDetached(["saltator", "music"]);
                    }
                    // one skip per flick, not one per wheel event
                    onWheel: w => {
                        if (skipWait.running) return;
                        skipWait.start();
                        if (w.angleDelta.y > 0) { if (ctx.player?.canGoPrevious) ctx.player.previous(); }
                        else if (ctx.player?.canGoNext) ctx.player.next();
                    }
                    Timer { id: skipWait; interval: 500 }
                }
            }
        }
    }
}
