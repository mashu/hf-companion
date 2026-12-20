import Toybox.Lang;
import Toybox.Application;
import Toybox.Graphics;
import Toybox.System;
import Toybox.Test;

// Shared helpers for the unit tests. Everything here is annotated (:test), so
// release builds do not include it. Only functions named test* in the other
// files are test cases; the methods below are plain helpers.

// Stands in for Communications.makeWebRequest: records each request and
// never answers. Tests answer by calling SolarModel.onReceive themselves.
// SolarModel calls request() directly (an exception thrown through
// Method.invoke would not reach SolarModel's try/catch).
(:test)
class HFFakeNet {
    var urls;
    var throwNext;

    function initialize() {
        urls = [];
        throwNext = false;
    }

    function request(url, params, options, callback) as Void {
        if (throwNext) {
            throwNext = false;
            throw new HFTestError();
        }
        urls.add(url);
    }

    function count() as Number { return urls.size(); }

    function last() {
        if (urls.size() == 0) { return null; }
        return urls[urls.size() - 1];
    }
}

(:test)
class HFTestError extends Lang.Exception {
    function initialize() { Exception.initialize(); }
}

(:test)
class HFKit {
    const KEYS = ["hfc_xml", "hfc_time", "hfc_fail", "hfc_src"];

    var net;
    var logger;

    function initialize(l) {
        logger = l;
        net = new HFFakeNet();
    }

    // A model with a fake network, a fixed clock, a working link, the default
    // manual-refresh settings and its own (cleared) storage keys.
    function model(prefix as String) as SolarModel {
        clear(prefix);
        var m = new SolarModel(null);
        m.keyPrefix = prefix;
        m.nowOverride = HFFixtures.NOW;
        m.linkOverride = true;
        m.settingsOverride = { "automaticRefreshEnabled" => 0, "autoRefreshMinutes" => 60 };
        m.requester = net;
        return m;
    }

    // A second model on the same storage keys: the next app launch.
    function relaunch(prefix as String) as SolarModel {
        var m = new SolarModel(null);
        m.keyPrefix = prefix;
        m.nowOverride = HFFixtures.NOW;
        m.linkOverride = true;
        m.settingsOverride = { "automaticRefreshEnabled" => 0, "autoRefreshMinutes" => 60 };
        m.requester = net;
        m.loadCache();
        return m;
    }

    function clear(prefix as String) as Void {
        for (var i = 0; i < KEYS.size(); i++) {
            Application.Storage.deleteValue(prefix + KEYS[i]);
        }
    }

    // Storage as a previous session leaves it after a good refresh.
    function seed(prefix as String, ageSeconds as Number) as Void {
        Application.Storage.setValue(prefix + "hfc_xml", HFFixtures.LIVE_FEED);
        Application.Storage.setValue(prefix + "hfc_time", HFFixtures.NOW - ageSeconds);
    }

    // A view on `m` that does not ask the system for redraws.
    function view(m as SolarModel) as HFCompanionView {
        var v = new HFCompanionView(m);
        v.quiet = true;
        return v;
    }

    // An offscreen drawing surface the size of this device's screen.
    function dc() as Graphics.Dc {
        var ds = System.getDeviceSettings();
        var w = ds.screenWidth;
        var h = ds.screenHeight;
        if (Graphics has :createBufferedBitmap) {
            var ref = Graphics.createBufferedBitmap({ :width => w, :height => h });
            var bmp = ref.get() as Graphics.BufferedBitmap;
            return bmp.getDc();
        }
        // Older API: a 2-colour palette keeps the bitmap small on Instinct.
        var old = new Graphics.BufferedBitmap({
            :width => w, :height => h,
            :palette => [Graphics.COLOR_BLACK, Graphics.COLOR_WHITE]
        });
        return old.getDc();
    }

    function isCompact() as Boolean {
        return System.getDeviceSettings().screenWidth <= 176;
    }

    // Puts a model into one of the states the screen has to show.
    function setState(m as SolarModel, state as String) as Void {
        if (state.equals("empty")) { m.loadCache(); return; }
        if (state.equals("loading")) { m.fetch(true); return; }
        if (state.equals("nophone")) { m.linkOverride = false; m.fetch(true); return; }
        if (state.equals("error")) {
            m.fetch(true); m.onReceive(-1002, null); m.onReceive(-1004, null); return;
        }
        if (state.equals("bad-feed")) {
            m.fetch(true);
            m.onReceive(200, HFFixtures.HTML_PAGE);
            m.onReceive(200, HFFixtures.HTML_PAGE);
            return;
        }
        // The rest start from a good reading.
        m.fetch(true);
        m.onReceive(200, state.find("wide") != null ? HFFixtures.WIDE_FEED : HFFixtures.LIVE_FEED);
        m.nowOverride = HFFixtures.NOW + 600;
        if (state.find("+loading") != null) { m.fetch(true); }
        if (state.find("+error") != null) { m.fetch(true); m.onReceive(-300, null); }
        if (state.find("+nophone") != null) { m.linkOverride = false; m.fetch(true); }
    }

    function states() as Array {
        return ["empty", "loading", "nophone", "error", "bad-feed",
                "ok", "wide", "ok+loading", "ok+error", "ok+nophone", "wide+error"];
    }

    // ---- assertions --------------------------------------------------------

    function str(v) as String {
        if (v == null) { return "null"; }
        return v.toString();
    }

    // Null-safe equality with a message naming what was checked.
    function eq(actual, expected, what as String) as Void {
        var ok;
        if (actual == null || expected == null) {
            ok = (actual == null && expected == null);
        } else {
            ok = actual.equals(expected);
        }
        if (!ok) {
            var msg = what + ": expected " + str(expected) + ", got " + str(actual);
            logger.error(msg);
            Test.assertMessage(false, msg);
        }
    }

    function check(cond as Boolean, what as String) as Void {
        if (!cond) {
            logger.error(what);
            Test.assertMessage(false, what);
        }
    }
}
