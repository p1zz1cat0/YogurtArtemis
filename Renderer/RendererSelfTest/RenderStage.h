#pragma once

#import <Metal/Metal.h>

#import "../EAGLContext.h"
#include "../ArtemisRenderer.h"

#include <functional>

@class SelfTestLayer;

namespace artemis_renderer {

// A window layer and the EAGL calls that the engine makes. A frame has four
// colors: blue, white (top row), red, green (bottom row).
//
// Only one stage can exist at a time. The destructor shuts the renderer down,
// so the next stage starts ANGLE again.
class RenderStage {
public:
    // The value of YOGHOURT_SPATIAL_SCALER, or nullptr for no value.
    explicit RenderStage(const char *scaler);
    ~RenderStage();
    RenderStage(const RenderStage &) = delete;
    RenderStage &operator=(const RenderStage &) = delete;

    bool ready() const { return ready_; }

    // Input
    void requestScaler(const char *scaler);
    void setFrameSize(GLsizei width, GLsizei height);
    // Replaces the engine context, as CGpuRenderer does.
    bool replaceContext();
    // The new context makes its own renderbuffer and never gets the drawable.
    bool replaceContextWithoutDrawable();
    bool present();
    // The engine drew into the window surface.
    bool presentWindowFramebuffer();

    // Observation
    SpatialPresentation *spatial() const { return gRenderer.spatial.get(); }
    bool scaledLayerVisible() const;
    bool waitForGPU() const;
    // The layers got a drawable with the four colors, the top row first.
    bool windowShowsFrame() const;
    // False until something draws into the window layer.
    bool windowHasFrame() const;
    bool scaledLayerShowsFrame() const;

private:
    void makeContext();
    bool attachEngineFramebuffer(id<EAGLDrawable> drawable);
    void drawFrame();

    SelfTestLayer *layer_ = nil;
    EAGLContext *context_ = nil;
    // The first context stays alive, as in the engine.
    EAGLContext *replacedContext_ = nil;
    GLuint framebuffer_ = 0;
    GLsizei width_ = 8;
    GLsizei height_ = 8;
    bool ready_ = false;
};

// Blocks the queue of the scaled output, so submitted frames stay in flight.
class GPUStall {
public:
    GPUStall();
    ~GPUStall() { release(); }
    void release();

private:
    id<MTLSharedEvent> gate_;
};

bool WaitUntil(const std::function<bool()> &condition);
// True when an 8x8 texture has the four colors, the top row first.
bool ShowsFrame(id<MTLTexture> texture);

} // namespace artemis_renderer
