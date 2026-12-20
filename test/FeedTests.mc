import Toybox.Lang;
import Toybox.Test;

// Parser and response-code tests (module Feed). Pure functions: no storage,
// network or screen involved.

(:test)
function testParseLiveFeed(logger as Test.Logger) as Boolean {
    var k = new HFKit(logger);
    var p = Feed.parse(HFFixtures.LIVE_FEED);
    k.check(p != null, "the live hamqsl feed must parse");
    var d = p as Dictionary;
    k.eq(d["updated"], "20 Dec 2026 2147 GMT", "updated");
    k.eq(d["sfi"], "84", "solar flux");
    k.eq(d["sunspots"], "35", "sunspots");
    k.eq(d["aIndex"], "5", "A index");
    k.eq(d["kIndex"], "1", "K index (not kindexnt)");
    k.eq(d["xray"], "A8.6", "x-ray");
    k.eq(d["aurora"], "1", "aurora");
    k.eq(d["geomag"], "VR QUIET", "geomagnetic field");
    k.eq(d["signalNoise"], "S0-S1", "signal noise");

    var bands = d["bands"] as Array;
    k.eq(bands.size(), 4, "band rows");
    var expect = [
        ["80-40m", "Fair", "Good"],
        ["30-20m", "Fair", "Fair"],
        ["17-15m", "Poor", "Poor"],
        ["12-10m", "Poor", "Poor"]
    ];
    for (var i = 0; i < expect.size(); i++) {
        var row = bands[i] as Array;
        var want = expect[i] as Array;
        k.eq(row[0], want[0], "band " + i + " label");
        k.eq(row[1], want[1], "band " + want[0] + " day");
        k.eq(row[2], want[2], "band " + want[0] + " night");
    }
    return true;
}

(:test)
function testParseRejectsNonFeed(logger as Test.Logger) as Boolean {
    var k = new HFKit(logger);
    k.check(Feed.parse(HFFixtures.HTML_PAGE) == null, "an HTML page is not the feed");
    k.check(Feed.parse("") == null, "an empty body is not the feed");
    k.check(Feed.parse("<solar><solardata></solardata></solar>") == null,
        "a feed with no flux and no bands carries nothing to show");
    return true;
}

(:test)
function testParseVariants(logger as Test.Logger) as Boolean {
    var k = new HFKit(logger);
    var d = Feed.parse(HFFixtures.VARIANT_FEED) as Dictionary;
    k.check(d != null, "variant feed must parse");
    k.eq(d["sfi"], "150", "spaces around a value are trimmed");
    k.eq(d["sunspots"], null, "an empty tag is no value");
    k.eq(d["kIndex"], "4", "tabs are trimmed");
    k.eq(d["aIndex"], null, "a missing tag is no value");
    k.eq(d["geomag"], "UNSETTLD", "geomag text is kept as sent");
    var bands = d["bands"] as Array;
    k.eq((bands[0] as Array)[1], "GOOD", "time-before-name attribute order");
    k.eq((bands[3] as Array)[2], "poor", "night band, other attribute order");
    k.eq((bands[1] as Array)[1], null, "missing band is no value");
    return true;
}

(:test)
function testParseWideValues(logger as Test.Logger) as Boolean {
    var k = new HFKit(logger);
    var d = Feed.parse(HFFixtures.WIDE_FEED) as Dictionary;
    k.check(d != null, "wide feed must parse");
    k.eq(d["sfi"], "345", "three-digit flux");
    k.eq(d["geomag"], "MAJ STORM", "storm text");
    return true;
}

(:test)
function testTrim(logger as Test.Logger) as Boolean {
    var k = new HFKit(logger);
    k.eq(Feed.trim("  a b \n"), "a b", "inner space kept");
    k.eq(Feed.trim("\t\r\n "), null, "whitespace only is no value");
    k.eq(Feed.trim(""), null, "empty is no value");
    k.eq(Feed.trim(null), null, "null stays null");
    k.eq(Feed.trim("x"), "x", "single char");
    return true;
}

