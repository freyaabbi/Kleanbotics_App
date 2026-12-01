# Kleanbotics

**Cleaner panels. Brighter tomorrow.**

A Flutter app to monitor and control a rooftop **solar-panel cleaning robot**
over Bluetooth. Scan for the robot, pair, describe the solar farm, then drive it
in real time — speed, direction, safety sensors and live performance stats, all
in one place.

The robot is an **STM32** bridged to the phone by an **HC-05** Bluetooth module.

---

## Contents

- [Features](#features)
- [App flow](#app-flow)
- [Hardware & connectivity](#hardware--connectivity)
- [Firmware protocol](#firmware-protocol-the-contract) ← **start here if you write the robot firmware**
- [Getting started](#getting-started)
- [Permissions](#permissions)
- [Project structure](#project-structure)
- [Roadmap](#roadmap)

---

## Features

- **Live Bluetooth scan** — discovers every nearby device with real name,
  MAC address, signal strength (RSSI) and paired status.
- **Connect & pair** — opens a serial link to the robot (auto-pairs with the
  HC-05 PIN if needed).
- **Solar-farm setup** — capture location, capacity and panels-per-row; a
  live layout preview and running panel total.
- **Real-time control** — pause/resume, speed slider + Eco/Normal/Max modes,
  a direction D-pad and an emergency stop. Every action is sent to the robot as
  it happens.
- **Live telemetry** — battery %, cleaning status, row progress, rain sensor,
  panel-edge (cliff) distance and four-direction obstacle ranges, all streamed
  from the robot.
- **On-device history** — scans, farm setups and performance sessions are
  persisted locally with SQLite.

## App flow

```
Splash → Login (username/password) → Connect robot (scan) → Solar farm setup → Robot control → Performance
```

The connected device's MAC is carried from the scan screen through to the
control screen so the whole journey drives one open serial link.

Login uses a local username/password (accounts are created on first use). The
session and the last screen are persisted with `shared_preferences`, so an app
restart or web reload keeps the user logged in and reopens where they were,
until they explicitly log out.

## Hardware & connectivity

The HC-05 is a **Bluetooth Classic (SPP / RFCOMM)** module — *not* Bluetooth
Low Energy. That has two important consequences:

- **Android only.** iOS cannot communicate with an HC-05 (Apple only allows
  Bluetooth Classic with MFi-certified accessories). Supporting iPhone later
  would require a BLE module instead (HM-10, ESP32, or an STM32WB with a
  built-in radio).
- The link is a **plain two-way byte stream.** Whatever the STM32 prints over
  its UART arrives in the app unchanged, and whatever the app sends goes
  straight to the STM32's RX. There are no GATT services or characteristics to
  configure — the "API" is simply the text your firmware reads and writes.

All Bluetooth logic lives in a single service: `lib/data/robot_connection.dart`
(`RobotConnection.instance`), which exposes two `ValueNotifier`s the UI listens
to — `linkState` and `telemetry`.

The app uses the maintained [`flutter_bluetooth_serial_plus`](https://pub.dev/packages/flutter_bluetooth_serial_plus)
package (the original `flutter_bluetooth_serial` is unmaintained and does not
build on modern Android Gradle Plugin versions).

---




## Firmware protocol (the contract)

The app and the robot agree on a simple line-based ASCII protocol. **Implement
this in the STM32's UART code and the app works end to end.**

### Commands — app → robot

Each command is a single line terminated by `\n`:

| Command | Meaning |
| --- | --- |
| `PAUSE` / `RESUME` | Pause or resume cleaning |
| `SPEED [m/s]` | Set speed, e.g. `SPEED 0.72` |
| `MODE ECO` / `NORMAL` / `MAX` | Set speed preset |
| `DIR FORWARD` / `BACKWARD` / `LEFT` / `RIGHT` / `STOP` | Drive direction |
| `OBSTACLE ON` / `OFF` | Enable/disable obstacle detection |

### Telemetry — robot → app

Print **one reading per line**, terminated by `\n`. Two formats are accepted:

**`KEY:VALUE` tokens** separated by `;`, `,` or spaces:

```
STATUS:cleaning;ROW:3/6;BAT:82;SPD:0.72;RAIN:0;EDGE:1.4;FRONT:1.5;LEFT:1.2;RIGHT:0.9;REAR:2.0;OBST:1
```

**…or a JSON object:**

```json
{"status":"cleaning","row":3,"rows":6,"bat":82,"spd":0.72,"rain":0,"edge":1.4}
```

Recognised keys (case-insensitive; **unknown keys are ignored**, so you can add
fields freely):

| Key | Type | Shown as |
|---|---|---|
| `STATUS` | `cleaning` / `paused` (or `1`/`0`) | Status line |
| `ROW` | `3/6` **or** a number | Row progress |
| `ROWS` / `TOTAL` | number | Total rows |
| `BAT` / `BATTERY` | 0–100 | Battery % |
| `HEALTH` | 0–100 | Battery health |
| `SPD` / `SPEED` | m/s | Speed readout |
| `DIR` | FORWARD/… | Direction |
| `RAIN` | `1`/`0`, `wet`/`dry` | Rain sensor |
| `EDGE` | metres | Panel-edge distance |
| `OBST` / `OBSTACLE` | `1`/`0`, `on`/`off` | Obstacle detection |
| `FRONT` `LEFT` `RIGHT` `REAR` | metres | Obstacle ranges |

### Still to confirm with the firmware engineer

These are firmware behaviours the app can't enforce — please decide and document:

1. **Auto-STOP on disconnect** — if Bluetooth drops mid-drive, the robot must
   stop itself. Critical safety requirement for a rooftop robot.
2. **Telemetry push rate** — e.g. one line every 500 ms.
3. **Command acknowledgements** — optional `OK` / `ERR` replies so the app can
   confirm commands instead of assuming success.

### Testing the firmware without the app

Install a generic serial terminal (e.g. **"Serial Bluetooth Terminal"** on the
Play Store), pair the HC-05 (default PIN `1234`), send `SPEED 0.72` and watch
your telemetry lines come back. Once that works, this app works too — it speaks
the exact same bytes.

---

## Getting started

### Prerequisites

- Flutter 3.44+ (Dart 3.12+)
- An **Android device** (a physical phone — emulators have no Bluetooth radio)
- The robot powered on with its HC-05 in range

### Run

```bash
flutter pub get
flutter run            # on a connected Android device
```

### Build an APK to share

```bash
flutter build apk --debug      # quick, installable for testing
flutter build apk --release    # for distribution
```

The APK lands in `build/app/outputs/flutter-apk/`. To hand the app to the
firmware engineer, send them **the APK** (not the source folder) plus the
[protocol section](#firmware-protocol-the-contract) above — they install the APK
directly on an Android phone; no Flutter setup needed.

---

## Permissions

Declared in `android/app/src/main/AndroidManifest.xml`:

- `BLUETOOTH`, `BLUETOOTH_ADMIN`, `ACCESS_FINE_LOCATION` (Android ≤ 11)
- `BLUETOOTH_SCAN` (`neverForLocation`) and `BLUETOOTH_CONNECT` (Android 12+)

The app requests the runtime permissions on first scan and prompts to enable
Bluetooth if it's off.

## Project structure

```
lib/
├── main.dart                     App entry + landing page
├── splash_page.dart              Splash
├── login_page.dart              Username/password auth
├── logout_button.dart           Shared logout control
├── bluetooth_page.dart           Live device scan + connect
├── solar_farm_setup_page.dart    Farm configuration
├── robot_control_page.dart       Real-time control + telemetry
├── performance_page.dart         Performance stats
├── app_colors.dart               Shared palette
└── data/
    ├── robot_connection.dart     ★ Bluetooth/SPP service + protocol
    ├── session.dart             Login session + page-state persistence
    ├── app_database.dart         SQLite persistence
    └── models.dart               Data models
```

## Roadmap

- Connection-lost banner + automatic reconnect on the control screen
- Raw serial log panel for hardware bring-up
- Release signing config
- iOS support (requires swapping the HC-05 for a BLE module)
