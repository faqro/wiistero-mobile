// Android hardware-test agent: a native executable, started over adb on a device or in the emulator. It connects out to the
// PC-side orchestrator (tests/hardware/run-hardware.mjs in the core repository), which then runs the same interoperability
// scenarios against unmodified Trystero 0.27.0 that the desktop CI runs:
//
//   adb push build-android-arm64-v8a/tests/hardware/wiistero_hwtest_android /data/local/tmp/
//   adb push cacert.pem /data/local/tmp/wiistero/cacert.pem                       # only for --public (see docs/platform-development/testing.md in the core repository)
//   adb shell /data/local/tmp/wiistero_hwtest_android --host 192.168.1.50 --port 7777
//
// Options:
//   --host <ip>        required: the PC running run-hardware.mjs, by the LAN address it was started with (--lan-ip). An emulator
//                      cannot use 127.0.0.1 (that is the emulator itself) and the orchestrator hands out relay URLs with that address.
//   --port <n>         control port, default 7777
//   --ca-file <path>   PEM bundle for wss:// relays; default: Android's system trust store (no file needed)
//   --update-ms <n>    pause between update() calls, default 5
//
// Output goes to stdout (adb shell shows it) and to logcat (tag "wiistero-hwtest"). See docs/platforms/android.md in the core repository.
#include <android/log.h>
#include <ifaddrs.h>
#include <malloc.h>
#include <net/if.h>
#include <netinet/in.h>
#include <sys/socket.h>
#include <unistd.h>

#include <cerrno>
#include <csignal>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <fstream>
#include <iterator>
#include <string>

#include "agent.hpp"

static volatile std::sig_atomic_t gStop = 0;

static std::string arg(int argc, char** argv, const char* name, const char* def = "") {
    for (int i = 1; i + 1 < argc; i++)
        if (!std::strcmp(argv[i], name)) return argv[i + 1];
    return def;
}

int main(int argc, char** argv) {
    std::signal(SIGINT, [](int) { gStop = 1; });
    std::signal(SIGTERM, [](int) { gStop = 1; });

    wiistero_test::AgentHooks hooks;
    hooks.platformName = "android";
    hooks.log = [](const std::string& s) {
        std::printf("%s\n", s.c_str());
        std::fflush(stdout);
        __android_log_print(ANDROID_LOG_INFO, "wiistero-hwtest", "%s", s.c_str());
    };
    hooks.updateMs = std::atoi(arg(argc, argv, "--update-ms", "5").c_str());
    hooks.pump = [] { return gStop == 0; };
    hooks.memoryReport = [] {
        struct mallinfo mi = mallinfo();
        char buf[160];
        std::snprintf(buf, sizeof buf, "heap_used=%zu heap_free_in_arena=%zu", static_cast<size_t>(mi.uordblks),
                      static_cast<size_t>(mi.fordblks));
        return std::string(buf);
    };
    hooks.probe = [](const std::function<void(const std::string&)>& report) {
        // The interfaces libjuice will gather candidates from.
        ifaddrs* list = nullptr;
        if (getifaddrs(&list) != 0) {
            report("getifaddrs failed errno=" + std::to_string(errno));
            return;
        }
        for (ifaddrs* ifa = list; ifa; ifa = ifa->ifa_next) {
            if (!ifa->ifa_addr || ifa->ifa_addr->sa_family != AF_INET || (ifa->ifa_flags & IFF_LOOPBACK)) continue;
            uint32_t ip = ntohl(reinterpret_cast<sockaddr_in*>(ifa->ifa_addr)->sin_addr.s_addr);
            report("interface " + std::string(ifa->ifa_name) + " " + std::to_string(ip >> 24) + "." +
                   std::to_string((ip >> 16) & 255) + "." + std::to_string((ip >> 8) & 255) + "." + std::to_string(ip & 255) +
                   ((ifa->ifa_flags & IFF_UP) ? " up" : " down"));
        }
        freeifaddrs(list);
    };

    // An empty bundle means "use the platform's trust store" (Wiistero asks the module, which reads Android's CA directory).
    std::string ca;
    const std::string caPath = arg(argc, argv, "--ca-file");
    if (!caPath.empty()) {
        std::ifstream f(caPath, std::ios::binary);
        ca.assign(std::istreambuf_iterator<char>(f), std::istreambuf_iterator<char>());
        hooks.log(ca.empty() ? "no CA bundle at " + caPath : "CA bundle loaded: " + caPath);
    }

    const std::string host = arg(argc, argv, "--host");
    if (host.empty()) {
        std::fprintf(stderr, "usage: wiistero_hwtest_android --host <PC LAN address> [--port 7777] [--ca-file <pem>] [--update-ms <n>]\n");
        return 2;
    }
    wiistero_test::Agent agent(hooks);
    return agent.run(host, static_cast<uint16_t>(std::atoi(arg(argc, argv, "--port", "7777").c_str())), ca);
}
