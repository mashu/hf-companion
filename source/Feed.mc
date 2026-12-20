import Toybox.Lang;

// Pure helpers for the N0NBH solar-terrestrial XML feed.
//
// Nothing here touches storage, the network, the clock or the screen, so the
// unit tests in test/ can call every function directly with fixed text.
module Feed {

    // Where the XML comes from, tried in this order.
    //
    // 0  N0NBH's own feed. hamqsl.com serves it as "text/xml;charset=UTF-8".
    //    Connect IQ has no XML response type, and the SDK documents that
    //    HTTP_RESPONSE_CONTENT_TYPE_TEXT_PLAIN needs a "text/plain" reply.
    //    Lenient firmware (and the simulator) accept the XML anyway; strict
    //    firmware rejects every reply with -1002 or -400, so the app never
    //    gets data. That matches the Instinct 2 "never pulls data" reports.
    // 1  The same XML, copied hourly by .github/workflows/feed-mirror.yml to
    //    this repository's "feed" branch. raw.githubusercontent.com always
    //    serves files as "text/plain", which every firmware accepts.
    //
    // SolarModel remembers which source last worked, so a watch with strict
    // firmware goes straight to the mirror after its first refresh.
    const SOURCES = [
        "https://www.hamqsl.com/solarxml.php",
        "https://raw.githubusercontent.com/mashu/hf-companion/feed/solar.txt"
    ];
    const SOURCE_NAMES = ["hamqsl", "mirror"];

    // Response codes the app produces itself. Garmin uses small negative
    // numbers and HTTP uses 100-599, so these never collide.
    const BAD_FEED    = -9001;  // a reply arrived, but it was not the solar feed
    const SEND_FAILED = -9002;  // makeWebRequest threw before anything was sent

    // Band names in the XML, and the shorter labels drawn on the watch.
    const BAND_KEYS   = ["80m-40m", "30m-20m", "17m-15m", "12m-10m"];
    const BAND_LABELS = ["80-40m", "30-20m", "17-15m", "12-10m"];

    // The longest value expected between two tags. Searching for a closing
    // tag only inside this window keeps every substring copy small, which
    // matters on the low-memory Instinct watches.
    const VALUE_WINDOW = 120;

    // Rows of [label, day condition, night condition] with no conditions.
    function emptyBands() as Array {
        var out = [];
        for (var i = 0; i < BAND_LABELS.size(); i++) {
            out.add([BAND_LABELS[i], null, null]);
        }
        return out;
    }

    // Parses the hamqsl XML into a Dictionary of display strings. Returns
    // null when the text is not the feed (an HTML error page, a firewall
    // challenge, an empty body), so a bad reply never replaces good data.
    function parse(xml as String) as Dictionary? {
        if (xml.find("<solardata>") == null) { return null; }

        var bands = [];
        var found = 0;
        for (var i = 0; i < BAND_KEYS.size(); i++) {
            var day = band(xml, BAND_KEYS[i], "day");
            var night = band(xml, BAND_KEYS[i], "night");
            if (day != null) { found += 1; }
            if (night != null) { found += 1; }
            bands.add([BAND_LABELS[i], day, night]);
        }

        var sfi = tag(xml, "solarflux");
        if (sfi == null && found == 0) { return null; }

        return {
            "updated"     => tag(xml, "updated"),
            "sfi"         => sfi,
            "sunspots"    => tag(xml, "sunspots"),
            "aIndex"      => tag(xml, "aindex"),
            "kIndex"      => tag(xml, "kindex"),
            "xray"        => tag(xml, "xray"),
            "aurora"      => tag(xml, "aurora"),
            "geomag"      => tag(xml, "geomagfield"),
            "signalNoise" => tag(xml, "signalnoise"),
            "bands"       => bands
        };
    }

    // Value of <name>...</name>, trimmed; null when missing or empty.
    function tag(src as String, name as String) as String? {
        return inner(src, "<" + name + ">", "</" + name + ">");
    }

