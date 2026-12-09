# Using Wiistero on Android, iOS, tvOS and visionOS

The general guide (every option, the fetch helper, packs for other platforms) is the core's
[docs/using.md](https://github.com/faqro/wiistero/blob/main/docs/using.md). This page is the mobile-specific version.

You need CMake 3.21 or newer for CMake projects; the Android NDK r27 (`sdkmanager "ndk;27.2.12479018"`) for Android, Xcode on macOS for the Apple platforms.

## 1. A pre-built pack (recommended)

Packs are published for every release of this repository (tag `v<core version>`), one per target:

| Target | Asset | Contains |
| --- | --- | --- |
| `android-arm64-v8a`, `android-armeabi-v7a`, `android-x86_64`, `android-x86` | `wiistero-<version>-<target>.tar.xz` (+ `.pack.json`, `.sha256`) | headers, static libraries, `cmake/wiistero-config.cmake` |
| `ios-arm64`, `ios-arm64-sim`, `ios-x64-sim` | `wiistero-<version>-<target>.tar.xz` (+ `.pack.json`, `.sha256`) | the same |
| (all four ABIs) | `wiistero-<version>-android.aar` | a Prefab package, see below |
| (the iOS slices) | `wiistero-<version>-ios.xcframework.zip` | `Wiistero.xcframework`: device and simulator slices with headers |

### CMake game

```cmake
cmake_minimum_required(VERSION 3.21)
project(mygame LANGUAGES C CXX)                  # after -DCMAKE_TOOLCHAIN_FILE=.../AndroidToolchain.cmake (or AppleMobileToolchain.cmake)
set(CMAKE_CXX_STANDARD 17)

include(cmake/WiisteroFetch.cmake)               # copy cmake/WiisteroFetch.cmake from the Wiistero core at the tag you use
wiistero_use_prebuilt(TARGET android-arm64-v8a GIT https://github.com/faqro/wiistero-mobile TAG v0.27.0a7)   # or ios-arm64, ...

add_library(mygame SHARED game.cpp)              # an Android native library; an app target on Apple
target_link_libraries(mygame PRIVATE wiistero::wiistero)
```

The helper downloads `wiistero-0.27.0a7-android-arm64-v8a.pack.json` and the archive from
`https://github.com/faqro/wiistero-mobile/releases/download/v0.27.0a7/`, verifies the SHA-256, unpacks into your build directory and
calls `find_package`. Without the helper: download and unpack an asset by hand and use
`-DCMAKE_PREFIX_PATH=<unpacked pack>` with `find_package(wiistero 0.27 CONFIG REQUIRED)`.

**Android: the NDK's toolchain only looks for packages under its sysroot**, so a `CMAKE_PREFIX_PATH` alone is not enough: add
`-DCMAKE_FIND_ROOT_PATH=<unpacked pack>` as well (the core's fetch helper passes `NO_CMAKE_FIND_ROOT_PATH` to `find_package` from the next core release on; this repository's CI passes both).
Pick the pack of the ABI you build: configure once per ABI (`-DANDROID_ABI=...`), as Gradle's `externalNativeBuild` does.

The packs are static and use the NDK's `c++_static` runtime (`ANDROID_STL=c++_static`, the default of both the NDK and
`toolchains/AndroidToolchain.cmake`); on Apple platforms they link `libc++` like any Xcode project.

### Android Studio / Gradle: the Prefab AAR

