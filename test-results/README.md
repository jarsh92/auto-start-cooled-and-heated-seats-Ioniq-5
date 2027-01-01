# Auto Seat test results

Latest: **3.4.1**, summarised in [../TEST-REPORT.md](../TEST-REPORT.md). The scripts in `pc-tests/` are the 3.4.1 ones. Everything below is the 3.1.3 record.

## 3.1.3

Car: Josh's 2023 IONIQ 5 Limited AWD (US), firmware `NEEV23.USA.0000.V016.010.260903`, NEMESIS 1.16.7. Written with Claude.

## 1. Real starts on the car (Nov 29 – Dec 8, 2026)

From Auto Seat's own service log on the head unit (NEMESIS keeps it across reboots; copied off the car on Dec 8). This is everyday driving with the 3.x service, settings: heat below 59–62 °F (wheel + driver High), ventilate above 67 °F (driver High).

| What happened | Count |
| --- | --- |
| **Real starts the service decided on** | **105** |
| · heated (wheel on + driver seat High) | 97 |
| · ventilated (68 °F) | 1 |
| · temperature between the two settings, nothing to do | 6 |
| · a seat button had already been pressed in Auto Seat, left alone | 1 |
| **Head-unit wakes with the ignition off, correctly ignored** (battery checks, Bluelink, the car waking itself) | **224** |
| Seat or wheel commands that failed | **0** |
| Starts where no outside temperature arrived | **0** |
| Outside temperatures seen | 35 °F to 68 °F |

41 of the 105 starts came with a fresh head-unit boot (the clock still reading 2015); the rest happened while the head unit stayed on between drives — the case Auto Seat 2.0 used to miss. Josh confirmed by hand that seats and wheel came on during this period, including several restarts in a row on Nov 29.

The raw log isn't published because it shows when the car is driven each day; these counts are taken directly from it.

Since then: Dec 13, 18:49 — 47 °F → wheel on, driver High (in the log below).

## 2. Install / uninstall / reinstall on the car — PASS (Dec 13, 2026)

[`car-uninstall-test-2026-12-13.log`](car-uninstall-test-2026-12-13.log) — the NEMESIS Package Store's requirement ("install it, use it, uninstall it, check the head unit is back to how it was"):

- Updated in place to 3.1.3, settings kept, service running.
- Uninstalled through NEMESIS → My Packages. All 7 things Auto Seat installs were gone: package folder, app helper folder, settings, run files, Android app, NEMESIS service, background process. `compat-check` for the store listing: **`compat=full`**.
- Reinstalled 3.1.3 and restored the settings.

## 3. PC tests — 73 of 73 pass (re-run Dec 13, 2026 on the exact 3.1.3 files)

Run on Linux under mksh (the head unit's shell) with only the tools the head unit has, using NEMESIS's own install code built from its source, and stand-ins for Android's `service`, `logcat`, `pm` and `getprop`. Scripts in [`pc-tests/`](pc-tests) (they expect the folder layout described in `pc-tests/README.md`).

| Suite | Result | Log |
| --- | --- | --- |
| Start logic: real ignition/temperature sequences from the car (every start, restarts on one boot, ignored wakes, the −40° "not ready" reading, manual button wins, heat/vent/between) | **24 / 24** | [`pc-start-logic-tests.txt`](pc-start-logic-tests.txt) |
| Install: fresh, update from 2.0 / 3.0.1 / 3.1.2 keeping settings, new signing key, 260507 firmware, refusals (other firmware, missing wheel service, old Cold-start Heat, missing ZIP), uninstall, reinstall | **39 / 39** | [`pc-install-tests.txt`](pc-install-tests.txt) |
| Uninstall-test stick (the one used on the car Dec 13), including proof it catches leftovers | **10 / 10** | [`pc-uninstall-stick-tests.txt`](pc-uninstall-stick-tests.txt) |

PC tests and one owner's car are not independent human review, and don't prove another car works.
