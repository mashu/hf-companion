# HF Companion — HF Propagation for Garmin Fenix and Instinct

A stylish, at-a-glance view of current HF band propagation conditions on
your wrist. Built for **Fenix 8 Pro / Fenix 8 51mm** (454×454 AMOLED), **Fenix 9
Pro 51mm** (466×466 AMOLED), **Fenix 7X Solar / Fenix 8 Solar 51mm / Fenix 9 Pro
Solar 51mm** (280×280 64-colour MIP), and **Instinct 2 Solar / Instinct 2X
Solar** (176×176 1-bit MIP). Garmin's shared Connect IQ IDs also cover the
47mm Fenix 8 AMOLED siblings, Instinct 2 / Dual Power / Tactical / dēzl, and
the 7X Pro Solar variants.

Data comes from **N0NBH's solar-terrestrial feed** at
[hamqsl.com](https://www.hamqsl.com/solar.html) — the same source used by most
ham-radio propagation dashboards.

HF Companion is an informational companion for radio operators. It is **not
connected to, and cannot control or wake, a radio**.

## What it shows

- **SOLAR FLUX** (large), **SSN** (sunspot number) and **K** (planetary
  K-index), with a status dot next to the flux label: green = fresh data,
  amber = updating or no phone, red = the last refresh failed. On the 1-bit
  Instinct screen a filled dot means fresh data and a ring means anything else.
- **Four HF band groups** (80-40m, 30-20m, 17-15m, 12-10m), each with a **day**
  (☀) and **night** (☾) condition chip, colour-coded:
  GOOD = green, FAIR = amber, POOR = red, CLSD = grey (cyan / amber / violet
  on colour MIP). Instinct shows one letter per chip: G / F / P, or - when
  closed.
- **Geomagnetic state** (QUIET / UNSETTLED / ACTIVE / STORM, colour-coded) and
  the **signal-to-noise** estimate.
- **Feed timestamp**, with your optional operator label in front when it fits.
- A **status line** in place of the timestamp whenever something needs your
  attention (see [On-screen messages](#on-screen-messages)).
- A **Morse code table** on a second screen (Fenix only: swipe or page
  up/down).

## Buttons

| | Touch Fenix | Fenix buttons | Instinct 2 / 2X |
|---|---|---|---|
| Refresh | tap the screen | START / ENTER | **GPS** (the start button) |
| Diagnostics | MENU (hold UP) | MENU (hold UP) | MENU (hold UP) |
| Morse table | swipe | UP / DOWN | — |

## Refreshing

- **First open:** when nothing is cached yet, the app fetches once by itself,
  so a fresh install shows data without having to discover the button.
- **After that** the default is **manual**: the app shows the cached reading
  instantly and fetches only when you press the refresh button (or tap). The
  opt-in "When opened" setting fetches on open when the reading is older than
  the configured interval.
- **Failures never loop.** A failed refresh is remembered (also across app
  launches) and turns off every automatic fetch until a manual refresh works.
  Automatic attempts are also at least two minutes apart.
- A request that never answers is abandoned after 90 seconds, so the next
  refresh can go out.

### Where the data comes from (and why Instinct did not update)

Connect IQ can only accept a text body when the server says it is
`text/plain`. hamqsl.com serves the feed as `text/xml`. Some watch firmware
lets that through; Instinct 2 (reported on an **Instinct 2 Solar Tactical**)
rejects every reply with error **-1002** ("unsupported content type") or
**-400**. Version 1.2.0 then showed the old reading, or nothing at all, and
never said why.

From 1.3.0 the app has two sources (`SOURCES` in `source/Feed.mc`):

1. `https://www.hamqsl.com/solarxml.php`, the original feed;
2. `https://raw.githubusercontent.com/mashu/hf-companion/feed/solar.txt`, a
   regularly refreshed copy of the same XML that GitHub serves as `text/plain`.

If a source's reply is rejected (wrong content type, bad body, an HTTP error,
a reply too large for the watch, or a page that is not the feed), the app
tries the other source straight away
and **remembers the one that worked**, so a watch that needs the copy uses it
first from then on. Link problems (no phone, Bluetooth timeouts) do not
switch sources, because the other source would fail the same way.

The copy is made by `.github/workflows/feed-mirror.yml`: it downloads the
feed, checks it really is the solar XML, and force-pushes a single commit to
the `feed` branch (the branch never grows). One fetch per hour from GitHub is
lighter on hamqsl.com than every watch fetching on its own, and N0NBH's
attribution stays inside the XML.

The workflow is scheduled once an hour, but GitHub starts scheduled runs late
and skips some when it is busy, so in practice the copy is refreshed every few
hours (gaps of 4–8 hours have been seen). hamqsl.com's firewall sometimes
answers a GitHub runner with its own page instead of the feed. The run then
retries twice, keeps the last good copy and logs a warning. It fails (and
GitHub emails you) only when the published copy is more than 24 hours old
(`STALE_HOURS` in the workflow).

**The mirror must be running before 1.3.0 is released:**

1. Merge this branch to `main`. Scheduled workflows only run from the default
   branch.
2. Open **Actions → Feed mirror → Run workflow** once. This creates the
   `feed` branch at once instead of waiting for the next hour.
3. Check that
   <https://raw.githubusercontent.com/mashu/hf-companion/feed/solar.txt>
   shows the XML.

GitHub pauses scheduled workflows in public repositories after 60 days without
repository activity. If the copy stops updating, re-enable the workflow on the
Actions page. A fork must change the mirror URL in `source/Feed.mc`;
`tools/check_project.py` checks that the URL's branch and file name match the
workflow.

## On-screen messages

The footer always says what is happening. Without data, the second line says
what to do ("Press GPS to load" on Instinct, "Press START to …" or "Tap to …"
on Fenix).

| Message | Meaning |
|---|---|
| `No data yet` | Nothing cached; press refresh (it also loads by itself on first open). |
| `Updating...` | A request is out. |
| `Phone not connected` / `Open Garmin Connect` | No phone link: open Garmin Connect on the phone. |
| `Err -1002 wrong type`, `Err -400 wrong type` | The watch rejected the reply's content type; the app switches source by itself. |
| `Err -104 no phone` | Garmin Connect could not reach the phone. |
| `Err -2 timed out`, `Err -300 timed out` | Bluetooth or network timeout. |
| `Err -1004 dropped` | The phone dropped the connection. |
| `HTTP 503` (any 1xx–5xx) | The server answered with an HTTP error. |
| `Bad feed data` | A reply came back but it was not the solar feed (firewall page, empty body). |
| `Send failed` | The watch refused to send the request. |

On a narrow screen the message is shortened to `Err <code>`. The full code,
the request count and the source in use are always in the diagnostics overlay.

## Connectivity

HF Companion reaches the internet the same way nearly every Connect IQ app does:
**over Bluetooth, through the Garmin Connect app on your phone** (or over the
watch's Wi-Fi on models that have it). It does *not* use the Fenix 8 Pro's LTE
or inReach — those are reserved for Garmin's own messaging features and
require a subscription; third-party apps can't send web requests over them.
All you need is:

- your phone nearby with **Garmin Connect running**, and
- the phone has internet.

The only permission it requests is **Communications**, shown when you install
it. It does not request, open, or wake GPS, heart-rate, or any other sensor.

## Settings (in Garmin Connect → HF Companion)

- **Data refresh** — "Manual only (tap or start button)" is the default.
  Apart from the one fetch on first open when nothing is cached, it never
  fetches on its own. "When opened (opt-in, if stale)" fetches when you open
  the app and the reading is older than the interval below.
- **Min minutes between auto refresh** — used only by the opt-in mode;
  default 60, minimum 15.
- **Operator location (optional)** — a short label (up to 32 characters),
  such as a grid square or call sign. It is shown in front of the feed
  timestamp when it fits on the screen (always on the large Fenix screens if
  it is short; usually not on Instinct). Garmin Connect keeps the last value.
  This is a manual label only: HF Companion does not use GPS.

## Diagnostics overlay

Press **MENU** to toggle it. The rows that fit are shown, in this order:

```
Link       yes        phone or Wi-Fi link available
Requests   1          web requests this session
Code       200        last result code (see the table above)
Source     hamqsl     the source that last worked: hamqsl or mirror
Auto       manual     manual / on / paused (a failure stopped auto refresh)
Updates    6          redraws this session (should climb slowly)
Render     3 ms       time the last redraw took
Battery    87%
Memory     41/128K
```

See [PROFILING.md](PROFILING.md) for using it to check battery and CPU cost.

## Testing

The unit tests run locally, in Docker or with a native SDK, because the
simulator needs Garmin's device files, which need your Garmin login. The
checks that need no SDK also run on GitHub on every push and pull request
(`.github/workflows/ciq.yml`).

### Unit tests (Monkey C, in the simulator)

`test/` holds 35 Connect IQ unit tests (`(:test)` code, never part of a
release build):

- **Feed parsing** (`FeedTests.mc`): the exact feed as served live, attribute
  order and case variants, empty and huge values, a firewall HTML page, error
  code texts that fit the screen, both sources use HTTPS.
- **Fetch policy** (`ModelTests.mc`, with a fake network and clock): fetch on
  first open, no fetch in manual mode once cached, opt-in refresh only when
  stale, content-type rejection falls back to the mirror and is remembered,
  both sources failing latches auto refresh across launches, link failures do
  not switch source, a bad reply keeps the cached data, a stalled request is
  abandoned after 90 s, late replies are ignored, corrupt storage is ignored,
  opening the app sends one request, settings are sanitised.
- **Theme** (`ThemeTests.mc`): condition and geomagnetic colours, the exact
  64-colour MIP palette.
- **Rendering and input** (`ViewTests.mc`): every screen, in every state
  (empty, loading, no phone, error, bad feed, ok, extreme values, errors with
  old data, with and without the location label), with and without
  diagnostics, is drawn on the device's real fonts. **Any text that runs past
  its area, past the Instinct sub-window, or off a round screen fails the
  test.** It also checks the footer names the right button on each watch, and
  that buttons, taps and swipes do what the table above says.

Run them on every product in `manifest.xml` (see
[Docker development environment](#docker-development-environment) for the
one-time setup):

```sh
CIQ_UID=$(id -u) CIQ_GID=$(id -g) docker compose run --rm ciq-test
```

or with a native SDK on Linux:

```sh
scripts/ciq-test                    # all products
scripts/ciq-test instinct2 fenix7x  # just these
CIQ_SKIP_SIM=1 scripts/ciq-test     # build only, no simulator
```

It builds a normal and a test `.prg` per device, starts the simulator on its
own Xvfb display (set `CIQ_USE_DISPLAY=1` to watch it on yours), runs the
tests and prints a summary. The exit code is 1 if anything failed. It needs
the SDK and the device files from the SDK Manager, and checks before starting
that the simulator's libraries are present, naming the Docker service to use
if not. Without `.ciq/developer_key.der` it signs with a throwaway key.

### Checks without the SDK

```sh
python3 tools/check_project.py
npm install --no-save --prefix tools/.npm @markw65/prettier-plugin-monkeyc@1.0.70 prettier@3.10.3
NODE_PATH=tools/.npm/node_modules node tools/parse-monkeyc.cjs source/*.mc test/*.mc
```

`check_project.py` checks the manifest (Instinct and Fenix products,
Communications permission), that settings and code only use defined
properties, the 65×65 launcher icon, that the mirror URL matches the mirror
workflow, and that test files cannot leak into release builds.
`parse-monkeyc.cjs` is a Monkey C syntax check that needs no Garmin login.

### GitHub Actions

Two workflows, neither needs secrets:

- **Checks** (`ciq.yml`): the two checks above, on every push and pull
  request.
- **Feed mirror** (`feed-mirror.yml`): the copy of the feed, scheduled
  hourly; a warning (not a failure) when hamqsl.com sends something else (see
  [Where the data comes from](#where-the-data-comes-from-and-why-instinct-did-not-update)).

Nothing logs in to Garmin from GitHub. If you added `GARMIN_USERNAME` /
`GARMIN_PASSWORD` repository secrets, they are no longer used and can be
deleted (**Settings → Secrets and variables → Actions**).

## Battery

Low power draw was a primary design goal. This is an **app you navigate to**, not
a watch face, so it consumes battery only while you're actively viewing it — the
watch returns to your normal face after its inactivity timeout and the app then
draws nothing.

What keeps it light:

- **No timers, no animation.** The screen is static; `onUpdate` runs only when
  the system asks or when new data arrives. The CPU is idle between draws.
- **No background service and no scheduled wakeups.** When the app is closed it
  does no work at all — nothing runs in the background.
- **No sensors.** GPS, heart-rate, and other sensors are never opened.
- **Few network requests.** The feed is cached to device storage. After the
  first load it is fetched only when you ask (or, if you opt in, on open when
  stale). Failed requests never auto-retry.
- **AMOLED-friendly rendering.** True-black background (pixels off) with colour
  used sparingly as signal, so the panel draws little current on the rare redraw.
- **MIP-friendly rendering.** Colour MIP skips anti-aliasing and per-pixel
  gradients; Instinct 1-bit MIP draws a compact mono layout. Both stay static
  between data changes.

Net effect: opening it for a glance uses only a few screen draws; a small HTTPS
GET (about 2 KB) occurs only when there is no data or you request a refresh.
Leaving the app costs nothing.

To verify on your own hardware, the Connect IQ simulator has a **power profiler**
(Simulation → Battery Drain / Profiler in the SDK) — run it against
`fenix8pro47mm`, which also represents Fenix 8 Pro 51mm, to see the estimated
drain for a viewing session.

## Design

The dashboard is drawn entirely in code — no image assets beyond the launcher
icon. The **solar flux** number sits at the top with its status dot, SSN and K
below it, then the four band groups as rows of day/night condition chips, and
the geomagnetic state, signal-to-noise and timestamp in the footer.

- **AMOLED** (Fenix 8 / 9 Pro): a dark vertical gradient background, the band
  groups as a carded list of glossy gradient pills, anti-aliased text.
- **Colour MIP** (Fenix 7X Solar, Fenix 8 Solar 51mm, Fenix 9 Pro Solar 51mm):
  the same layout on a solid black background with flat chips from the
  64-colour palette (cyan / amber / violet), since gradients would dither.
- **Instinct 2 / 2X** (1-bit): a compact black-and-white layout. The header
  values are kept left of the round sub-window (its size is read from the
  watch), status is spelled out in text, and the refresh hint names the GPS
  button.

The layout is chosen from screen width: compact mono at 176 px or narrower,
colour MIP up to 320 px, AMOLED above that.

## Publishing to the Connect IQ Store

HF Companion is a `watch-app`, not a watch face. The manifest packages AMOLED
Fenix 8/9, colour-MIP Fenix Solar, and Instinct 2:

- `fenix8pro47mm` — Fenix 8 Pro **47mm and 51mm** (454×454 AMOLED).
- `fenix847mm` — non-Pro Fenix 8 **47mm and 51mm** (454×454 AMOLED).
- `fenix9pro51mm` — Fenix 9 Pro **51mm** (466×466 AMOLED). This is a separate
  id from Fenix 8 Pro; the 51mm AMOLED Fenix 9 Pro is not a Solar MIP watch.
- `fenix7x` — Fenix 7X / **7X Solar** / tactix 7 / quatix 7X Solar / Enduro 2
  (280×280 64-colour MIP).
- `fenix7xpro` / `fenix7xpronowifi` — Fenix 7X Pro Solar (same 280×280 MIP).
- `fenix8solar51mm` — Fenix 8 Solar 51mm / tactix 8 Solar 51mm (280×280 MIP).
- `fenix9prosolar51mm` — Fenix 9 Pro Solar **51mm** (280×280 64-colour MIP).
- `instinct2` — Instinct 2 / **Solar** / **Solar Tactical** / Dual Power /
  dēzl Edition (176×176 1-bit MIP). Garmin uses one product id for all of
  these SKUs.
- `instinct2x` — Instinct 2X Solar (same 176×176 1-bit MIP screen as `instinct2`).

Garmin uses the 47mm suffix as the shared Connect IQ identifier for Fenix 8
AMOLED 47/51mm; there is no separate `fenix8pro51mm` or `fenix851mm` product ID.
Instinct 2S Solar (`instinct2s`, 163×156) is a different id and is not packaged.

The on-watch launcher artwork is `resources/drawables/launcher_icon.png`
(65×65 PNG, the size the Fenix 8 Pro device definition expects), referenced by
`resources/drawables/drawables.xml` and `manifest.xml`. This is separate from
the Connect IQ Store artwork: prepare an sRGB `500×500` cover icon (with 10px
edge padding) for the web and mobile store listing. Garmin also accepts
optional `128×128` icons for the on-device store: one full-colour OLED asset
and one 64-colour MIP asset.

Before uploading 1.3.0, make sure the feed mirror is running (see
[Where the data comes from](#where-the-data-comes-from-and-why-instinct-did-not-update)).

Export one signed `.iq` package containing all manifest targets with the
installed Docker SDK:

```sh
CIQ_UID=$(id -u) CIQ_GID=$(id -g) docker compose run --rm ciq bash -lc \
  'monkeyc -e -r -f monkey.jungle -o HFCompanion.iq -y .ciq/developer_key.der'
```

The unit tests in `test/` are annotated `(:test)` and are left out of this
package.

The installed Docker SDK inventory must recognise every product listed in
`manifest.xml`. SDK 9.2.0 and later provide the Fenix 8, Fenix 7X, Fenix 8
Solar 51mm, and Instinct 2 IDs. Fenix 9 Pro 51mm (`fenix9pro51mm`,
`fenix9prosolar51mm`) needs the Fenix 9 device pack from SDK Manager (the
watches shipped after SDK 9.2.0). Those two ids are commented in
`manifest.xml` until that pack is installed; uncomment them before exporting a
store `.iq` that includes Fenix 9.

Keep `.ciq/developer_key.der` private and retain it permanently: future store
updates must be signed with the same key. Register a Garmin Developer account,
upload `HFCompanion.iq` at the Connect IQ developer portal, complete the
listing and privacy fields, upload screenshots, then submit for Garmin review.
The upload is validated before the listing fields become available.

## Build & sideload

You need the free **Connect IQ SDK** and the **Monkey C** extension for VS Code.

1. Install the SDK via the [Connect IQ SDK Manager](https://developer.garmin.com/connect-iq/sdk/)
   and download the device files for Fenix 8, Fenix 8 Pro, Fenix 7X and
   Instinct 2 (API level 5.2.0 devices require SDK ≥ 8.3.0; tested with 9.3.1).
2. Open this folder in VS Code.
3. **Verify the product ids**:
   `Ctrl/Cmd-Shift-P` → **"Monkey C: Edit Products"** → select Fenix 8 Pro
   47mm, Fenix 8 47mm, Fenix 9 Pro 51mm, Fenix 7X, Fenix 7X Pro, Fenix 8 Solar
   51mm, Fenix 9 Pro Solar 51mm, Instinct 2, and Instinct 2X. Garmin uses the
   47mm IDs for Fenix 8 51mm AMOLED; Instinct 2 Solar shares `instinct2`.
4. Build a sideload package:
   `Ctrl/Cmd-Shift-P` → **"Monkey C: Build for Device"** → pick Fenix 8 Pro
   47mm (for a Pro 51mm AMOLED), `fenix7x` (for 7X Solar), `instinct2` (for
   any Instinct 2 Solar), or `fenix9prosolar51mm` (for 51mm Fenix 9 Pro
   Solar). Or from the CLI:
   ```
   monkeyc -f monkey.jungle -d instinct2 -o HFCompanion.prg -y <your_developer_key.der>
   ```
5. Copy the resulting `HFCompanion.prg` to `GARMIN/APPS/` on the watch over USB, then
   eject. It appears in the activity/app list.

To test without a watch: **"Monkey C: Run"** launches the simulator; use
**Simulation → Web Requests** if you need to inspect the HTTP call. To run the
unit tests from VS Code: **"Monkey C: Run Tests"**, or `scripts/ciq-test`.

### Docker development environment

`Dockerfile` builds two images; `compose.yaml` has a service for each. Both
share the SDK and device files through the `ciq-sdk` volume:

- **`ciq`** (Ubuntu 22.04): the SDK Manager and builds. Garmin's SDK Manager
  is linked to the obsolete WebKitGTK 4.0 libraries, and 22.04 is the last
  Ubuntu LTS that provides them, so the host does not need legacy packages.
- **`ciq-test`** (Ubuntu 24.04): `scripts/ciq-test`, headless under Xvfb.
  The SDK 9.3.1 simulator needs glibc 2.38 and WebKitGTK 4.1, which 22.04
  does not have.

Which one runs the simulator depends on the SDK installed: **9.3.1 and newer
→ `ciq-test`**; 9.3.0 and older still use WebKitGTK 4.0 → run
`scripts/ciq-test` in the `ciq` service instead. `scripts/ciq-test` tells you
if you picked the wrong one.

Run the following commands from the project directory:
```sh
cd /home/mateusz/HFCompanion
```
If running them elsewhere, replace `docker compose` with
`docker compose -f /home/mateusz/HFCompanion/compose.yaml`.

After changing the Docker files, rebuild both images with:
```sh
CIQ_UID=$(id -u) CIQ_GID=$(id -g) docker compose build
```
If this is the first run after a failed permission setup, reset the named
volumes before rebuilding. This discards any SDK downloads already stored in
the container:
```sh
docker compose down --volumes
CIQ_UID=$(id -u) CIQ_GID=$(id -g) docker compose build
```

1. Build the image and start the SDK Manager (this requires an X11 session):
   ```sh
   xhost +local:docker
   CIQ_UID=$(id -u) CIQ_GID=$(id -g) docker compose run --rm ciq \
     /opt/connectiq-sdk-manager/bin/sdkmanager
   ```
   Install an SDK (8.3.0 or newer) and the device files for every product in
   `manifest.xml` (Fenix 8 / 8 Pro, Fenix 7X / 7X Pro, Fenix 8 Solar, Instinct
   2 / 2X). The downloads are kept in Docker's `ciq-sdk` volume.
2. Generate a local signing key once:
   ```sh
   CIQ_UID=$(id -u) CIQ_GID=$(id -g) docker compose run --rm ciq scripts/ciq-keygen
   ```
   This writes private material under `.ciq/`, which is ignored by Git.
3. Build and unit-test every product (headless, no X11 needed). With SDK
   9.3.1 or newer:
   ```sh
   CIQ_UID=$(id -u) CIQ_GID=$(id -g) docker compose run --rm ciq-test
   ```
   Only some devices: append `scripts/ciq-test instinct2 fenix7x`. With SDK
   9.3.0 or older:
   ```sh
   CIQ_UID=$(id -u) CIQ_GID=$(id -g) docker compose run --rm ciq scripts/ciq-test
   ```
   The results end with a summary per device; logs are in `build/<device>/`.
4. Build one sideload `.prg`:
   ```sh
   CIQ_UID=$(id -u) CIQ_GID=$(id -g) docker compose run --rm ciq scripts/ciq-build
   ```

The build helper's default is `fenix8pro47mm`; set `CIQ_DEVICE=instinct2` (or
another id above) for other targets.

#### Target mapping

No extra SDK Manager package is needed for Fenix 8 51mm AMOLED. Garmin maps
each of those 51mm watches to the same product definition as its 47mm
sibling. Colour MIP and Fenix 9 51mm each have their own ids:

- Fenix 8 Pro 51mm → `fenix8pro47mm` (454×454 AMOLED)
- Fenix 8 51mm → `fenix847mm` (454×454 AMOLED)
- Fenix 9 Pro 51mm → `fenix9pro51mm` (466×466 AMOLED; needs Fenix 9 device pack)
- Fenix 7X Solar → `fenix7x` (280×280 64-colour MIP)
- Fenix 7X Pro Solar → `fenix7xpro` (280×280 64-colour MIP)
- Fenix 8 Solar 51mm → `fenix8solar51mm` (280×280 64-colour MIP)
- Fenix 9 Pro Solar 51mm → `fenix9prosolar51mm` (280×280 64-colour MIP; needs
  Fenix 9 device pack)
- Instinct 2 Solar / Solar Tactical → `instinct2` (176×176 1-bit MIP)
- Instinct 2X Solar → `instinct2x` (176×176 1-bit MIP, same layout as Instinct 2)

## If it doesn't work on the watch

1. **Open the diagnostics overlay** (MENU) and press refresh. `Code` shows the
   result, `Source` the source in use, and `Link` whether the watch sees a
   phone. The [message table](#on-screen-messages) explains the codes.
2. **`Link no`** — open Garmin Connect on the phone and check Bluetooth.
3. **`Err -1002` / `-400` on both sources** — check the mirror is updating
   (the raw URL above, or the **Feed mirror** runs on the Actions page) and
   that the phone has internet.
4. **Product ids.** If a build error says a product id is invalid, use
   **"Monkey C: Edit Products"** to select IDs recognised by that SDK. Fenix 9
   51mm ids need the Fenix 9 device pack.

## Files

```
manifest.xml                     app metadata, permissions, target devices
monkey.jungle                    build config (source/ and test/)
resources/strings/strings.xml    app name
resources/drawables/             launcher icon + drawable list
resources/settings/              refresh policy and manual location settings
source/HFCompanionApp.mc         entry point
source/HFCompanionView.mc        the dashboard, footer messages, diagnostics
source/HFCompanionDelegate.mc    button / tap / swipe / menu handling
source/SolarModel.mc             fetch, source fallback, cache, refresh policy
source/Feed.mc                   feed sources, XML parser, error-code texts
source/Gfx.mc                    gradient + pill primitives (no bitmaps)
source/Theme.mc                  palette and condition→colour mapping
test/                            unit tests ((:test), not in release builds)
scripts/ciq-test                 build + unit-test every product
scripts/ciq-products             product ids from manifest.xml
scripts/ciq-build, ciq-keygen    single build, signing key
tools/check_project.py           consistency checks (no SDK needed)
tools/parse-monkeyc.cjs          Monkey C syntax check (no SDK needed)
.github/workflows/ciq.yml        CI: checks that need no SDK
.github/workflows/feed-mirror.yml  hourly text/plain copy of the feed
PROFILING.md                     how to measure CPU / memory / battery
```

## License

This project's source code is MIT-licensed; the Garmin Connect IQ SDK remains proprietary.

## Credits & etiquette

Solar-terrestrial data © Paul L Herrman (N0NBH), hamqsl.com. Please keep the
refresh interval at an hour or more — it's what the feed asks of clients. The
mirror fetches it at most once an hour for every watch that needs it. Propagation
predictions are a guide only; the sure way to know a band is open is to get on
the air. 73!
