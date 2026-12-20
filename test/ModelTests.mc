import Toybox.Lang;
import Toybox.Application;
import Toybox.Test;

// Refresh policy, fallback, caching and failure-latch tests (SolarModel).
// The network is HFFakeNet: a test "answers" a request by calling
// model.onReceive itself. Each test uses its own storage-key prefix.

(:test)
function testFirstOpenFetchesWhenNothingCached(logger as Test.Logger) as Boolean {
    var k = new HFKit(logger);
    var m = k.model("t01_");
    m.loadCache();
    k.eq(m.status, :idle, "fresh install starts idle");
    m.fetch(false);
    k.eq(k.net.count(), 1, "first open with no cache fetches once");
    k.eq(k.net.last(), Feed.SOURCES[0], "first request goes to hamqsl");
    k.eq(m.status, :loading, "loading while waiting");
    m.fetch(false);
    m.fetch(true);
    k.eq(k.net.count(), 1, "no second request while one is in flight");
    return true;
}

(:test)
function testManualModeDoesNotFetchWhenCached(logger as Test.Logger) as Boolean {
    var k = new HFKit(logger);
    var m = k.model("t02_");
    k.seed("t02_", 10 * 24 * 3600);   // ten days old
    m.loadCache();
    k.eq(m.status, :ok, "cached reading loads");
    k.eq(m.sfi, "84", "cached SFI");
    m.fetch(false);
    k.eq(k.net.count(), 0, "manual mode never fetches on open when cached");
    m.fetch(true);
    k.eq(k.net.count(), 1, "START / tap always fetches");
    return true;
}

(:test)
function testOptInRefreshOnlyWhenStale(logger as Test.Logger) as Boolean {
    var k = new HFKit(logger);
    var m = k.model("t03_");
    m.settingsOverride = { "automaticRefreshEnabled" => 1, "autoRefreshMinutes" => 60 };
    k.seed("t03_", 10 * 60);          // ten minutes old
    m.loadCache();
    m.fetch(false);
    k.eq(k.net.count(), 0, "fresh cache: no fetch");

    var m2 = k.model("t03b_");
    m2.settingsOverride = { "automaticRefreshEnabled" => 1, "autoRefreshMinutes" => 60 };
    k.seed("t03b_", 2 * 3600);        // two hours old
    m2.loadCache();
    m2.fetch(false);
    k.eq(k.net.count(), 1, "stale cache: one fetch");
    return true;
}

(:test)
function testAutoRefreshSettingsAreSanitised(logger as Test.Logger) as Boolean {
    var k = new HFKit(logger);
    var m = k.model("t04_");
    m.settingsOverride = { "autoRefreshMinutes" => 5 };
    k.eq(m.autoRefreshSeconds(), 15 * 60, "below the 15 minute minimum is raised");
    m.settingsOverride = { "autoRefreshMinutes" => null };
    k.eq(m.autoRefreshSeconds(), 60 * 60, "missing value uses 60 minutes");
    m.settingsOverride = { "autoRefreshMinutes" => "x" };
    k.eq(m.autoRefreshSeconds(), 60 * 60, "a non-number uses 60 minutes");
    m.settingsOverride = { "autoRefreshMinutes" => 120 };
    k.eq(m.autoRefreshSeconds(), 120 * 60, "a valid value is used");
    m.settingsOverride = { "automaticRefreshEnabled" => 1 };
    k.check(m.automaticRefreshEnabled(), "1 enables on-open refresh");
    m.settingsOverride = { "automaticRefreshEnabled" => 0 };
    k.check(!m.automaticRefreshEnabled(), "0 is manual");
    m.settingsOverride = { "automaticRefreshEnabled" => "1" };
    k.check(!m.automaticRefreshEnabled(), "a string is not a valid setting");
    return true;
}

(:test)
function testLocationLabelSetting(logger as Test.Logger) as Boolean {
    var k = new HFKit(logger);
    var m = k.model("t05_");
    m.settingsOverride = { "locationLabel" => "  JO89  " };
    k.eq(m.locationLabel(), "JO89", "label is trimmed");
    m.settingsOverride = { "locationLabel" => "Not set" };
    k.eq(m.locationLabel(), null, "the default text is not shown");
    m.settingsOverride = { "locationLabel" => "   " };
    k.eq(m.locationLabel(), null, "blank is not shown");
    m.settingsOverride = { "locationLabel" => 7 };
    k.eq(m.locationLabel(), null, "a non-string is ignored");
    m.settingsOverride = { "locationLabel" => null };
    k.eq(m.locationLabel(), null, "missing is not shown");
    k.clear("t05_");
    return true;
}

