import Toybox.Lang;
import Toybox.System;
import Toybox.Graphics;
import Toybox.Test;

// Rendering and input tests (HFCompanionView, HFCompanionDelegate). They run
// on whichever device the simulator is set to, with that device's real
// fonts, so scripts/ciq-test runs them once per product in manifest.xml.

(:test)
function testEveryScreenAndStateDrawsCleanly(logger as Test.Logger) as Boolean {
    var k = new HFKit(logger);
    var dc = k.dc();
    var states = k.states();
    var failures = 0;
    for (var i = 0; i < states.size(); i++) {
        var m = k.model("tv_");
        // Every other state also carries an operator label in the footer.
        if (i % 2 == 0) {
            m.settingsOverride = { "automaticRefreshEnabled" => 0, "autoRefreshMinutes" => 60,
                                   "locationLabel" => "JO89" };
        }
        k.setState(m, states[i]);
        var v = k.view(m);
        var screens = k.isCompact() ? 1 : 2;
        for (var s = 0; s < screens; s++) {
            for (var d = 0; d < 2; d++) {
                var name = states[i] + " screen " + s + (d == 1 ? " +diag" : "");
                var before = v.updateCount();
                v.onUpdate(dc);
                k.eq(v.updateCount(), before + 1, name + ": drawn once");
                var issues = v.layoutIssues();
                for (var j = 0; j < issues.size(); j++) {
                    logger.error(name + ": " + issues[j]);
                    failures += 1;
                }
                if (s == 0) { v.toggleDiagnostics(); }
            }
            if (v.diagnosticsVisible()) { v.toggleDiagnostics(); }
            v.toggleScreen();
        }
    }
    k.clear("tv_");
    k.eq(failures, 0, "layout problems (see the log above)");
    return true;
}

(:test)
function testFooterTellsTheUserWhatToDo(logger as Test.Logger) as Boolean {
    var k = new HFKit(logger);
    var dc = k.dc();
    var w = dc.getWidth();
    var h = dc.getHeight();
    var ds = System.getDeviceSettings();
    var touch = (ds has :isTouchScreen) && ds.isTouchScreen;

    var m = k.model("tf_");
    var v = k.view(m);
    k.setState(m, "empty");
    var rows = v.footerRows(dc, w, h);
    k.eq((rows[0] as Array)[0], "No data yet", "empty: says there is no data");
    var hint = (rows[1] as Array)[0] as String;
    k.check(hint != null, "empty: shows how to load");
    if (touch) {
        k.check(hint.find("Tap") == 0, "touch watch says Tap: " + hint);
    } else {
        k.check(hint.find("GPS") != null || hint.find("START") != null, "button watch names the button: " + hint);
    }

    var m2 = k.model("tf2_");
    var v2 = k.view(m2);
    k.setState(m2, "error");
    var r2 = v2.footerRows(dc, w, h);
    var t2 = (r2[0] as Array)[0] as String;
    k.check(t2.find("-1004") != null, "error: the code is on screen: " + t2);

    var m3 = k.model("tf3_");
    var v3 = k.view(m3);
    k.setState(m3, "ok");
    var r3 = v3.footerRows(dc, w, h);
    var t3 = (r3[1] as Array)[0] as String;
    k.check(t3.find("20 Dec 2026") == 0, "ok: feed timestamp shown: " + t3);

    // The operator's label shares the timestamp row only when it fits; a
    // 32-character label (the settings maximum) must never overflow.
    var m5 = k.model("tf5_");
    m5.settingsOverride = { "locationLabel" => "JO89" };
    var v5 = k.view(m5);
    k.setState(m5, "ok");
    var row5 = v5.footerRows(dc, w, h)[1] as Array;
    var t5 = row5[0] as String;
    var room = v5.rowWidth(w, h, row5[2] as Number);
    var u = m5.updated as String;
    var uShort = v5.withoutSuffix(u, " GMT");
    var font = Graphics.FONT_XTINY;
    if (dc.getTextWidthInPixels("JO89  " + u, font) <= room) {
        k.eq(t5, "JO89  " + u, "label and full timestamp fit");
    } else if (uShort != null && dc.getTextWidthInPixels("JO89  " + uShort, font) <= room) {
        k.eq(t5, "JO89  " + uShort, "label and short timestamp fit");
    } else {
        k.check(t5.find("20 Dec 2026") == 0, "no room for the label: timestamp only: " + t5);
    }
    var longLabel = "Operator location label 32 chars";
    k.eq(longLabel.length(), 32, "test label is the settings maximum");
    m5.settingsOverride = { "locationLabel" => longLabel };
    var t6 = (v5.footerRows(dc, w, h)[1] as Array)[0] as String;
    k.check(dc.getTextWidthInPixels(t6, font) <= room || t6.equals(uShort), "long label never overflows: " + t6);
    k.eq(v5.layoutIssues().size(), 0, "no footer overflow with a long label");

    var m4 = k.model("tf4_");
    var v4 = k.view(m4);
    k.setState(m4, "ok+error");
    var r4 = v4.footerRows(dc, w, h);
    var t4 = (r4[1] as Array)[0] as String;
    k.check(t4.find("-300") != null, "failed refresh with old data: code shown: " + t4);

    k.clear("tf_"); k.clear("tf2_"); k.clear("tf3_"); k.clear("tf4_"); k.clear("tf5_");
    return true;
}

