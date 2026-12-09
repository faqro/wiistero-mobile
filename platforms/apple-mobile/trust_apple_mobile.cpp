// Root certificates on iOS, tvOS and visionOS.
//
// These systems expose no root store to apps (SecTrustCopyAnchorCertificates exists on macOS only), so the module embeds a CA
// bundle at build time (platform.cmake: WIISTERO_APPLE_CA_BUNDLE, by default curl.se's copy of Mozilla's root list). A game
// can always replace it with WiisteroConfig::tls.caBundlePem, for example a bundle it downloads and keeps current. Verifying
// through Security.framework (SecTrustEvaluateWithError, which also applies the system's trust policies) needs a certificate
// verification hook in the Platform SPI; docs/platforms/ios.md in the Wiistero core repository describes the plan.
#include "wiistero/spi/platform_cxx.hpp"

#ifdef WIISTERO_APPLE_HAVE_CA_BUNDLE
extern const unsigned char kWiisteroAppleCaBundle[];
extern const unsigned long kWiisteroAppleCaBundleSize;
#endif

namespace wiistero_spi {

std::string systemCaBundlePem() {
#ifdef WIISTERO_APPLE_HAVE_CA_BUNDLE
    return std::string(reinterpret_cast<const char*>(kWiisteroAppleCaBundle), kWiisteroAppleCaBundleSize);
#else
    return {};
#endif
}

} // namespace wiistero_spi
