#pragma once

#import <Foundation/Foundation.h>

#include <cstdio>

// The engine reads the iOS resource tables. A PC release can have these
// tables without the iOS resources. The Windows tables of the same pack are
// then kept in memory, and the engine reads those tables.

// Call one time, before the engine opens a file.
void PreparePlatformTables(NSString* gameRoot);
// The Windows table for the path of an iOS table, or nullptr.
FILE* OpenWindowsTable(const char* path);