(:test)
function testEmptyBands(logger as Test.Logger) as Boolean {
    var k = new HFKit(logger);
    var b = Feed.emptyBands();
    k.eq(b.size(), Feed.BAND_LABELS.size(), "one row per band");
    for (var i = 0; i < b.size(); i++) {
        var row = b[i] as Array;
        k.eq(row[0], Feed.BAND_LABELS[i], "label " + i);
        k.eq(row[1], null, "no day value");
        k.eq(row[2], null, "no night value");
    }
    return true;
}

(:test)
function testSourcesArePlainHttps(logger as Test.Logger) as Boolean {
    var k = new HFKit(logger);
    k.eq(Feed.SOURCES.size(), Feed.SOURCE_NAMES.size(), "one name per source");
    k.check(Feed.SOURCES.size() >= 2, "a fallback source exists");
    for (var i = 0; i < Feed.SOURCES.size(); i++) {
        var url = Feed.SOURCES[i];
        k.check(url.find("https://") == 0, "source " + i + " must use HTTPS: " + url);
    }
    // The fallback must be served as text/plain; raw.githubusercontent.com is.
    k.check(Feed.SOURCES[1].find("https://raw.githubusercontent.com/") == 0,
        "mirror is on raw.githubusercontent.com");
    k.eq(Feed.sourceName(0), "hamqsl", "name 0");
    k.eq(Feed.sourceName(1), "mirror", "name 1");
    k.eq(Feed.sourceName(null), "-", "no source yet");
    k.eq(Feed.sourceName(7), "-", "out of range");
    return true;
}

(:test)
function testTryOtherSource(logger as Test.Logger) as Boolean {
    var k = new HFKit(logger);
    // The reply was rejected: another URL may work.
    var retry = [-1002, -400, -401, -402, -403, Feed.BAD_FEED, 301, 403, 404, 429, 500, 503];
    for (var i = 0; i < retry.size(); i++) {
        k.check(Feed.tryOtherSource(retry[i]), "should try the other source after " + retry[i]);
    }
    // The link failed or the watch gave up: another URL fails the same way.
    var stop = [200, -1, -2, -3, -4, -5, -101, -102, -103, -104, -300,
                -1000, -1001, -1003, -1004, Feed.SEND_FAILED, 0];
    for (var i = 0; i < stop.size(); i++) {
        k.check(!Feed.tryOtherSource(stop[i]), "should not switch source after " + stop[i]);
    }
    return true;
}

(:test)
function testCodeText(logger as Test.Logger) as Boolean {
    var k = new HFKit(logger);
    k.eq(Feed.codeText(-1002), "Err -1002 wrong type", "content-type rejection");
    k.eq(Feed.codeText(-400), "Err -400 wrong type", "body rejection");
    k.eq(Feed.codeText(-104), "Err -104 no phone", "no BLE link");
    k.eq(Feed.codeText(-300), "Err -300 timed out", "timeout");
    k.eq(Feed.codeText(-402), "Err -402 too large", "too large");
    k.eq(Feed.codeText(-403), "Err -403 out of mem", "out of memory");
    k.eq(Feed.codeText(404), "HTTP 404", "HTTP status");
    k.eq(Feed.codeText(Feed.BAD_FEED), "Bad feed data", "not the feed");
    k.eq(Feed.codeText(Feed.SEND_FAILED), "Send failed", "send threw");
    k.eq(Feed.codeText(null), "Refresh failed", "unknown");
    k.eq(Feed.codeText(-77), "Err -77 error", "unlisted code");
    // Every label stays short enough for the 176 px Instinct footer.
    var codes = [-1, -2, -3, -4, -5, -101, -102, -103, -104, -300, -400, -401,
                 -402, -403, -1000, -1001, -1002, -1003, -1004, 503];
    for (var i = 0; i < codes.size(); i++) {
        var t = Feed.codeText(codes[i]);
        k.check(t.length() <= 21, "too long for Instinct: " + t);
    }
    return true;
}
