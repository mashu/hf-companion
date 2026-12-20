import Toybox.Lang;
import Toybox.Graphics;

// Palette: AMOLED Fenix uses deep near-black backgrounds with a cool
// cyan->teal accent and two-stop glossy condition pills. Colour MIP Fenix
// (7X / 8 Solar / 9 Pro Solar) uses the MIP_* solids (ARGB2222, 64 colours)
// so the same hues stay crisp instead of dithering. Instinct 2 / 2X are
// black and white: the compact layout draws only with WHITE.
module Theme {
    // background gradient (subtle, top -> bottom)
    const BG_TOP    = 0x05070C;
    const BG_BOTTOM = 0x0A0F17;

    // accent (teal), used for highlights and the diagnostics frame
    const ACCENT2 = 0x18E7B4;

    // structure / text
    const TRACK  = 0x222A34;    // dim rule lines
    const CARD_TOP    = 0x111520;
    const CARD_BOTTOM = 0x0A0D14;
    const WHITE  = 0xFFFFFF;
    const DIM    = 0x9AA4B0;     // cool grey secondary text
    const MUTED  = 0x59616C;     // tertiary / no-data
    // Morse reference: white glyphs + warm amber codes (not the old all-green).
    const MORSE_CODE = 0xFFD166;

    // Condition colours pair a distinct hue with a symbol label:
    // blue = Good, orange = Fair, violet = Poor. This avoids red/green-only
    // meaning for colour-vision deficiencies.
    const GOOD_TOP = 0x6BD8FF;  const GOOD_BOT = 0x2878C8;
    const FAIR_TOP = 0xFFD166;  const FAIR_BOT = 0xD67A1D;
    const POOR_TOP = 0xD9A6FF;  const POOR_BOT = 0x7646A8;
    const CLSD_TOP = 0x4A515B;  const CLSD_BOT = 0x2A2F37;

    // 64-colour MIP (ARGB2222) snaps each channel to 00/55/AA/FF. Use these
    // solids on Fenix 7X / 8 Solar / 9 Pro Solar so pills do not dither.
    const MIP_GOOD   = 0x00AAFF;
    const MIP_FAIR   = 0xFFAA00;
    const MIP_POOR   = 0xAA55FF;
    const MIP_CLSD   = 0x555555;
    const MIP_DIM    = 0xAAAAAA;
    const MIP_MUTED  = 0x555555;
    const MIP_ACCENT = 0x00FFAA;
    const MIP_MORSE  = 0xFFAA00;

    // ---- condition helpers -------------------------------------------------

    // 0 = Good, 1 = Fair, 2 = Poor, 3 = Closed / unknown. Case-insensitive,
    // so "GOOD" or "good" from a changed feed still colours correctly.
    function condIndex(cond as String?) as Number {
        if (cond == null) { return 3; }
        var u = cond.toUpper();
        if (u.equals("GOOD")) { return 0; }
        if (u.equals("FAIR")) { return 1; }
        if (u.equals("POOR")) { return 2; }
        return 3;
    }

    function condTop(cond as String?) as Number {
        var i = condIndex(cond);
        if (i == 0) { return GOOD_TOP; }
        if (i == 1) { return FAIR_TOP; }
        if (i == 2) { return POOR_TOP; }
        return CLSD_TOP;
    }

    function condBottom(cond as String?) as Number {
        var i = condIndex(cond);
        if (i == 0) { return GOOD_BOT; }
        if (i == 1) { return FAIR_BOT; }
        if (i == 2) { return POOR_BOT; }
        return CLSD_BOT;
    }

    // Dark text on the bright (Good/Fair) pills, light text on Poor/Closed.
    function condTextColor(cond as String?) as Number {
        var i = condIndex(cond);
        if (i == 0 || i == 1) { return 0x07131C; }
        return 0xFFFFFF;
    }

    function mipCondFill(cond as String?) as Number {
        var i = condIndex(cond);
        if (i == 0) { return MIP_GOOD; }
        if (i == 1) { return MIP_FAIR; }
        if (i == 2) { return MIP_POOR; }
        return MIP_CLSD;
    }

    function mipCondText(cond as String?) as Number {
        var i = condIndex(cond);
        if (i == 0 || i == 1) { return 0x000000; }
        return WHITE;
    }

    // Connect IQ's built-in bitmap fonts do not guarantee emoji glyphs, so use
    // unambiguous ASCII labels. Colour remains a second, independent cue.
    function condLabel(cond as String?) as String {
        var i = condIndex(cond);
        if (i == 0) { return "UP"; }
        if (i == 1) { return "OK"; }
        if (i == 2) { return "DN"; }
        return "--";
    }

    // One glyph for 176x176 1-bit MIP, where UP/OK/DN plus a chip clips.
    // G/F/P matches ham usage and stays distinct at FONT_TINY.
    function condMark(cond as String?) as String {
        var i = condIndex(cond);
        if (i == 0) { return "G"; }
        if (i == 1) { return "F"; }
        if (i == 2) { return "P"; }
        return "-";
    }

    // ---- geomagnetic severity ---------------------------------------------

    // -1 = no value, 0 = quiet, 1 = unsettled or active, 2 = storm,
    // 3 = text we do not recognise. hamqsl sends values such as "VR QUIET",
    // "QUIET", "ACTIVE" and "MIN STORM"; "UNSETTL" also matches the
    // abbreviated "UNSETTLD".
    function geomagLevel(g as String?) as Number {
        if (g == null) { return -1; }
        var u = g.toUpper();
        if (u.find("STORM") != null || u.find("SEVERE") != null) { return 2; }
        if (u.find("ACTIVE") != null || u.find("UNSETTL") != null) { return 1; }
        if (u.find("QUIET") != null) { return 0; }
        return 3;
    }

    function geomagTop(g as String?) as Number {
        var level = geomagLevel(g);
        if (level == 2) { return POOR_TOP; }
        if (level == 1) { return FAIR_TOP; }
        if (level == 0) { return GOOD_TOP; }
        if (level == -1) { return MUTED; }
        return DIM;
    }

    function mipGeomag(g as String?) as Number {
        var level = geomagLevel(g);
        if (level == 2) { return MIP_POOR; }
        if (level == 1) { return MIP_FAIR; }
        if (level == 0) { return MIP_GOOD; }
        if (level == -1) { return MIP_MUTED; }
        return MIP_DIM;
    }
}
