// iOS / tvOS / visionOS hardware-test agent: a UIKit app that connects out to the PC-side orchestrator (tests/hardware/run-hardware.mjs
// in the core repository), which then runs the same interoperability scenarios against unmodified Trystero 0.27.0 that the desktop CI
// runs. The agent runs on a background thread; the screen shows its log. Keep the app in the foreground (iOS suspends its sockets in
// the background); it asks the system to keep the screen awake.
//
// Where the settings come from, first match wins (see docs/platform-development/testing.md in the core repository):
//   1. launch arguments    --host <ip> --port <n> --ca-file <path> --update-ms <n>
//   2. environment         WIISTERO_HOST, WIISTERO_PORT   (xcrun simctl launch passes SIMCTL_CHILD_WIISTERO_HOST=... on)
//   3. Documents/hwtest.ini (the Files app shows the folder: file sharing is on), the same format the consoles use:
//        host=192.168.1.50
//        port=7777
//        ca=/path/to/cacert.pem          # optional; the library has Mozilla's roots embedded
//        update-ms=0                     # optional
// The simulator shares the Mac's network, so it defaults to host 127.0.0.1; a device needs the PC's LAN address.
// Results are shown on screen, written to the unified log (NSLog) and appended to Documents/hwtest.log.
#import <UIKit/UIKit.h>

#include <TargetConditionals.h>
#include <ifaddrs.h>
#include <mach/mach.h>
#include <net/if.h>
#include <netinet/in.h>
#include <sys/socket.h>

#include <atomic>
#include <cstdio>
#include <cstdlib>
#include <string>
#include <thread>

#include "agent.hpp"

static std::string fromNs(NSString* s) { return s ? std::string([s UTF8String]) : std::string(); }

static std::string readFile(const std::string& path) {
    std::string out;
    if (std::FILE* f = std::fopen(path.c_str(), "rb")) {
        char buf[4096];
        size_t n;
        while ((n = std::fread(buf, 1, sizeof buf, f)) > 0) out.append(buf, n);
        std::fclose(f);
    }
    return out;
}

static std::string trim(const std::string& s) {
    size_t a = s.find_first_not_of(" \t\r\n"), b = s.find_last_not_of(" \t\r\n");
    return a == std::string::npos ? std::string() : s.substr(a, b - a + 1);
}

static std::string iniValue(const std::string& ini, const std::string& key, const std::string& def) {
    size_t pos = 0;
    while (pos < ini.size()) {
        size_t nl = ini.find('\n', pos);
        std::string line = trim(ini.substr(pos, nl == std::string::npos ? std::string::npos : nl - pos));
        pos = nl == std::string::npos ? ini.size() : nl + 1;
        size_t hash = line.find('#');
        if (hash != std::string::npos) line = trim(line.substr(0, hash));
        size_t eq = line.find('=');
        if (eq != std::string::npos && trim(line.substr(0, eq)) == key) return trim(line.substr(eq + 1));
    }
    return def;
}

// "--name value" in the launch arguments.
static std::string launchArg(const char* name) {
    NSArray<NSString*>* args = NSProcessInfo.processInfo.arguments;
    for (NSUInteger i = 0; i + 1 < args.count; i++)
        if ([args[i] isEqualToString:[NSString stringWithUTF8String:name]]) return fromNs(args[i + 1]);
    return std::string();
}

static std::string environment(const char* name) {
    const char* v = std::getenv(name);
    return v ? std::string(v) : std::string();
}

@interface AgentViewController : UIViewController
- (void)append:(NSString*)line;
@end

@implementation AgentViewController {
    UITextView* _log;
    std::thread _agentThread;
    std::atomic<bool> _stop;
    std::FILE* _logFile;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = UIColor.systemBackgroundColor;
    _log = [[UITextView alloc] initWithFrame:self.view.bounds];
    _log.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    _log.editable = NO;
    _log.font = [UIFont monospacedSystemFontOfSize:11 weight:UIFontWeightRegular];
    [self.view addSubview:_log];
    UIApplication.sharedApplication.idleTimerDisabled = YES;
    [self startAgent];
}

- (void)append:(NSString*)line {
    // Newest lines at the bottom, and a bounded buffer: a long run must not make the text view the bottleneck.
    NSString* text = [_log.text stringByAppendingFormat:@"%@\n", line];
    if (text.length > 60000) text = [text substringFromIndex:text.length - 40000];
    _log.text = text;
    [_log scrollRangeToVisible:NSMakeRange(text.length, 0)];
}

