# Apple mobile toolchain: iOS (and, experimentally, tvOS and visionOS), device and simulator slices, with Xcode's clang.
# Needs macOS with Xcode. Pass it on the command line (it must be known before project()):
#
#   cmake -S . -B build-ios-arm64 -DCMAKE_TOOLCHAIN_FILE=toolchains/AppleMobileToolchain.cmake -DWIISTERO_APPLE_TARGET=ios-arm64
#
# WIISTERO_APPLE_TARGET is the pack target id (docs/platforms/ios.md in the Wiistero core repository):
#
#   ios-arm64          iPhone / iPad                      tvos-arm64           Apple TV            visionos-arm64      Apple Vision Pro
#   ios-arm64-sim      simulator on Apple silicon         tvos-arm64-sim                           visionos-arm64-sim
#   ios-x64-sim        simulator on Intel                 tvos-x64-sim
#
# WIISTERO_APPLE_DEPLOYMENT_TARGET overrides the minimum OS version (iOS and tvOS 13.0, visionOS 1.0).
# The generator is the caller's choice: Unix Makefiles and Ninja build the libraries and unsigned app bundles; the Xcode generator
# works too. Signing is off (CMAKE_XCODE_ATTRIBUTE_CODE_SIGNING_ALLOWED) so that try_compile() and CI need no signing identity;
# -DWIISTERO_APPLE_CODE_SIGNING=ON with the Xcode generator and your team turns it on for a device app (docs/platforms/ios.md in the Wiistero core repository).

if(NOT WIISTERO_APPLE_TARGET)
    set(WIISTERO_APPLE_TARGET ios-arm64)
endif()

if(WIISTERO_APPLE_TARGET MATCHES "^(ios|tvos|visionos)-(arm64|arm64-sim|x64-sim)$")
    set(_family "${CMAKE_MATCH_1}")
    set(_slice "${CMAKE_MATCH_2}")
else()
    message(FATAL_ERROR "WIISTERO_APPLE_TARGET='${WIISTERO_APPLE_TARGET}': expected ios-arm64, ios-arm64-sim, ios-x64-sim, "
                        "tvos-arm64, tvos-arm64-sim, tvos-x64-sim, visionos-arm64 or visionos-arm64-sim")
endif()
if(_family STREQUAL "visionos" AND _slice STREQUAL "x64-sim")
    message(FATAL_ERROR "visionOS has no Intel slice: use visionos-arm64 or visionos-arm64-sim")
endif()

if(_family STREQUAL "ios")
    set(CMAKE_SYSTEM_NAME iOS)
    set(_sdk iphoneos)
    set(_default_minimum 13.0)
elseif(_family STREQUAL "tvos")
    set(CMAKE_SYSTEM_NAME tvOS)
    set(_sdk appletvos)
    set(_default_minimum 13.0)
else()
    set(CMAKE_SYSTEM_NAME visionOS)
    set(_sdk xros)
    set(_default_minimum 1.0)
endif()

if(_slice STREQUAL "arm64")
    set(_arch arm64)
else()
    # Simulator SDK names: iphonesimulator, appletvsimulator, xrsimulator.
    if(_family STREQUAL "ios")
        set(_sdk iphonesimulator)
    elseif(_family STREQUAL "tvos")
        set(_sdk appletvsimulator)
    else()
        set(_sdk xrsimulator)
    endif()
    if(_slice STREQUAL "arm64-sim")
        set(_arch arm64)
    else()
        set(_arch x86_64)
    endif()
endif()

set(CMAKE_OSX_SYSROOT "${_sdk}" CACHE STRING "")
set(CMAKE_OSX_ARCHITECTURES "${_arch}" CACHE STRING "")
if(NOT WIISTERO_APPLE_DEPLOYMENT_TARGET)
    set(WIISTERO_APPLE_DEPLOYMENT_TARGET "${_default_minimum}")
endif()
set(CMAKE_OSX_DEPLOYMENT_TARGET "${WIISTERO_APPLE_DEPLOYMENT_TARGET}" CACHE STRING "")

option(WIISTERO_APPLE_CODE_SIGNING "Let the Xcode generator sign (pass your team with -DCMAKE_XCODE_ATTRIBUTE_DEVELOPMENT_TEAM=<id>)" OFF)
if(NOT WIISTERO_APPLE_CODE_SIGNING)
    set(CMAKE_XCODE_ATTRIBUTE_CODE_SIGNING_ALLOWED NO)
    set(CMAKE_XCODE_ATTRIBUTE_CODE_SIGNING_REQUIRED NO)
endif()
# Dependencies probe the platform with try_compile(): hand them the settings.
list(APPEND CMAKE_TRY_COMPILE_PLATFORM_VARIABLES WIISTERO_APPLE_TARGET WIISTERO_APPLE_DEPLOYMENT_TARGET)
