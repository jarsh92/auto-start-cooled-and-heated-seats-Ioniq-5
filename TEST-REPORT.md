# Auto Seat 3.1 - PC test report (2026-11-30)

Written with Claude.

## Build

* Compiled from the repo source with Android build-tools 30.0.3 (`dx`, min SDK 19).
  Before changing anything, the unchanged source was compiled and compared with the
  installed 2.0 app: same classes and methods, DEX 035.
* 3.1 app: versionName 3.1, versionCode 14, DEX 035, signed v1 + v2 with a new
  2048-bit RSA / SHA256withRSA key (same algorithm and size as the original).
* Below the screen code, MainActivity is identical to 2.0 except: a successful Save
  now marks the screen "All changes saved", and `gap()` takes a size. SeatCommands is unchanged.

## Layout on Android 4.4 (Robolectric, `tests/ui`): 4 of 4 pass

Every visible control inside the window, at least 44 dp tall, and no scrolling needed:

| Window (dp) | Main: content / room | Settings: content / room |
| --- | --- | --- |
| 1920×720 (standard density) | 327 / 568 | 256 / 568 |
| 1920×640 (with a status bar) | 327 / 488 | 256 / 488 |
| 1280×620 | 327 / 468 | 256 / 468 |
| 1280×480 (if the unit is high density) | 327 / 328 | 256 / 328 |

Behaviour in the same tests: picking a level sends nothing and shows "Unsaved changes";
Apply sends one seat (`driver_heat`, `passenger_heat`, `driver`, `passenger`); Test heating
/ ventilation, All Off and Save send exactly the 2.0 helper commands; Settings opens and
Done returns to the main screen.

## Install with NEMESIS's own code: 27 of 27 pass (`pc-tests/run-install-tests.sh`)

* Fresh install; run twice; update from 2.0; refusals; uninstall.
* **3.0.1 → 3.1 with the app signed by a different key** (the fake Android installer
  refuses a different signer like the head unit): PASS, NEMESIS removes the old app first,
  the 3.1 app is installed, Josh's settings kept (62°F / driver high / vent above 67°F),
  one log reader, and the service still skips -40.

## Not verified (needs the car)

* How the screen looks and feels on the real head unit (density, fonts, touch).
* Android 4.4 accepting the new signature (v1, SHA256withRSA, same as the original).
* The screenshots were drawn with newer Android, because 4.4 cannot draw off-screen here;
  the layout code and sizes are the same.

## 3.1.1 (Nov 30, 2026): layout fixed for the car screen
Written with Claude. Found on the car from Josh's photo of 3.1: the Test buttons and the
slider's round handle were cut off. The car's window is about 1280 x 407 dp once its own
top bar is taken out; 3.1 was only tested down to 1280 x 480.
- Slider now shares the title row ("Heating ---o--- Below 62 °F") and is 48 dp tall
  with no top/bottom padding, so the whole handle shows.
- Test buttons moved beside Wheel On/Off and Automatic On/Off (no row of their own).
- Slightly tighter row spacing; Settings rows 52 dp.
- PC tests: new checks at 1280 x 407 (measured car size) and 1280 x 390 (margin): main page
  234 dp of 255 available, settings 234 of 255; slider handle 32 dp fits in 48 dp.
  Install tests 27/27. Same signing key as 3.1, so this is a normal in-place update.
- Not verified until it is on the car: the real look of the new top row.

## 3.1.2 (Dec 1, 2026): slider handles on the line
Written with Claude. Josh's 3.1.1 car photo: each slider handle sat above its line.
Cause: Android 4.4 draws the handle at the top of the slider's inner space; the car's
built-in slider look drew the line lower.
- The slider now draws its own line (always through the middle) and its own round
  handle (28 dp, light with a red or blue ring); the inner space is exactly one handle tall.
- New PC check on Android 4.4: handle middle equals line middle. It failed on the 3.1.1
  approach (14 vs 24) and passes now (24 vs 24). All layout checks still pass at the
  car's size; install tests 27/27. Same signing key.
- Not verified until it is on the car.

## 3.1.3 (Dec 4, 2026): firmware 260507 + 260903, clean uninstall
Written with Claude. Prepares Auto Seat for the NEMESIS Package Store, whose guide asks
that a package be installed, used and uninstalled with the head unit "back to how it was".
- Firmware: the installer and the package's own check now accept firmware whose name
  (ro.build.product, what NEMESIS uses for store compatibility) ends in .260507 or .260903,
  the two firmware families where the seat and wheel commands are confirmed the same.
  260507 has more than one variant, so one exact build is no longer required. Josh's
  verified build is also accepted by name. Any other firmware is refused, nothing changes.
  The seat and wheel services must also exist, or the install is refused.
- Store listing: os="*.260507,*.260903", models=any (so the store shows full
  compatibility on those firmware and the package's own check guards the rest).
- Uninstall: new postuninstall hook removes the settings folder and run files. NEMESIS
  runs that hook on updates too; on an update it runs from inside the package folder,
  on an uninstall from a temporary copy, so the hook tells them apart and keeps your
  settings on updates. Uses only plain rm/rmdir.
- App and background service unchanged from 3.1.2 / 3.0.1.
- PC install tests 39/39 (new: 3.1.2 -> 3.1.3 keeps settings, 3.1.3 -> 3.1.3 keeps
  settings, 260507 installs, other firmware refused, missing wheel service refused,
  uninstall removes settings and run files, reinstall works). Uninstall-test stick 10/10,
  including proof that it catches 3.1.2's leftover settings.
- Not verified until it is on the car: the real firmware and model names, and the
  uninstall through NEMESIS Manager.