- (void)startAgent {
    NSString* documents = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject;
    const std::string dir = fromNs(documents);
    _logFile = std::fopen((dir + "/hwtest.log").c_str(), "a");

    const std::string ini = readFile(dir + "/hwtest.ini");
    std::string host = launchArg("--host");
    if (host.empty()) host = environment("WIISTERO_HOST");
    if (host.empty()) host = iniValue(ini, "host", "");
#if TARGET_OS_SIMULATOR
    if (host.empty()) host = "127.0.0.1"; // the simulator shares the Mac's network
#endif
    std::string portText = launchArg("--port");
    if (portText.empty()) portText = environment("WIISTERO_PORT");
    if (portText.empty()) portText = iniValue(ini, "port", "7777");
    std::string caPath = launchArg("--ca-file");
    if (caPath.empty()) caPath = iniValue(ini, "ca", "");
    std::string updateText = launchArg("--update-ms");
    if (updateText.empty()) updateText = iniValue(ini, "update-ms", "0");

    if (host.empty()) {
        [self append:@"No host. Pass --host <PC IP address>, set WIISTERO_HOST, or put host=<PC IP address> in hwtest.ini"];
        [self append:@"(the app's Documents folder, visible in the Files app). See the Wiistero docs (testing a platform)."];
        return;
    }

    __weak AgentViewController* weakSelf = self;
    wiistero_test::AgentHooks hooks;
#if TARGET_OS_VISION
    hooks.platformName = "visionos";
#elif TARGET_OS_TV
    hooks.platformName = "tvos";
#else
    hooks.platformName = "ios";
#endif
    hooks.updateMs = std::atoi(updateText.c_str());
    hooks.log = [weakSelf, self](const std::string& s) {
        NSLog(@"wiistero-hwtest: %s", s.c_str());
        if (self->_logFile) {
            std::fprintf(self->_logFile, "%s\n", s.c_str());
            std::fflush(self->_logFile);
        }
        NSString* line = [NSString stringWithUTF8String:s.c_str()] ?: @"(not UTF-8)";
        dispatch_async(dispatch_get_main_queue(), ^{
            [weakSelf append:line];
        });
    };
    hooks.pump = [self] { return !self->_stop.load(); };
    hooks.memoryReport = [] {
        mach_task_basic_info_data_t info;
        mach_msg_type_number_t count = MACH_TASK_BASIC_INFO_COUNT;
        if (task_info(mach_task_self(), MACH_TASK_BASIC_INFO, reinterpret_cast<task_info_t>(&info), &count) != KERN_SUCCESS)
            return std::string("memory: unavailable");
        return "resident=" + std::to_string(static_cast<unsigned long long>(info.resident_size));
    };
    hooks.probe = [](const std::function<void(const std::string&)>& report) {
        // The interfaces libjuice gathers candidates from (and, on iOS 14+, a hint when Local Network access was refused).
        ifaddrs* list = nullptr;
        if (getifaddrs(&list) != 0) {
            report("getifaddrs failed");
            return;
        }
        for (ifaddrs* ifa = list; ifa; ifa = ifa->ifa_next) {
            if (!ifa->ifa_addr || ifa->ifa_addr->sa_family != AF_INET || (ifa->ifa_flags & IFF_LOOPBACK)) continue;
            uint32_t ip = ntohl(reinterpret_cast<sockaddr_in*>(ifa->ifa_addr)->sin_addr.s_addr);
            report("interface " + std::string(ifa->ifa_name) + " " + std::to_string(ip >> 24) + "." +
                   std::to_string((ip >> 16) & 255) + "." + std::to_string((ip >> 8) & 255) + "." + std::to_string(ip & 255));
        }
        freeifaddrs(list);
    };

    // Empty = the library's trust store (the embedded CA bundle).
    const std::string ca = caPath.empty() ? std::string() : readFile(caPath);
    const std::string hostCopy = host;
    const uint16_t port = static_cast<uint16_t>(std::atoi(portText.c_str()));
    _stop = false;
    _agentThread = std::thread([hooks, hostCopy, port, ca] {
        wiistero_test::Agent agent(hooks);
        agent.run(hostCopy, port, ca);
    });
}

- (void)stop {
    _stop = true;
    if (_agentThread.joinable()) _agentThread.join();
    if (_logFile) std::fclose(_logFile);
    _logFile = nullptr;
}

@end

@interface AppDelegate : UIResponder <UIApplicationDelegate>
@property(nonatomic, strong) UIWindow* window;
@end

@implementation AppDelegate

- (BOOL)application:(UIApplication*)application didFinishLaunchingWithOptions:(NSDictionary*)launchOptions {
    self.window = [[UIWindow alloc] initWithFrame:UIScreen.mainScreen.bounds];
    self.window.rootViewController = [[AgentViewController alloc] init];
    [self.window makeKeyAndVisible];
    return YES;
}

- (void)applicationWillTerminate:(UIApplication*)application {
    [(AgentViewController*)self.window.rootViewController stop];
}

@end

int main(int argc, char* argv[]) {
    @autoreleasepool {
        return UIApplicationMain(argc, argv, nil, NSStringFromClass([AppDelegate class]));
    }
}
