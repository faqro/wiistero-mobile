# wiistero-mobile

Android and Apple mobile (iOS, tvOS, visionOS) platform modules for [Wiistero](https://github.com/faqro/wiistero), the Trystero 0.27.0 wire-protocol networking library for games.

This repository holds code only: the two platform modules, the toolchain files, an example app and a device test app per platform, the packaging scripts (a Prefab `.aar`, an `.xcframework`), and the
workflows that build and release them. Both families are built and released **together**, at the same version as the Wiistero core release they were built against (pinned in [`core.lock`](core.lock)).

**Documentation lives in the Wiistero core repository.**

| Target | Module | Toolchain | Docs |
| --- | --- | --- | --- |
| `android-arm64-v8a`, `android-armeabi-v7a`, `android-x86_64`, `android-x86` | [`platforms/android`](platforms/android) | Android NDK r27, API 24+ | [Android](https://github.com/faqro/wiistero/blob/main/docs/platforms/android.md) |
| `ios-arm64`, `ios-arm64-sim`, `ios-x64-sim` (tvOS and visionOS experimental) | [`platforms/apple-mobile`](platforms/apple-mobile) | Xcode, iOS 13+ | [iOS, tvOS, visionOS](https://github.com/faqro/wiistero/blob/main/docs/platforms/ios.md) |

* Using Wiistero in an Android or iOS app: [Installation](https://github.com/faqro/wiistero/blob/main/docs/getting-started/installation.md) and the platform pages above.
* Building this repository, testing on a device, and publishing releases: [Platform development](https://github.com/faqro/wiistero/blob/main/docs/platform-development/README.md).

## Quick start

* **Android Studio / Gradle:** add `wiistero-<version>-android.aar` from the release, enable Prefab (`buildFeatures { prefab = true }`) and `find_package(wiistero REQUIRED CONFIG)`.
* **Xcode:** drag `Wiistero.xcframework` into your target (*Do Not Embed*) and `#include <wiistero/wiistero.hpp>` from Objective-C++ or C++.
* **CMake:**

  ```cmake
  include(cmake/WiisteroFetch.cmake)        # from the Wiistero core repository, at the tag you use
  wiistero_use_prebuilt(TARGET android-arm64-v8a GIT https://github.com/faqro/wiistero-mobile TAG v0.27.0a7)   # or ios-arm64, ...
  target_link_libraries(mygame PRIVATE wiistero::wiistero)
  ```

## Building here

```sh
export ANDROID_NDK_HOME=$ANDROID_HOME/ndk/27.2.12479018
cmake -S . -B build-android -G Ninja -DCMAKE_TOOLCHAIN_FILE=toolchains/AndroidToolchain.cmake -DANDROID_ABI=arm64-v8a -DCMAKE_BUILD_TYPE=Release
cmake --build build-android -j
cmake --build build-android --target wiistero_pack

cmake -S . -B build-ios -G Ninja -DCMAKE_TOOLCHAIN_FILE=toolchains/AppleMobileToolchain.cmake -DWIISTERO_APPLE_TARGET=ios-arm64 -DCMAKE_BUILD_TYPE=Release
cmake --build build-ios -j
```

Add `-DWIISTERO_CORE_DIR=../wiistero` to build against a local checkout of the core instead of the tag in `core.lock`.

## Layout

```
core.lock, VERSION                           the pinned core and this repository's version
toolchains/                                  AndroidToolchain.cmake (NDK wrapper), AppleMobileToolchain.cmake (iOS/tvOS/visionOS slices)
platforms/android, apple-mobile              the platform modules
examples/basic-room, tests/hardware          the example and device test apps
scripts/                                     make_aar.py, make_xcframework.sh, android_interop.sh, latest_core_tag.py
.github/workflows                            ci, build, core-bump, release, emulator
```

## License

MIT, see [LICENSE](LICENSE). Dependencies fetched at build time: mbedTLS (Apache-2.0), libdatachannel (MPL-2.0) with libjuice (MPL-2.0), usrsctp (BSD) and plog (MIT); on Apple platforms a copy of
Mozilla's root certificate list (MPL-2.0) is embedded ([iOS](https://github.com/faqro/wiistero/blob/main/docs/platforms/ios.md#trust-store)).
