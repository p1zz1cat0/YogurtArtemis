// The EAGL API of iOS on ANGLE Metal, for the Artemis static library. This
// file selects how each engine frame gets to the window.
#import "EAGLContext.h"

#include "ArtemisRenderer.h"
#include "EAGLContext/FramebufferBlit.h"
#include "EAGLContext/FramebufferProbe.h"

#include <algorithm>
#include <cstdlib>
#include <cstring>

namespace artemis_renderer {

using yoghourt_spatial::ScalerMode;

RendererState gRenderer;

namespace {

// EAGL retains the current context of each thread. ARC permits a strong
// thread-local object only as a structure member.
struct CurrentContext {
    EAGLContext *context = nil;
};
thread_local CurrentContext tCurrent;

// nullptr when the launcher did not request scaling.
const char *RequestedScaler() {
    const char *name = std::getenv("YOGHOURT_SPATIAL_SCALER");
    if (!name || !name[0]) name = std::getenv("YOGHOURT_ARTEMIS_SPATIAL_SCALER");
    return name && name[0] && std::strcmp(name, "0") != 0 ? name : nullptr;
}

ScalerMode ScalerModeNamed(const char *name) {
    if (std::strcmp(name, "linear") == 0) return ScalerMode::linear;
    if (std::strcmp(name, "cunny") == 0) return ScalerMode::cuNNy;
    if (std::strcmp(name, "cunny+metalfx") == 0) return ScalerMode::cuNNyPlusMetalFX;
    return ScalerMode::metalFX;
}

void FallBackToNative(SpatialPresentation &spatial, const char *reason) {
    spatial.output.hide();
    if (!spatial.disabled) spatial.report.recordFallback(reason);
    spatial.disabled = true;
}

bool CopyFrameToSlot(SpatialOutput &output, SpatialOutput::Slot *slot, const FramebufferView &frame) {
    // Save the state first: the first use of a slot changes the bindings.
    const SavedBlitState engineState;
    const FramebufferView target{output.beginWrite(slot), frame.width, frame.height};
    const bool copied = target.name != 0 && BlitColor(frame, target, RowOrder::reversed) &&
        output.endWrite(slot);
    return engineState.restore() && copied;
}

// Returns false when the frame needs native presentation.
bool PresentScaled(const FramebufferView &frame) {
    const char *scaler = RequestedScaler();
    if (!scaler) {
        if (gRenderer.spatial) gRenderer.spatial->output.hide();
        return false;
    }
    CAMetalLayer *layer = gRenderer.windowLayer;
    if (!layer || frame.name == 0 || frame.width <= 0 || frame.height <= 0 || !gRenderer.angle.metalQueue) {
        if (gRenderer.spatial) FallBackToNative(*gRenderer.spatial, "the frame has no source, no size or no target");
        return false;
    }

    if (!gRenderer.spatial) gRenderer.spatial = std::make_unique<SpatialPresentation>(gRenderer.angle);
    SpatialPresentation &spatial = *gRenderer.spatial;
    SpatialOutput &output = spatial.output;
    output.cover(layer);
    const auto started = SpatialReport::Clock::now();
    output.reapRetired();
    if (spatial.disabled) return false;

    if (output.takeAsyncFailure()) {
        FallBackToNative(spatial, "the GPU did not complete a submitted frame");
        return false;
    }
    const auto readiness = output.prepare(ScalerModeNamed(scaler), frame.width, frame.height);
    if (readiness == SpatialOutput::Readiness::failed) {
        FallBackToNative(spatial, "the frame ring or the presenter did not start");
        return false;
    }
    if (readiness == SpatialOutput::Readiness::tooManyRetired) {
        // The layer shows a frame of the old size. Hide it until the GPU
        // releases a generation.
        output.hide();
        return false;
    }

    SpatialOutput::Slot *slot = output.acquire();
    if (!slot) {
        spatial.report.recordDroppedFrame();
        spatial.report.logMetricsIfDue(output.inFlight(), output.retiredCount());
        // A visible layer continues to show the last frame, and it hides a
        // native frame.
        return output.visible();
    }
    if (!CopyFrameToSlot(output, slot, frame) || !output.submit(slot)) {
        output.cancel(slot);
        FallBackToNative(spatial, "the frame copy or the submission failed");
        return false;
    }
    spatial.report.recordSubmission(SpatialReport::Clock::now() - started);
    spatial.report.logMetricsIfDue(output.inFlight(), output.retiredCount());
    spatial.report.logFirstFrame(scaler);
    output.show();
    return true;
}

void CopyFrameToWindow(const FramebufferView &frame) {
    ProbeFramebuffer(frame.name);
    FramebufferView window{0, frame.width, frame.height};
    if (CAMetalLayer *layer = gRenderer.windowLayer) {
        window.width = static_cast<GLsizei>(std::max(1.0, layer.drawableSize.width));
        window.height = static_cast<GLsizei>(std::max(1.0, layer.drawableSize.height));
    }
    const SavedBlitState engineState;
    (void)BlitColor(frame, window, RowOrder::same);
    (void)engineState.restore();
}

} // namespace

void ShutdownRenderer() {
    gRenderer.spatial.reset();
    [EAGLContext setCurrentContext:nil];
    if (gRenderer.windowSurface != EGL_NO_SURFACE) {
        eglDestroySurface(gRenderer.angle.display, gRenderer.windowSurface);
    }
    gRenderer.angle.stop();
    gRenderer = {};
}

} // namespace artemis_renderer