(:test)
function testSettingsDefaultsFromProperties(logger as Test.Logger) as Boolean {
    // Reads resources/settings/properties.xml through the real API, so a
    // renamed or missing property fails here.
    var k = new HFKit(logger);
    var auto = Application.Properties.getValue("automaticRefreshEnabled");
    var minutes = Application.Properties.getValue("autoRefreshMinutes");
    var label = Application.Properties.getValue("locationLabel");
    k.check(auto instanceof Number, "automaticRefreshEnabled is a number");
    k.eq(auto, 0, "manual refresh is the default");
    k.check(minutes instanceof Number, "autoRefreshMinutes is a number");
    k.check((minutes as Number) >= 15, "default interval respects the 15 minute minimum");
    k.check(label instanceof String, "locationLabel is a string");

    var m = new SolarModel(null);   // no override: real properties
    k.check(!m.automaticRefreshEnabled(), "model reads the manual default");
    k.eq(m.autoRefreshSeconds(), (minutes as Number) * 60, "model reads the interval");
    return true;
}

(:test)
function testNoLinkSkipsTheRequest(logger as Test.Logger) as Boolean {
    var k = new HFKit(logger);
    var m = k.model("t05_");
    m.linkOverride = false;
    m.fetch(true);
    k.eq(k.net.count(), 0, "no phone / Wi-Fi: no request");
    k.eq(m.status, :nophone, "status says why");
    m.linkOverride = true;
    m.fetch(true);
    k.eq(k.net.count(), 1, "link back: START fetches");
    return true;
}

(:test)
function testSuccessParsesStoresAndRemembersSource(logger as Test.Logger) as Boolean {
    var k = new HFKit(logger);
    var m = k.model("t06_");
    m.fetch(true);
    m.onReceive(200, HFFixtures.LIVE_FEED);
    k.eq(m.status, :ok, "status ok");
    k.check(m.hasData, "has data");
    k.eq(m.sfi, "84", "SFI parsed");
    k.eq(m.fetchedAt, HFFixtures.NOW, "fetch time recorded");
    k.eq(m.lastCode, 200, "last code");
    k.eq(Application.Storage.getValue("t06_hfc_xml"), HFFixtures.LIVE_FEED, "XML cached");
    k.eq(Application.Storage.getValue("t06_hfc_time"), HFFixtures.NOW, "time cached");
    k.eq(Application.Storage.getValue("t06_hfc_src"), 0, "source remembered");
    k.eq(Application.Storage.getValue("t06_hfc_fail"), null, "no failure latched");

    var again = k.relaunch("t06_");
    k.eq(again.status, :ok, "next launch shows the cache");
    k.eq(again.kIndex, "1", "next launch has the values");
    return true;
}

// The Instinct case: hamqsl's text/xml is rejected, the mirror works, and the
// next refresh goes straight to the mirror.
(:test)
function testContentTypeRejectionFallsBackToMirror(logger as Test.Logger) as Boolean {
    var k = new HFKit(logger);
    var m = k.model("t07_");
    m.fetch(true);
    k.eq(k.net.last(), Feed.SOURCES[0], "tries hamqsl first");
    m.onReceive(-1002, null);
    k.eq(k.net.count(), 2, "retries once at once");
    k.eq(k.net.last(), Feed.SOURCES[1], "second request goes to the mirror");
    k.eq(m.status, :loading, "still loading during the fallback");
    m.onReceive(200, HFFixtures.LIVE_FEED);
    k.eq(m.status, :ok, "mirror data shown");
    k.eq(m.source, 1, "source is the mirror");

    var next = k.relaunch("t07_");
    next.fetch(true);
    k.eq(k.net.last(), Feed.SOURCES[1], "the next refresh starts with the mirror");
    k.eq(k.net.count(), 3, "and makes a single request");
    return true;
}

(:test)
function testBothSourcesFailingLatchesAutoRefresh(logger as Test.Logger) as Boolean {
    var k = new HFKit(logger);
    var m = k.model("t08_");
    m.fetch(false);                  // first open, nothing cached
    m.onReceive(-400, null);
    m.onReceive(404, null);
    k.eq(k.net.count(), 2, "each source tried once, no loop");
    k.eq(m.status, :error, "error shown");
    k.eq(m.errorCode, 404, "the last failure is reported");
    k.check(m.autoBlocked(), "auto refresh latched off");

    var next = k.relaunch("t08_");
    k.eq(next.status, :error, "next launch still shows the failure");
    k.eq(next.errorCode, 404, "with its code");
    next.fetch(false);
    k.eq(k.net.count(), 2, "latched: opening again makes no request");
    next.fetch(true);
    k.eq(k.net.count(), 3, "START still refreshes");
    next.onReceive(200, HFFixtures.LIVE_FEED);
    k.check(!next.autoBlocked(), "success clears the latch");
    k.eq(Application.Storage.getValue("t08_hfc_fail"), null, "latch cleared in storage");
    return true;
}

