#include "SpatialOutput.h"

#include <atomic>

namespace artemis_renderer {

using yoghourt_spatial::FrameOrigin;
using yoghourt_spatial::MetalTextureFrame;
using yoghourt_spatial::Options;
using yoghourt_spatial::PixelFormat;
using yoghourt_spatial::Presenter;
using yoghourt_spatial::ScalerMode;
using yoghourt_surface_relay::IOSurfaceRing;
using yoghourt_surface_relay::IOSurfaceRingConfig;

namespace {
constexpr size_t kMaximumRetiredGenerations = 4;
} // namespace

struct SpatialOutput::Generation {
    // The slot framebuffers belong to this context.
    EGLContext producer = EGL_NO_CONTEXT;
    IOSurfaceRing ring;
    std::unique_ptr<Presenter> presenter;
    std::atomic_bool failed{false};

    ~Generation() {
        presenter.reset();
        ring.reset();
    }
};

// Keeps the generation alive until the GPU completes the frame.
struct SpatialOutput::SubmittedFrame {
    std::shared_ptr<Generation> generation;
    Slot *slot;
};

SpatialOutput::SpatialOutput(const ANGLERuntime &runtime) : runtime_(runtime) {}

SpatialOutput::~SpatialOutput() {
    if (active_) active_->presenter->drain();
    for (const auto &generation : retired_) generation->presenter->drain();
    [layer_ removeFromSuperlayer];
}

// MARK: - Layer

void SpatialOutput::cover(CAMetalLayer *baseLayer) {
    if (!layer_) {
        layer_ = [CAMetalLayer layer];
        layer_.device = runtime_.metalDevice;
        layer_.pixelFormat = MTLPixelFormatBGRA8Unorm;
        layer_.framebufferOnly = NO;
        layer_.maximumDrawableCount = 3;
        layer_.opaque = YES;
        layer_.hidden = YES;
    }
    if (layer_.superlayer != baseLayer) [baseLayer addSublayer:layer_];
    layer_.frame = baseLayer.bounds;
    layer_.contentsScale = baseLayer.contentsScale;
    layer_.drawableSize = baseLayer.drawableSize;
}

void SpatialOutput::show() {
    layer_.hidden = NO;
}

void SpatialOutput::hide() {
    layer_.hidden = YES;
}

bool SpatialOutput::visible() const {
    return layer_ && !layer_.hidden;
}

// MARK: - Generations

void SpatialOutput::reapRetired() {
    std::erase_if(retired_, [](const auto &generation) {
        return generation.use_count() == 1 && generation->presenter->isIdle();
    });
}

SpatialOutput::Readiness SpatialOutput::prepare(ScalerMode scaler, int width, int height) {
    if (active_ && active_->ring.width() == width && active_->ring.height() == height &&
        active_->producer == eglGetCurrentContext()) {
        return Readiness::ready;
    }
    if (retired_.size() >= kMaximumRetiredGenerations) return Readiness::tooManyRetired;
    auto next = makeGeneration(scaler, width, height);
    if (!next) return Readiness::failed;
    if (active_) retired_.push_back(std::move(active_));
    active_ = std::move(next);
    return Readiness::ready;
}

std::shared_ptr<SpatialOutput::Generation> SpatialOutput::makeGeneration(
    ScalerMode scaler, int width, int height) const {
    auto generation = std::make_shared<Generation>();
    generation->producer = eglGetCurrentContext();

    IOSurfaceRingConfig config;
    config.display = runtime_.display;
    config.config = runtime_.config;
    config.metalDevice = (__bridge void *)runtime_.metalDevice;
    config.width = width;
    config.height = height;
    config.syncAPI = runtime_.sharedEvents;
    if (!generation->ring.rebuild(config)) return nullptr;

    Options options;
    options.scaler = scaler;
    options.metalDevice = (__bridge void *)runtime_.metalDevice;
    options.commandQueue = (__bridge void *)runtime_.metalQueue;
    generation->presenter = std::make_unique<Presenter>((__bridge void *)layer_, width, height, options);
    return generation->presenter->isActive() ? generation : nullptr;
}

bool SpatialOutput::takeAsyncFailure() {
    return active_ && active_->failed.exchange(false, std::memory_order_acq_rel);
}

// MARK: - Frames

SpatialOutput::Slot *SpatialOutput::acquire() {
    return active_->ring.acquire();
}

GLuint SpatialOutput::beginWrite(Slot *slot) {
    const GLuint framebuffer = active_->ring.framebufferOf(slot);
    return framebuffer != 0 && active_->ring.waitPreviousMetalDone(slot) ? framebuffer : 0;
}

bool SpatialOutput::endWrite(Slot *slot) {
    return active_->ring.signalAngleReady(slot);
}

bool SpatialOutput::submit(Slot *slot) {
    IOSurfaceRing &ring = active_->ring;
    if (!ring.assignMetalDone(slot)) return false;
    auto submitted = std::make_unique<SubmittedFrame>(active_, slot);
    const MetalTextureFrame frame(
        ring.textureOf(slot), ring.width(), ring.height(), PixelFormat::bgra8Unorm,
        ring.angleReadyEvent(), ring.angleReadyValueOf(slot),
        ring.metalDoneEvent(), ring.metalDoneValueOf(slot),
        frameCompleted, submitted.get(), FrameOrigin::topLeft);
    if (!active_->presenter->present(frame)) return false;
    // The presenter calls frameCompleted for each frame that it accepts.
    (void)submitted.release();
    return true;
}

void SpatialOutput::frameCompleted(void *context, bool succeeded) {
    const std::unique_ptr<SubmittedFrame> frame(static_cast<SubmittedFrame *>(context));
    frame->generation->ring.complete(frame->slot, succeeded);
    if (!succeeded) frame->generation->failed.store(true, std::memory_order_release);
}

void SpatialOutput::cancel(Slot *slot) {
    active_->ring.forceFree(slot);
}

size_t SpatialOutput::inFlight() const {
    return active_ ? active_->ring.inFlight() : 0;
}

// MARK: - Self-test

id<MTLTexture> SpatialOutput::textureOf(const Slot *slot) const {
    return (__bridge id<MTLTexture>)active_->ring.textureOf(slot);
}

void SpatialOutput::failActiveGeneration() {
    active_->failed.store(true, std::memory_order_release);
}

} // namespace artemis_renderer
