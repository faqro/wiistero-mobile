# wiistero-mobile

**Wiistero for Android and Apple mobile (iOS, tvOS, visionOS).** This repository holds the two mobile [platform modules](https://github.com/faqro/wiistero/blob/main/docs/platforms.md)
for [Wiistero](https://github.com/faqro/wiistero), the Trystero 0.27.0 wire-protocol networking library for games, plus the toolchain files,
the example apps, the device test apps and the packaging (per-ABI/per-slice packs, an Android Prefab AAR and an iOS xcframework). Both
families are built and released **together**, from one codebase, automatically.

The Wiistero core itself is not in this repository: it is pulled in at the version pinned in [`core.lock`](core.lock) (a git URL plus a tag).

| Target | Platform module | Toolchain | Output |
| --- | --- | --- | --- |
| `android-arm64-v8a`, `android-armeabi-v7a`, `android-x86_64`, `android-x86` | [`platforms/android`](platforms/android) | Android NDK r27 (LTS), API level 24+ | a pack per ABI, and the Prefab `.aar` with all four |
| `ios-arm64`, `ios-arm64-sim`, `ios-x64-sim` | [`platforms/apple-mobile`](platforms/apple-mobile) | Xcode, iOS 13+ | a pack per slice, and `Wiistero.xcframework` |
| `tvos-*`, `visionos-*` | [`platforms/apple-mobile`](platforms/apple-mobile) | Xcode | experimental: the module builds for them, CI does not |

Status: **Android** builds with the complete WebRTC stack and **passed the interoperability scenarios against unmodified Trystero 0.27.0**
in an API 34 emulator (Nostr and MQTT, trickle and non-trickle, both offer directions, and the public `wss://` relays verified against
Android's own trust store): [docs/android.md](docs/android.md). It has **not** been tested on a physical device yet.
**iOS** is written, but no macOS machine has built it yet: the first run of the `apple` CI jobs is its first build, and it has not run in the
simulator or on a device: [docs/ios.md](docs/ios.md).

## Use it in a game

**Pre-built (recommended): nothing is compiled except your game.** Every release of this repository publishes a pack per target as a GitHub
release asset, tagged with the same version as the core release it was built against (`v0.27.0a7`).

```cmake
include(cmake/WiisteroFetch.cmake)       # one file, from the core repository at the tag you use; copy it into your project
wiistero_use_prebuilt(TARGET android-arm64-v8a TAG v0.27.0a7 GIT https://github.com/faqro/wiistero-mobile)   # or ios-arm64, ...
target_link_libraries(mygame PRIVATE wiistero::wiistero)
```

Configure your game with the platform toolchain (`-DCMAKE_TOOLCHAIN_FILE=<this repository>/toolchains/AndroidToolchain.cmake` or
`AppleMobileToolchain.cmake`, or the NDK's / Xcode's own). Details, every variant and troubleshooting: [docs/using.md](docs/using.md).

* **Android Studio / Gradle:** `wiistero-<version>-android.aar` is a Prefab package: `buildFeatures { prefab true }`, then `find_package(wiistero REQUIRED CONFIG)` in your CMake.
* **Xcode:** drag `Wiistero.xcframework` into your target (device and simulator slices; `#include <wiistero/wiistero.hpp>` just works).

**From source** (when you need to change something): `FetchContent` this repository at a tag with the platform toolchain, or build it in a
checkout:

```sh
export ANDROID_NDK_HOME=$ANDROID_HOME/ndk/27.2.12479018
cmake -S . -B build-android -DCMAKE_TOOLCHAIN_FILE=toolchains/AndroidToolchain.cmake -DANDROID_ABI=arm64-v8a -DCMAKE_BUILD_TYPE=Release
cmake --build build-android -j                              # library, example and device test app
cmake --build build-android --target wiistero_pack          # the same pack the release publishes

cmake -S . -B build-ios -DCMAKE_TOOLCHAIN_FILE=toolchains/AppleMobileToolchain.cmake -DWIISTERO_APPLE_TARGET=ios-arm64 -DCMAKE_BUILD_TYPE=Release
cmake --build build-ios -j
```

Pass `-DWIISTERO_CORE_DIR=../wiistero` to build against a local checkout of the core instead of the pinned tag.

## Repository layout

```
CMakeLists.txt, cmake/WiisteroCore.cmake   picks the platform from the toolchain, adds the core (core.lock or WIISTERO_CORE_DIR)
core.lock                                  the core version this repository builds against (git URL + tag)
VERSION                                    this repository's release version (= the core's, plus an optional -pK)
toolchains/                                AndroidToolchain.cmake (NDK wrapper), AppleMobileToolchain.cmake (iOS/tvOS/visionOS slices)
platforms/android                          the Android module: the hosted module's BSD sockets (shared from the core) + the system CA directory
platforms/apple-mobile                     the Apple module: the same sockets + an embedded CA bundle, wiistero_apple_package() for app bundles
examples/basic-room                        a minimal room: an adb executable for Android, a UIKit app for Apple
tests/hardware                             the device test apps (the scenarios and the PC-side orchestrator are in the core repository)
scripts/                                   latest_core_tag.py (core-bump), make_aar.py, make_xcframework.sh, android_interop.sh
docs/                                      android.md, ios.md, hardware-testing.md, using.md
.github/workflows                          ci (path-filtered), build (reusable), core-bump, release, emulator
```

## Automatic builds

* `ci.yml` is path-filtered: the four Android jobs run only when the Android module (or something both share) changes, the three Apple
  jobs likewise. Android builds on Linux runners with the pinned NDK, Apple on macOS runners.
* `core-bump.yml` follows the core: when a new core release appears it pushes a branch updating `core.lock` and `VERSION`, **builds every Android
  ABI and Apple slice on it (the only place the mobile targets are built for a core change; the core's own CI builds none)**, and only if all builds pass opens a
  pull request and merges it. That only updates this repository; it does not publish a release. `ci.yml` skips the bump branch and the commit that merges it.
* `release.yml` runs **only when you publish a GitHub release** here (or start it by hand for an existing release tag): create a release whose tag
  is `v<VERSION>` (for example `v0.27.0a7`; mark a/b/rc versions as pre-releases) and the workflow builds every target at that tag and attaches
  the attested packs, the AAR and the xcframework to it. It never creates a release itself. A platform-only fix is released by setting `VERSION` to
  `<core version>-p<K>` and releasing that tag.
* `emulator.yml` (on demand and nightly, not a required check) runs the interoperability scenarios on an Android emulator against Trystero.

How all of this fits together, and the one-time repository setup: the core's [docs/ci.md](https://github.com/faqro/wiistero/blob/main/docs/ci.md).

## Contributing

A mobile-adjacent platform for another toolchain family (a different engine runtime, WebAssembly) belongs in its own repository; a platform module
needs the contract in the core's [docs/platforms.md](https://github.com/faqro/wiistero/blob/main/docs/platforms.md#writing-a-platform-module), a
`CMakeLists.txt` like this one's, and the workflow files above; nothing has to be registered with the core.

## License

MIT, see [LICENSE](LICENSE). Dependencies fetched at build time: mbedTLS (Apache-2.0), libdatachannel (MPL-2.0) with libjuice (MPL-2.0),
usrsctp (BSD) and plog (MIT); on Apple platforms a copy of Mozilla's root certificate list (MPL-2.0) is embedded (see [docs/ios.md](docs/ios.md)).