    // Band lines look like <band name="80m-40m" time="day">Fair</band>.
    // Both attribute orders are accepted.
    function band(src as String, name as String, time as String) as String? {
        var v = inner(src, "name=\"" + name + "\" time=\"" + time + "\">", "</band>");
        if (v == null) {
            v = inner(src, "time=\"" + time + "\" name=\"" + name + "\">", "</band>");
        }
        return v;
    }

    // Text between the first `open` and the `close` that follows it.
    function inner(src as String, open as String, close as String) as String? {
        var i = src.find(open);
        if (i == null) { return null; }
        var start = i + open.length();
        var stop = start + VALUE_WINDOW;
        if (stop > src.length()) { stop = src.length(); }
        var rest = src.substring(start, stop);
        if (rest == null) { return null; }
        var k = rest.find(close);
        if (k == null) { return null; }
        return trim(rest.substring(0, k));
    }

    // Trims ASCII whitespace. An empty result becomes null ("no value"), so
    // tags such as <fof2></fof2> show as "--" instead of a blank.
    function trim(s as String?) as String? {
        if (s == null) { return null; }
        var chars = s.toCharArray();
        var start = 0;
        var end = chars.size();
        while (start < end && isSpace(chars[start])) { start++; }
        while (end > start && isSpace(chars[end - 1])) { end--; }
        if (start == end) { return null; }
        return s.substring(start, end);
    }

    function isSpace(c as Char) as Boolean {
        return c == ' ' || c == '\n' || c == '\r' || c == '\t';
    }

    // ---- response codes ----------------------------------------------------

    // True when another source might succeed where this one failed: the
    // reply itself was rejected (content type, HTTP error, wrong body, or a
    // body too big for the watch, such as a firewall page). Link failures
    // (Bluetooth, timeouts, cancellations, storage) are not retried
    // elsewhere, because any other URL would fail the same way. Each source
    // is tried at most once per refresh, so this can never loop.
    function tryOtherSource(code as Number) as Boolean {
        if (code == BAD_FEED) { return true; }
        if (code == -400 || code == -401 || code == -402 || code == -403) { return true; }
        if (code == -1002) { return true; }
        return code > 200 && code < 600;
    }

    // A short meaning for a response code, sized for the 176 px Instinct.
    function codeLabel(code as Number?) as String {
        if (code == null) { return "unknown"; }
        if (code == BAD_FEED) { return "bad feed"; }
        if (code == SEND_FAILED) { return "send failed"; }
        if (code == -104) { return "no phone"; }
        if (code == -2 || code == -3 || code == -300) { return "timed out"; }
        if (code == -1 || code == -4 || code == -103) { return "BT error"; }
        if (code == -5 || code == -1003) { return "cancelled"; }
        if (code == -101) { return "busy"; }
        if (code == -102) { return "too big"; }
        if (code == -1004) { return "dropped"; }
        if (code == -400 || code == -1002) { return "wrong type"; }
        if (code == -401) { return "bad header"; }
        if (code == -402) { return "too large"; }
        if (code == -403) { return "out of mem"; }
        if (code == -1000) { return "disk full"; }
        if (code == -1001) { return "needs HTTPS"; }
        if (code >= 100 && code < 600) { return "HTTP"; }
        return "error";
    }

    // The one-line error shown on the watch, e.g. "Err -1002 wrong type".
    function codeText(code as Number?) as String {
        if (code == null) { return "Refresh failed"; }
        if (code == BAD_FEED) { return "Bad feed data"; }
        if (code == SEND_FAILED) { return "Send failed"; }
        if (code >= 100 && code < 600) { return "HTTP " + code; }
        return "Err " + code + " " + codeLabel(code);
    }

    function sourceName(index as Number?) as String {
        if (index == null || index < 0 || index >= SOURCE_NAMES.size()) { return "-"; }
        return SOURCE_NAMES[index];
    }
}
