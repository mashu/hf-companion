import Toybox.Lang;
import Toybox.WatchUi;
import Toybox.Graphics;
import Toybox.System;
import Toybox.Math;

// The dashboard.
//
// Layout: the solar-flux number and its status dot at the top, SSN / K below
// it, four HF band rows with a day and a night condition chip, and a footer
// with the geomagnetic field, signal-to-noise and the feed timestamp. On
// AMOLED the background, cards and chips are gradients; on 64-colour MIP they
// are flat palette fills so they do not dither. Everything is drawn
// programmatically (no image assets).
//
// The footer always says what the data is doing: "Updating...", "Phone not
// connected", the error code of a failed refresh, or how to load data on this
// watch ("Press GPS to load" on Instinct, "Tap to load" on touch Fenix).
// Instinct is black and white, so colour alone (the status dot) cannot carry
// that information there.
//
// BATTERY DESIGN (deliberate):
//   * Watch-APP, not a watch face: runs only while viewed; draws nothing once
//     the system returns to the watch face.
//   * No Timer, no animation loop. onUpdate runs only when the system asks or
//     the data model changes (fetch start / complete). CPU idles between draws.
//   * No background service, no temporal events -> zero wakeups when closed.
//   * No GPS / heart-rate / any sensor opened.
//   * Network only through SolarModel's refresh policy.
//
// A MENU press toggles a diagnostics overlay (battery, memory, render time,
// request count, last response code, source) so the app can be profiled and
// debugged on the watch itself.
//
// Three display paths, selected from screen width so AMOLED drawing stays
// untouched:
//   <= 176  Instinct 2 / 2X — 1-bit MIP, compact mono layout, no Morse.
//   177-320 colour MIP (Fenix 7X / 8 Solar 51mm / 9 Pro Solar 51mm, 280x280
//           64-colour) — high-contrast solids, no gradients.
//   > 320   Fenix 8 / 9 Pro AMOLED — gloss layout.
//
// While drawing, the view measures the text it places in tight spots (the
// Instinct header column, chips, footer rows, diagnostics) and records any
// overflow in layoutIssues(). The unit tests render every screen and state on
// every target device and fail if anything was recorded.
class HFCompanionView extends WatchUi.View {

    var _model;
    var _diag;
    var _updateCount;
    var _lastRenderMs;
    var _screen;
    var _issues;
    var quiet;      // true in unit tests: skip WatchUi.requestUpdate()

    // model: null for the real app (storage + network). Tests pass their own
    // SolarModel with fake network, clock and storage keys.
    function initialize(model) {
        View.initialize();
        _diag = false;
        _updateCount = 0;
        _lastRenderMs = 0;
        _screen = 0;
        _issues = [];
        quiet = false;
        if (model == null) {
            model = new SolarModel(method(:onModelUpdate));
            model.loadCache();
        }
        _model = model;
    }

    // ---- accessors used by the delegate and the tests ---------------------

    function getModel() { return _model; }
    function screenIndex() as Number { return _screen; }
    function diagnosticsVisible() as Boolean { return _diag; }
    function updateCount() as Number { return _updateCount; }
    function layoutIssues() as Array { return _issues; }

    // ---- input actions ----------------------------------------------------

    function onModelUpdate() as Void { redraw(); }

    function redraw() as Void {
        if (!quiet) { WatchUi.requestUpdate(); }
    }

    function refresh() as Void {
        if (_screen == 0) { _model.fetch(true); }
    }

    function toggleDiagnostics() as Void {
        if (_screen == 0) {
            _diag = !_diag;
            redraw();
        }
    }

    function toggleScreen() as Void {
        if (isCompactMono()) { return; }
        _screen = (_screen == 0) ? 1 : 0;
        if (_screen == 1) { _diag = false; }
        redraw();
    }

    function onShow() as Void { _model.fetch(false); }

    function onHide() as Void {
        // Nothing to tear down: no timers/sensors/background work run here.
    }

    // ---- device class -----------------------------------------------------

    // Instinct 2 / 2X are 176x176 1-bit MIP.
    function isCompactMono() as Boolean {
        return System.getDeviceSettings().screenWidth <= 176;
    }

