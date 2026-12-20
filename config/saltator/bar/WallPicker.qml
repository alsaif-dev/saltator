// wallpaper picker: thumbnail grid + live duotone preview of the selection with the chosen hue
// keys: arrows move, Tab / Shift+Tab change hue, C switches static/animated, F hearts the selection,
// V shows only hearted ones, Enter applies, Esc closes
import QtQuick
import Qt.labs.folderlistmodel
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

PanelWindow {
    id: picker

    required property var modelData
    screen: modelData
    visible: Theme.open === "wall" && Theme.output === modelData.name

    implicitWidth: 1180
    implicitHeight: 760
    color: "transparent"
    exclusiveZone: 0
    WlrLayershell.namespace: "saltator-wall"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: visible ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    readonly property string wallDir: Theme.home + "/Pictures/Wallpapers"
    readonly property string animDir: wallDir + "/Animated"
    readonly property string thumbDir: Theme.home + "/.cache/saltator/thumbs"
    readonly property var staticFilters: ["*.jpg", "*.jpeg", "*.png", "*.webp", "*.JPG", "*.PNG"]
    readonly property var animFilters: ["*.mp4", "*.webm", "*.mkv", "*.mov", "*.gif", "*.MP4", "*.GIF"]
    // "static" or "animated" (Wallpapers/Animated, played by mpvpaper as-is)
    property string category: "static"
    readonly property bool animated: category === "animated"
    // favorites: full paths in settings.json wall_favs, shared by both categories; favOnly narrows the grid to them
    readonly property var favs: Theme.settings.wall_favs || []
    property bool favOnly: false
    function isFav(p) { return favs.indexOf(p) >= 0; }
    function toggleFav(p) {
        if (!p) return;
        Theme.set("wall_favs", isFav(p) ? favs.filter(x => x !== p) : favs.concat([p]));
    }
    // hearted files of one folder, as FolderListModel name filters (glob chars escaped); none -> a name no file has
    function favNames(dir) {
        const n = favs.filter(p => p.startsWith(dir + "/") && p.indexOf("/", dir.length + 1) < 0)
            .map(p => p.slice(dir.length + 1).replace(/[*?\[]/g, c => "[" + c + "]"));
        return n.length ? n : ["\u0001"];
    }
    function favCount(dir) { return favs.filter(p => p.startsWith(dir + "/") && p.indexOf("/", dir.length + 1) < 0).length; }
    readonly property var hues: [
        { name: "auto", h: -1, r: ["#3a3a3a", "#6e6e6e", "#a6a6a6", "#dedede"] },
        // palettes (gen.py PALETTES): c = main swatch, r = dark + ramp, for the chip strip / preview bar
        { name: "violet", h: -3, c: "#C1AEDF", r: ["#381b66", "#B9A3DB", "#C7B6E2", "#E3DAF0"] }, { name: "wine", h: -3, c: "#E1B1BD", r: ["#6a2433", "#DBA3B1", "#E4BBC4", "#F2DDE1"] },
        { name: "denim", h: -3, c: "#B2C1DF", r: ["#253d69", "#A1B3D9", "#B9C7E2", "#DCE3F0"] }, { name: "slate", h: -3, c: "#768AA2", r: ["#151e31", "#60738B", "#8A9EB6", "#AEC4DC"] },
        { name: "moss", h: -3, c: "#707F60", r: ["#111f0d", "#68795B", "#788565", "#9DA17D"] }, { name: "sand", h: -3, c: "#B6A58A", r: ["#271b10", "#AD9C82", "#C8B699", "#D8C5A6"] },
        { name: "mint", h: -3, c: "#AFDFCF", r: ["#225946", "#A3DCC9", "#B7E1D3", "#DBF0E9"] }, { name: "peach", h: -3, c: "#DFC0AF", r: ["#623318", "#DCB8A3", "#E1C6B7", "#F0E3DB"] },
        { name: "sky", h: -3, c: "#AFD3DF", r: ["#1c4e5f", "#A3CEDC", "#B7D7E1", "#DBEBF0"] }, { name: "plum", h: -3, c: "#DFAFDF", r: ["#592259", "#DCA3DC", "#E1B7E1", "#F0DBF0"] },
        { name: "lemon", h: -3, c: "#DFD9AF", r: ["#5f561c", "#DCD4A3", "#E1DCB7", "#F0EDDB"] }, { name: "ocean", h: -3, c: "#67999E", r: ["#0f2b2e", "#5A888C", "#79A5A9", "#9FBEC1"] },
        { name: "rust", h: -3, c: "#A17663", r: ["#2f180e", "#8F6756", "#AD8676", "#C4A89C"] }, { name: "ash", h: -3, c: "#7D8087", r: ["#1d1e20", "#6E7177", "#8D9096", "#ADAFB3"] },
        { name: "forest", h: -3, c: "#6E967B", r: ["#112c1a", "#60856D", "#80A38C", "#A3BDAC"] }, { name: "dusk", h: -3, c: "#71699B", r: ["#16122b", "#635C8A", "#837BA7", "#A5A0C0"] },
        { name: "amber", h: -3, c: "#E3CEAB", r: ["#594522", "#E0C89F", "#E4D2B4", "#F2E9D9"] }, { name: "coral", h: -3, c: "#E1B5AD", r: ["#592b22", "#DFABA0", "#E3BDB5", "#F1DEDA"] },
        { name: "teal", h: -3, c: "#ADE1E0", r: ["#225957", "#A0DFDD", "#B5E3E2", "#DAF1F0"] },
    ]
    readonly property string current: curSource.text().trim()
    // colors "auto" gives the selected wallpaper (gen.py --preview prints them); gray until the first render
    property var autoRamp: hues[0].r
    readonly property var ramp: hue === "auto" ? autoRamp : hues[hueIndex].r
    function rampOf(item) { return item.name === "auto" ? autoRamp : item.r; }
    property int hueIndex: 0
    property string style: "duotone"   // or "original": wallpaper untouched, colors still extracted
    readonly property string hue: hues[hueIndex].name
    readonly property string selected: grid.currentIndex >= 0 && grid.currentIndex < folder.count ? folder.get(grid.currentIndex, "filePath") || "" : ""
    readonly property string selectedThumb: selected
        ? thumbDir + "/" + selected.split("/").pop() + "." + folder.get(grid.currentIndex, "fileSize") + ".jpg" : ""

    // preview renders alternate between two files so the Image actually reloads
    property int previewGen: 0
    property string previewSrc: ""

    FolderListModel {
        id: folder
        folder: "file://" + (picker.animated ? picker.animDir : picker.wallDir)
        nameFilters: picker.favOnly ? picker.favNames(picker.animated ? picker.animDir : picker.wallDir)
            : picker.animated ? picker.animFilters : picker.staticFilters
        showDirs: false
        sortField: FolderListModel.Name
        onStatusChanged: if (status === FolderListModel.Ready) picker.selectCurrent()
        // un-hearting in favorites-only drops the cell: keep the selection inside the list
        onCountChanged: if (grid.currentIndex >= count) grid.currentIndex = count - 1
    }
    // counts for the category buttons
    FolderListModel { id: staticCount; folder: "file://" + picker.wallDir; nameFilters: picker.staticFilters; showDirs: false }
    FolderListModel { id: animCount; folder: "file://" + picker.animDir; nameFilters: picker.animFilters; showDirs: false }

    FileView { id: curSource; path: Theme.home + "/.local/state/saltator/source"; blockLoading: true }
    FileView { id: curHue; path: Theme.home + "/.local/state/saltator/hue"; blockLoading: true }
    FileView { id: curStyle; path: Theme.home + "/.local/state/saltator/style"; blockLoading: true }

    // created by a LazyLoader in shell.qml when opened; the folder listing arrives a moment later
    Component.onCompleted: {
        Quickshell.execDetached(["saltator", "thumbs"]);
        curSource.reload();
        curHue.reload();
        curStyle.reload();
        if (curSource.text().trim().startsWith(animDir + "/")) category = "animated";
        style = curStyle.text().trim() === "original" ? "original" : "duotone";
        const h = hues.findIndex(x => x.name === curHue.text().trim());
        hueIndex = h >= 0 ? h : 0;
        selectCurrent();
        grid.forceActiveFocus();
        render.restart();
    }
    // file to keep selected when the list refilters (favorites on/off), else the current wallpaper
    property string keepName: ""
    function setFavOnly(on) {
        if (on === favOnly) return;
        keepName = selected.split("/").pop();
        favOnly = on;
    }
    function selectCurrent() {
        const name = keepName || curSource.text().trim().split("/").pop();
        keepName = "";
        if (grid.currentIndex >= folder.count) grid.currentIndex = folder.count ? 0 : -1;
        for (let i = 0; i < folder.count; i++) {
            if (folder.get(i, "fileName") === name) { grid.currentIndex = i; break; }
        }
        // after the cells have their size, or it scrolls to the wrong row
        Qt.callLater(() => grid.positionViewAtIndex(grid.currentIndex, GridView.Center));
    }
    onSelectedChanged: if (visible) render.restart()
    function setCategory(c) {
        if (c === category) return;
        grid.currentIndex = 0;
        category = c;
        render.restart();
    }
    onHueChanged: if (visible) render.restart()
    // the hue stays when switching duotone / original: auto gives the same shell colors for both
    onStyleChanged: if (visible) render.restart()

    // debounce so holding an arrow key doesn't spawn a render per step
    Timer { id: render; interval: 120; onTriggered: previewProc.start() }
    Process {
        id: previewProc
        property string out: ""
        function start() {
            if (!picker.selected) { picker.previewSrc = ""; return; }
            running = false;
            out = Theme.home + "/.cache/saltator/preview-" + (picker.previewGen % 2) + ".png";
            // animated: preview the cached first-frame thumb, always original colors
            command = picker.animated
                ? ["python3", "-I", Theme.home + "/.config/saltator/gen.py", "--preview", picker.selectedThumb, picker.hue, out, "original"]
                : ["python3", "-I", Theme.home + "/.config/saltator/gen.py", "--preview", picker.selected, picker.hue, out, picker.style];
            running = true;
        }
        stdout: StdioCollector {
            onStreamFinished: {
                try { const r = JSON.parse(text).auto; if (r?.length === 4) picker.autoRamp = r; } catch (e) {}
            }
        }
        onExited: code => {
            if (code !== 0) return;
            picker.previewSrc = "file://" + out;
            picker.previewGen++;
        }
    }

    function apply() {
        if (!selected) return;
        Quickshell.execDetached(animated ? ["saltator", "theme", selected, "--hue", hue]
            : ["saltator", "theme", selected, "--hue", hue, "--style", style]);
        Theme.open = "";
    }

    Rectangle {
        anchors.fill: parent
        color: Theme.c.outer

        Rectangle {
            anchors.fill: parent
            anchors.margins: 2
            color: Theme.c.bg
            border.width: 2
            border.color: Theme.c.fg

            // top bar: title, category tabs, position in the list
            Item {
                id: top
                x: 16; y: 12
                width: parent.width - 32; height: 24
                Row {
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 10
                    Row {
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 2
                        Repeater {
                            model: picker.ramp
                            Rectangle { required property string modelData; width: 4; height: 14; color: modelData }
                        }
                    }
                    GradText {
                        anchors.verticalCenter: parent.verticalCenter
                        raw: "WALLPAPER"
                        font.family: Theme.font; font.pixelSize: 14; font.letterSpacing: 4; font.bold: true
                        color: Theme.c.bright
                    }
                }
                Row {
                    anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                    spacing: 6
                    Block { text: "♥ " + picker.favCount(picker.animated ? picker.animDir : picker.wallDir); on: picker.favOnly; onClicked: picker.setFavOnly(!picker.favOnly) }
                    Item { width: 6; height: 1 }
                    Block { text: "static  " + staticCount.count; on: !picker.animated; onClicked: picker.setCategory("static") }
                    Block { text: "▶ animated  " + animCount.count; on: picker.animated; onClicked: picker.setCategory("animated") }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        leftPadding: 10
                        text: folder.count ? String(grid.currentIndex + 1).padStart(3, "0") + " / " + String(folder.count).padStart(3, "0") : "--- / ---"
                        font.family: Theme.font; font.pixelSize: 13; color: Theme.c.mid
                    }
                }
            }
            Rectangle { x: 16; y: top.y + top.height + 8; width: parent.width - 32; height: 1; color: Theme.c.dim; opacity: 0.6 }

            // left: preview + style + palette
            Column {
                id: side
                x: 16; y: top.y + top.height + 22
                width: 480
                spacing: 12

                Item {
                    width: parent.width; height: width * 9 / 16
                    Rectangle {
                        id: frame
                        anchors.fill: parent
                        color: Theme.c.bg_alt
                        border.width: 1; border.color: Theme.c.dim
                        Image {
                            anchors.fill: parent
                            anchors.margins: 4
                            source: picker.previewSrc
                            cache: false
                            asynchronous: true
                            fillMode: Image.PreserveAspectCrop
                        }
                        // file name bar over the bottom of the preview
                        Rectangle {
                            anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
                            anchors.margins: 4
                            height: 24
                            color: Theme.c.bg; opacity: 0.85
                        }
                        Row {
                            x: 12; anchors.bottom: parent.bottom; anchors.bottomMargin: 8
                            spacing: 8
                            Rectangle {
                                visible: picker.animated && picker.selected !== ""
                                width: animBadge.implicitWidth + 10; height: 16
                                color: Theme.c.fg
                                Text { id: animBadge; anchors.centerIn: parent; text: "▶ ANIM"; font.family: Theme.font; font.pixelSize: 11; color: Theme.c.bg }
                            }
                            GradText {
                                width: frame.width - 140
                                elide: Text.ElideMiddle
                                raw: picker.selected.split("/").pop()
                                font.family: Theme.font; font.pixelSize: 13; color: Theme.c.fg
                            }
                        }
                        Text {
                            anchors.right: parent.right; anchors.bottom: parent.bottom
                            anchors.rightMargin: 12; anchors.bottomMargin: 8
                            text: previewProc.running ? "rendering ▒" : picker.selected !== "" && picker.selected === picker.current ? "● current" : ""
                            font.family: Theme.font; font.pixelSize: 12; color: Theme.c.mid
                        }
                    }
                    PickerCorner { x: -5; y: -5 }
                    PickerCorner { x: parent.width - 9; y: -5; rotation: 90 }
                    PickerCorner { x: parent.width - 9; y: parent.height - 9; rotation: 180 }
                    PickerCorner { x: -5; y: parent.height - 9; rotation: 270 }
                }
                // the chosen palette, as a strip under the preview
                Row {
                    width: parent.width; height: 6
                    spacing: 2
                    Repeater {
                        model: picker.ramp
                        Rectangle { required property string modelData; width: (side.width - 6) / 4; height: 6; color: modelData }
                    }
                }

                Item {
                    visible: !picker.animated
                    width: parent.width; height: 24
                    GradText {
                        anchors.verticalCenter: parent.verticalCenter
                        raw: "STYLE"
                        font.family: Theme.font; font.pixelSize: 13; font.letterSpacing: 2
                        color: Theme.c.mid
                    }
                    Row {
                        anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                        spacing: 6
                        Block { width: 112; text: "◧ duotone"; on: picker.style === "duotone"; onClicked: picker.style = "duotone" }
                        Block { width: 112; text: "◨ original"; on: picker.style === "original"; onClicked: picker.style = "original" }
                    }
                    Rectangle { x: 72; width: parent.width - 72 - 242; anchors.verticalCenter: parent.verticalCenter; height: 1; color: Theme.c.dim; opacity: 0.6 }
                }

                PickerHeader { label: picker.style === "original" || picker.animated ? "PALETTE · bar + borders + terminal" : "PALETTE" }
                Grid {
                    columns: 4
                    spacing: 6
                    Repeater {
                        model: picker.hues
                        Rectangle {
                            id: chip
                            required property var modelData
                            required property int index
                            readonly property bool sel: index === picker.hueIndex
                            width: (side.width - 18) / 4; height: 28
                            // selected chip takes the palette's own color
                            color: sel ? (modelData.c ?? picker.autoRamp[2]) : chipArea.containsMouse ? Theme.c.bg_alt : "transparent"
                            border.width: 1
                            border.color: sel ? color : chipArea.containsMouse ? Theme.c.fg : Theme.c.dim
                            Row {
                                x: 8; anchors.verticalCenter: parent.verticalCenter
                                spacing: 1
                                Repeater {
                                    model: picker.rampOf(chip.modelData)
                                    Rectangle {
                                        required property string modelData
                                        required property int index
                                        width: 4; height: 6 + index * 3
                                        anchors.bottom: parent.bottom
                                        color: modelData
                                        // outlined on the filled (selected) chip, or the light bars vanish into it
                                        border.width: chip.sel ? 1 : 0
                                        border.color: picker.rampOf(chip.modelData)[0]
                                    }
                                }
                            }
                            Text {
                                x: 34; anchors.verticalCenter: parent.verticalCenter
                                text: chip.modelData.name
                                font.family: Theme.font; font.pixelSize: 13
                                color: chip.sel ? (picker.rampOf(chip.modelData)[0]) : Theme.c.fg
                            }
                            Text {
                                visible: chip.sel
                                anchors.right: parent.right; anchors.rightMargin: 7; anchors.verticalCenter: parent.verticalCenter
                                text: "◆"
                                font.pixelSize: 9
                                color: picker.rampOf(chip.modelData)[0]
                            }
                            MouseArea { id: chipArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: picker.hueIndex = chip.index }
                        }
                    }
                }

                Item { width: 1; height: 2 }
                Row {
                    spacing: 8
                    Block { width: 130; text: "⏎ APPLY"; on: true; onClicked: picker.apply() }
                    Block { text: "CANCEL"; onClicked: Theme.open = "" }
                    // identical wallpapers -> trash (`saltator dups`), the grid updates by itself
                    Block { text: "remove dupes"; dimmed: true; onClicked: Quickshell.execDetached(["saltator", "dups"]) }
                }
                Flow {
                    width: parent.width
                    spacing: 12
                    KeyHint { k: "←↑↓→"; label: "move" }
                    KeyHint { k: "tab"; label: "palette" }
                    KeyHint { k: "space"; label: "style" }
                    KeyHint { k: "c"; label: "category" }
                    KeyHint { k: "f"; label: "favorite" }
                    KeyHint { k: "v"; label: "only ♥" }
                    KeyHint { k: "esc"; label: "close" }
                }
                GradText {
                    visible: picker.animated
                    width: parent.width
                    wrapMode: Text.WordWrap
                    raw: "mp4 / webm / gif in ~/Pictures/Wallpapers/Animated · plays with mpvpaper, pauses when covered"
                    font.family: Theme.font; font.pixelSize: 13; color: Theme.c.dim
                }
            }

            // right: thumbnail grid
            GridView {
                id: grid
                anchors.left: side.right
                anchors.leftMargin: 16
                anchors.right: parent.right
                anchors.rightMargin: 12
                anchors.top: side.top
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 16
                clip: true
                model: folder
                cellWidth: Math.floor(width / 3)
                cellHeight: Math.round(cellWidth * 9 / 16) + 4
                focus: true
                highlightFollowsCurrentItem: true
                highlightMoveDuration: 0
                boundsBehavior: Flickable.StopAtBounds

                Keys.onReturnPressed: picker.apply()
                Keys.onEnterPressed: picker.apply()
                Keys.onEscapePressed: Theme.open = ""
                Keys.onTabPressed: picker.hueIndex = (picker.hueIndex + 1) % picker.hues.length
                Keys.onSpacePressed: if (!picker.animated) picker.style = picker.style === "original" ? "duotone" : "original"
                Keys.onPressed: e => {
                    if (e.key === Qt.Key_C) { picker.setCategory(picker.animated ? "static" : "animated"); e.accepted = true; }
                    else if (e.key === Qt.Key_F) { picker.toggleFav(picker.selected); e.accepted = true; }
                    else if (e.key === Qt.Key_V) { picker.setFavOnly(!picker.favOnly); e.accepted = true; }
                }
                Keys.onBacktabPressed: picker.hueIndex = (picker.hueIndex + picker.hues.length - 1) % picker.hues.length

                delegate: Item {
                    id: cell
                    required property int index
                    required property string fileName
                    required property string filePath
                    required property real fileSize
                    width: grid.cellWidth
                    height: grid.cellHeight

                    Rectangle {
                        anchors.fill: parent
                        anchors.margins: 3
                        color: Theme.c.bg_alt
                        border.width: cell.index === grid.currentIndex ? 2 : 1
                        border.color: cell.index === grid.currentIndex ? Theme.c.bright
                            : hover.containsMouse ? Theme.c.mid : Theme.c.outer

                        Image {
                            id: thumb
                            anchors.fill: parent
                            anchors.margins: cell.index === grid.currentIndex ? 4 : 3
                            asynchronous: true
                            fillMode: Image.PreserveAspectCrop
                            sourceSize.width: 360
                            source: "file://" + picker.thumbDir + "/" + cell.fileName + "." + cell.fileSize + ".jpg"
                            // thumbnail not cached yet: decode the original (slower)
                            onStatusChanged: if (status === Image.Error) source = "file://" + cell.filePath
                            opacity: cell.index === grid.currentIndex ? 1 : hover.containsMouse ? 0.9 : 0.55
                            Behavior on opacity { NumberAnimation { duration: 120 } }
                        }
                        // the wallpaper on screen now
                        Rectangle {
                            visible: cell.filePath === picker.current
                            anchors.left: parent.left; anchors.top: parent.top
                            anchors.margins: 6
                            width: nowText.implicitWidth + 10; height: 16
                            color: Theme.c.fg
                            Text { id: nowText; anchors.centerIn: parent; text: "● NOW"; font.family: Theme.font; font.pixelSize: 10; color: Theme.c.bg }
                        }
                        // heart: filled when favorite, an empty one on hover to click
                        Rectangle {
                            id: heart
                            readonly property bool fav: picker.isFav(cell.filePath)
                            visible: fav || hover.containsMouse || heartArea.containsMouse
                            anchors.left: parent.left; anchors.bottom: parent.bottom
                            anchors.margins: 6
                            width: 20; height: 18
                            color: fav ? Theme.c.fg : Theme.c.bg
                            border.width: heartArea.containsMouse ? 1 : 0
                            border.color: Theme.c.bright
                            Text {
                                anchors.centerIn: parent
                                text: heart.fav ? "♥" : "♡"
                                font.family: Theme.font; font.pixelSize: 13
                                color: heart.fav ? Theme.c.bg : Theme.c.fg
                            }
                        }
                        // selected: little tab on the bottom edge
                        Rectangle {
                            visible: cell.index === grid.currentIndex
                            anchors.horizontalCenter: parent.horizontalCenter; anchors.bottom: parent.bottom
                            width: 28; height: 3
                            color: Theme.c.bright
                        }
                        GradText {
                            visible: picker.animated
                            anchors.right: parent.right; anchors.top: parent.top
                            anchors.margins: 6
                            raw: "▶"
                            font.family: Theme.font; font.pixelSize: 13; color: Theme.c.bright
                            style: Text.Outline; styleColor: Theme.c.bg
                        }
                    }
                    MouseArea {
                        id: hover
                        anchors.fill: parent
                        hoverEnabled: true
                        onClicked: grid.currentIndex = cell.index
                        onDoubleClicked: { grid.currentIndex = cell.index; picker.apply(); }
                    }
                    // above the cell's MouseArea so a click hearts instead of selecting
                    MouseArea {
                        id: heartArea
                        x: 3 + heart.x - 2; y: 3 + heart.y - 2
                        width: heart.width + 4; height: heart.height + 4
                        hoverEnabled: true
                        onClicked: picker.toggleFav(cell.filePath)
                    }
                }
            }

            GradText {
                visible: folder.status === FolderListModel.Ready && folder.count === 0 && picker.favOnly
                anchors.centerIn: grid
                horizontalAlignment: Text.AlignHCenter
                raw: "no favorites here yet\n\nF or the ♡ on a thumbnail hearts one,\nV shows them all again"
                font.family: Theme.font; font.pixelSize: 13; color: Theme.c.mid
            }
            GradText {
                visible: folder.status === FolderListModel.Ready && folder.count === 0 && !picker.favOnly
                anchors.centerIn: grid
                horizontalAlignment: Text.AlignHCenter
                raw: "no animated wallpapers yet\n\ndrop .mp4 / .webm / .gif files into\n~/Pictures/Wallpapers/Animated"
                font.family: Theme.font; font.pixelSize: 13; color: Theme.c.mid
            }

            Rectangle {
                visible: grid.contentHeight > grid.height
                x: grid.x + grid.width + 5; y: grid.y
                width: 2; height: grid.height
                color: Theme.c.dim; opacity: 0.4
            }
            Rectangle {
                // blocky scrollbar
                visible: grid.contentHeight > grid.height
                x: grid.x + grid.width + 4
                width: 4
                y: grid.y + grid.visibleArea.yPosition * grid.height
                height: grid.visibleArea.heightRatio * grid.height
                color: Theme.c.fg
            }
        }
    }
}
