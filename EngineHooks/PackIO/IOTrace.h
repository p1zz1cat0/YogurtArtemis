#pragma once

#include <cstddef>
#include <cstdio>

// The [ArtemisIO] log. All functions do nothing without
// YOGHOURT_ARTEMIS_IO_TRACE=1. Reads, seeks and tells are only logged for
// packs, and only when they fail or go above 2 GiB.
void TraceTableRedirect(const char* path);
void TracePackRedirect(const char* path, const char* pack, FILE* file);
void TraceOpen(const char* path, const char* mode, FILE* file);
// Call before the file closes.
void TraceClose(FILE* file);
// The offset for TraceRead. Call before the read.
long TraceOffset(FILE* file);
void TraceRead(FILE* file, long offset, size_t size, size_t count, size_t result);
void TraceSeek(FILE* file, long offset, int origin, int result);
void TraceTell(FILE* file, long result);
