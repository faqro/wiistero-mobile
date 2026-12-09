# Android platform module (NDK): see the core's cmake/wiistero_platform.cmake for the module contract.
# Toolchain: toolchains/AndroidToolchain.cmake (the NDK's android.toolchain.cmake with this repository's defaults); Gradle's
# externalNativeBuild and Android Studio pass the NDK toolchain themselves, which works as well.
if(NOT ANDROID)
    message(FATAL_ERROR "The android module builds with the NDK: -DCMAKE_TOOLCHAIN_FILE=<wiistero-mobile>/toolchains/AndroidToolchain.cmake "
                        "(docs/platforms/android.md in the Wiistero core repository)")
endif()

set(WIISTERO_ANDROID_DIR "${CMAKE_CURRENT_LIST_DIR}")
# Android is POSIX: the sockets are the hosted module's, shared from the core (the uwp module does the same with Winsock).
set(WIISTERO_PLATFORM_SOURCES
    ${WIISTERO_ANDROID_DIR}/platform_android.cpp
    ${WIISTERO_ANDROID_DIR}/trust_android.cpp
    ${WIISTERO_CORE_DIR}/platforms/hosted/net_posix.cpp)
# Android binaries run on a device or an emulator, never on the build machine.
set(WIISTERO_PLATFORM_HOST_RUNNABLE OFF)

# libjuice enumerates interfaces with getifaddrs(), which bionic provides from API level 24.
if(ANDROID_PLATFORM_LEVEL AND ANDROID_PLATFORM_LEVEL LESS 24)
    message(FATAL_ERROR "Wiistero on Android needs API level 24 or newer (ANDROID_PLATFORM=android-24), not ${ANDROID_PLATFORM_LEVEL}: "
                        "libjuice uses getifaddrs()")
endif()

function(wiistero_platform_configure target)
    target_compile_definitions(${target} PUBLIC WIISTERO_PLATFORM_ANDROID=1)
endfunction()

# What a pre-built pack of this module carries (the core's cmake/WiisteroPack.cmake reads these).
set(WIISTERO_PLATFORM_PACK_COMPILE_DEFINITIONS WIISTERO_PLATFORM_ANDROID=1)