(:test)
function testButtonsAndTaps(logger as Test.Logger) as Boolean {
    var k = new HFKit(logger);
    var m = k.model("tb_");
    var v = k.view(m);
    var d = new HFCompanionDelegate(v);

    k.check(d.onSelect(), "START is handled");
    k.eq(k.net.count(), 1, "START refreshes");
    m.onReceive(200, HFFixtures.LIVE_FEED);
    m.nowOverride = HFFixtures.NOW + 600;

    k.check(d.onTap(null), "tap is handled");
    k.eq(k.net.count(), 2, "tap refreshes");
    m.onReceive(200, HFFixtures.LIVE_FEED);

    k.check(d.onMenu(), "MENU is handled");
    k.check(v.diagnosticsVisible(), "MENU opens diagnostics");
    d.onMenu();
    k.check(!v.diagnosticsVisible(), "MENU closes diagnostics");

    d.onNextPage();
    if (k.isCompact()) {
        k.eq(v.screenIndex(), 0, "Instinct stays on propagation");
    } else {
        k.eq(v.screenIndex(), 1, "page down shows Morse");
        m.nowOverride = HFFixtures.NOW + 1200;
        d.onSelect();
        k.eq(k.net.count(), 2, "START on the Morse screen does not fetch");
        d.onMenu();
        k.check(!v.diagnosticsVisible(), "no diagnostics over Morse");
        d.onPreviousPage();
        k.eq(v.screenIndex(), 0, "page up returns");
        d.onSwipe(null);
        k.eq(v.screenIndex(), 1, "swipe shows Morse");
        d.onSwipe(null);
        k.eq(v.screenIndex(), 0, "swipe returns");
    }
    k.clear("tb_");
    return true;
}

(:test)
function testInstinctHeaderAvoidsSubWindow(logger as Test.Logger) as Boolean {
    var k = new HFKit(logger);
    var dc = k.dc();
    var v = k.view(k.model("ts_"));
    var w = dc.getWidth();
    if (!k.isCompact()) {
        k.eq(v.compactHeaderWidth(w), w, "no sub-window off Instinct");
        k.eq(v.subscreenBottom(), 0, "no sub-window bottom");
        return true;
    }
    var left = v.compactHeaderWidth(w);
    k.check(left > w / 2 && left < w, "header column ends before the sub-window: " + left);
    k.check(v.subscreenBottom() > 0, "sub-window bottom known");
    k.clear("ts_");
    return true;
}
