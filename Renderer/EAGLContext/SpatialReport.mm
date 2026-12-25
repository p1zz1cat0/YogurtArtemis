#include "SpatialReport.h"

#include <algorithm>
#include <cstdio>

namespace artemis_renderer {

void SpatialReport::recordFallback(const char *reason) {
    ++fallbacks_;
    std::fprintf(stderr, "[Yoghourt] Artemis spatial fallback: %s\n", reason);
}

void SpatialReport::recordSubmission(Clock::duration submitTime) {
    ++submitted_;
    submitMs_[sampleCursor_] = std::chrono::duration<double, std::milli>(submitTime).count();
    sampleCursor_ = (sampleCursor_ + 1) % submitMs_.size();
    sampleCount_ = std::min(sampleCount_ + 1, submitMs_.size());
}

double SpatialReport::submitTimePercentile(double fraction) const {
    if (sampleCount_ == 0) return 0.0;
    auto sorted = submitMs_;
    std::sort(sorted.begin(), sorted.begin() + sampleCount_);
    return sorted[static_cast<size_t>((sampleCount_ - 1) * fraction)];
}

void SpatialReport::logFirstFrame(const char *scaler) {
    if (firstFrameLogged_) return;
    firstFrameLogged_ = true;
    std::fprintf(stdout,
                 "[Yoghourt] SPATIAL engine=artemis bridge=iosurface-metal sync=metal-shared-event buffers=3 readback=none glFinish=none externalWait=none scaler=%s\n",
                 scaler);
    std::fflush(stdout);
}

void SpatialReport::logMetricsIfDue(size_t inFlight, size_t retired) {
    const auto now = Clock::now();
    if (logged_ == Clock::time_point{}) {
        logged_ = now;
        return;
    }
    const double seconds = std::chrono::duration<double>(now - logged_).count();
    if (seconds < 1.0) return;
    // A full ring is the only cause of a dropped frame, so both fields have
    // the same value. The log keeps them for the tools that read it.
    std::fprintf(stdout,
                 "[Yoghourt] Artemis spatial metrics submitCPU.p50=%.3fms submitCPU.p95=%.3fms submittedFPS=%.1f droppedScalingFPS=%.1f droppedScalingFrames=%llu ringSaturation=%llu fallback=%llu activeInFlight=%zu retired=%zu\n",
                 submitTimePercentile(0.50), submitTimePercentile(0.95),
                 (submitted_ - loggedSubmitted_) / seconds, (dropped_ - loggedDropped_) / seconds,
                 (unsigned long long)dropped_, (unsigned long long)dropped_, (unsigned long long)fallbacks_,
                 inFlight, retired);
    std::fflush(stdout);
    logged_ = now;
    loggedSubmitted_ = submitted_;
    loggedDropped_ = dropped_;
}

} // namespace artemis_renderer
