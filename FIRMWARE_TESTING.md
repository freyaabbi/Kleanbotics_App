# Kleanbotics App — Firmware Engineer Testing Guide

You've been sent `app-release.apk`. This guide gets you from "I have an APK" to
"my STM32 firmware is talking to the app." No Flutter, no source code, no build
tools needed — just an Android phone and your robot.

---

## 0. What you need

- An **Android phone** (Android 8+). **iPhone will not work** — the HC-05 is
  Bluetooth *Classic*, which Apple blocks for non-certified accessories.
- Your robot powered on, with the **HC-05** module powered and in range.
- The HC-05 wired to your STM32 UART (HC-05 TX → STM32 RX, HC-05 RX → STM32 TX,
  common ground, 9600 or 38400 baud — whatever you configured the HC-05 for).

---

## 1. Install the APK

1. Copy `app-release.apk` to the phone (USB, email, WhatsApp, Drive…).
2. Tap it. Android will say "install from unknown sources is blocked" — tap
   **Settings → allow from this source**, then install.
3. If Play Protect warns "unknown app," tap **Install anyway**. It's unsigned
   for distribution — that's expected for a test build.

---

## 2. Get through the app's login screens

The app has a username/password login in front of the robot screen. **Accounts
are created on first use — no server, no sign-up step:**

1. **Splash → Landing → Log in:** tap *Continue*, then enter **any username and
   password**. The first time you use a username, that password is saved for it
   (locally on the device); next time you must enter the same password.
2. You land on the **Connect robot** (Bluetooth scan) screen. This is where real
   testing begins.
3. You stay logged in across app restarts until you tap **Log out**.

---

## 3. Connect to your HC-05

1. On the Connect screen, grant the Bluetooth/Location permissions when asked
   (Android requires location permission for Bluetooth scanning — the app
   doesn't use your location).
2. Tap **Scan**. Your HC-05 appears by its name (often `HC-05`) with its MAC
   address and signal strength.
3. Tap it to connect. If the phone hasn't paired before, it pairs automatically
   using PIN **`1234`** (the HC-05 factory default). If you changed the PIN,
   pair manually first in Android Bluetooth settings.
4. Once connected, the app moves on to farm setup, then the **Robot control**
   screen.

---

## 4. The contract — what the app sends and expects

The link is a **plain two-way serial stream**. Whatever your STM32 prints over
UART arrives in the app; whatever the app sends lands on your STM32 RX. There is
nothing else to configure — the "API" is just the text below.

### App → robot (commands)

Each command is **one line ending in `\n`**. When you press a control in the
app, it sends exactly:

| You do this in the app | Robot receives |
| --- | --- |
| START (Power ON) / STOP (Power OFF) | `START` / `STOP` |
| Move speed slider / preset | `SPEED 60`  (0–100 PWM/speed %, whole number) |
| Eco / Normal / Max preset | `MODE ECO` / `MODE NORMAL` / `MODE MAX` |
| D-pad direction | `DIR FORWARD` / `BACKWARD` / `LEFT` / `RIGHT` / `STOP` |
| Obstacle detection toggle | `OBSTACLE ON` / `OBSTACLE OFF` |

`START` powers the motors on; `STOP` powers them off. The app sends `SPEED`
only after the user picks a speed following each `START`, so treat a fresh
`START` as "running at 0 until a `SPEED` arrives." (`DIR STOP` just halts
movement in the current direction — it is not a power-off.)

Parse these on the STM32 and act on them. That's the whole command set.

### Robot → app (telemetry)

Print **one reading per line, ending in `\n`**. Two formats both work — pick
whichever is easier in your firmware.

**Option A — `KEY:VALUE` tokens** (separate with `;`, `,` or spaces):

```
STATUS:cleaning;ROW:3/6;BAT:82;SPD:60;RAIN:0;EDGE:1.4;FRONT:1.5;LEFT:1.2;RIGHT:0.9;REAR:2.0;OBST:0
```

**Option B — JSON:**

```
{"status":"cleaning","row":3,"rows":6,"bat":82,"spd":60,"rain":0,"edge":1.4,"obst":0}
```

Keys are **case-insensitive** and **unknown keys are ignored**, so you can add
your own fields freely without breaking the app.

| Key | Meaning / value | Appears in app as |
|---|---|---|
| `STATUS` | `cleaning`/`stopped` (or `1`/`0`) | Status line |
| `ROW` | `3/6` or just a number | Row progress |
| `ROWS` / `TOTAL` | total rows (if ROW is a bare number) | Row progress |
| `BAT` / `BATTERY` | 0–100 | Battery % |
| `HEALTH` | 0–100 | Battery health |
| `SPD` / `SPEED` | 0–100 (PWM/speed %) | Speed readout (`%`) |
| `DIR` | FORWARD/BACKWARD/… | Direction |
| `RAIN` | `1`/`0`, `wet`/`dry` | Rain sensor |
| `EDGE` | metres | Panel-edge (cliff) distance |
| `OBST` / `OBSTACLE` | `1` = obstacle **detected now**, `0` = clear | "Obstacle Detected" status |
| `FRONT` `LEFT` `RIGHT` `REAR` | metres | Obstacle ranges |

**Important — obstacle status:** the app now shows a live **"Obstacle Detected"**
status whenever your telemetry reports `OBST:1` (and detection is enabled).
Send `OBST:1` the moment a sensor trips and `OBST:0` once the path clears, so
the status reflects reality. This is separate from the `OBSTACLE ON/OFF`
*command* the app sends to enable/disable detection.

Send a fresh telemetry line on a timer (e.g. every 500 ms) and the control
screen's gauges update live.

---

## 5. Fastest way to sanity-check your firmware FIRST (no app)

Before involving the app, prove the HC-05 ↔ STM32 link with a generic terminal:

1. Install **"Serial Bluetooth Terminal"** from the Play Store.
2. Pair the HC-05 (PIN `1234`) and connect.
3. Type `SPEED 0.72` and press send — confirm your STM32 receives/parses it.
4. Have your firmware print a telemetry line like the example above — confirm it
   shows up in the terminal.

**If that works, the Kleanbotics app works too** — it sends and reads the exact
same bytes. This separates "is my firmware/wiring right?" from "is the app
right?", which saves a lot of time.

---

## 6. Please confirm these firmware behaviours

The app can't enforce these — they're your call:

1. **Auto-STOP on disconnect.** If Bluetooth drops mid-drive, the robot must
   stop itself. Safety-critical for a rooftop robot — the app may not get a
   chance to send `DIR STOP`.
2. **Telemetry rate.** How often you push lines (500 ms is a good default).
3. **Command acknowledgements (optional).** If you reply `OK`/`ERR`, tell us and
   we can make the app confirm commands instead of assuming success.

---

## 7. If something doesn't work

| Symptom | Likely cause |
|---|---|
| HC-05 doesn't appear in scan | Robot/HC-05 not powered, out of range, or already connected to another phone |
| Pairing fails | PIN isn't `1234` — pair manually in Android Bluetooth settings with your actual PIN |
| Connects but no gauges move | Firmware isn't printing telemetry lines, or not ending them with `\n` |
| App shows garbage/partial values | Baud-rate mismatch between STM32 and HC-05, or missing `\n` line terminator |
| Commands ignored | Firmware not reading UART, or not splitting on `\n` |

The one rule that catches most bugs: **every line — both directions — must end
with `\n`.**

---

Questions on any of this: reply with what you see on screen (or a photo of the
control screen) and we'll sort it out.
