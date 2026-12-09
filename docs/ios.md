# iOS, tvOS and visionOS port

The Apple mobile backend is a self-contained platform module, `platforms/apple-mobile/`, implementing the Platform SPI
(`include/wiistero/spi/platform.h` in the Wiistero core); everything else is the same shared core the other platforms use, which this
repository builds against the version pinned in `core.lock`. It builds with **Xcode** for **iOS 13+** (device and simulator); tvOS 13+ and
visionOS 1+ use the same module. See [platforms.md](https://github.com/faqro/wiistero/blob/main/docs/platforms.md) for how the modules fit together,
[android.md](android.md) for the Android half of this repository and [using.md](using.md) for how to use Wiistero in a game.

## Status (read this first)

| Piece | State |
| --- | --- |
| Protocol, crypto, signaling, actions, room logic | Shared with every platform: **verified** on desktop against Trystero 0.27.0 (the core's CI also builds and tests it on macOS) |
| Build for iOS (`ios-arm64`, `ios-arm64-sim`, `ios-x64-sim`) | **Written, not yet built.** No macOS machine has run these builds: the `apple` CI jobs (macOS runners) are their first build. Expect to fix compile or link problems on that first run |
| Platform layer (`platforms/apple-mobile/`): BSD sockets, embedded CA bundle | **Not run.** The sockets are the hosted module's, which the core's CI runs on macOS; the trust store is new |
| WebRTC engine on iOS (libdatachannel + libjuice + usrsctp + mbedTLS) | **Not built.** The same libraries run on macOS (core CI); an iOS build of them is untried here |
| Example app, hardware test app (UIKit) | **Not compiled or run** |
| tvOS, visionOS | **Experimental**: the toolchain file and the module accept them; CI does not build them |
| Real iPhones / iPads, the simulator | **Not tested.** The release gate ([hardware-testing.md](hardware-testing.md)) has not been run |

This page documents the intended behaviour; the status table is the truth. When the first CI run goes green, the simulator run in
[Testing](#testing) is the next gate.

## Building

Most apps should not build Wiistero at all: use the pre-built xcframework or pack ([using.md](using.md)). To build the library, the example and the
test app from this repository you need macOS with Xcode, CMake 3.21+ and Ninja (or Make):

```sh
cmake -S . -B build-ios-arm64 -G Ninja -DCMAKE_TOOLCHAIN_FILE=toolchains/AppleMobileToolchain.cmake \
      -DWIISTERO_APPLE_TARGET=ios-arm64 -DCMAKE_BUILD_TYPE=Release
cmake --build build-ios-arm64 -j
cmake --build build-ios-arm64 --target wiistero_pack          # the pack the release publishes
```

`WIISTERO_APPLE_TARGET` is the pack target id and selects one slice:

| Target | Runs on | SDK / architecture |
| --- | --- | --- |
| `ios-arm64` | iPhone, iPad | `iphoneos`, arm64 |
| `ios-arm64-sim` | simulator on Apple silicon | `iphonesimulator`, arm64 |
| `ios-x64-sim` | simulator on Intel | `iphonesimulator`, x86_64 |
| `tvos-arm64`, `tvos-arm64-sim`, `tvos-x64-sim` | Apple TV (experimental) | `appletvos` / `appletvsimulator` |
| `visionos-arm64`, `visionos-arm64-sim` | Apple Vision Pro (experimental, CMake 3.28+) | `xros` / `xrsimulator` |

The deployment target is 13.0 (visionOS 1.0); `-DWIISTERO_APPLE_DEPLOYMENT_TARGET=<version>` changes it. The Wiistero core is fetched at the tag in
`core.lock`; pass `-DWIISTERO_CORE_DIR=../wiistero` to build against a local core checkout instead.

`examples/basic-room/ios_main.mm` is built into `basic_room_ios.app` and the test app into `wiistero_hwtest_ios.app`. Both come from the
`wiistero_apple_package()` function the module defines (an `Info.plist` with the local-network usage description, the Foundation and UIKit
frameworks, ARC): use it for your own app target too. The apps are **unsigned**. Simulator builds run after an ad-hoc signature
(`codesign --force --sign - basic_room_ios.app`). A device build needs your identity: generate an Xcode project
(`-G Xcode -DWIISTERO_APPLE_CODE_SIGNING=ON -DCMAKE_XCODE_ATTRIBUTE_DEVELOPMENT_TEAM=<team id>`) or sign the bundle yourself.

The xcframework is assembled from the three iOS builds by `scripts/make_xcframework.sh` (the release workflow runs it): one merged static library
per variant (device, and one fat simulator library for Apple silicon and Intel) with the headers.

## Using Wiistero in an iOS app

1. **Xcode:** drag `Wiistero.xcframework` (from the release) into your target's *Frameworks, Libraries, and Embedded Content* (*Do Not Embed*: it is a static library) and
   `#include <wiistero/wiistero.hpp>` from Objective-C++ or C++ sources (a `.mm` file); the API is C++, not Swift.
2. **A pack with plain CMake** ([using.md](using.md)): `wiistero_use_prebuilt(TARGET ios-arm64 GIT https://github.com/faqro/wiistero-mobile TAG ...)` with the Apple toolchain.

The library is **static**: iOS does not allow an app to load code it did not ship, so Wiistero is linked into your app, not embedded as a dynamic framework.

What an app has to do:

* **Local network permission (iOS 14+).** WebRTC connects directly to peers, including peers on the same Wi-Fi. iOS asks the user before an app talks to local addresses and refuses silently when the Info.plist has no `NSLocalNetworkUsageDescription` (`wiistero_apple_package()` adds one; write your own text for a shipping app). A peer on the LAN that never connects is the typical symptom of a refused or missing permission.
* **Threads.** Create the `Client` once and call `client.update()` from one thread, for example the main thread on a `CADisplayLink` or `NSTimer` (see `examples/basic-room/ios_main.mm`); every callback then runs on that thread and can touch UIKit.
* **Identity.** Pass a path in the app's Documents or Application Support folder as `WiisteroConfig::identityPath` for a stable `userId` across launches.
* **Background.** iOS suspends an app soon after it leaves the foreground and closes its sockets: leave the room in `applicationDidEnterBackground:` and join again in `applicationWillEnterForeground:` (the example does the first). The library does not do it for you yet, see [Known gaps](#known-gaps).
* **Trust.** `wss://` relays are verified against the CA bundle embedded in the library, see below.

## Port notes

* **Sockets are the hosted module's.** iOS, tvOS and visionOS are Darwin with BSD sockets, so `platforms/apple-mobile/platform.cmake` compiles the core's
  `platforms/hosted/net_posix.cpp` (`poll()` for the connect timeout, `SO_NOSIGPIPE`) instead of copying it; the module adds the trust store, entropy (`arc4random_buf`) and the SPI table.
* **Trust store (`trust_apple_mobile.cpp`).** iOS gives apps no way to list the system's root certificates (`SecTrustCopyAnchorCertificates` is macOS only), so the module
  **embeds a CA bundle** at build time: `WIISTERO_APPLE_CA_BUNDLE` is `AUTO` (default: curl.se's copy of Mozilla's root list, downloaded when the build is configured, SHA-256 recorded in the pack's `NOTICE.txt`; pin it with
  `WIISTERO_APPLE_CA_BUNDLE_SHA256`), a path to a PEM file, or `NONE` (the app then sets `WiisteroConfig::tls.caBundlePem` itself, for example a bundle it downloads and keeps current). The bundle is the one limitation
  versus a system trust store: a root that Apple adds or revokes between your release and a user's launch is not seen. The better design is verifying through Security.framework (`SecTrustEvaluateWithError`), which also applies the system's trust
  policies and revocation; that needs a certificate-verification hook in the Platform SPI (the core's `DESIGNPLAN.md` lists `verify_certificate(chain)` among the SPI v2 groups) and is planned once the hook exists.
* **Pack contents.** The pack lists no frameworks to link: the library itself uses none (the core's hosted module links Security.framework and CoreFoundation on macOS only for its trust store). The first macOS build confirms it.

## Testing

The test app (`tests/hardware/ios_main.mm`, built into `wiistero_hwtest_ios.app`) is the Apple front end of the same agent code every other platform and the desktop
use (`agent.hpp` in the core repository's `tests/hardware/`): it connects out to the PC-side orchestrator (`tests/hardware/run-hardware.mjs` in the core repository), which runs
the interoperability scenarios against unmodified Trystero 0.27.0. The simulator shares the Mac's network, so on one Mac the whole run is:

```sh
# terminal 1, in the Wiistero core repository
cd tests/interop && npm install && cd ../hardware
node run-hardware.mjs --lan-ip 127.0.0.1 --quick --both-directions

# terminal 2, in this repository (the CI artifact wiistero-hwtest-ios-arm64-sim has the ad-hoc signed apps)
unzip wiistero_hwtest_ios.app.zip
xcrun simctl boot "iPhone 16"            # any iOS 13+ simulator; skip if one is booted
xcrun simctl install booted wiistero_hwtest_ios.app
SIMCTL_CHILD_WIISTERO_HOST=127.0.0.1 xcrun simctl launch --console booted org.wiistero.hwtest
```

On a device, give the app the PC's LAN address with a launch argument (`--host <ip>`), or with `hwtest.ini` in the app's Documents folder (file sharing is on: Finder or the Files app shows the folder),
and keep the app in the foreground. Procedure, options and the release-gate checklist: [hardware-testing.md](hardware-testing.md).

## Known gaps

* **Not built or run yet.** See the status table: the first macOS CI run, then the simulator run above, then a device, are the open steps.
* **No Swift API.** The library is C++; use it from Objective-C++ or C++ code. A Swift/Objective-C facade is planned.
* **Embedded CA bundle instead of the system trust policy** (see Port notes).
* **No lifecycle or network-change hooks.** The Platform SPI (v1) has no "the app is going to the background" or "the network changed" callback; the app leaves and re-joins rooms itself.
* **tvOS and visionOS** are experimental: nothing builds them in CI, and `wiistero_apple_package()` produces a UIKit app that is untested there.
* **Bitcode** is not produced (Xcode removed it).