    // Fenix 7X / 8 Solar 51mm / 9 Pro Solar 51mm are 280x280 64-colour MIP.
    // 240 and 260 colour-MIP Fenix Solar sizes fall in the same bucket.
    // AMOLED Fenix 8/9 are 416-466, so this never selects them.
    function isColorMip() as Boolean {
        var w = System.getDeviceSettings().screenWidth;
        return (w > 176) && (w <= 320);
    }

    function isTouch() as Boolean {
        var ds = System.getDeviceSettings();
        return (ds has :isTouchScreen) && ds.isTouchScreen;
    }

    // Instinct 2 / 2X overlay a round sub-window on the top-right of the
    // 176x176 MIP, so header content must stay in the column left of it.
    function compactHeaderWidth(w as Number) as Number {
        if (!isCompactMono()) { return w; }
        var left = w - 68;
        if (WatchUi has :getSubscreen) {
            var box = WatchUi.getSubscreen();
            if (box != null) {
                var bx = box.x;
                if (bx != null && bx > w / 2) { left = bx - 6; }
            }
        }
        return left;
    }

    // Bottom edge of that sub-window; 0 on watches without one.
    function subscreenBottom() as Number {
        if (!isCompactMono()) { return 0; }
        var bottom = 64;
        if (WatchUi has :getSubscreen) {
            var box = WatchUi.getSubscreen();
            if (box != null) {
                var by = box.y;
                if (by != null) { bottom = by + box.height; }
            }
        }
        return bottom;
    }

    // Usable width of a text row centred at y: the chord of a round screen
    // less a small margin, or 80% of the width on other shapes (Instinct is a
    // semi-octagon with bevelled corners).
    function rowWidth(w as Number, h as Number, y as Number) as Number {
        if (System.getDeviceSettings().screenShape == System.SCREEN_SHAPE_ROUND) {
            var r = ((w < h) ? w : h) / 2.0;
            var dy = y - h / 2.0;
            if (dy < 0) { dy = -dy; }
            if (dy >= r) { return 0; }
            return (2 * Math.sqrt(r * r - dy * dy)).toNumber() - 8;
        }
        return (w * 0.80).toNumber();
    }

    // ---- layout checks ----------------------------------------------------

    function note(what as String) as Void {
        if (_issues.size() < 12) { _issues.add(what); }
    }

    // Records a problem when text drawn from x0 would end right of maxRight.
    function checkRight(dc as Graphics.Dc, font, text, x0 as Number,
                        maxRight as Number, what as String) as Void {
        if (text == null) { return; }
        var right = x0 + dc.getTextWidthInPixels(text, font);
        if (right > maxRight) {
            note(what + " '" + text + "' ends at " + right + " > " + maxRight);
        }
    }

    // The long text when it fits maxW, otherwise the short one.
    function fit(dc as Graphics.Dc, font, longText, shortText, maxW as Number) {
        if (longText == null) { return null; }
        if (shortText == null) { return longText; }
        if (dc.getTextWidthInPixels(longText, font) <= maxW) { return longText; }
        return shortText;
    }

    // The first text that fits maxW, otherwise the last one; nulls skipped.
    function fitFirst(dc as Graphics.Dc, font, texts as Array, maxW as Number) {
        var last = null;
        for (var i = 0; i < texts.size(); i++) {
            var t = texts[i];
            if (t == null) { continue; }
            last = t;
            if (dc.getTextWidthInPixels(t as String, font) <= maxW) { return t; }
        }
        return last;
    }

    // ---- drawing ----------------------------------------------------------

    function onUpdate(dc as Graphics.Dc) as Void {
        var t0 = System.getTimer();
        _issues = [];
        var compact = isCompactMono();
        var mip = isColorMip();
        if (!compact && !mip && (dc has :setAntiAlias)) { dc.setAntiAlias(true); }

        var w = dc.getWidth();
        var h = dc.getHeight();
        var cx = w / 2;
        var cy = h / 2;

        if (compact || mip) {
            dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
            dc.clear();
        } else {
            Gfx.vGradient(dc, 0, 0, w, h, Theme.BG_TOP, Theme.BG_BOTTOM, 2);
        }

        if (_screen == 1) {
            drawMorseTable(dc, w, h);
        } else {
            drawSolarGauge(dc, cx, cy, w, h);
            drawSecondaryStats(dc, w, h);
            drawColumnGlyphs(dc, w, h);
            drawBands(dc, w, h);
            drawFooter(dc, cx, w, h);
        }

        if (_diag) { drawDiagnostics(dc, w, h); }

        _lastRenderMs = System.getTimer() - t0;
        _updateCount = _updateCount + 1;
    }

