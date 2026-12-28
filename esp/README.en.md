# AFSK Transceiver for ESP32

[Русская версия](README.md)

UPTS-RK1 firmware — an AFSK modem/transceiver based on the ESP32.
The phone/PC client is the Flutter app in `../flutter` (see its
[README.en.md](../flutter/README.en.md)).

Transmit: AD9851 DDS (1200/2200 Hz, 200 baud). The module must have an
active **125 MHz** oscillator: the firmware computes the tones from a
125 MHz reference without the ×6 multiplier (`REF_CLOCK` in
`main/tx_ad9851.h`). The standard AD9851 module with a 30 MHz oscillator
will produce 288/528 Hz tones and will not work.
Receive: I2S ADC (PCM1808 Type-C with a 12.288 MHz active oscillator, or
an equivalent) with a quadrature demodulator, matched filter and DPLL.

Supported boards: **ESP32-WROOM** (target `esp32`) and **ESP32-S3**
(target `esp32s3`).

The main variant is the WROOM: its 4 MB of flash is plenty, the
firmware takes about 900 KB. The ESP32-S3 is an equal replacement: it
works the same, but it is overkill for this job (the author's board has
16 MB of flash and 8 MB of PSRAM, and the firmware does not use PSRAM).
Use an S3 if you already have such a board; all the local-chat and BCL
screenshots and videos were made while running on an S3.

---

## What the firmware does

- Transmits text messages on air as an AFSK signal.
- Receives the AFSK signal from the radio and decodes it.
- Acts as a Wi-Fi access point (`AFSK-TRX-xxxx`) with an HTTP and
  WebSocket API.
- Accepts messages over the UART console (handy for debugging without
  Wi-Fi).
- Splits long messages into blocks of 50 payload bytes (with CRC-16 in
  each block).

---

## Hardware connection

### General scheme

```
ESP32 (TX + AD9851) → radio TX → air → radio RX → ESP32 (RX + PCM1808)
```

The same binary works as both TX and RX: the role is determined by the
connected peripheral hardware.

### ESP32-WROOM pins (default, `sdkconfig.defaults`)

| Function | GPIO | Note |
|---|---|---|
| AD9851 FQ_UD | 18 | frequency update |
| AD9851 W_CLK | 19 | word clock |
| AD9851 DATA  | 21 | serial data |
| AD9851 RESET | 16 | reset |
| PTT (radio)  | 15 | opto-isolator / MOSFET instead of the PTT button |
| I2S BCK      | 26 | bit clock from the ADC |
| I2S WS       | 25 | word select / LRCK |
| I2S DATA     | 22 | audio samples from the ADC |

### ESP32-S3 pins (`sdkconfig.defaults.esp32s3`)

| Function | GPIO | Note |
|---|---|---|
| AD9851 FQ_UD | 18 | frequency update |
| AD9851 W_CLK | 4  | word clock (GPIO19 is taken by native USB) |
| AD9851 DATA  | 21 | serial data |
| AD9851 RESET | 16 | reset |
| PTT (radio)  | 15 | opto-isolator / MOSFET |
| I2S BCK      | 5  | bit clock |
| I2S WS       | 6  | word select |
| I2S DATA     | 7  | audio samples |

Pins can be changed via `idf.py menuconfig` → **AFSK Pin Configuration**.

---

## Building and flashing

**ESP-IDF v5.x–v6.x** is required (tested on v6.0.1).

```bash
cd esp
. /path/to/esp-idf/export.sh

# For ESP32-WROOM:
idf.py set-target esp32
idf.py build
idf.py -p /dev/ttyUSB0 flash monitor

# For ESP32-S3:
# idf.py set-target esp32s3
# idf.py build
# idf.py -p /dev/ttyUSB0 flash monitor
```

When the target changes, the pin configuration is picked up
automatically from `sdkconfig.defaults.esp32s3`.

### Two logging profiles

| Profile | What goes to UART | When |
|---|---|---|
| **verbose** (default) | preamble, levels, every RX block with text and `Stats`, TX blocks with text, full WS frames | debugging, bench, log analysis by script |
| **release** | CRC FAIL, assembled-message headers, TX block number/length, Wi-Fi events | field, operational set |

