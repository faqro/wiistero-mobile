// Android platform: the hosted module's BSD sockets (platforms/hosted/net_posix.cpp in the core, shared, not copied) with
// Android's trust store (trust_android.cpp).
//
//   net_posix.cpp (core)   sockets, poll() for the connect timeout, MSG_NOSIGNAL
//   trust_android.cpp      the system root certificates, read as a directory of PEM files
//   platform_android.cpp   sleep, entropy, the SPI table
#include "wiistero/spi/platform_cxx.hpp"

#include <chrono>
#include <thread>

namespace wiistero_spi {

size_t gatherEntropy(uint8_t*, size_t) { return 0; } // mbedTLS reads /dev/urandom, the kernel CSPRNG

void sleepMs(uint32_t ms) { std::this_thread::sleep_for(std::chrono::milliseconds(ms)); }

} // namespace wiistero_spi

WIISTERO_SPI_DEFINE_PLATFORM("android")
