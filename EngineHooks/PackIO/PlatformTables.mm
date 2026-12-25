#include "PlatformTables.h"

#include "PlatformTables/PackResources.h"

#include <algorithm>
#include <map>
#include <optional>

namespace {

const std::string kIOSTables = "system/table/list_ios";
const std::string kWindowsTables = "system/table/list_windows";

// From the path of an iOS table to the content of the Windows table.
std::map<std::string, NSData*> gWindowsTables;

// MARK: - Selection

struct MainTables {
    const Pack& pack;
    NSString* ios;
    NSString* windows;
};

// The two tables must come from one pack. A mix can join the resources of
// different patch versions.
std::optional<MainTables> FindMainTables(const PackResources& resources) {
    for (auto pack = resources.packs().rbegin(); pack != resources.packs().rend(); ++pack) {
        NSData* ios = pack->read(kIOSTables + ".tbl");
        NSData* windows = pack->read(kWindowsTables + ".tbl");
        if (!ios || !windows) continue;
        NSString* iosText = [[NSString alloc] initWithData:ios encoding:NSUTF8StringEncoding];
        NSString* windowsText = [[NSString alloc] initWithData:windows encoding:NSUTF8StringEncoding];
        if (iosText && windowsText) return MainTables{*pack, iosText, windowsText};
    }
    return std::nullopt;
}

NSString* PathValue(NSString* table, NSString* key) {
    NSString* pattern = [NSString stringWithFormat:@"(?m)\\b%@\\s*=\\s*\\\"([^\\\"]+)\\\"", key];
    NSRegularExpression* expression = [NSRegularExpression regularExpressionWithPattern:pattern options:0 error:nil];
    NSTextCheckingResult* match = [expression firstMatchInString:table options:0 range:NSMakeRange(0, table.length)];
    return match ? [table substringWithRange:[match rangeAtIndex:1]] : nil;
}

bool HasOnlyWindowsResources(const PackResources& resources, const MainTables& tables) {
    for (NSString* key in @[@"ui_path", @"image_path", @"movie_path"]) {
        NSString* ios = PathValue(tables.ios, key);
        NSString* windows = PathValue(tables.windows, key);
        if (!ios || !windows || [ios isEqualToString:windows]) continue;
        if (!resources.hasPrefix(ios) && resources.hasPrefix(windows)) return true;
    }
    return false;
}

} // namespace

void PreparePlatformTables(NSString* gameRoot) {
    const PackResources resources(gameRoot);
    const auto tables = FindMainTables(resources);
    if (!tables || !HasOnlyWindowsResources(resources, *tables)) return;
    for (const auto& [name, entry] : tables->pack.entries()) {
        if (!name.starts_with(kIOSTables) || !name.ends_with(".tbl")) continue;
        NSData* windows = tables->pack.read(kWindowsTables + name.substr(kIOSTables.size()));
        if (windows) gWindowsTables[name] = windows;
    }
    std::fprintf(stderr, "[Yoghourt] ARTEMIS resource-table-override platform=windows tables=%zu\n",
                 gWindowsTables.size());
    std::fflush(stderr);
}

FILE* OpenWindowsTable(const char* path) {
    const std::string normalized = NormalizePackPath(path);
    const auto table = std::ranges::find_if(gWindowsTables, [&](const auto& entry) {
        return normalized.ends_with(entry.first);
    });
    if (table == gWindowsTables.end()) return nullptr;
    // The "rb" mode does not write to the buffer.
    return fmemopen(const_cast<void*>(table->second.bytes), table->second.length, "rb");
}