Both build from one tree into separate directories without interfering:

```bash
# verbose — plain build (build/, sdkconfig)
idf.py build
idf.py -p /dev/ttyUSB0 flash monitor

# release — separate build directory and separate sdkconfig
idf.py -B build_release -DSDKCONFIG=sdkconfig.release \
    -DSDKCONFIG_DEFAULTS="sdkconfig.defaults;sdkconfig.defaults.release" build
idf.py -B build_release -p /dev/ttyUSB0 flash monitor

# release for ESP32-S3
idf.py -B build_release_s3 -DIDF_TARGET=esp32s3 -DSDKCONFIG=sdkconfig.release.s3 \
    -DSDKCONFIG_DEFAULTS="sdkconfig.defaults;sdkconfig.defaults.esp32s3;sdkconfig.defaults.release" build
```

The switch is `idf.py menuconfig` → **AFSK Logging** → *Verbose
diagnostics* (`CONFIG_AFSK_VERBOSE_LOG`). Details in "Logging and
performance" below.

### Merged image for browser flashing (merged-binary.bin)

For users without ESP-IDF the board is flashed through
[ESP Launchpad](https://espressif.github.io/esp-launchpad/) (instructions
— the chip button in the app). This needs a single file with the
bootloader, partition table and application already merged at their
addresses. `idf.py merge-bin` (ESP-IDF ≥ 5.3) makes it from a finished
build:

```bash
# ESP32-WROOM, release profile.
# -DIDF_TARGET is mandatory: without it the target is taken from the
# environment and you can silently get an image for the wrong chip.
idf.py -B build_release_esp32 -DIDF_TARGET=esp32 -DSDKCONFIG=sdkconfig.release \
    -DSDKCONFIG_DEFAULTS="sdkconfig.defaults;sdkconfig.defaults.release" build merge-bin
cp build_release_esp32/merged-binary.bin merge_bin/esp32/merged-binary.bin

# ESP32-S3, release profile
idf.py -B build_release_s3 -DIDF_TARGET=esp32s3 -DSDKCONFIG=sdkconfig.release.s3 \
    -DSDKCONFIG_DEFAULTS="sdkconfig.defaults;sdkconfig.defaults.esp32s3;sdkconfig.defaults.release" build merge-bin
cp build_release_s3/merged-binary.bin merge_bin/esp32s3/merged-binary.bin
```

Locally built images live in `merge_bin/esp32/` and `merge_bin/esp32s3/`
and are not committed to the repository (`*.bin` in `.gitignore`). The ready
images served through web flashing are committed at
`../radiochat-privacy/firmware/esp32/merged-binary.bin` (ESP32) and
`../radiochat-privacy/firmware/esp32s3/merged-binary-esp32s3.bin` (ESP32-S3);
do not flash one chip's image onto the other. Checking which chip an
image was built for (the target is recorded at build time):

```bash
python3 -c "import json;print(json.load(open('build_release_esp32/project_description.json'))['target'])"   # esp32
python3 -c "import json;print(json.load(open('build_release_s3/project_description.json'))['target'])"      # esp32s3
```

For the verbose profile — just `idf.py build merge-bin`, the file will be
in `build/merged-binary.bin`.

In ESP-IDF without `merge-bin` the same is done with esptool (addresses
from `build/flasher_args.json`):

```bash
cd build && python -m esptool --chip esp32 merge_bin -o ../merge_esp32.bin @flash_args && cd ..
```

The image is written in Launchpad (DIY tab) at address **0x0** and fits
only the chip it was built for: `merge_esp32.bin` for ESP32-WROOM,
`merge_esp32s3.bin` for ESP32-S3. Flash both boards of a set (TX and RX)
with the same version: firmware with and without the AFSK header is
incompatible on air. Checking the image address and contents:

```bash
python -m esptool image_info --version 2 merge_esp32.bin
```

---

## Radio channel parameters

