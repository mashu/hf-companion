import Toybox.Lang;
import Toybox.Communications;
import Toybox.Application;
import Toybox.PersistedContent;
import Toybox.Time;
import Toybox.System;

// Fetches, validates, caches and holds the solar-terrestrial reading.
//
// CONNECTIVITY: Connect IQ web requests travel over Bluetooth through the
// phone's Garmin Connect app, or over Wi-Fi on watches that have it. They
// never use LTE/inReach. With no link available the request is skipped and
// the screen says so.
//
// REFRESH POLICY (settings.xml):
//   * The very first open, with nothing cached, fetches once: there is
//     nothing to show otherwise.
//   * automaticRefreshEnabled = 0 (default): after that, only START / tap
//     fetches.
//   * automaticRefreshEnabled = 1: opening the app also fetches when the
//     cache is older than autoRefreshMinutes.
//   * A failed request latches automatic fetching off, and the latch is kept
//     in storage, so a dead feed cannot cause a request on every open. A
//     manual refresh always runs and clears the latch on success.
//
// SOURCES: see Feed.SOURCES. When a reply is rejected (wrong content type,
// HTTP error, not the feed) the other source is tried once in the same
// refresh, and the one that worked is remembered for next time.
class SolarModel {

    // Minimum gap between automatic attempts, in seconds.
    const MIN_RETRY = 120;
    // A request with no answer after this many seconds no longer blocks a
    // new manual refresh.
    const LOADING_TIMEOUT = 90;

    const KEY_XML    = "hfc_xml";
    const KEY_TIME   = "hfc_time";
    const KEY_FAILED = "hfc_fail";  // code of the last failure; latches auto off
    const KEY_SOURCE = "hfc_src";   // index into Feed.SOURCES that last worked

    // ---- status
    var status;        // :idle, :loading, :ok, :error, :nophone
    var errorCode;     // code of the last failure, or null
    var lastCode;      // last response code seen (diagnostics)
    var fetchCount;    // network requests issued this session (diagnostics)
    var hasData;
    var fetchedAt;
    var source;        // index into Feed.SOURCES of the last request, or null

    // ---- parsed values (display strings, null when unknown)
    var updated; var sfi; var sunspots; var aIndex; var kIndex;
    var xray; var aurora; var geomag; var signalNoise;
    var bands;         // [[label, day, night], ...]

    // ---- test seams; production code leaves these at their defaults
    var nowOverride;       // Number: replaces Time.now()
    var linkOverride;      // Boolean: replaces the connection check
    var settingsOverride;  // Dictionary: replaces Application.Properties
    var requester;         // object with request(url, params, options, callback)
    var keyPrefix;         // prefix for storage keys, so tests use their own

    var _cb;
    var _lastAttempt;
    var _failed;
    var _tried;            // bit mask of sources tried in this refresh

    function initialize(callback) {
        _cb = callback;
        status = :idle;
        errorCode = null;
        lastCode = null;
        fetchCount = 0;
        hasData = false;
        fetchedAt = 0;
        source = null;
        nowOverride = null;
        linkOverride = null;
        settingsOverride = null;
        requester = null;
        keyPrefix = "";
        _lastAttempt = null;
        _failed = false;
        _tried = 0;
        bands = Feed.emptyBands();
    }

    // ---- settings ----------------------------------------------------------

    function setting(key as String) {
        if (settingsOverride != null && settingsOverride.hasKey(key)) {
            return settingsOverride[key];
        }
        try {
            return Application.Properties.getValue(key);
        } catch (e) {
            return null;
        }
    }

    function automaticRefreshEnabled() as Boolean {
        var v = setting("automaticRefreshEnabled");
        return (v instanceof Number) && v == 1;
    }

    function autoRefreshSeconds() as Number {
        var v = setting("autoRefreshMinutes");
        var minutes = 60;
        if (v instanceof Number) { minutes = v; }
        if (minutes < 15) { minutes = 15; }
        return minutes * 60;
    }

    // The operator's own label from Garmin Connect (a grid square, a call
    // sign, a place), or null when not set. Only a label: there is no GPS.
    function locationLabel() {
        var v = setting("locationLabel");
        if (!(v instanceof String)) { return null; }
        var t = Feed.trim(v);
        if (t == null || t.equals("Not set")) { return null; }
        return t;
    }

    // ---- storage -----------------------------------------------------------

    function load(key as String) {
        try {
            return Application.Storage.getValue(keyPrefix + key);
        } catch (e) {
            return null;
        }
    }

    function store(key as String, value) as Void {
        try {
            if (value == null) {
                Application.Storage.deleteValue(keyPrefix + key);
            } else {
                Application.Storage.setValue(keyPrefix + key, value);
            }
        } catch (e) {
            // Storage full or unavailable: the reading still shows, it just
            // will not survive a restart.
        }
    }

    function loadCache() as Void {
        var fail = load(KEY_FAILED);
        if (fail instanceof Number) {
            _failed = true;
            errorCode = fail;
        }

        var xml = load(KEY_XML);
        if (xml instanceof String) {
            var parsed = Feed.parse(xml);
            if (parsed != null) {
                apply(parsed);
                hasData = true;
                var t = load(KEY_TIME);
                fetchedAt = (t instanceof Number) ? t : 0;
            }
        }

        if (_failed) {
            status = :error;
        } else if (hasData) {
            status = :ok;
        }
    }

