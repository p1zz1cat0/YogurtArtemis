#include "PackResources.h"

#import <CommonCrypto/CommonDigest.h>

#include <cctype>
#include <cstring>

namespace {
bool ReadUInt32(NSData* data, NSUInteger offset, uint32_t& value) {
    if (offset > data.length || data.length - offset < sizeof(value)) return false;
    std::memcpy(&value, static_cast<const uint8_t*>(data.bytes) + offset, sizeof(value));
    value = CFSwapInt32LittleToHost(value);
    return true;
}

} // namespace

std::string NormalizePackPath(std::string path) {
    for (char& character : path) {
        if (character == '\\') character = '/';
        else character = static_cast<char>(std::tolower(static_cast<unsigned char>(character)));
    }
    return path;
}

std::optional<Pack> Pack::open(NSString* path) {
    NSData* data = [NSData dataWithContentsOfFile:path options:NSDataReadingMappedIfSafe error:nil];
    if (!data || data.length < 11) return std::nullopt;
    const uint8_t* bytes = static_cast<const uint8_t*>(data.bytes);
    if (bytes[0] != 'p' || bytes[1] != 'f' || bytes[2] != '8') return std::nullopt;

    uint32_t indexSize = 0;
    if (!ReadUInt32(data, 3, indexSize)
        || indexSize < 4
        || static_cast<uint64_t>(indexSize) + 7 > data.length) {
        return std::nullopt;
    }
    NSData* index = [data subdataWithRange:NSMakeRange(7, indexSize)];
    uint32_t count = 0;
    if (!ReadUInt32(index, 0, count) || count == 0 || count > 100000) return std::nullopt;

    NSUInteger cursor = 4;
    Pack pack;
    for (uint32_t entryIndex = 0; entryIndex < count; ++entryIndex) {
        uint32_t nameLength = 0;
        if (!ReadUInt32(index, cursor, nameLength)) return std::nullopt;
        cursor += 4;
        if (nameLength == 0 || cursor > index.length || index.length - cursor < nameLength) {
            return std::nullopt;
        }
        NSData* nameData = [index subdataWithRange:NSMakeRange(cursor, nameLength)];
        NSString* name = [[NSString alloc] initWithData:nameData encoding:NSUTF8StringEncoding];
        if (!name) name = [[NSString alloc] initWithData:nameData encoding:NSShiftJISStringEncoding];
        cursor += nameLength;
        if (!name || cursor > index.length || index.length - cursor < 12) return std::nullopt;
        cursor += 4; // reserved
        uint32_t offset = 0;
        uint32_t size = 0;
        if (!ReadUInt32(index, cursor, offset) || !ReadUInt32(index, cursor + 4, size)) {
            return std::nullopt;
        }
        cursor += 8;
        if (static_cast<uint64_t>(offset) + size > data.length) return std::nullopt;
        pack.entries_[NormalizePackPath(name.UTF8String ?: "")] = {offset, size};
    }
    pack.data_ = data;
    pack.index_ = index;
    return pack;
}

NSData* Pack::read(const std::string& name) const {
    const auto entry = entries_.find(name);
    if (entry == entries_.end()) return nil;
    // The key is the SHA-1 of the index.
    unsigned char key[CC_SHA1_DIGEST_LENGTH];
    CC_SHA1(index_.bytes, static_cast<CC_LONG>(index_.length), key);
    NSMutableData* content =
        [[data_ subdataWithRange:NSMakeRange(entry->second.offset, entry->second.size)] mutableCopy];
    auto* bytes = static_cast<uint8_t*>(content.mutableBytes);
    for (NSUInteger index = 0; index < content.length; ++index) bytes[index] ^= key[index % sizeof(key)];
    return content;
}

PackResources::PackResources(NSString* gameRoot) : gameRoot_(gameRoot) {
    NSArray<NSString*>* files = [[NSFileManager defaultManager] contentsOfDirectoryAtPath:gameRoot error:nil];
    for (NSString* name in [files sortedArrayUsingSelector:@selector(localizedStandardCompare:)]) {
        if (![name isEqualToString:@"root.pfs"] && ![name hasPrefix:@"root.pfs."]) continue;
        if (auto pack = Pack::open([gameRoot stringByAppendingPathComponent:name])) {
            packs_.push_back(std::move(*pack));
        }
    }
}

bool PackResources::hasPrefix(NSString* prefix) const {
    if (!prefix.length) return false;
    if ([[NSFileManager defaultManager] fileExistsAtPath:[gameRoot_ stringByAppendingPathComponent:prefix]]) {
        return true;
    }
    const std::string normalized = NormalizePackPath(prefix.UTF8String ?: "");
    for (const Pack& pack : packs_) {
        for (const auto& [name, entry] : pack.entries()) {
            if (name.starts_with(normalized)) return true;
        }
    }
    return false;
}
