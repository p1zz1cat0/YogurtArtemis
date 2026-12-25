#pragma once

#import <Metal/Metal.h>
#import <QuartzCore/CAMetalLayer.h>

#include "ANGLERuntime.h"

#include <IOSurfaceRing.h>
#include <YoghourtSpatialPresenter.h>

#include <cstddef>
#include <memory>
#include <vector>

namespace artemis_renderer {

// The scaled output: a layer above the engine layer, and the frame ring and
// presenter that draw into it. One ring and its presenter are a generation.
// A new frame size or a new EGL context needs a new generation. The old one
// stays until the GPU releases its frames.
//
// Call from the thread of the current EGL context.
class SpatialOutput {
public:
    using Slot = yoghourt_surface_relay::IOSurfaceRing::Slot;
    enum class Readiness { ready, tooManyRetired, failed };

    explicit SpatialOutput(const ANGLERuntime &runtime);
    // Waits for the submitted frames, then removes the layer.
    ~SpatialOutput();
    SpatialOutput(const SpatialOutput &) = delete;
    SpatialOutput &operator=(const SpatialOutput &) = delete;

    // Puts the layer above the base layer, with the same size. The layer
    // stays hidden until show().
    void cover(CAMetalLayer *baseLayer);
    void show();
    void hide();
    bool visible() const;

    // Releases the retired generations that the GPU does not use.
    void reapRetired();
    // Makes sure that the active generation agrees with the frame size and
    // the current EGL context.
    Readiness prepare(yoghourt_spatial::ScalerMode scaler, int width, int height);
    // True one time after a submitted frame of the active generation fails.
    bool takeAsyncFailure();

    // nullptr when the GPU uses all slots. Give each slot to submit() or
    // cancel().
    Slot *acquire();
    // The framebuffer to draw the frame into, or 0. Metal reads the top row
    // of the frame from the bottom GL row.
    GLuint beginWrite(Slot *slot);
    bool endWrite(Slot *slot);
    // The slot becomes free when the GPU completes the frame. After a
    // failure, call cancel().
    [[nodiscard]] bool submit(Slot *slot);
    void cancel(Slot *slot);

    size_t inFlight() const;
    size_t retiredCount() const { return retired_.size(); }

    // For the self-test. A caller that keeps the handle holds the generation
    // in the same way as a frame that the GPU did not complete.
    std::shared_ptr<const void> activeGeneration() const { return active_; }
    id<MTLTexture> textureOf(const Slot *slot) const;
    void failActiveGeneration();

private:
    struct Generation;
    struct SubmittedFrame;

    static void frameCompleted(void *context, bool succeeded);
    std::shared_ptr<Generation> makeGeneration(yoghourt_spatial::ScalerMode scaler, int width, int height) const;

    const ANGLERuntime &runtime_;
    CAMetalLayer *layer_ = nil;
    std::shared_ptr<Generation> active_;
    std::vector<std::shared_ptr<Generation>> retired_;
};

} // namespace artemis_renderer
