// Root certificates on Android: the system trust store is a directory of PEM files, one certificate per file
// (<subject hash>.<n>). Android 14 and later serve the updatable store from the Conscrypt APEX; older releases (and the
// APEX-less fallback) use /system/etc/security/cacerts. Certificates that a user installed are not included: since API 24 apps
// do not trust them unless their network security configuration says so; pass such a bundle with WiisteroConfig::tls.caBundlePem.
#include "wiistero/spi/platform_cxx.hpp"

#include <dirent.h>

#include <algorithm>
#include <set>
#include <vector>

namespace wiistero_spi {

namespace {

std::string readFile(const std::string& path) {
    std::string out;
    if (FILE* f = std::fopen(path.c_str(), "rb")) {
        char buf[4096];
        size_t n;
        while ((n = std::fread(buf, 1, sizeof buf, f)) > 0) out.append(buf, n);
        std::fclose(f);
    }
    return out;
}

// Some store files carry a text dump of the certificate around the PEM block: keep only the blocks, once each.
void appendCertificates(const std::string& text, std::set<std::string>& seen, std::string& pem) {
    static const char kBegin[] = "-----BEGIN CERTIFICATE-----";
    static const char kEnd[] = "-----END CERTIFICATE-----";
    size_t pos = 0;
    while ((pos = text.find(kBegin, pos)) != std::string::npos) {
        size_t end = text.find(kEnd, pos);
        if (end == std::string::npos) break;
        end += sizeof kEnd - 1;
        std::string block = text.substr(pos, end - pos);
        block.push_back('\n');
        if (seen.insert(block).second) pem += block;
        pos = end;
    }
}

std::string readCertificateDirectory(const char* path) {
    DIR* dir = opendir(path);
    if (!dir) return {};
    std::vector<std::string> names;
    while (dirent* entry = readdir(dir)) {
        if (entry->d_name[0] != '.') names.emplace_back(entry->d_name);
    }
    closedir(dir);
    std::sort(names.begin(), names.end()); // a stable bundle for a given store

    std::set<std::string> seen;
    std::string pem;
    for (const std::string& name : names) appendCertificates(readFile(std::string(path) + "/" + name), seen, pem);
    return pem;
}

} // namespace

std::string systemCaBundlePem() {
    static const char* const directories[] = {
        "/apex/com.android.conscrypt/cacerts", // Android 14 and later (updatable through Google Play system updates)
        "/system/etc/security/cacerts",        // every release
    };
    for (const char* directory : directories) {
        std::string pem = readCertificateDirectory(directory);
        if (!pem.empty()) return pem;
    }
    return {};
}

} // namespace wiistero_spi
