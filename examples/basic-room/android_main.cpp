// Minimal Android example: a native executable that joins a room and chats. It needs no APK; run it in `adb shell`:
//
//   cmake -S . -B build-android-arm64-v8a -DCMAKE_TOOLCHAIN_FILE=toolchains/AndroidToolchain.cmake -DANDROID_ABI=arm64-v8a
//   cmake --build build-android-arm64-v8a -j
//   adb push build-android-arm64-v8a/examples/basic_room_android /data/local/tmp/
//   adb shell /data/local/tmp/basic_room_android --room demo --seconds 60
//
// Open the same app id and room with unmodified Trystero in a browser to see both sides talk. An app uses the same calls from
// its own native code (a JNI library, a game engine): create the Client once, call update() on one thread (a game loop, a
// Handler), and treat every callback as running on that thread. docs/platforms/android.md in the core repository has the integration notes.
#include <atomic>
#include <chrono>
#include <csignal>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <string>
#include <thread>

#include "wiistero/wiistero.hpp"

using namespace wiistero;

static std::atomic<bool> gStop{false};

static std::string arg(int argc, char** argv, const char* name, const char* def) {
    for (int i = 1; i + 1 < argc; i++)
        if (!std::strcmp(argv[i], name)) return argv[i + 1];
    return def;
}

int main(int argc, char** argv) {
    std::signal(SIGINT, [](int) { gStop = true; });
    std::signal(SIGTERM, [](int) { gStop = true; });
    const std::string room = arg(argc, argv, "--room", "demo");
    const int seconds = std::atoi(arg(argc, argv, "--seconds", "0").c_str()); // 0 = until interrupted

    WiisteroConfig config;
    config.appId = arg(argc, argv, "--app-id", "wiistero-demo"); // same appId + room as the browser demo
    config.strategy = SignalingStrategy::Nostr;
    config.trickleIce = false;
    config.limits.maxPeers = 4;
    // config.identityPath = "<your app's files dir>/identity.key";  // persistent userId across launches (an app passes Context.filesDir)
    // Android's system trust store is used for wss:// automatically (platforms/android/trust_android.cpp).

    Client client(config);
    if (!client.initialize()) {
        std::fprintf(stderr, "initialize failed: %s\n", client.lastError().c_str());
        return 1;
    }
    auto joined = client.joinRoom(room);
    if (!joined) {
        std::fprintf(stderr, "joinRoom failed: %s\n", client.lastError().c_str());
        return 1;
    }
    std::printf("Wiistero %s joined '%s' as %s\n", WIISTERO_VERSION, room.c_str(), joined->getPeerId().c_str());

    joined->onPeerJoin([](const PeerEvent& e) { std::printf("peer joined: %.8s\n", e.peerId.c_str()); });
    joined->onPeerLeave([](const PeerEvent& e) { std::printf("peer left:   %.8s\n", e.peerId.c_str()); });
    joined->onError([](const ErrorInfo& e) { std::printf("error: %s\n", e.code.c_str()); });

    Action chat = joined->makeAction("chat");
    chat.onMessage([](const Payload& p, const PeerContext& ctx) {
        std::printf("[%.6s] %s\n", ctx.peerId.c_str(), p.isText() ? p.text.c_str() : "(binary)");
    });

    const auto start = std::chrono::steady_clock::now();
    auto lastSend = start;
    while (!gStop) {
        const auto now = std::chrono::steady_clock::now();
        if (seconds > 0 && now - start > std::chrono::seconds(seconds)) break;
        if (now - lastSend > std::chrono::seconds(10)) {
            chat.send("hello from Android");
            lastSend = now;
        }
        client.update(); // callbacks run here, on this thread; it never blocks on networking
        std::fflush(stdout);
        std::this_thread::sleep_for(std::chrono::milliseconds(16));
    }
    joined->leave();
    client.shutdown();
    return 0;
}
