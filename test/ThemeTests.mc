import Toybox.Lang;
import Toybox.Test;

// Condition / geomagnetic mapping and colour helper tests (Theme, Gfx).

(:test)
function testConditionMapping(logger as Test.Logger) as Boolean {
    var k = new HFKit(logger);
    var good = ["Good", "GOOD", "good"];
    for (var i = 0; i < good.size(); i++) { k.eq(Theme.condIndex(good[i]), 0, good[i]); }
    k.eq(Theme.condIndex("Fair"), 1, "Fair");
    k.eq(Theme.condIndex("poor"), 2, "poor");
    k.eq(Theme.condIndex(null), 3, "no value");
    k.eq(Theme.condIndex("Band Closed"), 3, "closed / unknown");

    k.eq(Theme.condLabel("Good"), "UP", "label good");
    k.eq(Theme.condLabel("Fair"), "OK", "label fair");
    k.eq(Theme.condLabel("Poor"), "DN", "label poor");
    k.eq(Theme.condLabel(null), "--", "label none");
    k.eq(Theme.condMark("Good"), "G", "mark good");
    k.eq(Theme.condMark("Fair"), "F", "mark fair");
    k.eq(Theme.condMark("Poor"), "P", "mark poor");
    k.eq(Theme.condMark(null), "-", "mark none");

    // Each condition gets its own colour on both colour paths.
    var conds = ["Good", "Fair", "Poor", null];
    for (var i = 0; i < conds.size(); i++) {
        for (var j = i + 1; j < conds.size(); j++) {
            k.check(Theme.condTop(conds[i]) != Theme.condTop(conds[j]), "AMOLED colours differ " + i + "/" + j);
            k.check(Theme.mipCondFill(conds[i]) != Theme.mipCondFill(conds[j]), "MIP colours differ " + i + "/" + j);
        }
    }
    // Text colour contrasts with its chip.
    for (var i = 0; i < conds.size(); i++) {
        k.check(Theme.condTextColor(conds[i]) != Theme.condTop(conds[i]), "AMOLED text visible " + i);
        k.check(Theme.mipCondText(conds[i]) != Theme.mipCondFill(conds[i]), "MIP text visible " + i);
    }
    return true;
}

(:test)
function testGeomagLevels(logger as Test.Logger) as Boolean {
    var k = new HFKit(logger);
    k.eq(Theme.geomagLevel("VR QUIET"), 0, "VR QUIET (live feed)");
    k.eq(Theme.geomagLevel("QUIET"), 0, "QUIET");
    k.eq(Theme.geomagLevel("UNSETTLD"), 1, "abbreviated UNSETTLD");
    k.eq(Theme.geomagLevel("Unsettled"), 1, "Unsettled");
    k.eq(Theme.geomagLevel("ACTIVE"), 1, "ACTIVE");
    k.eq(Theme.geomagLevel("MIN STORM"), 2, "MIN STORM");
    k.eq(Theme.geomagLevel("MAJ STORM"), 2, "MAJ STORM");
    k.eq(Theme.geomagLevel("SEVERE"), 2, "SEVERE");
    k.eq(Theme.geomagLevel("NO REPORT"), 3, "unknown text");
    k.eq(Theme.geomagLevel(null), -1, "no value");

    k.eq(Theme.geomagTop("QUIET"), Theme.GOOD_TOP, "quiet colour");
    k.eq(Theme.geomagTop("UNSETTLD"), Theme.FAIR_TOP, "unsettled colour");
    k.eq(Theme.geomagTop("MAJ STORM"), Theme.POOR_TOP, "storm colour");
    k.eq(Theme.mipGeomag("QUIET"), Theme.MIP_GOOD, "MIP quiet");
    k.eq(Theme.mipGeomag("ACTIVE"), Theme.MIP_FAIR, "MIP active");
    k.eq(Theme.mipGeomag("MIN STORM"), Theme.MIP_POOR, "MIP storm");
    k.eq(Theme.mipGeomag(null), Theme.MIP_MUTED, "MIP no value");
    return true;
}

(:test)
function testMipPaletteIsExact(logger as Test.Logger) as Boolean {
    // 64-colour MIP only shows channels 00/55/AA/FF; anything else dithers.
    var k = new HFKit(logger);
    var colours = [Theme.MIP_GOOD, Theme.MIP_FAIR, Theme.MIP_POOR, Theme.MIP_CLSD,
                   Theme.MIP_DIM, Theme.MIP_MUTED, Theme.MIP_ACCENT, Theme.MIP_MORSE];
    for (var i = 0; i < colours.size(); i++) {
        var c = colours[i];
        for (var shift = 0; shift <= 16; shift += 8) {
            var ch = (c >> shift) & 0xFF;
            k.check(ch == 0x00 || ch == 0x55 || ch == 0xAA || ch == 0xFF,
                "MIP colour " + i + " channel " + shift + " is " + ch);
        }
    }
    return true;
}

(:test)
function testLerp(logger as Test.Logger) as Boolean {
    var k = new HFKit(logger);
    k.eq(Gfx.lerp(0x000000, 0xFFFFFF, 0.0), 0x000000, "t = 0");
    k.eq(Gfx.lerp(0x000000, 0xFFFFFF, 1.0), 0xFFFFFF, "t = 1");
    k.eq(Gfx.lerp(0x000000, 0xFFFFFF, 0.5), 0x7F7F7F, "midpoint");
    k.eq(Gfx.lerp(0x102030, 0x405060, -1.0), 0x102030, "clamped below");
    k.eq(Gfx.lerp(0x102030, 0x405060, 2.0), 0x405060, "clamped above");
    k.eq(Gfx.lerp(0xFF0000, 0x0000FF, 0.5), 0x7F007F, "channels independent");
    return true;
}
