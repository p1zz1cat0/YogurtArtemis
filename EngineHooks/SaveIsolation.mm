#import <Foundation/Foundation.h>
#include <cstdio>

namespace {
NSString* ArtemisGameIdentifier() {
    NSString* identifier = NSProcessInfo.processInfo.environment[@"YOGHOURT_GAME_ID"];
    identifier = identifier.lowercaseString;
    NSCharacterSet* invalidCharacters = [
        [NSCharacterSet characterSetWithCharactersInString:@"abcdefghijklmnopqrstuvwxyz0123456789-"]
        invertedSet
    ];
    if (identifier.length == 0
        || [identifier rangeOfCharacterFromSet:invalidCharacters].location != NSNotFound) {
        return nil;
    }
    return identifier;
}

NSString* IsolatedDocumentsDirectory() {
    static NSString* directory;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        NSString* identifier = ArtemisGameIdentifier();
        NSString* configuredDirectory =
            NSProcessInfo.processInfo.environment[@"YOGHOURT_SAVE_ROOT"];
        if (!identifier || configuredDirectory.length == 0) {
            std::fputs(
                "[ArtemisSave] missing game identity or YOGHOURT_SAVE_ROOT; "
                "refusing to use the shared Documents directory\n",
                stderr
            );
            return;
        }

        directory = configuredDirectory.stringByStandardizingPath;

        NSError* error = nil;
        if (![[NSFileManager defaultManager]
                createDirectoryAtPath:directory
                withIntermediateDirectories:YES
                attributes:nil
                error:&error]) {
            std::fprintf(
                stderr,
                "[ArtemisSave] could not create isolated Documents directory: %s\n",
                error.localizedDescription.UTF8String ?: "unknown error"
            );
            directory = nil;
            return;
        }
        std::fprintf(
            stderr,
            "[ArtemisSave] isolated Documents game=%s path=%s\n",
            identifier.UTF8String,
            directory.fileSystemRepresentation
        );
    });
    return directory;
}

} // namespace

extern "C" NSArray<NSString*>* YoghourtPathForDirectoriesInDomains(
    NSSearchPathDirectory directory,
    NSSearchPathDomainMask domainMask,
    BOOL expandTilde
) {
    if (directory == NSDocumentDirectory && (domainMask & NSUserDomainMask) != 0) {
        NSString* isolatedDirectory = IsolatedDocumentsDirectory();
        if (isolatedDirectory) return @[isolatedDirectory];
        // A missing game identity must not silently reopen the shared save
        // directory. Returning no path makes the SDK report a normal storage
        // initialization failure instead of mixing two games' saves.
        return @[];
    }
    return NSSearchPathForDirectoriesInDomains(directory, domainMask, expandTilde);
}