    // ---- morse code reference ---------------------------------------------

    function drawMorseTable(dc, w, h) as Void {
        var entries = [
            "A .-", "B -...", "C -.-.", "D -..", "E .", "F ..-.",
            "G --.", "H ....", "I ..",
            "J .---", "K -.-", "L .-..", "M --", "N -.", "O ---",
            "P .--.", "Q --.-", "R .-.",
            "1 .----", "2 ..---", "3 ...--", "4 ....-", "5 .....",
            "6 -....", "7 --...", "8 ---..", "9 ----.",
            "S ...", "T -", "U ..-", "V ...-", "W .--", "X -..-",
            "Y -.--", "Z --..", "0 -----"
        ];
        var compact = isCompactMono();
        var mip = isColorMip();
        var margin = ((compact ? 0.080 : (mip ? 0.090 : 0.100)) * w).toNumber();
        var tableW = w - 2 * margin;
        var colW = tableW / 4;
        // Four columns turn the 36-entry reference into nine rows. On Instinct
        // 2/2X the top-right circular window covers the first ~62 px, so the
        // table starts below that band. Colour MIP Fenix has no overlay.
        var ruleTop = ((compact ? 0.385 : 0.175) * h).toNumber();
        var ruleBottom = ((compact ? 0.930 : (mip ? 0.860 : 0.855)) * h).toNumber();
        var rowsPerCol = 9;
        var rowH = (ruleBottom - ruleTop) / rowsPerCol;
        var padX = (0.06 * colW).toNumber();
        if (padX < 3) { padX = 3; }
        // Fixed letter slot sized for the widest glyph (W/M) plus breathing room,
        // so every code column lines up and dashes never kiss the letter.
        var letterFont = (compact || mip) ? Graphics.FONT_XTINY : Graphics.FONT_TINY;
        var codeGap = ((compact ? 0.08 : (mip ? 0.10 : 0.12)) * colW).toNumber();
        if (!compact && !mip && codeGap < 14) { codeGap = 14; }
        if ((compact || mip) && codeGap < 4) { codeGap = 4; }
        var letterSlot = dc.getTextWidthInPixels("W", letterFont) + codeGap;

        if (!compact && !mip) {
            Gfx.gradientPill(dc, margin - 4, ruleTop - 8, tableW + 8,
                ruleBottom - ruleTop + 16, Theme.CARD_TOP, Theme.CARD_BOTTOM, 12);
            for (var r = 1; r < rowsPerCol; r += 2) {
                var zy = ruleTop + rowH * r;
                dc.setColor(0x0E131C, Graphics.COLOR_TRANSPARENT);
                dc.fillRectangle(margin + 1, zy + 1, tableW - 2, rowH - 2);
            }
        }

        // Amber top rail + teal bottom rail frame the reference.
        dc.setColor(mip ? Theme.MIP_MORSE : Theme.MORSE_CODE, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(2);
        dc.drawLine(margin, ruleTop, w - margin, ruleTop);
        dc.setColor(mip ? Theme.MIP_ACCENT : Theme.ACCENT2, Graphics.COLOR_TRANSPARENT);
        dc.drawLine(margin, ruleBottom, w - margin, ruleBottom);
        dc.setPenWidth(1);

        // Corner ticks give the frame a meter-panel feel.
        var tick = (0.018 * w).toNumber();
        dc.setColor(mip ? Theme.MIP_MORSE : Theme.MORSE_CODE, Graphics.COLOR_TRANSPARENT);
        dc.drawLine(margin, ruleTop, margin, ruleTop + tick);
        dc.drawLine(w - margin, ruleTop, w - margin, ruleTop + tick);
        dc.setColor(mip ? Theme.MIP_ACCENT : Theme.ACCENT2, Graphics.COLOR_TRANSPARENT);
        dc.drawLine(margin, ruleBottom - tick, margin, ruleBottom);
        dc.drawLine(w - margin, ruleBottom - tick, w - margin, ruleBottom);

        dc.setColor(mip ? Theme.MIP_MUTED : Theme.TRACK, Graphics.COLOR_TRANSPARENT);
        dc.drawLine(margin + colW, ruleTop, margin + colW, ruleBottom);
        dc.drawLine(margin + colW * 2, ruleTop, margin + colW * 2, ruleBottom);
        dc.drawLine(margin + colW * 3, ruleTop, margin + colW * 3, ruleBottom);

        for (var i = 0; i < entries.size(); i++) {
            var col = i / rowsPerCol;
            var row = i % rowsPerCol;
            var x = margin + col * colW + padX;
            var y = ruleTop + rowH * row + rowH / 2;
            var letter = entries[i].substring(0, 1);
            var code = entries[i].substring(2, entries[i].length());
            // Long digit codes need the smaller font; letters stay readable.
            var codeFont = (compact || mip || col == 2) ? Graphics.FONT_XTINY : Graphics.FONT_TINY;

            dc.setColor(Theme.WHITE, Graphics.COLOR_TRANSPARENT);
            dc.drawText(x, y, letterFont, letter,
                Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
            dc.setColor(mip ? Theme.MIP_MORSE : Theme.MORSE_CODE, Graphics.COLOR_TRANSPARENT);
            dc.drawText(x + letterSlot, y, codeFont, code,
                Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
        }
    }

    // ---- top: solar-flux number + status dot -------------------------------

    function drawSolarGauge(dc, cx, cy, w, h) as Void {
        var compact = isCompactMono();
        var mip = isColorMip();
        var headerW = compactHeaderWidth(w);
        var hx = compact ? headerW / 2 : cx;
        var label = compact ? "SFI" : "SOLAR FLUX";
        var lf = Graphics.FONT_XTINY;
        var ly = ((compact ? 0.120 : (mip ? 0.118 : 0.105)) * h).toNumber();
        dc.setColor(compact ? Theme.WHITE : (mip ? Theme.MIP_DIM : Theme.DIM), Graphics.COLOR_TRANSPARENT);
        dc.drawText(hx, ly, lf, label,
            Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
        var lw = dc.getTextWidthInPixels(label, lf);

        var dotX = hx - lw / 2 - (compact ? 8 : 12);
        if (compact) {
            // 1-bit screen: filled dot = fresh data, ring = anything else.
            dc.setColor(Theme.WHITE, Graphics.COLOR_TRANSPARENT);
            if (_model.status == :ok) {
                dc.fillCircle(dotX, ly, 3);
            } else {
                dc.drawCircle(dotX, ly, 3);
            }
        } else {
            dc.setColor(mip ? mipStatusColor() : statusColor(), Graphics.COLOR_TRANSPARENT);
            dc.fillCircle(dotX, ly, 4);
        }

        var s = (_model.sfi == null) ? "--" : _model.sfi;
        var sfiFont = (compact || mip) ? Graphics.FONT_MEDIUM : Graphics.FONT_LARGE;
        dc.setColor(Theme.WHITE, Graphics.COLOR_TRANSPARENT);
        dc.drawText(hx, ((compact ? 0.230 : (mip ? 0.225 : 0.190)) * h).toNumber(), sfiFont, s,
            Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);

        if (compact) {
            checkRight(dc, lf, label, hx - lw / 2, headerW, "SFI label");
            var sw = dc.getTextWidthInPixels(s, sfiFont);
            checkRight(dc, sfiFont, s, hx - sw / 2, headerW, "SFI value");
        }
    }

    function statusColor() as Number {
        if (_model.status == :ok)      { return Theme.GOOD_TOP; }
        if (_model.status == :loading) { return Theme.FAIR_TOP; }
        if (_model.status == :nophone) { return Theme.FAIR_TOP; }
        if (_model.status == :error)   { return Theme.POOR_TOP; }
        return Theme.MUTED;
    }

    function mipStatusColor() as Number {
        if (_model.status == :ok)      { return Theme.MIP_GOOD; }
        if (_model.status == :loading) { return Theme.MIP_FAIR; }
        if (_model.status == :nophone) { return Theme.MIP_FAIR; }
        if (_model.status == :error)   { return Theme.MIP_POOR; }
        return Theme.MIP_MUTED;
    }

    // ---- secondary stats --------------------------------------------------

    function drawSecondaryStats(dc, w, h) as Void {
        var compact = isCompactMono();
        var mip = isColorMip();
        var headerW = compactHeaderWidth(w);
        var y = ((compact ? 0.355 : (mip ? 0.325 : 0.300)) * h).toNumber();
        var left = compact ? (0.32 * headerW).toNumber() : (0.38 * w).toNumber();
        var right = compact ? (0.68 * headerW).toNumber() : (0.62 * w).toNumber();
        drawStat(dc, left, y, "SSN", _model.sunspots, headerW);
        drawStat(dc, right, y, "K",   _model.kIndex, headerW);
    }

    function drawStat(dc, cx, y, label, value, maxRight) as Void {
        var s = (value == null) ? "--" : value;
        var labelFont = Graphics.FONT_XTINY;
        var valueFont = Graphics.FONT_TINY;
        var gap = 6;
        var labelW = dc.getTextWidthInPixels(label, labelFont);
        var valueW = dc.getTextWidthInPixels(s, valueFont);
        var x0 = cx - (labelW + gap + valueW) / 2;

        var compact = isCompactMono();
        dc.setColor(compact ? Theme.WHITE : (isColorMip() ? Theme.MIP_DIM : Theme.DIM), Graphics.COLOR_TRANSPARENT);
        dc.drawText(x0, y, labelFont, label,
            Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
        dc.setColor(Theme.WHITE, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x0 + labelW + gap, y, valueFont, s,
            Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
        if (compact) {
            checkRight(dc, valueFont, s, x0 + labelW + gap, maxRight, label + " value");
        }
    }

    // ---- day / night headers ----------------------------------------------

    function dayCenterX(w) {
        if (isCompactMono()) { return (0.58 * w).toNumber(); }
        if (isColorMip()) { return (0.62 * w).toNumber(); }
        return (0.64 * w).toNumber();
    }
    function nightCenterX(w) {
        if (isCompactMono()) { return (0.86 * w).toNumber(); }
        if (isColorMip()) { return (0.845 * w).toNumber(); }
        return (0.83 * w).toNumber();
    }

    function drawColumnGlyphs(dc, w, h) as Void {
        var compact = isCompactMono();
        var mip = isColorMip();
        var y = ((compact ? 0.405 : (mip ? 0.400 : 0.420)) * h).toNumber();
        dc.setColor(compact ? Theme.WHITE : (mip ? Theme.MIP_DIM : Theme.DIM), Graphics.COLOR_TRANSPARENT);
        dc.drawText(dayCenterX(w), y, Graphics.FONT_XTINY, compact ? "D" : "DAY",
            Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
        dc.drawText(nightCenterX(w), y, Graphics.FONT_XTINY, compact ? "N" : "NIGHT",
            Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
    }

    // ---- band rows --------------------------------------------------------

    function drawBands(dc, w, h) as Void {
        var compact = isCompactMono();
        var mip = isColorMip();
        var yTop = ((compact ? 0.460 : (mip ? 0.440 : 0.450)) * h).toNumber();
        var rowH = ((compact ? 0.090 : (mip ? 0.088 : 0.080)) * h).toNumber();
        var labelX = ((compact ? 0.100 : (mip ? 0.110 : 0.120)) * w).toNumber();
        var chipW = ((compact ? 0.170 : (mip ? 0.175 : 0.130)) * w).toNumber();
        var chipH = ((compact ? 0.062 : (mip ? 0.072 : 0.052)) * h).toNumber();
        var cardX = ((compact ? 0.070 : 0.075) * w).toNumber();
        var cardW = w - 2 * cardX;
        var cardH = ((compact ? 0.078 : 0.070) * h).toNumber();
        var labelFont = compact ? Graphics.FONT_XTINY : Graphics.FONT_TINY;

        var bands = _model.bands;
        for (var i = 0; i < bands.size(); i++) {
            var row = bands[i];
            var rowCy = yTop + rowH * i + rowH / 2;

            if (!compact && !mip) {
                Gfx.gradientPill(dc, cardX, rowCy - cardH / 2, cardW, cardH,
                    Theme.CARD_TOP, Theme.CARD_BOTTOM, 10);
            }

            dc.setColor(Theme.WHITE, Graphics.COLOR_TRANSPARENT);
            dc.drawText(labelX, rowCy, labelFont, row[0],
                Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
            var dayLeft = compact ? dayCenterX(w) - 6 : dayCenterX(w) - chipW / 2;
            checkRight(dc, labelFont, row[0], labelX, dayLeft - 2, "band label");

            drawPill(dc, dayCenterX(w),   rowCy, chipW, chipH, row[1]);
            drawPill(dc, nightCenterX(w), rowCy, chipW, chipH, row[2]);
        }
    }

    function drawPill(dc, cx, cy, pw, ph, cond) as Void {
        if (isCompactMono()) {
            // No chip chrome on 1-bit MIP: a 2-letter label in an 11 px pill
            // is unreadable. One mark, larger font.
            dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
            dc.drawText(cx, cy, Graphics.FONT_TINY, Theme.condMark(cond),
                Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
            return;
        }
        var x = cx - pw / 2;
        var y = cy - ph / 2;
        var r = (ph / 2).toNumber();
        if (r < 1) { r = 1; }
        if (isColorMip()) {
            Gfx.solidPill(dc, x, y, pw, ph, Theme.mipCondFill(cond), r);
            dc.setColor(Theme.mipCondText(cond), Graphics.COLOR_TRANSPARENT);
        } else {
            Gfx.gradientPill(dc, x, y, pw, ph,
                Theme.condTop(cond), Theme.condBottom(cond), r);
            dc.setColor(Theme.condTextColor(cond), Graphics.COLOR_TRANSPARENT);
        }
        var text = Theme.condLabel(cond);
        dc.drawText(cx, cy, Graphics.FONT_XTINY, text,
            Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
        var tw = dc.getTextWidthInPixels(text, Graphics.FONT_XTINY);
        checkRight(dc, Graphics.FONT_XTINY, text, cx - tw / 2, x + pw, "chip label");
    }

    // ---- footer -----------------------------------------------------------

    // What the data is doing, in a few words; null when the feed timestamp
    // should show instead.
    function statusText() {
        var st = _model.status;
        if (st == :loading) { return "Updating..."; }
        if (st == :nophone) { return "Phone not connected"; }
        if (st == :error) { return Feed.codeText(_model.errorCode); }
        if (!_model.hasData) { return "No data yet"; }
        return null;
    }

    function statusShort() {
        var st = _model.status;
        if (st == :nophone) { return "No phone link"; }
        if (st == :error) {
            var code = _model.errorCode;
            if (code != null && code > -9000) { return "Err " + code; }
        }
        return null;
    }

    // How to refresh on this watch. Instinct has no touchscreen and its
    // start button is labelled GPS.
    function actionHint(verb as String) as String {
        if (isTouch()) { return "Tap to " + verb; }
        if (isCompactMono()) { return "Press GPS to " + verb; }
        return "Press START to " + verb;
    }

    function actionHintShort(verb as String) as String {
        if (isTouch()) { return "Tap: " + verb; }
        if (isCompactMono()) { return "GPS: " + verb; }
        return "START: " + verb;
    }

    function statusTextColor() as Number {
        if (isCompactMono()) { return Theme.WHITE; }
        var mip = isColorMip();
        var st = _model.status;
        if (st == :error) { return mip ? Theme.MIP_POOR : Theme.POOR_TOP; }
        if (st == :loading || st == :nophone) { return mip ? Theme.MIP_FAIR : Theme.FAIR_TOP; }
        return mip ? Theme.MIP_DIM : Theme.DIM;
    }

    // The two footer rows as [text, colour, y], text already shortened to
    // fit the row. Text is null when the row stays empty.
    function footerRows(dc, w, h) as Array {
        var compact = isCompactMono();
        var mip = isColorMip();
        var font = Graphics.FONT_XTINY;
        var y1 = ((compact ? 0.820 : (mip ? 0.808 : 0.795)) * h).toNumber();
        var y2 = ((compact ? 0.900 : (mip ? 0.885 : 0.865)) * h).toNumber();
        var w1 = rowWidth(w, h, y1);
        var w2 = rowWidth(w, h, y2);
        var dimColor = compact ? Theme.WHITE : (mip ? Theme.MIP_DIM : Theme.MUTED);
        var st = _model.status;
        var status = statusText();

        var t1 = null; var c1 = dimColor;
        var t2 = null; var c2 = dimColor;

        if (_model.hasData) {
            var geo = (_model.geomag == null) ? "--" : _model.geomag;
            var sn  = (_model.signalNoise == null) ? "--" : _model.signalNoise;
            t1 = fit(dc, font, geo + "  S/N " + sn, geo, w1);
            if (compact) { c1 = Theme.WHITE; }
            else if (mip) { c1 = Theme.mipGeomag(_model.geomag); }
            else { c1 = Theme.geomagTop(_model.geomag); }

            if (status != null) {
                t2 = fit(dc, font, status, statusShort(), w2);
                c2 = statusTextColor();
            } else if (_model.updated != null) {
                var u = _model.updated;
                var uShort = withoutSuffix(u, " GMT");
                var texts = [u, uShort];
                // The operator's label goes in front when the row has room.
                var place = _model.locationLabel();
                if (place != null) {
                    texts = [place + "  " + u,
                             (uShort == null) ? null : place + "  " + uShort,
                             u, uShort];
                }
                t2 = fitFirst(dc, font, texts, w2);
                c2 = compact ? Theme.WHITE : (mip ? Theme.MIP_DIM : Theme.MUTED);
            }
        } else {
            t1 = fit(dc, font, status, statusShort(), w1);
            c1 = statusTextColor();
            if (st == :nophone) {
                t2 = fit(dc, font, "Open Garmin Connect", "Open Connect", w2);
            } else if (st == :error) {
                t2 = fit(dc, font, actionHint("retry"), actionHintShort("retry"), w2);
            } else if (st != :loading) {
                t2 = fit(dc, font, actionHint("load"), actionHintShort("load"), w2);
            }
        }

        if (t1 != null && dc.getTextWidthInPixels(t1, font) > w1) {
            note("footer row 1 '" + t1 + "' wider than " + w1);
        }
        if (t2 != null && dc.getTextWidthInPixels(t2, font) > w2) {
            note("footer row 2 '" + t2 + "' wider than " + w2);
        }
        return [[t1, c1, y1], [t2, c2, y2]];
    }

    // s without a trailing suffix, or null when s does not end with it.
    function withoutSuffix(s as String, suffix as String) {
        var n = s.length() - suffix.length();
        if (n <= 0) { return null; }
        var tail = s.substring(n, s.length());
        if (tail == null || !tail.equals(suffix)) { return null; }
        return s.substring(0, n);
    }

    function drawFooter(dc, cx, w, h) as Void {
        var rows = footerRows(dc, w, h);
        for (var i = 0; i < rows.size(); i++) {
            var row = rows[i];
            if (row[0] == null) { continue; }
            dc.setColor(row[1], Graphics.COLOR_TRANSPARENT);
            dc.drawText(cx, row[2], Graphics.FONT_XTINY, row[0],
                Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
        }
    }

    // ---- diagnostics overlay (MENU) ---------------------------------------

    // [label, value] pairs, most useful for debugging a refresh first: on a
    // small screen the rows that do not fit are left out from the end. The
    // first rows have the shortest values, because on Instinct they sit
    // beside the sub-window.
    function diagnosticsRows() as Array {
        var stats = System.getSystemStats();
        var used = (stats has :usedMemory)  ? stats.usedMemory  : 0;
        var total = (stats has :totalMemory) ? stats.totalMemory : 0;
        var batt = (stats has :battery) ? stats.battery : 0.0;

        var autoStr;
        if (!_model.automaticRefreshEnabled()) {
            autoStr = "manual";
        } else if (_model.autoBlocked()) {
            autoStr = "paused";
        } else {
            autoStr = "on";
        }

        return [
            ["Link",     _model.linkAvailable() ? "yes" : "no"],
            ["Requests", _model.fetchCount.toString()],
            ["Code",     _model.lastCode == null ? "-" : _model.lastCode.toString()],
            ["Source",   Feed.sourceName(_model.source)],
            ["Auto",     autoStr],
            ["Updates",  _updateCount.toString()],
            ["Render",   _lastRenderMs.toString() + " ms"],
            ["Battery",  batt.toNumber().toString() + "%"],
            ["Memory",   kb(used).toString() + "/" + kb(total).toString() + "K"]
        ];
    }

    function drawDiagnostics(dc, w, h) as Void {
        var rows = diagnosticsRows();
        var compact = isCompactMono();
        var mip = isColorMip();
        var font = Graphics.FONT_XTINY;
        var fh = dc.getFontHeight(font);

        var px; var py; var pw; var ph;
        if (compact) {
            // Full screen on Instinct: a framed panel would cross the
            // sub-window and waste the few pixels there are.
            px = 0; py = 0; pw = w; ph = h;
            dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
            dc.clear();
        } else {
            pw = ((mip ? 0.86 : 0.74) * w).toNumber();
            ph = ((mip ? 0.80 : 0.66) * h).toNumber();
            px = (w - pw) / 2;
            py = (h - ph) / 2;
            var radius = mip ? 6 : 14;
            dc.setColor(mip ? Graphics.COLOR_BLACK : 0x0D0F15, Graphics.COLOR_TRANSPARENT);
            dc.fillRoundedRectangle(px, py, pw, ph, radius);
            dc.setColor(mip ? Theme.MIP_ACCENT : Theme.ACCENT2, Graphics.COLOR_TRANSPARENT);
            dc.setPenWidth(2);
            dc.drawRoundedRectangle(px, py, pw, ph, radius);
            dc.setPenWidth(1);
        }

        var headerW = compactHeaderWidth(w);
        var padX = compact ? 6 : (mip ? 10 : 22);
        var titleY = compact ? fh / 2 + 2 : py + (mip ? 12 : 18);
        dc.setColor(compact ? Theme.WHITE : (mip ? Theme.MIP_ACCENT : Theme.ACCENT2), Graphics.COLOR_TRANSPARENT);
        if (compact) {
            // Left of the sub-window; on Instinct 2 the full word is 3 px too
            // wide for that space.
            var title = fit(dc, font, "DIAGNOSTICS", "DIAG", headerW - padX);
            dc.drawText(padX, titleY, font, title,
                Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
            checkRight(dc, font, title, padX, headerW, "diag title");
        } else {
            dc.drawText(w / 2, titleY, font, "DIAGNOSTICS",
                Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
        }

        var top = compact ? fh + 4 : py + (mip ? 24 : 40);
        var bottom = py + ph - (compact ? 2 : 6);
        var lineH = fh + 1;
        var count = (bottom - top) / lineH;
        if (count > rows.size()) { count = rows.size(); }
        if (count > 0) { lineH = (bottom - top) / count; }

        // Values start after the widest label so the column lines up.
        var labelW = 0;
        for (var i = 0; i < count; i++) {
            var lw = dc.getTextWidthInPixels(rows[i][0], font);
            if (lw > labelW) { labelW = lw; }
        }
        var tx = px + padX;
        var vx = tx + labelW + 6;
        var subBottom = subscreenBottom();

        dc.setColor(Theme.WHITE, Graphics.COLOR_TRANSPARENT);
        for (var j = 0; j < count; j++) {
            var y = top + lineH * j + lineH / 2;
            dc.drawText(tx, y, font, rows[j][0],
                Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
            dc.drawText(vx, y, font, rows[j][1],
                Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
            var limit = px + pw - 4;
            if (compact && (y - fh / 2) < subBottom) { limit = headerW; }
            checkRight(dc, font, rows[j][1], vx, limit, "diag " + rows[j][0]);
        }
    }

    function kb(bytes) {
        return (bytes / 1024).toNumber();
    }
}