using namespace artemis_renderer;

@implementation EAGLContext {
    EGLContext _context;
    EGLSurface _surface;
}

- (instancetype)initWithAPI:(EAGLRenderingAPI)api {
    self = [super init];
    if (!self) return nil;
    if (!gRenderer.angle.start()) {
        NSLog(@"EAGLContext: explicit ANGLE Metal initialization failed");
        return nil;
    }
    _context = gRenderer.angle.makeContext();
    if (_context == EGL_NO_CONTEXT) {
        NSLog(@"EAGLContext: failed to create context");
        return nil;
    }
    // CGpuRenderer can replace its context after it registers the drawable.
    // The new context must have the window surface from the start.
    _surface = gRenderer.windowSurface;
    NSLog(@"[compat] created EAGLContext %@ surface=%p", self, _surface);
    return self;
}

- (void)dealloc {
    if (_context != EGL_NO_CONTEXT) eglDestroyContext(gRenderer.angle.display, _context);
}

+ (BOOL)setCurrentContext:(EAGLContext *)context {
    // A context without a surface can still make GL resources.
    const EGLSurface surface = context ? context->_surface : EGL_NO_SURFACE;
    if (!eglMakeCurrent(gRenderer.angle.display, surface, surface, context ? context->_context : EGL_NO_CONTEXT)) {
        return NO;
    }
    tCurrent.context = context;
    return YES;
}

+ (EAGLContext *)currentContext {
    static BOOL reported = NO;
    if (!reported) {
        reported = YES;
        NSLog(@"[compat] EAGLContext.currentContext -> %p", tCurrent.context);
    }
    return tCurrent.context;
}

- (BOOL)renderbufferStorage:(NSUInteger)target fromDrawable:(id<EAGLDrawable>)drawable {
    NSLog(@"[compat] renderbufferStorage target=%lu drawable=%@", (unsigned long)target, [drawable class]);
    if (![drawable isKindOfClass:CAMetalLayer.class]) {
        NSLog(@"EAGLContext: drawable must be CAMetalLayer, got %@", [drawable class]);
        return NO;
    }
    CAMetalLayer *layer = (CAMetalLayer *)drawable;
    gRenderer.windowLayer = layer;
    // ANGLE and the scaled output need the same device.
    layer.device = gRenderer.angle.metalDevice;

    if (gRenderer.windowSurface == EGL_NO_SURFACE) {
        const EGLint attributes[] = {EGL_NONE};
        gRenderer.windowSurface = eglCreateWindowSurface(
            gRenderer.angle.display, gRenderer.angle.config, layer, attributes);
    } else {
        NSLog(@"EAGLContext: reusing shared window surface");
    }
    _surface = gRenderer.windowSurface;
    if (_surface == EGL_NO_SURFACE) {
        NSLog(@"EAGLContext: eglCreateWindowSurface failed. EGL error=0x%x", eglGetError());
        NSLog(@"  CAMetalLayer device=%p size=%.0fx%.0f scale=%.1f", (__bridge void *)layer.device,
              layer.drawableSize.width, layer.drawableSize.height, layer.contentsScale);
        return NO;
    }
    [EAGLContext setCurrentContext:self];

    if (target == GL_RENDERBUFFER) [self allocateBoundRenderbuffer:layer.drawableSize];
    NSLog(@"EAGLContext: surface created successfully! device=%p", (__bridge void *)layer.device);
    return YES;
}

// The iOS renderer binds its renderbuffer and expects EAGL to allocate it.
// Without storage, the engine framebuffer is incomplete.
- (void)allocateBoundRenderbuffer:(CGSize)size {
    GLint renderbuffer = 0;
    glGetIntegerv(GL_RENDERBUFFER_BINDING, &renderbuffer);
    if (renderbuffer == 0) return;
    gRenderer.engineWidth = static_cast<GLsizei>(std::max(1.0, size.width));
    gRenderer.engineHeight = static_cast<GLsizei>(std::max(1.0, size.height));
    glRenderbufferStorage(GL_RENDERBUFFER, GL_RGBA8_OES, gRenderer.engineWidth, gRenderer.engineHeight);
    NSLog(@"[compat] renderbuffer %d storage=%dx%d error=0x%x",
          renderbuffer, gRenderer.engineWidth, gRenderer.engineHeight, glGetError());
}

- (BOOL)presentRenderbuffer:(NSUInteger)target {
    GLint framebuffer = 0;
    GLint viewport[4] = {};
    glGetIntegerv(GL_FRAMEBUFFER_BINDING, &framebuffer);
    glGetIntegerv(GL_VIEWPORT, viewport);
    static bool reported = false;
    if (!reported) {
        reported = true;
        NSLog(@"[compat] first presentRenderbuffer sourceFBO=%d viewport=%d,%d %dx%d",
              framebuffer, viewport[0], viewport[1], viewport[2], viewport[3]);
    }
    const FramebufferView frame{
        static_cast<GLuint>(framebuffer),
        viewport[2] > 0 ? viewport[2] : gRenderer.engineWidth,
        viewport[3] > 0 ? viewport[3] : gRenderer.engineHeight,
    };

    if (PresentScaled(frame)) return YES;
    // Framebuffer 0 is the window surface: the engine already drew into it.
    if (frame.name != 0 && frame.width > 0 && frame.height > 0) CopyFrameToWindow(frame);
    return eglSwapBuffers(gRenderer.angle.display, _surface);
}

@end
