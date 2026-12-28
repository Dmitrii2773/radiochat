# RadioChat

[![CI](https://github.com/Dmitrii2773/radiochat/actions/workflows/ci.yml/badge.svg)](https://github.com/Dmitrii2773/radiochat/actions/workflows/ci.yml)

[Русская версия](README.md)

Text and emoji over a radio channel — no mesh, no APRS, no cellular
network. Your phone connects over Wi-Fi to the **UPTS-RK1** — a device for
transmitting text messages over a radio channel, built on the ESP32. The
device sends your message on air through an ordinary handheld radio
(AFSK 1200/2200 Hz, 200 baud) and receives replies from the air back into
the chat.

Up to four mobile devices connected to one UPTS-RK1 over Wi-Fi can also message
each other without a radio (see "Local chat without a radio" below).

**Who this is for.** People who already have a radio and want to add text
messaging to it.

The same device connects to an HF station as well:
AFSK 1200/2200 Hz at 200 baud fits into an SSB passband (~2.5 kHz), and
ionospheric reflection gives not line of sight but tens and hundreds of
kilometres with suitable transmitter power. This is the difference from
Meshtastic on LoRa: there, range grows with the number of mesh nodes;
here, it grows with HF propagation. HF operation has not been tested yet
(see the section below) — it is a direction, not a ready mode.

## Quick start: a chat in a minute

**4 mobile devices + 1 board = a local chat. No radio needed for this.**

1. Power on the UPTS-RK1.
2. Connect up to four mobile devices to its Wi-Fi network `AFSK-TRX-xxxx`.
3. Open the RadioChat app — and message each other.

If a VPN is on on your phone, turn it off, otherwise the app will not connect to the UPTS-RK1.

Messages go through the same transmit queue and busy-channel lockout (BCL) as on-air ones: with BCL on and the channel busy, a delay of up to 30 seconds is possible. Connect a radio, and the same messages will go on air. With the ADC input not connected through the A5 attenuator, it may pick up noise and the channel may read as busy: in that case send `/*bcl*/` in the chat — BCL turns off and messages go through at once.

## Screenshots

The four app designs in use: Classic, Radio, Air and Minimal.

| Classic | Radio | Air | Minimal |
| --- | --- | --- | --- |
| ![Classic design](screenshot/classic-en.jpg) | ![Radio design](screenshot/racia-en.jpg) | ![Air design](screenshot/efir-en.jpg) | ![Minimal design](screenshot/minimal-en.jpg) |

Busy channel lockout (BCL): while the channel is busy, the message is not sent.

![Channel busy, message not sent](screenshot/bcl-en.jpg)

## What you need to build one

- An **ESP32-WROOM** board — the main, tested variant. An **ESP32-S3**
  also fits and works the same, but it is overkill for this job: use
  one if you already have such a board. The S3 schematic and firmware
  are in `hardware/` and on the flashing page
- A DDS module **AD9851 (HC-SR08) with a 125 MHz active oscillator** —
  transmitter. The standard variant of this module with a 30 MHz
  oscillator will not work: the tones will land at 288/528 Hz instead
  of 1200/2200 and there will be no link
  Note when ordering on AliExpress: listings usually describe the
  AD9851 variant with a 30 MHz oscillator, while 125 MHz is stated
  for the AD9850. In my experience AD9851 orders arrived with a
  125 MHz oscillator, but that is not guaranteed. On receipt, check
  the oscillator marking on the board: it must read 125.000. If the
  module came with a 30 MHz oscillator, replace the oscillator with
  a 125 MHz one in the same package

  ![AD9851 module with a 125.000 MHz oscillator](hardware/ad9851-125mhz.jpg)
- An ADC module **PCM1808 Type-C with a 12.288 MHz active oscillator** —
  receiver. The purple PCM1808 module without a crystal does not fit

  ![PCM1808 module with a 12.288 MHz oscillator](hardware/pcm1808-12288mhz.jpg)
- An optocoupler module **PC817** — radio PTT key. The board has two
  independent optocouplers, one is used
- A radio with a Kenwood 2-pin cable (microphone + speaker + PTT)
- An Android phone with the app from `flutter/`

**Radio compatibility.** Directly — any analogue FM radio with a Kenwood
2-pin connector (3.5 + 2.5 mm): Baofeng, Kenwood, Quansheng, Wouxun,
Retevis and other handhelds. Will not connect directly: a radio with a
different connector (Motorola, Yaesu — an adapter or a different cable is
needed), a digital-only radio (DMR and the like — AFSK will not pass
through a digital vocoder, an analogue FM mode is required), a radio
without an external microphone jack. Audio levels differ between radios —
the A1/A5 attenuators may need adjusting for your specific radio. Brand
and power do not matter; what matters is both sides on the same frequency
in FM.

The device schematic is **UPTS-RK1 v1.0** (ESP32-WROOM-UE, HC-SR08,
PCM1808, PC817, Kenwood cable). The schematic is in the `hardware/`
folder (KiCad source `UPTS-RK1.kicad_sch` and PDF `UPTS-RK1.pdf`); the
resistor and capacitor values of the A1/A5 attenuators are stated in
the schematic and the parts list. The ESP32-S3 has a separate schematic:
`UPTS-RK1-S3.en.kicad_sch` and `UPTS-RK1-S3.en.pdf`.

## Repository layout

| Folder | What it is |
|---|---|
| `esp/` | ESP32 firmware: AFSK modem, DDS, Wi-Fi AP, HTTP + WebSocket API. Details — `esp/README.en.md` |
| `flutter/` | Android (and Linux) app: chat, connection to the board over Wi-Fi. Details — `flutter/README.en.md` |
| `radiochat-privacy/` | Privacy policy for app stores and the browser flashing page |
| `hardware/` | UPTS-RK1 schematics (WROOM and S3): KiCad sources and PDF |

Code — GPL-3.0 (see LICENSE). Hardware schematic and documentation —
CERN-OHL-S-2.0 (see hardware/LICENSE). You may use, modify, distribute
and sell; derivative code and hardware must stay open on the same terms.

## How it works

```
Phone (app) ◄──Wi-Fi──► ESP32 (access point AFSK-TRX-xxxx)
                           │ AD9851 → radio microphone → radio TX ──► air
                           ▲
                     PCM1808 ◄── radio speaker ◄── radio RX ◄── air
```

- **ALWAYS set the radio volume to maximum** — the receive-path
  attenuator is designed for the maximum speaker level (about
  7.5–8 Vpp). Maximum volume is not only about level: the
  radio's amplifier clipping equalises the 1200 Hz and 2200 Hz tones at
  the device input, compensating for the upper tone's attenuation, so a
  trapezoid waveform at the input is normal and the decoder reads it
  reliably.
- The phone connects to the board's Wi-Fi (`AFSK-TRX-xxxx`, default
  password `afsk12345`, the board's address is always `192.168.4.1`).
- A message goes from the phone over WebSocket (`ws://192.168.4.1:81/`),
  the board splits it into 50-byte blocks with CRC-16 and transmits them
  on air.
- A message received from the air arrives in the chat from the name
  `Remote`; the real author is embedded at the start of the text
  (`Name: text`). In local chat, messages carry the participants' real
  names.
- The access point password is shared by all participants: the model
  is a closed group where everyone is trusted. To change the password,
  set it in the firmware (`menuconfig` → AFSK Wi-Fi Access Point), then
  rebuild and reflash. The password cannot be changed in the field —
  it is set in the firmware.

## Local chat without a radio

Up to 4 people connected to one UPTS-RK1 over Wi-Fi can message each
other without a second station.

If the radio is off, users connected to one UPTS-RK1 over Wi-Fi can talk
to each other without transmitting anything on air.

If the radio is on, local chat keeps working, but **every message also
goes on air**: everyone on the frequency will hear it, and on amateur
frequencies a callsign is required to transmit. With BCL enabled, a
message waits for the radio channel to become free (up to 30 seconds).
If busy-channel checking is not needed, BCL is toggled with the `/*bcl*/`
command (it toggles BCL; status is `/*bcl?*/`); the device then does not
wait for silence before transmitting.

Technically: the echo at the start of transmission is broadcast to all
WebSocket clients (`wifi_link_broadcast` in `esp/main/wifi_ws.c`,
`WS_MAX_CLIENTS 4` in `esp/main/wifi_common.h`). The message still goes
through the TX queue and BCL; the 75-character limit applies, messages
are transmitted in queue. Range is the device's Wi-Fi range.

## Building the firmware

ESP-IDF v5.x–v6.x is required (tested on v6.0.1).

```bash
cd esp
. /path/to/esp-idf/export.sh

# ESP32-WROOM:
idf.py set-target esp32
idf.py build
idf.py -p /dev/ttyUSB0 flash monitor

```

Pins are defined in `esp/main/Kconfig.projbuild` and taken by default
from `esp/sdkconfig.defaults`. Change them via `idf.py menuconfig` → AFSK Pin Configuration.

Default pins (firmware):

| Signal | WROOM |
|---|---|
| AD9851 FQ_UD | GPIO18 |
| AD9851 W_CLK | GPIO19 |
| AD9851 DATA | GPIO21 |
| AD9851 RESET | GPIO16 |
| PTT | GPIO15 |
| I2S BCK | GPIO26 |
| I2S WS | GPIO25 |
| I2S DATA | GPIO22 |


## Building the app

```bash
cd flutter
flutter pub get
flutter build apk --debug     # for testing on a phone
flutter build apk --release   # production APK, signing — see android/SIGNING.md
```

Current version is **1.1.0+6** (`flutter/pubspec.yaml`). Before launching,
the phone must be connected to the board's Wi-Fi.

## Connecting to the radio

Module pinout: DDS — FQ_UD→GPIO18, W_CLK→GPIO19, DATA→GPIO21,
RESET→GPIO16; PTT→GPIO15; I2S DATA→GPIO22, BCK→GPIO26, WS→GPIO25.
The schematic and the firmware agree on these pins.

Audio lines through the Kenwood cable:

- **TX:** DDS output → A1 attenuator → radio microphone input;
- **RX:** radio speaker → A5 attenuator → ADC input;
- **PTT:** GPIO15 → PC817 optocoupler → radio transmit button.

Check the Kenwood plug contacts with a multimeter against your radio's
pinout before soldering.

⚠️ If the ADC input is not connected through the A5 attenuator, it floats and picks
up noise — the device considers the channel busy (BCL, Busy Channel
Lockout, waits for silence up to 30 s) and does not transmit:
`Канал занят, сообщение не отправлено` ("Channel busy, message not
sent"). So without the RX line connected, transmission is blocked even
if TX and PTT are wired up.

## Radio channel parameters

| Parameter | Value |
|---|---|
| Mark / Space | 1200 / 2200 Hz |
| Rate | 200 baud |
| Block | 3-byte header + up to 50 bytes of text + CRC-16/CCITT-FALSE |
| PTT lead / tail | 300 / 100 ms |
| Pause between blocks | 500 ms |

Firmware with CRC-16 and with the old CRC-8 are incompatible on air —
flash every board in a set with the same version.

## HF band (a direction, not a ready mode)

The same principle works on an HF station: the 1200/2200 Hz tone at
200 baud fits comfortably into an SSB passband of about 2.5 kHz. Audio is
fed into the station's microphone input in SSB mode; on the other side
the receiver returns the same 1200/2200, and the decoder reads them just
as it does from VHF. Then the ionosphere does the work: reflection from
it gives tens and hundreds of kilometres, and with good propagation,
thousands.

But this is **not** a matter of moving the cable from a handheld:

- an HF station has no Kenwood 2-pin — it has its own microphone
  connector, speaker or line output, PTT via the ACC or DATA connector;
  a different cable and level adjustment are needed;
- USB mode, speech compressor off;
- power is not the main factor: the antenna, the chosen band and the
  time of day (propagation) matter more. 5 W with a good antenna on the
  right band will go further than 100 W with a poor antenna at the wrong
  time;
- BCL on HF behaves differently than on a quiet VHF channel, and this
  has not been tested on air yet: steady wideband noise does not hold
  BCL (adaptive threshold via min_env), but a narrowband tone, voice or
  CW in the passband holds it like a signal; a sharp noise burst can
  also block transmission for about a second: the threshold adapts
  within ~100 ms, but the channel still counts as busy for a second
  after triggering (BCL_HOLD_MS).

Two-way on-air exchange was proven on VHF on 2026-12-06: two stations
(User193 and User812) exchanged messages both ways, with delivery
confirmations and BCL toggles over the air. HF testing is the next step;
it has not been done yet.

## More

- Firmware: `esp/README.en.md` — API, protocol, logging, merged binary for ESP Launchpad.
- App: `flutter/README.en.md` — connection, WebSocket protocol, publishing to RuStore.
