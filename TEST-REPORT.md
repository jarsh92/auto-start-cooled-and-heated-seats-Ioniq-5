# Auto Seat 3.4.1 test report

Written with Claude (AI), Dec 31, 2026. No independent human code review.

## 3.4.1 fix (Dec 31)
On the car, 3.4.0 once showed "Could not load saved settings: ERR timed out". Likely cause: the
settings load searched the whole car log (added in 3.4.0). 3.4.1 reads only the unit the service
saved. The service is unchanged except its version comments. The Copy diagnostic log button now shows writing and done. A later Opus (AI) review of 3.4.1 found no blocker.
PC: app helper 38/38, screen tests 23/23, install 42/42 (NEMESIS 1.18.0). Then run on the car Dec 31: see Not verified.
The table below is from 3.4.0 (Dec 29).

## Change
The app shows every temperature in the car's own unit (°C or °F).
- Unit source: `tempunit` on the car's `setOutsideTempUIAdvanced` log line (1 = °C, 2 = °F).
  0, 3 and other values are ignored. `outTemperature` is never used for the unit.
- The "Temperature unit" setting shows only until the car reports a unit, then it is hidden.
  The service also prefers the car's saved unit for a climate line that has no unit.
- Settings stay stored in °F. Seat commands and start decisions are unchanged.
- °C limits use the same conversion the service applies to a °C reading, so "below 6 °C"
  means the car heats at 5 °C and not at 6 °C. Some saved defaults therefore read one degree
  above simple conversion (38 °F shows as 4 °C).

## Review
An Opus (AI) review found no blocker. Fixed afterwards: the unit is now followed live by the
service (also with automatic off, after a restart, and on a mid-drive change), -40 placeholder
lines and values like 12 or 255 are ignored, the start-up decision no longer does the unit
lookup first, a late refresh no longer overwrites a command message, and the slider label
has a fixed width.

A second Opus review covered the hidden unit row and saved-unit fallback (no blocker). Its
small findings were fixed and PC-tested, not reviewed again.

## Tested on the PC (passed)
| Area | Result |
|---|---|
| Background service (real mksh, car log format) | 93/93 |
| App helper (save, read, commands, unit) | 46/46 |
| Screen tests on Android 4.4 | 22/22, plus 6 screen drawings |
| NEMESIS 1.17.3 / 1.17.4, earlier 3.4.0 build | 40/40 and 42/42 |
| Install/update/downgrade/uninstall, NEMESIS 1.18.0 | 42/42 |

## Not verified
- 3.4.1 ran on one US car (Dec 31): install PASS, °F then °C after switching, loaded after a restart.
  No car sold as metric has been tried.
- How often the car logs the climate line, and whether it always does so right after a unit change (it did once).

## Known, small
- Two steps saved 1 °F apart can show the same °C number until one is moved.