| Parameter | Value |
|---|---|
| Mark (logical 1) | 1200 Hz |
| Space (logical 0) | 2200 Hz |
| Baud rate | 200 baud |
| I2S sample rate | 48000 Hz |
| Preamble | 640 bits |
| Block header | 3 bytes: `seq` (message counter, 0–255), `block_no` (from 0), `total` |
| Block payload | 50 bytes of text (frame = 3 + up to 50 + CRC) |
| CRC | CRC-16/CCITT-FALSE (poly 0x1021, init 0xFFFF, no reflection), 2 bytes little-endian, over header and text. Check value: `123456789` → `0x29B1`. **Incompatible with CRC-8 firmware** |
| PTT lead | 300 ms |
| PTT tail | 100 ms |
| Pause between blocks | 500 ms |

**Rollback to CRC-8.** CRC-16 and CRC-8 firmware are incompatible on
air: a device on old firmware sees new frames as CRC FAIL. The rollback
point is the `pre-crc16` tag on the last CRC-8 commit:

```bash
git fetch --tags
git checkout pre-crc16
idf.py set-target <esp32|esp32s3>   # when changing target
idf.py build flash
```

All devices in a network must run the same protocol version.

---

## Using the UART console

After startup the console shows a prompt:

```
[MAIN] === AFSK Transceiver Ready ===
[MAIN] Type message and press Enter:
```

Type text and press Enter — the message is split into blocks and sent
on air.

Maximum message length over UART: **8191 bytes** (`BUF_SIZE - 1`).

Console commands (not sent on air):

- `bcl` — toggle BCL (Busy Channel Lockout)
- `bcl on` / `bcl off` — enable / disable BCL
- `bcl?` — show the BCL state

The state is stored in NVS and survives a reboot (the write is deferred
up to 5 s after toggling). Toggling notifies all connected clients.

---

## Wi-Fi API

Each board raises an access point:

- **SSID**: `AFSK-TRX-xxxx` (last 2 bytes of the MAC)
- **IP**: `192.168.4.1`
- **Default password**: `afsk12345` (to change it: `menuconfig` →
  **AFSK Wi-Fi Access Point**, then rebuild and reflash)

### HTTP (port 80)

| Method | Endpoint | Description |
|---|---|---|
| GET | `/ping` | Replies `pong` |
| GET | `/info` | JSON: `{"ssid":"AFSK-TRX-xxxx","ip":"192.168.4.1"}` |
| POST | `/send` | Send a message on air. Body: `from=<name>&text=<message>` |

Example:

```bash
curl -d "from=Operator&text=Hello" http://192.168.4.1/send
```

`/send` limits:

- Maximum body size: `POST_BUF_SIZE - 1` (~1023 bytes).
- `from` non-empty, without `:` and not starting with `System`.
- `%00` in the body is dropped.
- When the transmit queue is full, `503 Service Unavailable` is returned.

An accepted message is broadcast to WebSocket clients as
`<from>:p<n>:<text>` (`p` is the HTTP message counter prefix).

### WebSocket (port 81)

URI: `ws://192.168.4.1:81/`

Frames from the client:

```text
setName:<name>
msg:<name>:<id>:<text>      # new format, id generated by the client
msg:<name>:<text>           # legacy without id
```

Frames from the board (to all connected clients, including the sender —
this is the echo confirmation):

```text
<name>:<id>:<text>          # client message, echo at the start of the first block
Remote:r<n>:<name>: <text>  # received from the air; the real author is embedded at the start of the text
hist:<name>:<id>:<text>     # history after the handshake
System:<text>               # service notification (to this client or to all, not stored in history)
```

Example:

```text
setName:Operator
msg:Operator:k3f9a1:Hello world
→ Operator:k3f9a1:Hello world
```

Rules:

- The name from `setName` is used for all subsequent `msg`; otherwise
  the name from the frame is taken.
- The name must be non-empty, without `:`, not starting with `System`
  and not equal to `hist`, `ping` or `pong` (protection against forged
  service frames); otherwise `Unknown`.
- A pause of ≥ 100 ms is needed between `setName:` and the first `msg:`:
  the rate limit is one message per `WS_MIN_MSG_INTERVAL_MS = 100` ms
  per client.
