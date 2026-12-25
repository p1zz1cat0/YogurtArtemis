#pragma once

#import <Foundation/Foundation.h>

#include <optional>
#include <string>
#include <unordered_map>
#include <vector>

// Lowercase, with forward slashes. Pack entries have this form.
std::string NormalizePackPath(std::string path);

// One PF8 archive.
class Pack {
public:
    struct Entry {
        uint32_t offset;
        uint32_t size;
    };

    // No value when the file is not a correct PF8 archive.
    static std::optional<Pack> open(NSString* path);

    // Normalized names.
    const std::unordered_map<std::string, Entry>& entries() const { return entries_; }
    // The decrypted content, or nil. The name must be normalized.
    NSData* read(const std::string& name) const;

private:
    NSData* data_ = nil;
    NSData* index_ = nil;
    std::unordered_map<std::string, Entry> entries_;
};

// The packs and the loose files of a game directory.
class PackResources {
public:
    explicit PackResources(NSString* gameRoot);

    // In patch order: a later pack replaces the entries of an earlier pack.
    const std::vector<Pack>& packs() const { return packs_; }
    bool hasPrefix(NSString* prefix) const;

private:
    NSString* gameRoot_;
    std::vector<Pack> packs_;
};
