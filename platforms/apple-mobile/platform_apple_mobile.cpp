// Apple mobile platform: iOS, tvOS and visionOS (device and simulator, every CPU architecture).
//
//   net_posix.cpp (core)         sockets: the hosted module's BSD sockets, shared from the core (SO_NOSIGPIPE on Apple)
//   trust_apple_mobile.cpp       the root certificates (an embedded bundle: iOS exposes no root store to apps)
//   platform_apple_mobile.cpp    sleep, entropy, the SPI table
#include "wiistero/spi/platform_cxx.hpp"

#include <TargetConditionals.h>
#include <stdlib.h>

#include <chrono>
#include <thread>

namespace wiistero_spi {

size_t gatherEntropy(uint8_t* out, size_t len) {
    arc4random_buf(out, len); // the system CSPRNG
    return len;
}

void sleepMs(uint32_t ms) { std::this_thread::sleep_for(std::chrono::milliseconds(ms)); }

} // namespace wiistero_spi

#if defined(TARGET_OS_VISION) && TARGET_OS_VISION
WIISTERO_SPI_DEFINE_PLATFORM("visionos")
#elif defined(TARGET_OS_TV) && TARGET_OS_TV
WIISTERO_SPI_DEFINE_PLATFORM("tvos")
#else
WIISTERO_SPI_DEFINE_PLATFORM("ios")
#endif
