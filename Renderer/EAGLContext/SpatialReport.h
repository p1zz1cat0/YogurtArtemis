#pragma once

#include <array>
#include <chrono>
#include <cstddef>
#include <cstdint>

namespace artemis_renderer {

// Counts the frames of the scaled output and writes the metrics log.
class SpatialReport {
public:
    using Clock = std::chrono::steady_clock;

    void recordDroppedFrame() { ++dropped_; }
    // The reason goes to the log.
    void recordFallback(const char *reason);
    void recordSubmission(Clock::duration submitTime);

    void logFirstFrame(const char *scaler);
    // One line each second.
    void logMetricsIfDue(size_t inFlight, size_t retired);

    uint64_t submittedFrames() const { return submitted_; }
    uint64_t droppedFrames() const { return dropped_; }
    uint64_t fallbacks() const { return fallbacks_; }

private:
    double submitTimePercentile(double fraction) const;

    uint64_t submitted_ = 0;
    uint64_t dropped_ = 0;
    uint64_t fallbacks_ = 0;
    std::array<double, 256> submitMs_{};
    size_t sampleCount_ = 0;
    size_t sampleCursor_ = 0;
    Clock::time_point logged_{};
    uint64_t loggedSubmitted_ = 0;
    uint64_t loggedDropped_ = 0;
    bool firstFrameLogged_ = false;
};

} // namespace artemis_renderer
