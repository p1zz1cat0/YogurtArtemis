#include "IOTrace.h"

#include <cerrno>
#include <cstdarg>
#include <cstdlib>
#include <cstring>
#include <mutex>
#include <unordered_set>

namespace {

constexpr long kTwoGiB = 0x7fff'ffffL;

std::mutex gPackMutex;
std::unordered_set<FILE*> gPacks;

bool Enabled() {
    static const bool enabled = [] {
        const char* value = std::getenv("YOGHOURT_ARTEMIS_IO_TRACE");
        return value && std::strcmp(value, "1") == 0;
    }();
    return enabled;
}

bool TracesPack(FILE* file) {
    if (!Enabled()) return false;
    std::lock_guard lock(gPackMutex);
    return gPacks.contains(file);
}

__attribute__((format(printf, 1, 2)))
void Log(const char* format, ...) {
    va_list arguments;
    va_start(arguments, format);
    std::fputs("[ArtemisIO] ", stderr);
    std::vfprintf(stderr, format, arguments);
    std::fputc('\n', stderr);
    std::fflush(stderr);
    va_end(arguments);
}

} // namespace

void TraceTableRedirect(const char* path) {
    if (Enabled()) Log("redirect platform table path=%s", path);
}

void TracePackRedirect(const char* path, const char* pack, FILE* file) {
    if (!Enabled()) return;
    // The engine tries many numbered packs that do not exist.
    if (!file && std::strstr(pack, "root.pfs.")) return;
    Log("redirect pack path=%s -> %s result=%p", path, pack, file);
}

void TraceOpen(const char* path, const char* mode, FILE* file) {
    if (!Enabled() || !path) return;
    if (file || !std::strstr(path, "root.pfs.")) Log("fopen path=%s mode=%s result=%p", path, mode ?: "", file);
    if (file && std::strstr(path, "root.pfs")) {
        std::lock_guard lock(gPackMutex);
        gPacks.insert(file);
    }
}

void TraceClose(FILE* file) {
    if (!Enabled()) return;
    std::lock_guard lock(gPackMutex);
    gPacks.erase(file);
}

long TraceOffset(FILE* file) {
    return TracesPack(file) ? std::ftell(file) : -1;
}

void TraceRead(FILE* file, long offset, size_t size, size_t count, size_t result) {
    if (!TracesPack(file) || (offset < kTwoGiB && result == count)) return;
    Log("fread file=%p offset=%ld size=%zu count=%zu result=%zu after=%ld error=%d eof=%d",
        file, offset, size, count, result, std::ftell(file), std::ferror(file), std::feof(file));
}

void TraceSeek(FILE* file, long offset, int origin, int result) {
    if (!TracesPack(file) || (offset >= 0 && offset < kTwoGiB && result == 0)) return;
    const long after = std::ftell(file);
    Log("fseek file=%p offset=%ld origin=%d result=%d after=%ld errno=%d",
        file, offset, origin, result, after, errno);
}

void TraceTell(FILE* file, long result) {
    if (!TracesPack(file) || (result >= 0 && result < kTwoGiB)) return;
    Log("ftell file=%p result=%ld errno=%d", file, result, errno);
}
