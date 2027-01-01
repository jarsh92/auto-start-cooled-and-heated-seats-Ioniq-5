# Auto Seat 3.4.1 for Hyundai Gen5W head units (NEMESIS)

> ✅ **NEMESIS package — NEMESIS only.** Auto Seat installs and runs through [NEMESIS](https://github.com/xwtk/hmg_nemesis) (NEMESIS Package Store or a NEMESIS USB stick) and needs nothing else. **It is not an HMG-API mod:** it does not use, need or install HMG-API, and it is not distributed through HMG-API. If you're looking at an "Auto Seat"-style listing marked *HMG-API*, that's a different project.

Auto Seat turns on your heated seats and steering wheel, or your ventilated seats, **every time you start the car**, based on the outside temperature. Package ID **`autoseat.heat`**.

> **Who wrote this.** Auto Seat 3.x was written with **Claude (Anthropic)** under Josh Waldmire's direction. Auto Seat 2.0 was written with OpenAI ChatGPT/Codex. Both build on Gregory Taylor's original **[HKMC Cold-start Heat](https://github.com/eclipseempire/hkmc-coldstart-heat)**. Josh sets the requirements and tests everything on his own car; he does not claim to be the programmer. **No independent human code review has been done.** See [CREDITS.md](CREDITS.md).

![Auto Seat temperature steps (app drawn on a PC at the car's screen size)](screenshots/screen-steps.png)

## What it does

- **Heating:** below the temperature you choose, it turns on the driver and/or passenger seat heat (Off / Low / Med / High each) and, if you want, the steering wheel heat.
- **Ventilation:** above a second temperature you choose, it turns on driver and/or passenger seat ventilation (Off / Low / Med / High each).
- **Temperature steps (new).** Each side can stay on **One level** or switch to **Steps**: three temperatures (Cool / Cold / Freezing, or Warm / Hot / Very hot), each with its own levels. Nothing changes after updating until you switch and Save.
- **Passenger detection (new).** By default the passenger seat comes on only when someone is seated **and** buckled. Choose *Always* in Settings for the old behaviour. **Do not use seat heat under a child seat.**
- **Your car's unit (new).** Temperatures show in °C or °F, following the car's own setting. The old unit setting shows only until the car has reported its unit.
- **Every real start.** One decision each time the car's ignition turns on, including restarts where the head unit never rebooted.
- **Ignores wakes with nobody driving.** Battery-check wakes, Bluelink wakes, opening a door or waking the screen never trigger it.
- **Ignores "not ready" temperatures.** The car briefly reports −40° (and −1) right after starting; Auto Seat waits for the real reading.
- **Your button wins.** If you press a seat button in Auto Seat after a start, it leaves that drive alone.
- **An old clock date is no problem.** The head unit sometimes boots with a date from years ago; Auto Seat goes by the order of the car's log, not its dates.
- **One screen, no scrolling**, built for the car's display. Rarely used options (automatic on/off, diagnostic log) are behind **Settings**.
- Settings are kept when you update and **removed when you uninstall**, so the head unit is left exactly as it was.

<img src="screenshots/screen-settings.png" alt="Auto Seat settings page (drawn on a PC)" width="720">

## Does it work? The test record

- **3.4.1 on the car, Dec 31, 2026:** install PASS with settings kept; screen showed °F, then °C after the car was switched to °C; settings loaded after a restart. Tried on one US car only.
- **3.4.1 on the PC:** app button helper 38/38, screen tests 23/23, install and update 42/42 (NEMESIS 1.18.0).
- **3.3.4 on the car, Dec 25, 2026:** install PASS; driver seat and wheel heated at start; passenger seat stayed off until someone was seated and buckled; turning it off on the car's own screen was respected.
- **3.3.3 on the car, Dec 23 – 24:** starts below the heat step heated as set, including boots dated 01-01; an empty buckled belt did not turn the passenger seat on.
- **PC tests on 3.3.4:** background service 73/73, app button helper 33/33, install and update 36/36 (NEMESIS 1.17.3), 38/38 (1.17.4), 38/38 (1.18.0). Screen tests were not rerun after 3.3.0.
- **Not proven on the car:** the fix that keeps your passenger choice when you then press a driver button (PC only); ventilation with passenger detection; uninstall of 3.3.4 (its uninstall scripts are unchanged from 3.1.3, which passed on the car; PC tests cover 3.3.4).
- **Earlier:** 3.x had 105 real starts with 0 failed commands (Nov 29 – Dec 8).

Details: [TEST-REPORT.md](TEST-REPORT.md) and [test-results](test-results/README.md).

## Known minor limits

- If a seat command is already running at the moment of a start, that start is skipped.
- If the background service restarts mid-drive, it stops watching the passenger seat until the next start.
- A hand change made in the instant before an automatic command can be overwritten.
- If the app's button helper is killed mid-command, seat commands wait until the service or head unit restarts.

## Will it work on my car?

Auto Seat installs only on head-unit firmware where its seat and wheel commands have been confirmed: firmware names ending in **`.260507`** or **`.260903`**. On anything else the installer stops and changes nothing.

| Car | Status |
| --- | --- |
| Josh's 2023 IONIQ 5 Limited AWD (US), firmware `NEEV23.USA.0000.V016.010.260903`, NEMESIS 1.18.0 | Used daily since Nov 29, 2026. 3.4.1 installed and checked Dec 31. |
| Other Gen5W cars on 260507 or 260903 | Should work (same commands) but **not tested**. Reports welcome. |
| Other firmware, ccNC, non-Gen5W | Not supported; the installer refuses. |

Ventilation only works if your seats have it. Auto Seat can't yet detect whether your trim has ventilated seats — leave ventilation set to Off if yours don't.

**Remote start:** the head unit can't heat the seats during a Bluelink remote start (the seat module has no power until ignition is on), and can't turn on the wheel during a key-fob remote start. Tested on the car Dec 8, 2026. On a key-fob remote start Auto Seat does heat the seats.

## Install

**From the NEMESIS Package Store:** find **Auto Seat** and tap Install.

**From USB** — download **[`Auto-Seat-3.4.1-USB.zip`](downloads/3.4.1/Auto-Seat-3.4.1-USB.zip)** ([checksums](downloads/3.4.1/SHA256SUMS.txt)):

1. Unzip it onto the top level of a USB stick. Leave the inner `autoseat.heat-3.4.1.zip` zipped.
2. Car parked, head unit fully started: insert the stick and approve **Execute**. Wait about 30 seconds.
3. `Auto-Seat-3.4.1-Install.log` on the stick ends with `RESULT: PASS`, or `RESULT: FAIL` and the reason.

Updating from Auto Seat 2.0 / 3.x keeps your settings. If you have the old **Cold-start Heat** (`coldstart.heat`) package, uninstall it first; the two would fight over the seats. Don't run another automatic seat mod alongside Auto Seat for the same reason.

**Uninstall:** NEMESIS → My Packages → Auto Seat → Uninstall. This removes the app, the background service and its settings.

## How it works (short version)

A NEMESIS background service (`autoseat.heat/apply`) follows the head unit's own `ivi_welcome_ign_on` event. On each ignition on, it waits for an outside temperature logged *after* that start, then sends the same seat and wheel commands the stock head unit uses:

| | Command | Values |
| --- | --- | --- |
| Driver seat | `service call com.hkmc.micom.usm 213 i32 <v>` | 2 off · 6/7/8 heat low/med/high · 3/4/5 vent low/med/high |
| Passenger seat | `service call com.hkmc.micom.usm 214 i32 <v>` | same |
| Steering wheel | `service call com.hkmc.vr 16 i32 <v>` | 1 on · 0 off |

Settings live in `/data/nemesis/state/coldstart.heat`; each decision is written to `decisions.log` there. The Android app keeps its original ID `com.nemesis.coldstart` from Cold-start Heat.

Source layout: `app/` (Android app, Java), `package/` (NEMESIS package: `NEMESIS.data`, service, install/uninstall hooks), `usb/` (USB installer), `tests/ui/` (layout tests). Test results and logs are in [test-results](test-results/README.md); the earlier PC test notes for 3.1–3.1.3 are in [TEST-REPORT.md](TEST-REPORT.md). The 2.0-era documents, tests and downloads are kept in [history/2.0](history/2.0).

## Help, forks and other cars

MIT licensed — inspect it, fork it, adapt it (with AI tools too), and keep the license and credits. Issues are welcome, especially reports from other cars: include model, year, trim, market, the full firmware name, NEMESIS version and what happened. Please don't post keys or private vehicle data. AI-written fixes can be wrong; test carefully, parked first.

## Planned (not in 3.4.1)

- Refusing to install alongside other automatic seat mods.
- A faster start.

These are plans, not promises.

---
This update was prepared and posted with Claude.