`wiistero-<version>-android.aar` carries the four ABIs as one [Prefab](https://google.github.io/prefab/) package (the static libraries of each ABI merged into one `libwiistero.a`):

```kotlin
android {
    ndkVersion = "27.2.12479018"
    defaultConfig { minSdk = 24; externalNativeBuild { cmake { arguments += "-DANDROID_STL=c++_static" } } }
    buildFeatures { prefab = true }
    externalNativeBuild { cmake { path = file("src/main/cpp/CMakeLists.txt") } }
}
dependencies { implementation(files("libs/wiistero-0.27.0a7-android.aar")) }
```

(Verified with Gradle 8.9 and Android Gradle Plugin 8.5.2, `arm64-v8a`: the AAR's Prefab package is found by `find_package` and the app's native library links.)

```cmake
find_package(wiistero REQUIRED CONFIG)
target_link_libraries(mylib PRIVATE wiistero::wiistero)
```

### Xcode: the xcframework

Unzip `wiistero-<version>-ios.xcframework.zip` and add `Wiistero.xcframework` to your target (*Do Not Embed*: it is a static library). It contains the device slice
(arm64) and one fat simulator slice (arm64 + x86_64), with the headers, so `#include <wiistero/wiistero.hpp>` works from `.mm` and `.cpp` files. Add
`NSLocalNetworkUsageDescription` to your Info.plist ([ios.md](ios.md#using-wiistero-in-an-ios-app)).

### Pinning

Use a tag (`v0.27.0a7`), and add `SHA256 <hash>` (from the `.pack.json`, field `archive.sha256`) to make a moved tag a build error.
Without `TAG` the newest *stable* release is used; the current releases are alphas (`a` stage), so pin one. See the core's
[versioning.md](https://github.com/faqro/wiistero/blob/main/docs/versioning.md) for what `0.27.0r5` / `0.27.0a7` mean.

## 2. Build from source

For a game that must build the library itself (to change options or patch something):

```cmake
# -DCMAKE_TOOLCHAIN_FILE=<checkout of this repository>/toolchains/AndroidToolchain.cmake   (set on the command line: it must be known before project())
include(FetchContent)
FetchContent_Declare(wiistero GIT_REPOSITORY https://github.com/faqro/wiistero-mobile.git GIT_TAG v0.27.0a7)
FetchContent_MakeAvailable(wiistero)       # fetches the core pinned in core.lock, mbedTLS and libdatachannel, cross-compiles them
target_link_libraries(mygame PRIVATE wiistero::wiistero)
```

Because the toolchain file has to be known before `project()`, `FetchContent` cannot also be what delivers it: clone (or vendor) this
repository, or copy the toolchain file into your project. Under Gradle the NDK toolchain is passed for you and the module accepts it (it is selected from `ANDROID`).
On Apple platforms any invocation that sets `CMAKE_SYSTEM_NAME` to `iOS`, `tvOS` or `visionOS` plus the SDK, architecture and deployment target works; `toolchains/AppleMobileToolchain.cmake` does that for the ids in [ios.md](ios.md).
Build options: `WIISTERO_ANDROID_DEBUG_INFO` ([android.md](android.md#building)), `WIISTERO_APPLE_CA_BUNDLE` and its siblings ([ios.md](ios.md#port-notes)).

## 3. Build here, with or without a local core

```sh
git clone https://github.com/faqro/wiistero-mobile && cd wiistero-mobile
export ANDROID_NDK_HOME=$ANDROID_HOME/ndk/27.2.12479018
cmake -S . -B build-android -G Ninja -DCMAKE_TOOLCHAIN_FILE=toolchains/AndroidToolchain.cmake -DANDROID_ABI=arm64-v8a -DCMAKE_BUILD_TYPE=Release   # core fetched at the tag in core.lock
cmake --build build-android -j                          # library + examples/basic-room + tests/hardware
cmake --build build-android --target wiistero_pack      # stages the release pack (path: WIISTERO_PACK_STAGE_DIR in build-android/CMakeCache.txt)
```

(`-DCMAKE_TOOLCHAIN_FILE=toolchains/AppleMobileToolchain.cmake -DWIISTERO_APPLE_TARGET=ios-arm64` on a Mac.)

Developing the core and a mobile module together: clone both next to each other and add `-DWIISTERO_CORE_DIR=../wiistero`.
On a Windows host use a native CMake (not the MSYS2 one in devkitPro) and quote arguments that contain `.cmake` in PowerShell.

## Which one?

| | Pre-built pack / AAR / xcframework | From source |
| --- | --- | --- |
| Time to first build | seconds | minutes (mbedTLS, libdatachannel, usrsctp, libjuice cross-compiled, once per ABI or slice) |
| Reproducible | pinned by tag + SHA-256 | pinned by tag |
| Change Wiistero's build options | no (variants may be published) | yes |
