cmake_minimum_required(VERSION 3.21)

# Release version: <trystero-version><stage><N>[-p<K>] (see docs/reference/versioning.md in the core repository).
file(STRINGS "${CMAKE_CURRENT_SOURCE_DIR}/VERSION" WIISTERO_MOBILE_VERSION_STRING LIMIT_COUNT 1)
string(STRIP "${WIISTERO_MOBILE_VERSION_STRING}" WIISTERO_MOBILE_VERSION_STRING)
if(NOT WIISTERO_MOBILE_VERSION_STRING MATCHES "^([0-9]+\\.[0-9]+\\.[0-9]+)(a|b|rc|r)[0-9]+(-p[0-9]+)?$")
    message(FATAL_ERROR "VERSION: '${WIISTERO_MOBILE_VERSION_STRING}' is not <trystero-version><stage><N>[-p<K>]")
endif()
project(wiistero_mobile VERSION ${CMAKE_MATCH_1} LANGUAGES C CXX
        DESCRIPTION "Wiistero platform modules for Android and Apple mobile (iOS, tvOS, visionOS)")

set(WIISTERO_MOBILE_IS_TOP_LEVEL OFF)
if(CMAKE_SOURCE_DIR STREQUAL CMAKE_CURRENT_SOURCE_DIR)
    set(WIISTERO_MOBILE_IS_TOP_LEVEL ON)
endif()

# Which platform: from the toolchain (toolchains/AndroidToolchain.cmake and the NDK's own android.toolchain.cmake set ANDROID;
# toolchains/AppleMobileToolchain.cmake sets CMAKE_SYSTEM_NAME to iOS, tvOS or visionOS), or forced with
# -DWIISTERO_MOBILE_PLATFORM=android|ios|tvos|visionos.
set(WIISTERO_MOBILE_PLATFORM "" CACHE STRING "Platform to build: android, ios, tvos or visionos (default: from the toolchain)")
if(NOT WIISTERO_MOBILE_PLATFORM)
    if(ANDROID)
        set(WIISTERO_MOBILE_PLATFORM "android")
    elseif(CMAKE_SYSTEM_NAME STREQUAL "iOS")
        set(WIISTERO_MOBILE_PLATFORM "ios")
    elseif(CMAKE_SYSTEM_NAME STREQUAL "tvOS")
        set(WIISTERO_MOBILE_PLATFORM "tvos")
    elseif(CMAKE_SYSTEM_NAME STREQUAL "visionOS")
        set(WIISTERO_MOBILE_PLATFORM "visionos")
    else()
        message(FATAL_ERROR "wiistero-mobile builds for Android or an Apple mobile OS. Configure with "
                            "-DCMAKE_TOOLCHAIN_FILE=<wiistero-mobile>/toolchains/AndroidToolchain.cmake or "
                            "AppleMobileToolchain.cmake (docs/getting-started/installation.md in the core repository).")
    endif()
endif()
if(WIISTERO_MOBILE_PLATFORM STREQUAL "android")
    set(WIISTERO_MOBILE_MODULE "android")
elseif(WIISTERO_MOBILE_PLATFORM MATCHES "^(ios|tvos|visionos)$")
    set(WIISTERO_MOBILE_MODULE "apple-mobile")
else()
    message(FATAL_ERROR "Unknown platform '${WIISTERO_MOBILE_PLATFORM}': expected android, ios, tvos or visionos")
endif()

# The pack target id of this configuration (docs/reference/packs.md in the core): android-<abi>, ios-arm64, ios-arm64-sim, ...
if(WIISTERO_MOBILE_PLATFORM STREQUAL "android")
    set(WIISTERO_MOBILE_TARGET "android-${ANDROID_ABI}")
else()
    set(WIISTERO_MOBILE_TARGET "${WIISTERO_APPLE_TARGET}")
endif()
message(STATUS "Wiistero mobile: platform ${WIISTERO_MOBILE_PLATFORM}, pack target ${WIISTERO_MOBILE_TARGET}")

# The core builds with one of our modules. WIISTERO_PLATFORM stays the name the core reports ("android", "ios").
set(WIISTERO_MOBILE_DIR "${CMAKE_CURRENT_SOURCE_DIR}")
set(WIISTERO_MOBILE_PLATFORMS_DIR "${CMAKE_CURRENT_SOURCE_DIR}/platforms")
set(WIISTERO_PLATFORM "${WIISTERO_MOBILE_PLATFORM}" CACHE STRING "" FORCE)
set(WIISTERO_PLATFORM_MODULE_DIR "${WIISTERO_MOBILE_PLATFORMS_DIR}/${WIISTERO_MOBILE_MODULE}" CACHE PATH "" FORCE)

# Mobile builds do not run on the build machine: no host tests, tools or rehearsal agent in the core part of the build.
set(WIISTERO_BUILD_TESTS OFF CACHE BOOL "" FORCE)
set(WIISTERO_BUILD_TOOLS OFF CACHE BOOL "" FORCE)
set(WIISTERO_BUILD_EXAMPLES OFF CACHE BOOL "" FORCE)
set(WIISTERO_BUILD_HARDWARE_TEST OFF CACHE BOOL "" FORCE)

include(cmake/WiisteroCore.cmake)
wiistero_mobile_add_core()

# The core builds as C++17 (set in its own directory); the examples and test apps here include its headers, which need it too.
# Apple's clang defaults to an older standard, the NDK's to C++17.
set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_CXX_EXTENSIONS OFF)

option(WIISTERO_MOBILE_BUILD_EXAMPLES "Build the mobile examples" ${WIISTERO_MOBILE_IS_TOP_LEVEL})
option(WIISTERO_MOBILE_BUILD_HARDWARE_TEST "Build the mobile hardware test app" ${WIISTERO_MOBILE_IS_TOP_LEVEL})

if(WIISTERO_MOBILE_BUILD_EXAMPLES)
    add_subdirectory(examples)
endif()
if(WIISTERO_MOBILE_BUILD_HARDWARE_TEST)
    add_subdirectory(tests/hardware)
endif()
