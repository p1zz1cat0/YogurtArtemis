// The file functions of the Artemis static library. intercepted_symbols.txt
// connects them to the engine calls.
#include "PackIO.h"

#include "PackIO/IOTrace.h"
#include "PackIO/PlatformTables.h"

#include <cstdio>
#include <cstring>
#include <string>

namespace {

std::string gGameRoot;

// The part of the path from "root.pfs", or nullptr for other files.
const char* PackName(const char* path) {
    const char* name = std::strstr(path, "root.pfs");
    return name && (name == path || name[-1] == '/') ? name : nullptr;
}

std::string InGameRoot(const char* name) {
    if (gGameRoot.empty()) return name;
    return gGameRoot.back() == '/' ? gGameRoot + name : gGameRoot + '/' + name;
}

FILE* OpenEngineFile(const char* path, const char* mode) {
    if (!path || !mode) return std::fopen(path, mode);

    if (FILE* table = mode[0] == 'r' ? OpenWindowsTable(path) : nullptr) {
        TraceTableRedirect(path);
        return table;
    }
    FILE* file = std::fopen(path, mode);
    if (file) return file;

    // The iOS runtime looks for the packs near argv[0], in the signed app.
    // The packs are in the game directory.
    const char* packName = PackName(path);
    if (!packName) return nullptr;
    const std::string pack = InGameRoot(packName);
    file = std::fopen(pack.c_str(), mode);
    TracePackRedirect(path, pack.c_str(), file);
    return file;
}

} // namespace

void ArtemisSetGameRoot(const char* path) {
    PreparePlatformTables([NSString stringWithUTF8String:path]);
    gGameRoot = path;
}

extern "C" FILE* yopen(const char* path, const char* mode) {
    FILE* file = OpenEngineFile(path, mode);
    TraceOpen(path, mode, file);
    return file;
}

extern "C" int yclose(FILE* file) {
    TraceClose(file);
    return std::fclose(file);
}

extern "C" size_t yread(void* buffer, size_t size, size_t count, FILE* file) {
    const long offset = TraceOffset(file);
    const size_t result = std::fread(buffer, size, count, file);
    TraceRead(file, offset, size, count, result);
    return result;
}

extern "C" int yseek(FILE* file, long offset, int origin) {
    const int result = std::fseek(file, offset, origin);
    TraceSeek(file, offset, origin, result);
    return result;
}

extern "C" long ytell(FILE* file) {
    const long result = std::ftell(file);
    TraceTell(file, result);
    return result;
}
