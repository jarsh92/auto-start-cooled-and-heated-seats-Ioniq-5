# Auto Seat 3.4.1 (`autoseat.heat`)

**NEMESIS package — NEMESIS only.** Written with Claude (Anthropic) under Josh Waldmire's direction. No independent human code review.

## New since 3.3.4
- **Temperatures follow your car's unit,** °C or °F. In °C the + and − buttons move 1 °C. Saved settings are unchanged.
- **Copy diagnostic log** now says when it is writing and when it is done.

Tried on one US car (2023 IONIQ 5), including switched to °C.

**Downloads** (in [`downloads/3.4.1`](downloads/3.4.1)): USB installer, NEMESIS package, checksums.

---

# Auto Seat 3.3.4 (`autoseat.heat`)

**NEMESIS package — NEMESIS only.** Not an HMG-API mod. Written with Claude (Anthropic) under Josh Waldmire's direction. No independent human code review.

## New since 3.1.3
- **Temperature steps:** three levels for colder or hotter days, per side.
- **Passenger detection:** the passenger seat comes on only when someone is seated and buckled.
- **Fixes:** an old boot clock date no longer stops starts; your passenger button choice is kept; nothing is sent after the car is turned off; a leftover command lock is cleared; a quick hand change to passenger heat is respected.

Settings are kept when you update. Do not use seat heat under a child seat. What is and is not verified: see README.

**Downloads** (in [`downloads/3.3.4`](downloads/3.3.4)): USB installer, NEMESIS package, checksums.

---

# Auto Seat 3.1.3 (`autoseat.heat`)

**NEMESIS package — NEMESIS only.** Installs and runs through NEMESIS (Package Store or USB). Not an HMG-API mod: it doesn't use, need or install HMG-API.

Written with Claude (Anthropic) under Josh Waldmire's direction; builds on Auto Seat 2.0 (ChatGPT/Codex) and Gregory Taylor's Cold-start Heat. No independent human code review.

**Downloads** (in [`downloads/3.1.3`](downloads/3.1.3))
- `Auto-Seat-3.1.3-USB.zip` — unzip onto a USB stick and approve Execute (see README).
- `autoseat.heat-3.1.3.zip` — the NEMESIS package itself (what the Package Store installs).
- `SHA256SUMS.txt`

## What's new since 2.0

- **3.0 / 3.0.1 — acts on every start.** 2.0 decided once per head-unit boot and missed later starts. The new background service makes one decision for every real ignition on, ignores wakes with nobody driving, and ignores the car's −40° "not ready" temperature (2.0 could heat on a warm day because of it).
- **3.1 / 3.1.1 / 3.1.2 — one-screen app.** Heating and ventilation side by side, Save always visible, no scrolling on the car's screen, rarely used options behind Settings, slider handles drawn on the line.
- **3.1.3 — firmware 260507 + 260903, clean uninstall.** Installs on firmware ending `.260507` or `.260903` (same seat and wheel commands) and refuses anything else. Uninstalling removes its settings and run files; updating keeps them.

## Tested

- PC (re-run Dec 13 on these exact files): start logic 24/24, install/update/uninstall with NEMESIS's own code 39/39, uninstall-test stick 10/10; app layout checks at the car's 1280×407 dp window.
- Car, Nov 29 – Dec 8: 105 real starts decided, 0 failed commands, 224 ignition-off wakes ignored. See test-results/README.md.
- Car (2023 IONIQ 5 Limited AWD, US, `NEEV23.USA.0000.V016.010.260903`): daily use since Nov 29, 2026; Dec 13, 2026 store-style test — update to 3.1.3, uninstall through NEMESIS (nothing left behind, `compat=full`), reinstall with settings restored: **PASS**.

The app is signed with a new key (the 2.0 key was never recovered). NEMESIS removes the old app before installing the new one, so updating from 2.0 works and settings are kept.