(:test)
function testLinkFailureDoesNotSwitchSource(logger as Test.Logger) as Boolean {
    var k = new HFKit(logger);
    var m = k.model("t09_");
    m.fetch(true);
    m.onReceive(-104, null);
    k.eq(k.net.count(), 1, "a Bluetooth failure is not retried on the mirror");
    k.eq(m.status, :error, "error shown");
    k.eq(m.errorCode, -104, "code kept");
    return true;
}

(:test)
function testBadReplyKeepsCachedData(logger as Test.Logger) as Boolean {
    var k = new HFKit(logger);
    var m = k.model("t10_");
    k.seed("t10_", 3600);
    m.loadCache();
    m.fetch(true);
    m.onReceive(200, HFFixtures.HTML_PAGE);    // firewall page from hamqsl
    k.eq(k.net.count(), 2, "a 200 that is not the feed tries the mirror");
    m.onReceive(200, HFFixtures.HTML_PAGE);
    k.eq(m.status, :error, "error shown");
    k.eq(m.errorCode, Feed.BAD_FEED, "reported as bad feed data");
    k.eq(m.sfi, "84", "the cached reading is still shown");
    k.eq(Application.Storage.getValue("t10_hfc_xml"), HFFixtures.LIVE_FEED, "cache not overwritten");
    return true;
}

(:test)
function testNonStringBodyIsRejected(logger as Test.Logger) as Boolean {
    var k = new HFKit(logger);
    var m = k.model("t11_");
    m.fetch(true);
    m.onReceive(200, { "not" => "xml" });
    m.onReceive(200, null);
    k.eq(m.status, :error, "a dictionary or empty body is an error, not a crash");
    k.eq(m.errorCode, Feed.BAD_FEED, "bad feed");
    return true;
}

(:test)
function testStalledRequestUnblocksAfterTimeout(logger as Test.Logger) as Boolean {
    var k = new HFKit(logger);
    var m = k.model("t12_");
    m.fetch(true);
    m.nowOverride = HFFixtures.NOW + 30;
    m.fetch(true);
    k.eq(k.net.count(), 1, "a second press within the timeout is ignored");
    m.nowOverride = HFFixtures.NOW + 91;
    m.fetch(true);
    k.eq(k.net.count(), 2, "after the timeout START sends a new request");
    return true;
}

(:test)
function testLateErrorAfterSuccessIsIgnored(logger as Test.Logger) as Boolean {
    var k = new HFKit(logger);
    var m = k.model("t13_");
    m.fetch(true);
    m.onReceive(200, HFFixtures.LIVE_FEED);
    m.onReceive(-2, null);           // the abandoned request answers late
    k.eq(m.status, :ok, "a late error does not replace good data");
    k.check(!m.autoBlocked(), "and does not latch");
    k.eq(k.net.count(), 1, "and does not trigger a fallback");
    return true;
}

(:test)
function testSendExceptionBecomesAnError(logger as Test.Logger) as Boolean {
    var k = new HFKit(logger);
    var m = k.model("t14_");
    k.net.throwNext = true;
    m.fetch(true);
    k.eq(m.status, :error, "a throwing makeWebRequest is reported, not a crash");
    k.eq(m.errorCode, Feed.SEND_FAILED, "as send failed");
    return true;
}

(:test)
function testCorruptStorageIsIgnored(logger as Test.Logger) as Boolean {
    var k = new HFKit(logger);
    var m = k.model("t15_");
    Application.Storage.setValue("t15_hfc_xml", 42);
    Application.Storage.setValue("t15_hfc_time", "yesterday");
    Application.Storage.setValue("t15_hfc_src", 99);
    m.loadCache();
    k.check(!m.hasData, "a non-string cache is ignored");
    k.eq(m.preferredSource(), 0, "an out-of-range source falls back to hamqsl");
    k.clear("t15_");
    return true;
}

(:test)
function testOpeningTheAppFetchesOnlyOnce(logger as Test.Logger) as Boolean {
    // onShow is what the watch calls when the app opens.
    var k = new HFKit(logger);
    var m = k.model("t16_");
    var v = k.view(m);
    v.onShow();
    k.eq(k.net.count(), 1, "first open fetches");
    m.onReceive(200, HFFixtures.LIVE_FEED);
    v.onHide();
    v.onShow();
    k.eq(k.net.count(), 1, "re-showing a cached app in manual mode does not fetch");
    return true;
}
