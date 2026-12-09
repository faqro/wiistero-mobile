// Minimal iOS / tvOS / visionOS example: a UIKit app that joins a room and chats. Build it with
//
//   cmake -S . -B build-ios-arm64-sim -DCMAKE_TOOLCHAIN_FILE=toolchains/AppleMobileToolchain.cmake -DWIISTERO_APPLE_TARGET=ios-arm64-sim
//   cmake --build build-ios-arm64-sim -j
//
// and run it in the simulator (docs/platforms/ios.md in the core repository): codesign --force --sign - basic_room_ios.app, xcrun simctl install booted ..., launch.
//
// Open the same app id and room with unmodified Trystero in a browser to see both sides talk. The pattern for a real app: create the
// Client once, call update() from the main thread on a timer or a display link (every callback then runs on the main thread and
// can touch UIKit), and drop out of the room when the app goes to the background (docs/platforms/ios.md in the core repository explains why).
#import <UIKit/UIKit.h>

#include <memory>
#include <string>

#include "wiistero/wiistero.hpp"

static NSString* ns(const std::string& s) { return [NSString stringWithUTF8String:s.c_str()]; }

@interface RoomViewController : UIViewController
@end

@implementation RoomViewController {
    UITextView* _log;
    NSTimer* _timer;
    std::unique_ptr<wiistero::Client> _client;
    std::shared_ptr<wiistero::Room> _room;
    std::unique_ptr<wiistero::Action> _chat;
}

- (void)append:(NSString*)line {
    _log.text = [_log.text stringByAppendingFormat:@"%@\n", line];
    [_log scrollRangeToVisible:NSMakeRange(_log.text.length, 0)];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = UIColor.systemBackgroundColor;

    UIButton* send = [UIButton buttonWithType:UIButtonTypeSystem];
    [send setTitle:@"Send hello" forState:UIControlStateNormal];
    [send addTarget:self action:@selector(sendHello) forControlEvents:UIControlEventTouchUpInside];
    send.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:send];

    _log = [[UITextView alloc] init];
    _log.editable = NO;
    _log.font = [UIFont monospacedSystemFontOfSize:12 weight:UIFontWeightRegular];
    _log.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:_log];

    UILayoutGuide* safe = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [send.topAnchor constraintEqualToAnchor:safe.topAnchor constant:8],
        [send.centerXAnchor constraintEqualToAnchor:safe.centerXAnchor],
        [_log.topAnchor constraintEqualToAnchor:send.bottomAnchor constant:8],
        [_log.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor],
        [_log.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor],
        [_log.bottomAnchor constraintEqualToAnchor:safe.bottomAnchor],
    ]];

    [self join];
}

- (void)join {
    wiistero::WiisteroConfig config;
    config.appId = "wiistero-demo"; // same appId + room as the browser demo
    config.strategy = wiistero::SignalingStrategy::Nostr;
    config.trickleIce = false;
    config.limits.maxPeers = 4;
    // A persistent userId across launches: keep the identity in the app's Documents folder.
    NSString* documents = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject;
    config.identityPath = std::string([documents UTF8String]) + "/wiistero-identity.key";
    // wss:// relays are verified against the CA bundle embedded in the library (docs/platforms/ios.md in the core repository).

    _client = std::make_unique<wiistero::Client>(config);
    if (!_client->initialize()) {
        [self append:[@"initialize failed: " stringByAppendingString:ns(_client->lastError())]];
        _client.reset();
        return;
    }
    _room = _client->joinRoom("demo");
    if (!_room) {
        [self append:@"joinRoom failed"];
        return;
    }
    [self append:[NSString stringWithFormat:@"Wiistero %s joined as %@", WIISTERO_VERSION, ns(_room->getPeerId())]];

    __weak RoomViewController* weakSelf = self;
    _room->onPeerJoin([weakSelf](const wiistero::PeerEvent& e) {
        [weakSelf append:[@"peer joined: " stringByAppendingString:ns(e.peerId.substr(0, 8))]];
    });
    _room->onPeerLeave([weakSelf](const wiistero::PeerEvent& e) {
        [weakSelf append:[@"peer left:   " stringByAppendingString:ns(e.peerId.substr(0, 8))]];
    });
    _room->onError([weakSelf](const wiistero::ErrorInfo& e) {
        [weakSelf append:[@"error: " stringByAppendingString:ns(e.code)]];
    });
    _chat = std::make_unique<wiistero::Action>(_room->makeAction("chat"));
    _chat->onMessage([weakSelf](const wiistero::Payload& p, const wiistero::PeerContext& ctx) {
        [weakSelf append:[NSString stringWithFormat:@"[%@] %@", ns(ctx.peerId.substr(0, 6)),
                                                    p.isText() ? ns(p.text) : @"(binary)"]];
    });

    // All callbacks run inside update(), on the main thread.
    _timer = [NSTimer scheduledTimerWithTimeInterval:1.0 / 60 repeats:YES block:^(NSTimer*) {
        if (self->_client) self->_client->update();
    }];
}

- (void)sendHello {
    if (_chat) _chat->send("hello from iOS");
}

- (void)leave {
    [_timer invalidate];
    _timer = nil;
    if (_room) _room->leave();
    _room.reset();
    _chat.reset();
    if (_client) _client->shutdown();
    _client.reset();
}

@end

@interface AppDelegate : UIResponder <UIApplicationDelegate>
@property(nonatomic, strong) UIWindow* window;
@end

@implementation AppDelegate

- (BOOL)application:(UIApplication*)application didFinishLaunchingWithOptions:(NSDictionary*)launchOptions {
    self.window = [[UIWindow alloc] initWithFrame:UIScreen.mainScreen.bounds];
    self.window.rootViewController = [[RoomViewController alloc] init];
    [self.window makeKeyAndVisible];
    return YES;
}

// iOS suspends the app's sockets soon after it leaves the foreground: leave cleanly instead of finding dead connections later.
- (void)applicationDidEnterBackground:(UIApplication*)application {
    [(RoomViewController*)self.window.rootViewController leave];
}

@end

int main(int argc, char* argv[]) {
    @autoreleasepool {
        return UIApplicationMain(argc, argv, nil, NSStringFromClass([AppDelegate class]));
    }
}
