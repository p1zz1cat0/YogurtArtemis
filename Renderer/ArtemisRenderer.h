// Renderer state behind EAGLContext. The host view reads the engine frame
// size, and the self-test reads the result of each frame. Not part of the
// EAGL API.
#pragma once

#include "EAGLContext/ANGLERuntime.h"
#include "EAGLContext/SpatialOutput.h"
#include "EAGLContext/SpatialReport.h"

#include <memory>

namespace artemis_renderer {

struct SpatialPresentation {
    explicit SpatialPresentation(const ANGLERuntime &runtime) : output(runtime) {}

    SpatialOutput output;
    SpatialReport report;
    // Set by the first failure. Native presentation then continues until the
    // shutdown.
    bool disabled = false;
};

struct RendererState {
    ANGLERuntime angle;
    // A CAMetalLayer can have only one EGL surface, so all contexts share the
    // layer and its surface. The engine registers the layer one time.
    __weak CAMetalLayer *windowLayer = nil;
    EGLSurface windowSurface = EGL_NO_SURFACE;
    // The size of the renderbuffer that the engine draws into.
    GLsizei engineWidth = 0;
    GLsizei engineHeight = 0;
    // Made by the first frame that requests scaling.
    std::unique_ptr<SpatialPresentation> spatial;
};

extern RendererState gRenderer;

// Releases all renderer state. A new EAGLContext then starts ANGLE again.
// Release the EAGLContext objects first. Only the self-test starts the
// renderer again: the player stops with _exit, and the system releases all.
void ShutdownRenderer();

} // namespace artemis_renderer
