# 3.3.4 test report (2026-12-25, written with Claude)

PC results below. Car check the same night: install PASS, start heat and passenger detection worked; the passenger-Off-then-driver-button fix was not exercised on the car.

- Service 73/73, app helper 33/33, install 36/36 (NEMESIS 1.17.3), 38/38 (1.17.4), 38/38 (1.18.0). Screen tests not rerun (screens unchanged).
- The tests for the four fixes (28-31) each failed on 3.3.3 and pass on 3.3.4.
- Independent review by a Claude Opus agent: no release blocker. Its vent readback and newer-start findings are fixed. No human code review.
- Still open (minor): a busy command lock skips that start; a service restart mid-drive does not resume passenger watching; a hand change in the instant before the automatic command can be overwritten; a command lock left by a killed app helper stays until service restart or reboot.

---

# 3.3.3 (2026-12-22, written with Claude)

Fix: old boot clock date (10-31 / 11-01 2000, 01-01 2015). The service goes by log order, not log dates.

Verified on the PC: service tests 68/68 (new test 27 fails on 3.3.2, passes on 3.3.3); action tests 25/25; install tests 36/36 (NEMESIS 1.17.3) and 38/38 (1.17.4). Test 23 had invalid time stamps that hid its last samples; corrected.

Also adds the Package Manager icon (favicon=icon.png).

Not verified: on the car. Known limit: a hand change to the passenger seat within about 5 s of automatic heat may not be noticed.

# Auto Seat 3.3.2 — PC test report (2026-12-22)

Fixes after an Opus review of 3.3.1: old ignition lines are skipped by position after a service start (both failures reproduced on the PC before the fix); the check stick copies the decision log during the recording; test steps include a car off/on.

* Service 64/64, app helper and install results in the project status note. App screen code unchanged apart from the version number; screen tests not rerun.
* NOT verified on the car.

Still open from the review: passenger Off can be undone by a driver button within about 4 s; seat commands can still be sent if the car is turned off while waiting for a temperature; a stale command lock after a service kill; a 2000-dated boot clock breaks starts January to October.

Earlier reports:

# Auto Seat 3.3.1 — PC test report (2026-12-22)

Fix for 3.3.0: on the car the passenger seat never turned on, because the car's `rm` stops at the first missing file and the old "car off" marker survived each start. The PC stand-in `rm` now behaves the same way; the new test failed before the fix and passes after it.

* Service 62/62, app helper 25/25, install 35/35 (NEMESIS 1.17.3) and 37/37 (1.17.4).
* App screen code is unchanged apart from the version number; screen tests were not rerun.
* NOT yet verified on the car.

Earlier report (3.3.0):

# Auto Seat 3.3.0 — PC test report (2026-12-21)

Written with Claude.

## What changed from 3.2.0
* Passenger detection: with "Passenger seat on automatic: Buckled" (the default) the passenger
  seat is commanded only while the car reports someone seated (OccupancyPa 1) and buckled
  (SeatBeltPs 0). Watched for the whole drive; off after about 30 s empty; a change made by
  hand or with a passenger button in the app ends it for that drive. "Always" = 3.2.0.
* Only the tapped button shows "Sending…"; the others are no longer greyed out.
* Recording stick ends when the car is turned off (30-minute safety limit).

## Results (PC only)
| Test | Result |
| --- | --- |
| Background service (run-tests.sh, includes passenger cases) | 60 of 60 |
| App helper (run-action-tests.sh) | 25 of 25 |
| App screen, Android 4.4 (tests/ui) | 14 of 14 |
| Install / update, NEMESIS 1.17.4 | 37 of 37 |
| Install / update, NEMESIS 1.17.3 | 35 of 35 |
| Recording stops at ignition off (stand-in) | pass |

## NOT verified
* Passenger detection on the car. The signals were recorded on the car with 3.2.0; 3.3.0's
  handling of them has only run on the PC.
* How soon after a start the signals are right. A bag on the seat. Vent-level readback.
* The "Sending…" label has no automated test.
* Passenger watching does not resume if the background service restarts mid-drive.

## Car test (one parked test, cold enough for a passenger level to apply)
1. Insert the stick: install. Set the Cool passenger box as wanted, or raise Cool above the
   outside temperature with Cool passenger on Low, and Save.
2. Turn the car off and on. Passenger seat empty: it must stay off.
3. Sit in the passenger seat unbuckled (off), buckle (on within about 5 s), get out (off after
   about 30 s). Then set the temperatures back.
