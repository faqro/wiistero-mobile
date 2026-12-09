# The mobile hardware-test apps. The scripted scenarios (agent.hpp), the orchestrator (run-hardware.mjs) and the Trystero
# interop harness live in the core repository (tests/hardware, tests/interop); this directory only holds the per-platform
# entry points. See docs/platform-development/testing.md in the core repository.
set(WIISTERO_CORE_TESTS "${WIISTERO_CORE_DIR}/tests")
include_directories(${WIISTERO_CORE_DIR}/src ${WIISTERO_CORE_TESTS}/hardware ${WIISTERO_CORE_TESTS}/interop)

if(WIISTERO_MOBILE_PLATFORM STREQUAL "android")
    # A native executable: push it with adb and run it in `adb shell` (device or emulator), no APK needed.
    add_executable(wiistero_hwtest_android android_main.cpp)
    target_link_libraries(wiistero_hwtest_android PRIVATE wiistero log)
else()
    # A UIKit app bundle (wiistero_hwtest_ios.app) that lists its Documents folder in the Files app for hwtest.ini.
    add_executable(wiistero_hwtest_ios ios_main.mm)
    target_link_libraries(wiistero_hwtest_ios PRIVATE wiistero)
    wiistero_apple_package(wiistero_hwtest_ios NAME "Wiistero hardware test" IDENTIFIER org.wiistero.hwtest FILE_SHARING)
endif()
