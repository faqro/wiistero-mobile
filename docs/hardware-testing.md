# Hardware testing (Android and iOS ↔ Trystero 0.27.0)

This is the release gate (modelled on the console gate in the [wiistero-homebrew](https://github.com/faqro/wiistero-homebrew) repository): the same
interoperability scenarios that run in CI on the desktop, but with the Wiistero peer running **on an Android device or emulator, or an iOS
simulator or device**, and unmodified Trystero 0.27.0 running on your PC (and, optionally, in a browser). You need a phone (or an emulator), and a PC on the same network.

Status: the scenarios **passed in an Android API 34 x86_64 emulator** (see [android.md](android.md#testing)); the gate has **not** been run on a physical
Android device, and **nothing has been run on iOS yet** ([ios.md](ios.md)). Repeat the gate on real hardware before each release.

## What you need

* A PC on the **same LAN** as the device with Node.js 18 or newer (22 recommended).
* The Wiistero **core** repository, which holds the orchestrator and the Trystero harness:

  ```sh
  git clone https://github.com/faqro/wiistero && cd wiistero/tests/interop && npm install
  ```

* The test program for your platform, from the **`wiistero-hwtest-<target>`** artifact of the latest CI run (jobs `android` / `apple`), or [built yourself](#building-the-test-apps).
* **Firewall.** The orchestrator opens the control port (default 7777) and two local signaling servers on random ports. Allow `node` through the firewall for *private* networks (Windows shows a prompt the first time).

## Running the tests

On the PC, in the Wiistero core repository:

```sh
cd tests/hardware
node run-hardware.mjs --quick --both-directions         # prints this PC's LAN address and waits for the device
```

Then start the agent on the device (below). It connects to the PC and the PC runs every scenario:

| Scenario | What it proves |
| --- | --- |
| `nostr trickle`, `nostr non-trickle`, `nostr password room` | discovery over a Nostr relay, authenticated handshake, text/JSON/binary/metadata echo, broadcast, 300 KB and 200 KB chunked transfers, request/response, ping, disconnect detection, with and without trickle ICE and with a room password |
| `mqtt …` (same three) | the same over an MQTT 3.1.1 broker |

The orchestrator's options are the ones in the console documentation: `--quick` (skip the password scenarios), `--strategy nostr|mqtt`, `--both-directions`,
`--public` (also run against the **public** relays with the library defaults: `wss://` with certificate verification), `--timeout-scale N`, `--lan-ip <address>`
(the PC address the device can reach; pass it when the PC has several), `--turn-url … --turn-user … --turn-pass …` (adds a TURN-assisted scenario), `--bench`, `--manual`
(keep the device in a room and serve a browser page), `--debug`, `--show-lines`, `--rtc-verbose`. A passing run ends with `ALL HARDWARE SCENARIOS PASSED` and exit code 0.

### Android

The agent is a native executable; no APK is needed (it is built into `wiistero_hwtest_android`, and the CI artifact for each ABI has it next to `basic_room_android`):

```sh
adb push wiistero_hwtest_android /data/local/tmp/
adb shell chmod +x /data/local/tmp/wiistero_hwtest_android
adb shell /data/local/tmp/wiistero_hwtest_android --host <PC LAN address> --port 7777
```

* The orchestrator must be started with `--lan-ip <PC LAN address>` (the same address): the relays and the control port are reached through it. The emulator reaches the PC's LAN address through its NAT like any other host, so this works for emulators too.
* No CA file is needed: the agent uses Android's own trust store for `--public`. `--ca-file <pem>` overrides it.
* Output goes to the terminal and to logcat (`adb logcat -s wiistero-hwtest`). Ctrl-C stops the agent.
* `scripts/android_interop.sh <core checkout> <dir with the binary>` does all of this against whatever `adb` sees (this is what `.github/workflows/emulator.yml` runs in an emulator):

  ```sh
  scripts/android_interop.sh ../wiistero build-android-x86_64/tests/hardware --quick --both-directions --public
  ```

  An x86_64 emulator needs the `android-x86_64` build; a phone needs `android-arm64-v8a` (or `armeabi-v7a` on a 32-bit device).

### iOS (simulator)

The simulator shares the Mac's network, so the whole run is on one Mac (the app is `wiistero_hwtest_ios.app`, from the `wiistero-hwtest-ios-arm64-sim` / `-x64-sim` artifacts, already ad-hoc signed):

```sh
node run-hardware.mjs --lan-ip 127.0.0.1 --quick --both-directions                      # in the core repository, tests/hardware
unzip wiistero_hwtest_ios.app.zip
xcrun simctl boot "iPhone 16"                                                           # any iOS 13+ simulator; skip if one is booted
xcrun simctl install booted wiistero_hwtest_ios.app
SIMCTL_CHILD_WIISTERO_HOST=127.0.0.1 xcrun simctl launch --console booted org.wiistero.hwtest
```

### iOS (device)

Sign the app for your device ([ios.md](ios.md#building)), install it, and tell it where the orchestrator is, first match wins:

1. a launch argument: `--host <PC LAN address> --port 7777 [--ca-file <path>] [--update-ms <n>]` (Xcode scheme arguments, or `xcrun devicectl device process launch … -- --host …`),
2. the `WIISTERO_HOST` / `WIISTERO_PORT` environment variables,
3. `hwtest.ini` in the app's Documents folder (Finder / the Files app show it: file sharing is on), the same format the consoles use:

   ```ini
   host=192.168.1.50                         # the PC running run-hardware.mjs
   port=7777
   ca=/path/to/cacert.pem                    # optional: the library embeds Mozilla's roots
   update-ms=0                               # optional
   ```

Run the orchestrator with `--lan-ip <that address>`, accept the **Local Network** prompt the first time, and keep the app in the foreground (it keeps the screen awake). Results appear on screen, in the unified log
(`NSLog`, tag `wiistero-hwtest`) and in `Documents/hwtest.log`.

## Troubleshooting

| Symptom | Likely cause |
| --- | --- |
| the agent keeps printing `connect failed` | wrong `--host`, PC firewall, or the device and PC are on different subnets / Wi-Fi client isolation. (An emulator's `127.0.0.1` is the emulator itself: use the PC's LAN address) |
| agent connects, scenario times out before `SELF` | the PC's firewall blocks the device from the relay port; allow `node` on private networks |
| `RELAY … connected` but no peer joins | clock far off and the relay does not send a `Date` header (use `--fix-clock` or `clock.offsetSeconds`) |
| `peer-connect-failed … configure TURN` | the two devices cannot reach each other over UDP (AP isolation, VPN, an emulator behind two NATs); try the same Wi-Fi, a real device, or TURN |
| `--public` scenarios fail with `relay-failed` | a stale CA bundle (iOS: the embedded one; pass a newer `ca=`), or the device clock is far off (certificate validity) |
| iOS: LAN peers never connect, WAN peers do | the Local Network permission was refused or the Info.plist has no `NSLocalNetworkUsageDescription`; Settings › Privacy & Security › Local Network |
| iOS: the agent stops when the screen locks | iOS suspends background apps and closes their sockets: keep the app in the foreground |

## Release-gate checklist

Record the results of your run (copy into the pull request / release notes):

- [ ] `nostr` scenarios pass (trickle, non-trickle, password), both offer directions (`--both-directions`)
- [ ] `mqtt` scenarios pass (same set)
- [ ] `--public` passes (default relays, wss:// verification, no `verifyPeer=false`)
- [ ] browser ↔ device on the LAN (`--manual`)
- [ ] STUN-only across two networks (`--manual --public`, the phone on mobile data)
- [ ] TURN-assisted (`--turn-url … --relay-only`)
- [ ] `--bench`: record `pbkdf2_600k_ms` and the memory figures
- [ ] a 10-minute soak: leave `--manual` running, confirm nothing crashed and memory (`--bench` after) did not grow

Done so far: the first three, on an API 34 x86_64 emulator (`--quick`, without the password scenarios), Android only.

## Building the test apps

Android (NDK installed, [android.md](android.md#building)):

```sh
cmake -S . -B build-android-arm64-v8a -G Ninja -DCMAKE_TOOLCHAIN_FILE=toolchains/AndroidToolchain.cmake -DANDROID_ABI=arm64-v8a -DCMAKE_BUILD_TYPE=Release
cmake --build build-android-arm64-v8a -j
# result: build-android-arm64-v8a/tests/hardware/wiistero_hwtest_android
```

iOS (Xcode installed, [ios.md](ios.md#building)):

```sh
cmake -S . -B build-ios-arm64-sim -G Ninja -DCMAKE_TOOLCHAIN_FILE=toolchains/AppleMobileToolchain.cmake -DWIISTERO_APPLE_TARGET=ios-arm64-sim -DCMAKE_BUILD_TYPE=Release
cmake --build build-ios-arm64-sim -j
codesign --force --sign - build-ios-arm64-sim/tests/hardware/wiistero_hwtest_ios.app
```

The scripted scenarios (`agent.hpp`) come from the Wiistero core, fetched at the tag in `core.lock` (or `-DWIISTERO_CORE_DIR=<checkout>`).

## Running it without a device

* **Desktop agent** (`wiistero_hwtest_agent`, built from the Wiistero core repository's normal build): rehearses the whole orchestrator protocol.
* **Android emulator**: an x86_64 AVD (`google_apis` image, API 34 was used) boots headless on a machine with hardware virtualisation (WHPX, Hyper-V, KVM); `emulator.yml` does it on a GitHub runner.
* **iOS simulator**: see above.
