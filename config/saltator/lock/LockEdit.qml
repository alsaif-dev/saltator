// lock screen editor (`saltator lock edit`): add / drag / resize step-1 widgets, blur + dim per step.
// Every change is saved to lock.json right away; Esc or done closes
import QtQuick

Item {
    id: ed

    required property var host
    readonly property var shell: host.shell
    readonly property var c: host.c
    readonly property var cfg: host.cfg
    readonly property var sel: cfg.widgets.find(w => w.id === host.selected) ?? null
    readonly property var kinds: [
        ["clock", "clock", 9], ["tall", "tall clock", 10], ["date", "date", 1], ["media", "now playing", 4],
        ["disc", "disc", 5], ["text", "text", 2], ["hint", "locked hint", 1]
    ]
    function tr(en, ru) { return host.ru ? ru : en; }

    function setWidgets(list) { shell.patch({ widgets: list }); }
    function edit(id, p) { setWidgets(cfg.widgets.map(w => w.id === id ? Object.assign({}, w, p) : w)); }
    function remove(id) { setWidgets(cfg.widgets.filter(w => w.id !== id)); host.selected = ""; }
    function resize(id, d) {
        const w = cfg.widgets.find(w => w.id === id);
        if (w) edit(id, { s: Math.max(1, Math.min(30, (w.s || 1) + d)) });
    }
    function add(k) {
        const id = k[0] + "-" + Date.now().toString(36);
        setWidgets(cfg.widgets.concat([{ id: id, key: k[0], x: 0.5, y: 0.5, s: k[2], text: "" }]));
        host.selected = id;
        shell.step = 1;
    }

    component Bar: Rectangle {
        default property alias content: row.data
        implicitWidth: row.implicitWidth + 16
        implicitHeight: row.implicitHeight + 12
        color: ed.c.outer
        border.width: 2
        border.color: ed.c.fg
        Row { id: row; x: 8; y: 6; spacing: 4 }
    }
    component Label: Text {
        anchors.verticalCenter: parent ? parent.verticalCenter : undefined
        font.family: ed.host.font; font.pixelSize: 13
        color: ed.c.mid
        leftPadding: 4; rightPadding: 4
    }
    component Sep: Rectangle { width: 1; height: 22; anchors.verticalCenter: parent ? parent.verticalCenter : undefined; color: ed.c.dim }
    // 0..100 in 10 cells, click or drag
    component Cells: Item {
        id: cells
        property int value: 0
        signal moved(int v)
        anchors.verticalCenter: parent ? parent.verticalCenter : undefined
        implicitWidth: cellRow.implicitWidth
        implicitHeight: cellRow.implicitHeight
        Row {
            id: cellRow
            spacing: 2
            Repeater {
                model: 10
                Rectangle {
                    required property int index
                    width: 9; height: 16
                    color: index < Math.round(cells.value / 10) ? ed.c.fg : ed.c.bg_alt
                }
            }
        }
        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            // the first cell's left half = 0
            function at(x) { return Math.max(0, Math.min(100, Math.round(x / width * 10) * 10)); }
            onPressed: m => cells.moved(at(m.x))
            onPositionChanged: m => { if (pressed) cells.moved(at(m.x)); }
        }
    }

    // top: add widgets, steps, blur + dim of the step shown, done
    Column {
        anchors.horizontalCenter: parent.horizontalCenter
        y: 16
        spacing: 6
        Bar {
            anchors.horizontalCenter: parent.horizontalCenter
            Label { text: ed.tr("LOCK SCREEN", "ЭКРАН БЛОКИРОВКИ"); color: ed.c.bright; font.letterSpacing: 2 }
            Sep {}
            LockBtn { c: ed.c; label: ed.tr("step 1: widgets", "шаг 1: виджеты"); on: ed.shell.step === 1; onClicked: ed.shell.step = 1 }
            LockBtn { c: ed.c; label: ed.tr("step 2: password", "шаг 2: пароль"); on: ed.shell.step === 2; onClicked: { ed.shell.step = 2; ed.host.selected = ""; } }
            Sep {}
            Label { text: ed.tr("BLUR", "РАЗМЫТИЕ") }
            Cells { value: ed.cfg["blur" + ed.shell.step] ?? 0; onMoved: v => ed.shell.patch({ ["blur" + ed.shell.step]: v }) }
            Label { text: ed.tr("DARKER", "ТЕМНЕЕ") }
            Cells { value: ed.cfg["dim" + ed.shell.step] ?? 0; onMoved: v => ed.shell.patch({ ["dim" + ed.shell.step]: v }) }
            Sep {}
            LockBtn { c: ed.c; label: ed.tr("grid", "сетка"); on: ed.cfg.grid ?? true; onClicked: ed.shell.patch({ grid: !(ed.cfg.grid ?? true) }) }
            LockBtn { c: ed.c; label: ed.tr("done", "готово"); on: true; onClicked: Qt.callLater(Qt.quit) }
        }
        Bar {
            anchors.horizontalCenter: parent.horizontalCenter
            visible: ed.shell.step === 1
            Label { text: ed.tr("ADD", "ДОБАВИТЬ") }
            Repeater {
                model: ed.kinds
                LockBtn { required property var modelData; c: ed.c; label: "+ " + modelData[1]; onClicked: ed.add(modelData) }
            }
        }
        // selected widget
        Bar {
            anchors.horizontalCenter: parent.horizontalCenter
            visible: !!ed.sel && ed.shell.step === 1
            Label { text: (ed.kinds.find(k => k[0] === ed.sel?.key)?.[1] ?? "").toUpperCase(); color: ed.c.bright }
            Sep {}
            Label { text: ed.tr("SIZE", "РАЗМЕР") }
            LockBtn { c: ed.c; label: "-"; onClicked: ed.resize(ed.host.selected, -1) }
            Label { text: String(ed.sel?.s ?? 1); color: ed.c.fg; width: 30; horizontalAlignment: Text.AlignHCenter }
            LockBtn { c: ed.c; label: "+"; onClicked: ed.resize(ed.host.selected, 1) }
            Sep {}
            Rectangle {
                visible: ed.sel?.key === "text"
                width: 260; height: 28
                color: ed.c.bg_alt
                border.width: input.activeFocus ? 2 : 1
                border.color: ed.c.fg
                TextInput {
                    id: input
                    anchors.fill: parent; anchors.leftMargin: 8; anchors.rightMargin: 8
                    verticalAlignment: TextInput.AlignVCenter
                    clip: true
                    font.family: ed.host.font; font.pixelSize: 13
                    color: ed.c.fg
                    // follows the selection; typing saves
                    property string forId: ""
                    readonly property string want: ed.sel?.key === "text" ? ed.host.selected : ""
                    onWantChanged: { forId = want; text = ed.sel?.text ?? ""; }
                    onTextChanged: if (forId && forId === ed.host.selected && text !== (ed.sel?.text ?? "")) ed.edit(forId, { text: text })
                    Keys.onEscapePressed: ed.host.forceActiveFocus()
                    Keys.onReturnPressed: ed.host.forceActiveFocus()
                }
            }
            LockBtn { c: ed.c; label: ed.tr("center", "по центру"); onClicked: ed.edit(ed.host.selected, { x: 0.5 }) }
            LockBtn { c: ed.c; label: ed.tr("delete", "удалить"); onClicked: ed.remove(ed.host.selected) }
        }
    }
    Text {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 8
        text: ed.shell.step === 1 ? ed.tr("drag to move  ·  scroll to resize  ·  del removes  ·  g grid  ·  esc closes  ·  saves by itself", "тащи  ·  колесо = размер  ·  del удаляет  ·  g сетка  ·  esc закрывает  ·  сохраняется само")
            : ed.tr("step 2 is always the time + password; set its blur and darkness above", "шаг 2 — всегда время + пароль; размытие и затемнение сверху")
        font.family: ed.host.font; font.pixelSize: 13
        color: ed.c.fg
        style: Text.Outline; styleColor: ed.c.outer
    }
}