- Up to `WS_MAX_CLIENTS = 4` clients at once.
- Maximum frame length: `WS_MAX_FRAME_LEN = 1024` bytes; frames longer
  than `WS_HARD_MAX_LEN = 8192` close the connection.
- The same limit is checked for the final frame `<name>:<id>:<text>`
  (`wifi_link_message_fits`) for both WS and HTTP `/send`: a WS client
  gets `System:Сообщение слишком длинное для передачи` ("message too
  long to transmit"), HTTP gets `400 Message too long`. The client
  computes the same in `messageFitsFrame()`.
- A message from the air missing at least one block (CRC FAIL or a block
  never received) is not broadcast to the chat — instead all clients get
  `System:Сообщение из эфира принято не полностью (получено блоков: X из N)`
  ("message from the air received incompletely, X of N blocks").

### Message identifiers

The counters are independent, so ids carry a source prefix: `p<hex>` —
HTTP `/send`, `r<hex>` — received from the air, client ids — as sent by
the client. Counters reset when the board reboots; the client
deduplicates history by the (sender, id) pair.

### History

The board keeps the last `HISTORY_SIZE = 20` broadcast frames and sends
them to a new client right after the handshake with the `hist:` prefix.
A history slot fits any frame that passed `WS_MAX_FRAME_LEN`; anything
longer (e.g. an AFSK message) is truncated at a UTF-8 character
boundary.

### BCL commands

BCL (Busy Channel Lockout) waits for silence on the channel before
transmitting (up to 30 s, `BCL_TIMEOUT_MS`). It can be turned off with a
text command from the message input line — as an ordinary message over
WebSocket or `POST /send`:

- `/*bcl*/` — toggle BCL; all clients get a
  `System:BCL включен/выключен оператором <name>` notification
  ("BCL on/off by operator <name>")
- `/*bcl?*/` — request the state; the reply `BCL включен` /
  `BCL выключен` ("BCL on" / "BCL off") goes only to the requesting
  client (over WebSocket) or in the HTTP response body (for
  `POST /send`)

The comparison is an exact string match: `/*bcl?*/` does not trigger
the toggle. The commands do not go on air and do not enter history. The
state is stored in NVS and survives a reboot (BCL is on by default; the
write is deferred up to 5 s after toggling). With BCL off, transmission
starts immediately, without waiting for silence. Console commands:
`bcl`, `bcl on` / `bcl off`, `bcl?` (see above).

---

## Messages and protocol

- Messages are transmitted in UTF-8.
- Long messages are automatically split into 50-byte blocks so that
  multi-byte UTF-8 characters are not cut.
- Each block starts with a 3-byte header `seq / block_no / total`
  (`afsk_block_hdr_t`, `AFSK_HDR_LEN`) and is protected as a whole by
  CRC-16. `seq` is the TX message counter (mod 256), so a message is at
  most `AFSK_MAX_BLOCKS = 255` blocks.
- RX lays blocks out by number into slots of the current `seq`. As soon
  as all `total` blocks have arrived, the message is delivered
  immediately, without waiting for silence. A pause longer than
  `MESSAGE_IDLE_MS` (1.5 × `BLOCK_TIME_MS`) or a block with a different
  `seq` closes the assembly as is; the buffer is
  `RX_ASSEMBLY_MAX = 8192` bytes, duplicate blocks are ignored.
- The assembled message goes to Wi-Fi as `Remote:r<n>:<text>` with
  exactly the assembly length (no `strlen`, so an embedded `\0` does not
  truncate the text). If there are fewer blocks than `total` (CRC FAIL,
  missed preamble, broken frame — RX does not distinguish these, it sees
  an empty slot), the message is not broadcast — only a `System:`
  notification about the loss, and in UART, instead of `FULL MESSAGE`,
  it prints `INCOMPLETE MESSAGE: seq S, X of N blocks received` and
  `WARNING: K block(s) lost`.
- Both sides print the CRC32 (zlib-compatible, `esp_rom_crc32_le`) of
  the whole message: TX in
  `Message: N bytes, Blocks: B, CRC32: XXXXXXXX, Seq: S`, RX in
  `FULL MESSAGE: ... CRC32: XXXXXXXX, seq S`. Comparing the RX CRC32
  with `zlib.crc32` of the sent text (e.g. with a script over the UART
  log) verifies the contents without printing the body from `rx_task`.

---

## Logging and performance

UART 115200 baud ≈ 11.5 KB/s, output is blocking. The I2S DMA buffer
(16 × 256 frames @ 48 kHz) gives ~85 ms of headroom — printing longer
than that in `rx_task` loses input samples.

| What | Where | Cost | Control |
|---|---|---|---|
| `FULL MESSAGE` header (bytes, blocks, CRC32 without body) | `rx_task` | ~5 ms per message | always |
| Per-block RX diagnostics (`Message received`, `Stats`) | `rx_task` | ~25 ms per 50-byte block (~1 % of 2.5 s on air) | `AFSK_VERBOSE` |
| `[PREAMBLE] n/480`, `[RX] Frame aborted` | decoder | ~4 ms every ~300 ms | `AFSK_VERBOSE` |
| `[LEVEL]` signal levels | decoder | every 5 s | `LEVEL_REPORT_MS` |
| `TX Block i/n: <len> bytes[: <text>]` | `tx_task` | 5–10 ms, outside the bit loop | text — `AFSK_VERBOSE` |
| `WS text from fd` | httpd | verbose: whole frame, up to ~90 ms; quiet: length + 64 bytes at `ESP_LOGD` | `AFSK_VERBOSE` |

`AFSK_VERBOSE` comes from menuconfig → **AFSK Logging**
(`CONFIG_AFSK_VERBOSE_LOG`, on by default); the compiler flag
`-DAFSK_VERBOSE=0/1` takes priority. The `FULL MESSAGE`, `Stats:` and
`[PREAMBLE]` lines in the UART log are meant for analysis by test
scripts, so run them on a verbose build. **Never print the whole
message body from `rx_task`** — that is not enabled even in the verbose
profile.

---

## Limitations

- Serial console: up to **8191 bytes** per message.
- HTTP/WS: up to **~1 KB** per request/frame; history — the last 20
  frames.
- One print in `rx_task` must not exceed ~85 ms (see "Logging").
- Transmitting one 50-byte block takes about 6.9 s (including header,
  preamble, PTT and the inter-block pause).
- Firmware with and without the block header is incompatible on air —
  the TX and RX boards are flashed together.
- A full end-to-end `TX → air → RX` test over Wi-Fi usually needs two
  client devices, since each board is a separate AP.

---

## Useful commands

```bash
# Rebuild after changes
idf.py fullclean
idf.py set-target esp32
idf.py build

# Flash only
idf.py -p /dev/ttyUSB0 flash

# Monitor
idf.py -p /dev/ttyUSB0 monitor
```

---

## Project files

| File | Purpose |
|---|---|
| `main/afsk_common.h` | Shared AFSK parameters (frequencies, baud rate, timings) |
| `main/afsk_protocol.c` | Splitting UTF-8 messages into blocks, CRC-16 |
| `main/afsk_decoder.c` | Demodulator: quadrature + matched filter + DPLL |
| `main/tx_ad9851.c` | AD9851 DDS and PTT control |
| `main/wifi_link.c` | Wi-Fi AP and server init, transmit queue, broadcast to clients |
| `main/wifi_http.c` | HTTP server on :80 (`/ping`, `/info`, POST `/send`) |
| `main/wifi_ws.c` | WebSocket server on :81: handshake, frame parsing, broadcast |
| `main/wifi_clients.c` | WS client slots: names, throttling, name validation |
| `main/wifi_history.c` | Message history (ring buffer, sent on connect) |
| `test_host/` | Host tests of the block CRC-16 and decoder (gcc, no board) |
| `main/main.c` | FreeRTOS TX, RX and UART console tasks |
| `sdkconfig.defaults` | Pins for ESP32-WROOM |
| `sdkconfig.defaults.esp32s3` | Pins for ESP32-S3 |

Code — GPL-3.0 (see [../LICENSE](../LICENSE)). Hardware schematic and
documentation — CERN-OHL-S-2.0 (see [../hardware/LICENSE](../hardware/LICENSE)).
