import Toybox.Lang;
import Toybox.WatchUi;
import Toybox.Graphics;
import Toybox.System;

// The dashboard.
//
// SIGNATURE ELEMENT: a curved solar-flux gauge hugging the top bezel - the
// instrument language shared by Garmin's own faces and radio propagation
// meters. On AMOLED, real gradients (gauge sweep, glossy band pills,
// background, geomag arc) give it depth. On 64-colour MIP those become flat
// palette fills so they do not dither. Everything is drawn programmatically
// (no image assets).
//
// BATTERY DESIGN (deliberate):
//   * Watch-APP, not a watch face: runs only while viewed; draws nothing once
//     the system returns to the watch face.
//   * No Timer, no animation loop. onUpdate runs only when the system asks or
//     the data model changes (fetch start / complete). CPU idles between draws.
//   * No background service, no temporal events -> zero wakeups when closed.
//   * No GPS / heart-rate / any sensor opened.
//   * Network travels over the phone via Bluetooth (no LTE/inReach), at most
//     once per the configured interval, only while open, and never when the
//     phone is disconnected (SolarModel connectivity guard).
//
// A MENU press toggles a diagnostics overlay (battery, memory, render time,
// request count) so the app can be profiled on the watch itself.
//
// Three display paths, selected from screen width so AMOLED drawing stays
// untouched:
//   <= 176  Instinct 2 / 2X — 1-bit MIP, compact mono layout, no Morse.
//   177-320 colour MIP (Fenix 7X / 8 Solar 51mm / 9 Pro Solar 51mm, 280x280
//           64-colour) — high-contrast solids, no gradients.
//   > 320   Fenix 8 / 9 Pro AMOLED — existing gloss layout.
class HFCompanionView extends WatchUi.View {

    var _model;
    var _diag;
    var _updateCount;
    var _lastRenderMs;
    var _screen;

    function initialize() {
        View.initialize();
        _diag = false;
        _updateCount = 0;
        _lastRenderMs = 0;
        _screen = 0;
        _model = new SolarModel(method(:onModelUpdate));
        _model.loadCache();
    }

    function onModelUpdate() as Void { WatchUi.requestUpdate(); }
    function refresh() as Void {
        if (_screen == 0) { _model.fetch(true); }
    }
    function toggleDiagnostics() as Void {
        if (_screen == 0) {
            _diag = !_diag;
            WatchUi.requestUpdate();
        }
    }
    function toggleScreen() as Void {
        if (isCompactMono()) { return; }
        _screen = (_screen == 0) ? 1 : 0;
        if (_screen == 1) { _diag = false; }
        WatchUi.requestUpdate();
    }
    function onShow() as Void { _model.fetch(false); }
    function onHide() as Void {
        // Nothing to tear down: no timers/sensors/background work run here.
    }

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

    // Instinct 2 / 2X overlay a 62x62 circular window on the top-right of the
    // 176x176 MIP, so header content must stay in the remaining left column.
    function compactHeaderWidth(w as Number) as Number {
        if (isCompactMono()) { return w - 68; }
        return w;
    }

    function onUpdate(dc as Graphics.Dc) as Void {
        var t0 = System.getTimer();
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
            drawFooter(dc, cx, cy, w, h);
        }

        if (_diag) { drawDiagnostics(dc, w, h); }