    function preferredSource() as Number {
        var v = load(KEY_SOURCE);
        if ((v instanceof Number) && v >= 0 && v < Feed.SOURCES.size()) { return v; }
        return 0;
    }

    // ---- environment -------------------------------------------------------

    function now() as Number {
        if (nowOverride != null) { return nowOverride; }
        return Time.now().value();
    }

    // True when a web request can reach the internet: phone over Bluetooth,
    // or Wi-Fi on watches that have it.
    function linkAvailable() as Boolean {
        if (linkOverride != null) { return linkOverride == true; }
        var ds = System.getDeviceSettings();
        if ((ds has :connectionAvailable) && ds.connectionAvailable) { return true; }
        if (ds has :phoneConnected) { return ds.phoneConnected; }
        return true; // assume reachable if the device cannot tell us
    }

    function isStale() as Boolean {
        if (!hasData) { return true; }
        var age = now() - fetchedAt;
        // A clock that moved backwards makes the age meaningless: refresh.
        return age < 0 || age > autoRefreshSeconds();
    }

    // True when automatic refresh is latched off by a failure (diagnostics).
    function autoBlocked() as Boolean { return _failed; }

    // Whether the on-open check should fetch.
    function shouldAutoFetch() as Boolean {
        if (_failed) { return false; }
        if (_lastAttempt != null && (now() - _lastAttempt) < MIN_RETRY) { return false; }
        if (!hasData) { return true; }
        return automaticRefreshEnabled() && isStale();
    }

    // ---- fetch -------------------------------------------------------------

    // force = true: the user pressed START or tapped. Otherwise this is the
    // on-open check described at the top of this class.
    function fetch(force as Boolean) as Void {
        if (status == :loading && _lastAttempt != null
                && (now() - _lastAttempt) < LOADING_TIMEOUT) {
            return;
        }
        if (!force && !shouldAutoFetch()) { return; }

        if (!linkAvailable()) {
            _lastAttempt = now();
            status = :nophone;
            _notify();
            return;
        }

        _tried = 0;
        send(preferredSource());
    }

    function send(index as Number) as Void {
        source = index;
        _tried = _tried | (1 << index);
        _lastAttempt = now();
        status = :loading;
        fetchCount += 1;
        _notify();

        var url = Feed.SOURCES[index];
        var options = {
            :method => Communications.HTTP_REQUEST_METHOD_GET,
            :responseType => Communications.HTTP_RESPONSE_CONTENT_TYPE_TEXT_PLAIN
        };
        try {
            // Direct calls, not Method.invoke: an exception thrown through
            // invoke is not caught by this try.
            if (requester != null) {
                requester.request(url, {}, options, method(:onReceive));
            } else {
                request(url, {}, options, method(:onReceive));
            }
        } catch (e) {
            onReceive(Feed.SEND_FAILED, null);
        }
    }

    // The real network call. Tests set `requester` to a fake object with the
    // same method.
    function request(url, params, options, callback) as Void {
        Communications.makeWebRequest(url, params, options, callback);
    }

    // The next source not yet tried in this refresh, or -1.
    function nextUntried() as Number {
        var n = Feed.SOURCES.size();
        var from = (source == null) ? 0 : source;
        for (var step = 1; step < n; step++) {
            var i = (from + step) % n;
            if ((_tried & (1 << i)) == 0) { return i; }
        }
        return -1;
    }

    function onReceive(responseCode as Number, data as Null or Dictionary or String or PersistedContent.Iterator) as Void {
        // Every request sets :loading, so an answer that arrives when we are
        // not loading belongs to a request that was already given up on.
        var late = (status != :loading);
        if (late && responseCode != 200) { return; }

        lastCode = responseCode;
        var code = responseCode;
        if (code == 200) {
            var parsed = null;
            if (data instanceof String) { parsed = Feed.parse(data as String); }
            if (parsed != null) {
                apply(parsed);
                hasData = true;
                status = :ok;
                errorCode = null;
                fetchedAt = now();
                _failed = false;
                store(KEY_FAILED, null);
                store(KEY_XML, data);
                store(KEY_TIME, fetchedAt);
                store(KEY_SOURCE, source);
                _notify();
                return;
            }
            if (late) { return; }
            code = Feed.BAD_FEED;
        }

        // The reply was rejected: give an untried source one chance.
        if (Feed.tryOtherSource(code)) {
            var next = nextUntried();
            if (next >= 0) {
                send(next);
                return;
            }
        }

        status = :error;
        errorCode = code;
        _failed = true;
        store(KEY_FAILED, code);
        _notify();
    }

    function apply(p as Dictionary) as Void {
        updated     = p["updated"];
        sfi         = p["sfi"];
        sunspots    = p["sunspots"];
        aIndex      = p["aIndex"];
        kIndex      = p["kIndex"];
        xray        = p["xray"];
        aurora      = p["aurora"];
        geomag      = p["geomag"];
        signalNoise = p["signalNoise"];
        bands       = p["bands"];
    }

    function _notify() as Void {
        if (_cb != null) { _cb.invoke(); }
    }
}
