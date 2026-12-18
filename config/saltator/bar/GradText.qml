// Text that fades from the theme color to white, left to right, one color per character. software
// rendering has no shaders, so it's StyledText color spans (the steps suit the pixel font).
// set `raw` instead of `text`; only fg / bright text gets the gradient (dim / mid labels and inverted
// text on filled blocks stay plain) unless gradAny is set, and settings.text_gradient turns it off everywhere
import QtQuick
import Quickshell

Text {
    property string raw: ""
    property bool grad: true
    // fade from whatever color this text has (titles in mid), not only fg / bright
    property bool gradAny: false
    readonly property bool graded: grad && Theme.gradText && raw.length > 0
        && (gradAny || Qt.colorEqual(color, Theme.c.fg) || Qt.colorEqual(color, Theme.c.bright))
    // elided: run the whole fade over the characters that fit, so the visible part still reaches white.
    // set later from handlers, not a binding: width often follows implicitWidth, which follows the text
    property int span: 0
    function fitSpan() {
        const cw = Theme.charW * font.pixelSize + font.letterSpacing;
        const fit = cw > 0 ? Math.floor(width / cw) : 0;
        const next = elide !== Text.ElideNone && width > 0 && fit < Array.from(raw).length ? Math.max(2, fit) : 0;
        if (next !== span) span = next;
    }
    onWidthChanged: Qt.callLater(fitSpan)
    onRawChanged: Qt.callLater(fitSpan)
    Component.onCompleted: fitSpan()

    // glitch burst: a few light-shade characters, same brightness, the text stays in place. only in windows that
    // say glitchZone (the bar, desktop widgets), never in settings / popups / editors
    readonly property bool glitched: Theme.glitchOn && !!QsWindow.window?.glitchZone && Theme.glitchHit(raw)
    // stack: one word per line (side bar)
    property bool stack: false
    readonly property string shown: glitched ? Theme.glitchText(raw) : stack ? Theme.stackText(raw) : raw
    text: graded ? Theme.gradient(shown, span, gradAny ? color : "") : shown
    textFormat: graded ? Text.StyledText : Text.PlainText
}
