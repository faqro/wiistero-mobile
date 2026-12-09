if(WIISTERO_MOBILE_PLATFORM STREQUAL "android")
    # A native executable: push it with adb and run it in `adb shell` (device or emulator), no APK needed.
    add_executable(basic_room_android basic-room/android_main.cpp)
    target_link_libraries(basic_room_android PRIVATE wiistero)
else()
    # A UIKit app bundle (basic_room_ios.app): wiistero_apple_package() adds the Info.plist and the frameworks (platforms/apple-mobile/platform.cmake).
    add_executable(basic_room_ios basic-room/ios_main.mm)
    target_link_libraries(basic_room_ios PRIVATE wiistero)
    wiistero_apple_package(basic_room_ios NAME "Wiistero basic room" IDENTIFIER org.wiistero.basic-room)
endif()
