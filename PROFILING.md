# Profiling HF Companion for battery & performance

Battery drain on a Connect IQ **watch-app** (as opposed to a watch face) comes
from three things while the app is open: CPU time per redraw, memory pressure,
and optional phone-network use. HF Companion is built to keep all three tiny.
This guide shows how to measure each, both in the simulator and on the watch.

The behaviour checked by hand below is also covered by the unit tests in
`test/` (fetch policy, fallback, no retry loops, layout on every device); run
them with `docker compose run --rm ciq-test`, see the Testing section of the
README.

## What can and can't be simulated

The Connect IQ simulator does **not** print an exact battery-drain percentage
for a foreground app. What it *does* give you is everything that drives drain:

- **CPU cost per redraw** — via the Monkey C **Profiler** (execution time and
  call counts per function).
- **Memory** — peak/used memory in the simulator's memory viewer.
- **Connectivity + battery states** — you can toggle the phone connection and
  set battery level to exercise every code path.

Because this app has **no timer and no animation loop**, its redraws happen only
on data change. So "CPU per redraw × number of redraws" is essentially the whole
active-CPU story, and the profiler measures it directly. Actual battery life is
then a short on-device confirmation (below).

## 1. CPU profiler (simulator)

1. Open the project in VS Code with the Monkey C extension.
2. `Ctrl/Cmd-Shift-P` → **"Monkey C: Run"** to launch the simulator on
   `fenix8pro47mm` (which also represents Fenix 8 Pro 51mm), or `instinct2`.
3. `Ctrl/Cmd-Shift-P` → **"Monkey C: Start Profiler"**, interact with the app
   (let it load, refresh, open the diagnostics overlay), then
   **"Monkey C: Stop Profiler"**.
4. Read the per-function table. The functions to watch are `onUpdate` and the
   `Gfx.*` gradient helpers. They should show a small average time and, crucially,
   a **low call count** — `onUpdate` is only invoked on data changes, not on a
   timer. If you ever see `onUpdate` being called continuously, that's a
   regression: something is requesting updates in a loop.

Official reference: https://developer.garmin.com/connect-iq/core-topics/profiling/

## 2. Memory (simulator)

In the simulator, open **File → View Memory** (or the memory gauge in the device
window). Note the peak. This app uses only programmatic drawing — no bitmap
resources beyond the launcher icon — so memory stays modest and flat; there's no
per-redraw allocation growth to watch for. The feed is about 2 KB and the
parser only looks inside a bounded window after each tag.

## 3. Connectivity paths (simulator)

Use the simulator's **connection** toggle to turn the phone link off, then
press refresh: the footer should say "Phone not connected" (with "Open Garmin
Connect" when there is no cached data) and the app must **not** issue a web
request — **Requests** in the diagnostics overlay stays the same. Turn the
link back on and refresh to confirm it succeeds.

To force feed errors, temporarily change the URLs in `SOURCES` in
`source/Feed.mc`:

- point the first one at a small page that is not the feed (for example
  `https://raw.githubusercontent.com/mashu/hf-companion/main/LICENSE`): the
  app quietly switches to the second source, and **Source** reads `mirror`
  afterwards;
- point both at that page: "Bad feed data" is shown, **Requests** goes up by
  exactly 2, and **Auto** reads `paused`;
- point the first one at a host that does not exist: the footer shows the
  error code the phone reports.

Put the URLs back before building a release (`tools/check_project.py` fails
when the mirror URL no longer matches the mirror workflow).

## 4. On-device diagnostics overlay (the profiler you can carry)

Press **MENU** on the watch (or in the simulator) to toggle a live overlay. The
rows that fit the screen are shown, in this order:

```
Link       yes        <- phone (or Wi-Fi) link available
Requests   1          <- web requests issued this session
Code       200        <- last result code (README: On-screen messages)
Source     hamqsl     <- the source that last worked: hamqsl or mirror
Auto       manual     <- manual / on / paused (a failure stopped auto refresh)
Updates    6          <- total redraws this session (should climb slowly)
Render     3 ms       <- time the last onUpdate took
Battery    87%
Memory     41/128K
```

How to read it for battery:

- **Render** should be a few milliseconds. Redraws are rare, so even a larger
  number wouldn't dominate — but it confirms each draw is cheap.
- **Updates** should climb only when data changes or you interact, never on its
  own. Leave the app open and untouched for a minute: the counter should barely
  move. A steadily incrementing counter means something is redrawing on a timer.
- **Requests** is 1 after the first open of a fresh install (2 if the first
  source was rejected and the mirror answered), and 0 in Manual mode with a
  cached reading until you refresh. It must never climb on its own — after a
  failed request it does not auto-retry at all: **Auto** reads `paused` until a
  manual refresh works. Verify this with the failing URLs from section 3:
  open the app, then navigate away and back several times: **Requests** must
  not increase.

For a real battery figure: fully charge, note the battery %, leave the app open
and idle for 15–30 minutes with the overlay visible, and compare. Because there
are no timers, the drop reflects display-on cost, which is the same for any app
you'd leave open — the app itself adds almost nothing.

## 5. Controlling refresh frequency

**Data refresh → Manual only** is the default. After the one fetch a fresh
install makes when nothing is cached, the app never fetches on its own; it
shows the cached reading and refreshes only when you press the refresh button
(or tap). If you explicitly select "When opened (opt-in, if stale)", raise
**Min minutes between auto refresh** (default 60) to reduce how often an open
triggers a fetch.
