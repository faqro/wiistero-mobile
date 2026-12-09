# Android port

The Android backend is a self-contained platform module, `platforms/android/`, implementing the Platform SPI
(`include/wiistero/spi/platform.h` in the Wiistero core); everything else is the same shared core the other platforms use, which this
repository builds against the version pinned in `core.lock`. It uses the **Android NDK** (r27, an LTS release) and needs **API level 24**
(Android 7.0) or newer. See [platforms.md](https://github.com/faqro/wiistero/blob/main/docs/platforms.md) for how the modules fit together,
[ios.md](ios.md) for the Apple half of this repository and [using.md](using.md) for how to use Wiistero in a game.

## Status (read this first)

| Piece | State |
| --- | --- |
| Protocol, crypto, signaling, actions, room logic | Shared with every platform: **verified** on desktop against Trystero 0.27.0 |
| Build for Android (NDK r27c, API 24, `c++_static`) | **Builds** for `arm64-v8a`, `armeabi-v7a`, `x86_64` and `x86` (built locally on Windows with the NDK and Ninja; the `android` CI jobs and the release job build all four on Linux runners), WebRTC included. Output: a pack per ABI and the Prefab AAR |
| Platform layer (`platforms/android/`): BSD sockets, DNS, system trust store | **Runs** — verified in an **API 34 x86_64 emulator** |
| WebRTC engine on Android (libdatachannel + libjuice + usrsctp + mbedTLS) | **Runs and passes the interop scenarios in the emulator** against unmodified Trystero 0.27.0 (see below) |
| TLS (`wss://`) with certificate verification | **Verified in the emulator** against the real public Nostr relays and MQTT brokers, using Android's own CA directory (no bundle shipped) |
| Real Android **devices** | **Not tested.** The release gate ([hardware-testing.md](hardware-testing.md)) has not been run on a phone or tablet |
| Kotlin/Java facade, network-change and background hooks | **Not implemented**: see [Known gaps](#known-gaps) |

An emulator is a proxy, not a phone. It runs x86_64 code under hardware virtualisation behind a NAT, so it says nothing about ARM CPU speed
(PBKDF2 will be slower), Wi-Fi/cellular behaviour, battery optimisation or vendor-specific networking quirks. Items that are unverified are
listed in [Known gaps](#known-gaps).

## Testing

The device test agent (`tests/hardware/android_main.cpp`, built into `wiistero_hwtest_android`) is the Android front end of the same agent
code every other platform and the desktop use (`agent.hpp` in the core repository's `tests/hardware/`). It connects out to the PC-side
orchestrator (`tests/hardware/run-hardware.mjs` in the core repository), which runs the interoperability scenarios against unmodified Trystero
0.27.0. It is a plain native executable: `adb push` it and run it in `adb shell`, no APK. Procedure and options:
[hardware-testing.md](hardware-testing.md).

Verified in an **API 34 `google_apis` x86_64 emulator** (Windows host, WHPX), with the orchestrator on the same PC:

| Scenario | Result |
| --- | --- |
| nostr / mqtt × trickle / non-trickle, each in **both offer directions** (`--quick --both-directions`) | all pass: discovery, authenticated handshake, text / JSON / binary / metadata echo, broadcast, 300 KB and 200 KB chunked transfers, request/response, ping, disconnect detection; no warnings or errors from the library |
| Public Nostr relays and public MQTT brokers (library defaults, `wss://`, certificate verification on, **no CA file**: `--public`) | pass |
| `examples/basic-room` against the public relays | joins, connects the relays whose DNS names resolve, reports the dead ones |

The timing numbers of the emulator do not transfer to a device; run the scenarios (and `--bench`) on hardware.

## Building

Most games should not build Wiistero at all: use the pre-built pack or the AAR ([using.md](using.md)). To build the library, the example and
the device test app from this repository you need CMake 3.21+, Ninja and the NDK:

```sh
sdkmanager "ndk;27.2.12479018"
export ANDROID_NDK_HOME=$ANDROID_HOME/ndk/27.2.12479018       # or -DANDROID_NDK=<dir>
cmake -S . -B build-android-arm64-v8a -G Ninja -DCMAKE_TOOLCHAIN_FILE=toolchains/AndroidToolchain.cmake \
      -DANDROID_ABI=arm64-v8a -DCMAKE_BUILD_TYPE=Release
cmake --build build-android-arm64-v8a -j
```

`toolchains/AndroidToolchain.cmake` finds the NDK (`ANDROID_NDK`, `ANDROID_NDK_HOME`, `ANDROID_NDK_ROOT`, or the newest under
`$ANDROID_HOME/ndk`), then includes the NDK's own `android.toolchain.cmake` with these defaults: `ANDROID_PLATFORM=android-24`,
`ANDROID_STL=c++_static`, 16 KiB page alignment (`ANDROID_SUPPORT_FLEXIBLE_PAGE_SIZES`, which Google Play requires of apps that target Android 15+),
and **no debug information** (`-g0`: the NDK's default `-g` makes the libraries ten times larger; `-DWIISTERO_ANDROID_DEBUG_INFO=ON` keeps it).
Using the NDK toolchain directly (`-DCMAKE_TOOLCHAIN_FILE=$ANDROID_NDK_HOME/build/cmake/android.toolchain.cmake -DANDROID_ABI=... -DANDROID_PLATFORM=android-24`) works as well.

The Wiistero core is fetched at the tag in `core.lock`; pass `-DWIISTERO_CORE_DIR=../wiistero` to build against a local core checkout instead.
`examples/basic-room/android_main.cpp` is built into `build-android-*/examples/basic_room_android`, the test agent into
`build-android-*/tests/hardware/wiistero_hwtest_android`. On a **Windows** host use a native CMake (the `pip install cmake` one works), not the
MSYS2 build that ships with devkitPro, and quote `-D...=...cmake` arguments in PowerShell (it splits an unquoted argument at the dot).

## Using Wiistero in an Android app

Wiistero is a C++ library, and an Android app reaches it through the NDK: from your own JNI code, from a native-activity game, or from an engine
(Unity IL2CPP, Unreal, Godot, ...) that builds native code. There is no Kotlin/Java API in this repository yet.

1. **Gradle + Prefab** (an app with a CMake `externalNativeBuild`): add the AAR from the release, enable Prefab, and link the imported target:

   ```kotlin
   // app/build.gradle.kts
   android {
       ndkVersion = "27.2.12479018"                    // the NDK the library was built with
       defaultConfig { minSdk = 24; externalNativeBuild { cmake { arguments += "-DANDROID_STL=c++_static" } } }
       buildFeatures { prefab = true }
       externalNativeBuild { cmake { path = file("src/main/cpp/CMakeLists.txt") } }
   }
   dependencies { implementation(files("libs/wiistero-0.27.0a7-android.aar")) }   // or a flatDir repository
   ```

   (Built and linked with Gradle 8.9 and Android Gradle Plugin 8.5.2 for `arm64-v8a`.)

   ```cmake
   # app/src/main/cpp/CMakeLists.txt
   find_package(wiistero REQUIRED CONFIG)
   target_link_libraries(mylib PRIVATE wiistero::wiistero)
   ```

2. **A pack with plain CMake** ([using.md](using.md)): `wiistero_use_prebuilt(TARGET android-arm64-v8a GIT https://github.com/faqro/wiistero-mobile TAG ...)`.

The library is static and uses the NDK's `c++_static` runtime, so your native code must use `c++_static` as well (with `c++_shared` the two
runtimes would have separate state). Keep the whole app on one runtime.

What an app has to do:

* **Permissions.** `android.permission.INTERNET` (signaling over `wss://`/`ws://`, STUN and WebRTC UDP). `ACCESS_NETWORK_STATE` is not needed by Wiistero but is what you would use to react to network changes.
* **Cleartext.** Wiistero opens its own sockets, so Android's *network security configuration* (which only governs the Java HTTP stacks) does not apply; `ws://` works wherever the network lets it through.
* **Threads.** Create the `Client` once and call `client.update()` from one thread, for example the game loop or a `Handler`; every callback then runs on that thread. Do not call `update()` from the UI thread if your callbacks do heavy work.
* **Identity.** Pass a path under `Context.getFilesDir()` as `WiisteroConfig::identityPath` for a stable `userId` across launches.
* **Background.** Android freezes and kills background apps and Doze cuts the network: leave the room in `onStop()` and join again in `onStart()` (the library does not do it for you yet, see [Known gaps](#known-gaps)).

## Port notes

* **Sockets are the hosted module's.** Android is Linux with bionic, so `platforms/android/platform.cmake` compiles the core's
  `platforms/hosted/net_posix.cpp` (BSD sockets, `poll()` for the connect timeout, `MSG_NOSIGNAL`) instead of copying it; the module adds only the trust store and the SPI table.
* **API level 24.** libjuice enumerates interfaces with `getifaddrs()`, which bionic provides from API 24; the module refuses to configure for an earlier level.
* **Trust store (`trust_android.cpp`).** The system roots are a directory of PEM files: `/apex/com.android.conscrypt/cacerts` (Android 14+, updated through Google Play system updates), else `/system/etc/security/cacerts`. The module reads the files, keeps the `BEGIN`/`END CERTIFICATE` blocks (some files carry a text dump) and hands one PEM string to the core. Certificates a user installed are not trusted, as for any app targeting API 24+ by default; pass such a bundle in `WiisteroConfig::tls.caBundlePem`.
* **Entropy.** mbedTLS reads `/dev/urandom`, the kernel CSPRNG; the module adds no entropy source of its own.
* **16 KiB pages.** The toolchain wrapper enables NDK r27's flexible page size support, so the example and test executables (and a library you link from this repository) load on 16 KiB-page devices.

## Known gaps

* **No physical device run.** The release gate in [hardware-testing.md](hardware-testing.md) is still open for Android.
* **No Kotlin/Java facade.** Planned: a thin JNI wrapper and Kotlin API in the AAR. Until then use the C++ API from native code.
* **No network-change or lifecycle hooks.** The Platform SPI (v1) has no callback for "the network changed" or "the app is going to the background"; the plan is SPI v2 capabilities (`network_changed`, `BACKGROUND_SUSPEND`, see the core's `DESIGNPLAN.md`). Until then the app re-joins rooms itself after a connectivity change.
* **IPv6.** Wiistero connects to relays over whatever `getaddrinfo` returns; WebRTC candidates on IPv6-only networks (NAT64/DNS64 on some carriers) are untested.
* **Power.** The worker thread and the WebRTC stack are idle-friendly but not tuned for battery life; measure before shipping a battery-sensitive app.