        _lastRenderMs = System.getTimer() - t0;
        _updateCount = _updateCount + 1;
    }

    // Keep corner content clear of the circular AMOLED display's curved edge.
    // Central rows can use more width than the top and bottom safe areas.
    function roundInset(w, h) as Number {
        var side = (w < h) ? w : h;
        return (side * 0.125).toNumber();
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

    // ---- top: solar-flux gauge + hero number ------------------------------

    function drawSolarGauge(dc, cx, cy, w, h) as Void {
        var compact = isCompactMono();
        var mip = isColorMip();
        var headerW = compactHeaderWidth(w);
        var hx = compact ? headerW / 2 : cx;
        var label = compact ? "SFI" : "SOLAR FLUX";
        var lf = Graphics.FONT_XTINY;
        var ly = ((compact ? 0.120 : (mip ? 0.118 : 0.105)) * h).toNumber();
        dc.setColor(mip ? Theme.MIP_DIM : Theme.DIM, Graphics.COLOR_TRANSPARENT);
        dc.drawText(hx, ly, lf, label,
            Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
        var lw = dc.getTextWidthInPixels(label, lf);
        dc.setColor(mip ? mipStatusColor() : statusColor(), Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(hx - lw / 2 - (compact ? 8 : 12), ly, compact ? 3 : 4);

        var s = (_model.sfi == null) ? "--" : _model.sfi;
        var sfiFont = (compact || mip) ? Graphics.FONT_MEDIUM : Graphics.FONT_LARGE;
        dc.setColor(Theme.WHITE, Graphics.COLOR_TRANSPARENT);
        dc.drawText(hx, ((compact ? 0.230 : (mip ? 0.225 : 0.190)) * h).toNumber(), sfiFont, s,
            Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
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
        drawStat(dc, left, y, "SSN", _model.sunspots);
        drawStat(dc, right, y, "K",   _model.kIndex);
    }

    function drawStat(dc, cx, y, label, value) as Void {
        var s = (value == null) ? "--" : value;
        var labelFont = Graphics.FONT_XTINY;
        var valueFont = Graphics.FONT_TINY;
        var gap = 6;
        var labelW = dc.getTextWidthInPixels(label, labelFont);
        var valueW = dc.getTextWidthInPixels(s, valueFont);
        var x0 = cx - (labelW + gap + valueW) / 2;

        dc.setColor(isColorMip() ? Theme.MIP_DIM : Theme.DIM, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x0, y, labelFont, label,
            Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
        dc.setColor(Theme.WHITE, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x0 + labelW + gap, y, valueFont, s,
            Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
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
        dc.setColor(mip ? Theme.MIP_DIM : Theme.DIM, Graphics.COLOR_TRANSPARENT);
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
        dc.drawText(cx, cy, Graphics.FONT_XTINY, Theme.condLabel(cond),
            Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
    }

    // ---- footer -----------------------------------------------------------

    function drawFooter(dc, cx, cy, w, h) as Void {
        var compact = isCompactMono();
        var mip = isColorMip();
        var geo = (_model.geomag == null) ? "--" : _model.geomag;
        var sn  = (_model.signalNoise == null) ? "--" : _model.signalNoise;
        var geoColor;
        if (compact) { geoColor = Theme.WHITE; }
        else if (mip) { geoColor = Theme.mipGeomag(_model.geomag); }
        else { geoColor = Theme.geomagTop(_model.geomag); }
        dc.setColor(geoColor, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, ((compact ? 0.820 : (mip ? 0.808 : 0.795)) * h).toNumber(), Graphics.FONT_XTINY,
            geo + "  S/N " + sn,
            Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);

        if (_model.updated != null) {
            var tsColor = Theme.MUTED;
            if (compact) { tsColor = Theme.DIM; }
            else if (mip) { tsColor = Theme.MIP_DIM; }
            dc.setColor(tsColor, Graphics.COLOR_TRANSPARENT);
            dc.drawText(cx, ((compact ? 0.900 : (mip ? 0.885 : 0.865)) * h).toNumber(), Graphics.FONT_XTINY,
                _model.updated,
                Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
        }
    }

    // ---- diagnostics overlay (MENU) ---------------------------------------

    function drawDiagnostics(dc, w, h) as Void {
        var stats = System.getSystemStats();
        var used = (stats has :usedMemory)  ? stats.usedMemory  : 0;
        var total = (stats has :totalMemory) ? stats.totalMemory : 0;
        var batt = (stats has :battery) ? stats.battery : 0.0;

        var autoStr;
        if (!_model.automaticRefreshEnabled()) {
            autoStr = "manual only";
        } else if (_model.autoBlocked()) {
            autoStr = "paused (tap)";
        } else {
            autoStr = "on";
        }

        var lines = [
            "Battery   " + batt.format("%d") + "%",
            "Memory    " + kb(used) + " / " + kb(total) + " KB",
            "Render    " + _lastRenderMs + " ms",
            "Updates   " + _updateCount,
            "Requests  " + _model.fetchCount,
            "Last code " + (_model.lastCode == null ? "-" : _model.lastCode.toString()),
            "Phone     " + (_model.phoneConnected() ? "connected" : "away"),
            "Auto      " + autoStr
        ];

        var compact = isCompactMono();
        var mip = isColorMip();
        var hi = compact || mip;
        var pw = ((hi ? 0.86 : 0.74) * w).toNumber();
        var ph = ((hi ? 0.80 : 0.66) * h).toNumber();
        var px = (w - pw) / 2;
        var py = (h - ph) / 2;
        var radius = hi ? 6 : 14;

        dc.setColor(hi ? Graphics.COLOR_BLACK : 0x0D0F15, Graphics.COLOR_TRANSPARENT);
        dc.fillRoundedRectangle(px, py, pw, ph, radius);
        dc.setColor(hi ? (mip ? Theme.MIP_ACCENT : Graphics.COLOR_WHITE) : Theme.ACCENT2, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(2);
        dc.drawRoundedRectangle(px, py, pw, ph, radius);
        dc.setPenWidth(1);

        var titleY = py + (hi ? 12 : 18);
        dc.drawText(w / 2, titleY, Graphics.FONT_XTINY, "DIAGNOSTICS",
            Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);

        var head = hi ? 28 : 44;
        var lineH = (ph - head) / lines.size();
        var tx = px + (hi ? 10 : 22);
        var ty = py + (hi ? 24 : 40);
        dc.setColor(Theme.WHITE, Graphics.COLOR_TRANSPARENT);
        for (var i = 0; i < lines.size(); i++) {
            dc.drawText(tx, ty + lineH * i + lineH / 2, Graphics.FONT_XTINY, lines[i],
                Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
        }
    }

    function kb(bytes) {
        return (bytes / 1024).toNumber();
    }
}
