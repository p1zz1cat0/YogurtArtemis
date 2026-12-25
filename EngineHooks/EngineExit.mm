#include <cstdio>
#include <cstdlib>
#include <execinfo.h>
#include <unistd.h>

extern "C" __attribute__((noreturn)) void yxit(int status) {
    void* frames[64];
    int count = backtrace(frames, 64);
    std::fprintf(stderr, "[ArtemisIO] engine requested exit status=%d\n", status);
    backtrace_symbols_fd(frames, count, STDERR_FILENO);
    _exit(status);
}

extern "C" __attribute__((noreturn)) void ybort() {
    void* frames[64];
    int count = backtrace(frames, 64);
    std::fputs("[ArtemisIO] engine requested abort\n", stderr);
    backtrace_symbols_fd(frames, count, STDERR_FILENO);
    abort();
}
