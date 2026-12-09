# Android toolchain: a thin wrapper around the NDK's own android.toolchain.cmake that finds the NDK and applies this repository's
# defaults. Pass it on the command line (it must be known before project()):
#
#   cmake -S . -B build-android-arm64-v8a -DCMAKE_TOOLCHAIN_FILE=toolchains/AndroidToolchain.cmake -DANDROID_ABI=arm64-v8a
#
# NDK: ANDROID_NDK, or the ANDROID_NDK_HOME / ANDROID_NDK_ROOT / ANDROID_NDK environment variables, or the newest
# $ANDROID_HOME/ndk/<version> (ANDROID_SDK_ROOT works as well). Everything below can be overridden with -D.
#
#   ANDROID_ABI        arm64-v8a (default), armeabi-v7a, x86_64 or x86
#   ANDROID_PLATFORM   android-24 (default): API level 24 is the minimum (getifaddrs, which libjuice needs, exists from API 24)
#   ANDROID_STL        c++_static (default); use c++_shared when your app has several native libraries (and ship libc++_shared.so)

if(NOT ANDROID_NDK)
    foreach(_var IN ITEMS ANDROID_NDK_HOME ANDROID_NDK_ROOT ANDROID_NDK)
        if(DEFINED ENV{${_var}} AND EXISTS "$ENV{${_var}}/build/cmake/android.toolchain.cmake")
            set(ANDROID_NDK "$ENV{${_var}}")
            break()
        endif()
    endforeach()
endif()
if(NOT ANDROID_NDK)
    foreach(_var IN ITEMS ANDROID_HOME ANDROID_SDK_ROOT)
        if(DEFINED ENV{${_var}} AND IS_DIRECTORY "$ENV{${_var}}/ndk")
            file(GLOB _ndks LIST_DIRECTORIES TRUE "$ENV{${_var}}/ndk/*")
            list(SORT _ndks COMPARE NATURAL ORDER DESCENDING)
            foreach(_ndk IN LISTS _ndks)
                if(EXISTS "${_ndk}/build/cmake/android.toolchain.cmake")
                    set(ANDROID_NDK "${_ndk}")
                    break()
                endif()
            endforeach()
        endif()
        if(ANDROID_NDK)
            break()
        endif()
    endforeach()
endif()
if(NOT ANDROID_NDK OR NOT EXISTS "${ANDROID_NDK}/build/cmake/android.toolchain.cmake")
    message(FATAL_ERROR "Android NDK not found. Install it (sdkmanager \"ndk;27.2.12479018\") and pass -DANDROID_NDK=<dir> or set "
                        "ANDROID_NDK_HOME (docs/platforms/android.md in the Wiistero core repository).")
endif()

if(NOT ANDROID_ABI)
    set(ANDROID_ABI arm64-v8a)
endif()
if(NOT ANDROID_PLATFORM)
    set(ANDROID_PLATFORM android-24)
endif()
if(NOT ANDROID_STL)
    set(ANDROID_STL c++_static)
endif()

# Android 15+ devices may use 16 KiB pages and Google Play requires native code aligned for them: NDK r27 needs this switch,
# r28 and later do it by default (it affects the shared libraries and executables linked from this repository).
if(NOT DEFINED ANDROID_SUPPORT_FLEXIBLE_PAGE_SIZES)
    set(ANDROID_SUPPORT_FLEXIBLE_PAGE_SIZES ON)
endif()

# The variables must reach CMake's try_compile() projects as well.
list(APPEND CMAKE_TRY_COMPILE_PLATFORM_VARIABLES ANDROID_NDK ANDROID_ABI ANDROID_PLATFORM ANDROID_STL)

include("${ANDROID_NDK}/build/cmake/android.toolchain.cmake")

# The NDK compiles with -g in every configuration, which makes the static libraries (and a pack) ten times larger. Debug info is
# off unless asked for; apps strip their native libraries anyway. -DWIISTERO_ANDROID_DEBUG_INFO=ON keeps it for symbolication.
option(WIISTERO_ANDROID_DEBUG_INFO "Keep the NDK's -g debug information" OFF)
if(NOT WIISTERO_ANDROID_DEBUG_INFO AND NOT CMAKE_C_FLAGS MATCHES "-g0")
    foreach(_lang IN ITEMS C CXX ASM)
        string(APPEND CMAKE_${_lang}_FLAGS " -g0")
    endforeach()
endif()
