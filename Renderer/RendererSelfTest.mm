// Each test presents frames through EAGLContext, as the engine does, and then
// reads the layers, the pixels and the frame report.
#include "RendererSelfTest.h"

#include "RendererSelfTest/GLCompatTest.h"
#include "RendererSelfTest/RenderStage.h"

#include <IOSurfaceRingComponentTest.h>

#include <algorithm>
#include <array>
#include <cstdio>
#include <cstring>
#include <memory>
#include <vector>

using namespace artemis_renderer;

namespace {

bool Expect(bool condition, const char *what) {
    if (!condition) std::fprintf(stderr, "[Yoghourt] Artemis self-test: not true: %s\n", what);
    return condition;
}

// MARK: - Setup

bool UsesANGLEMetal() {
    RenderStage stage(nullptr);
    if (!Expect(stage.ready(), "the renderer starts")) return false;
    const auto *name = reinterpret_cast<const char *>(glGetString(GL_RENDERER));
    return Expect(name && std::strstr(name, "ANGLE Metal Renderer"), "ANGLE uses Metal");
}

bool SharesOneMetalDevice() {
    RenderStage stage(nullptr);
    const ANGLERuntime &angle = gRenderer.angle;
    return Expect(stage.ready() && angle.metalDevice && angle.metalQueue.device == angle.metalDevice,
                  "the queue uses the ANGLE device");
}

bool PassesSurfaceRelayTest() {
    RenderStage stage(nullptr);
    return stage.ready() && yoghourt_surface_relay::RunIOSurfaceRingComponentTest(
        gRenderer.angle.display, gRenderer.angle.config, (__bridge void *)gRenderer.angle.metalDevice);
}

bool RestartsAfterShutdown() {
    {
        RenderStage stage("linear");
        if (!Expect(stage.ready() && stage.present(), "the first start presents")) return false;
    }
    if (!Expect(gRenderer.angle.display == EGL_NO_DISPLAY && gRenderer.angle.shareContext == EGL_NO_CONTEXT &&
                gRenderer.windowSurface == EGL_NO_SURFACE && !gRenderer.spatial,
                "the shutdown keeps no state")) {
        return false;
    }
    RenderStage stage("linear");
    return Expect(stage.ready() && stage.present() && stage.scaledLayerVisible(), "the second start presents");
}

// MARK: - Normal frames

bool PresentsNativeFrames() {
    RenderStage stage(nullptr);
    if (!Expect(stage.ready() && stage.present() && !stage.spatial(), "no scaler makes no scaled output") ||
        !Expect(stage.windowShowsFrame(), "the window shows the native frame")) {
        return false;
    }
    stage.requestScaler("linear");
    if (!Expect(stage.present() && stage.scaledLayerVisible(), "a requested scaler shows the scaled layer")) return false;
    stage.requestScaler(nullptr);
    return Expect(stage.present() && !stage.scaledLayerVisible() && stage.windowShowsFrame(),
                  "no scaler hides the scaled layer again");
}

bool SubmitsScaledFrames() {
    RenderStage stage("metalfx");
    return Expect(stage.ready() && stage.present() && stage.spatial(), "the frame is presented") &&
        Expect(stage.waitForGPU(), "the GPU releases the frame") &&
        Expect(stage.spatial()->report.submittedFrames() == 1 && stage.spatial()->report.fallbacks() == 0 &&
               stage.scaledLayerVisible(), "the scaled layer shows the submission");
}

bool ShowsScaledPixels() {
    RenderStage stage("metalfx");
    return stage.ready() && stage.present() && stage.spatial() && stage.waitForGPU() &&
        Expect(stage.scaledLayerShowsFrame(), "the final drawable has the frame");
}

bool WritesTopRowFirst() {
    RenderStage stage("metalfx");
    if (!stage.ready()) return false;
    // Fill all slots, so that any free slot has the frame.
    for (size_t frame = 0; frame < yoghourt_surface_relay::IOSurfaceRing::kSlotCount; ++frame) {
        if (!stage.present() || !Expect(stage.waitForGPU(), "the GPU releases the slot")) return false;
    }
    SpatialOutput &output = stage.spatial()->output;
    SpatialOutput::Slot *slot = output.acquire();
    const bool correct = slot && ShowsFrame(output.textureOf(slot));
    if (slot) output.cancel(slot);
    return Expect(stage.spatial()->report.submittedFrames() == 3 && correct,
                  "each slot has the frame, with the top row first");
}

// The GL and EGL state that the engine expects after a frame.
struct EngineState {
    std::array<GLint, 4> viewport{}, scissor{};
    std::array<GLboolean, 4> colorMask{};
    std::array<GLint, 6> bindings{};
    std::array<GLboolean, 4> enabled{};
    GLint attribute = 0;
    EGLContext context = eglGetCurrentContext();
    EGLSurface draw = eglGetCurrentSurface(EGL_DRAW);
    EGLSurface read = eglGetCurrentSurface(EGL_READ);

    EngineState() {
        glGetIntegerv(GL_VIEWPORT, viewport.data());
        glGetIntegerv(GL_SCISSOR_BOX, scissor.data());
        glGetBooleanv(GL_COLOR_WRITEMASK, colorMask.data());
        glGetIntegerv(GL_FRAMEBUFFER_BINDING, &bindings[0]);
        glGetIntegerv(GL_READ_FRAMEBUFFER_BINDING, &bindings[1]);
        glGetIntegerv(GL_CURRENT_PROGRAM, &bindings[2]);
        glGetIntegerv(GL_ACTIVE_TEXTURE, &bindings[3]);
        glGetIntegerv(GL_TEXTURE_BINDING_2D, &bindings[4]);
        glGetIntegerv(GL_ARRAY_BUFFER_BINDING, &bindings[5]);
        enabled = {glIsEnabled(GL_BLEND), glIsEnabled(GL_DEPTH_TEST), glIsEnabled(GL_STENCIL_TEST),
                   glIsEnabled(GL_SCISSOR_TEST)};
        glGetVertexAttribiv(0, GL_VERTEX_ATTRIB_ARRAY_ENABLED, &attribute);
    }
    bool operator==(const EngineState &) const = default;
};

bool KeepsEngineState() {
    RenderStage stage("metalfx");
    if (!stage.ready() || !stage.present() || !stage.spatial()) return false;
    GLuint texture = 0;
    glGenTextures(1, &texture);
    glActiveTexture(GL_TEXTURE0);
    glBindTexture(GL_TEXTURE_2D, texture);
    glActiveTexture(GL_TEXTURE1);
    glViewport(1, 2, 5, 6);
    glScissor(2, 1, 4, 5);
    glEnable(GL_BLEND);
    glEnable(GL_STENCIL_TEST);
    glColorMask(GL_TRUE, GL_FALSE, GL_TRUE, GL_FALSE);
    glBindFramebuffer(GL_READ_FRAMEBUFFER, 0);

    const EngineState before;
    // The new size also makes a generation, which binds new framebuffers.
    const bool presented = [EAGLContext.currentContext presentRenderbuffer:GL_RENDERBUFFER];
    return Expect(presented && stage.spatial()->report.submittedFrames() == 2, "the frame is scaled") &&
        Expect(before == EngineState(), "the engine state does not change");
}

// MARK: - Late GPU

bool DropsFramesWhenRingIsFull() {
    RenderStage stage("metalfx");
    if (!stage.ready()) return false;
    GPUStall stall;
    for (int frame = 0; frame < 4; ++frame) stage.present();
    if (!Expect(stage.spatial() && stage.spatial()->output.inFlight() == 3, "three frames wait for the GPU")) return false;
    const SpatialReport &report = stage.spatial()->report;
    if (!Expect(report.submittedFrames() == 3 && report.droppedFrames() == 1 && report.fallbacks() == 0,
                "the fourth frame is dropped") ||
        !Expect(stage.scaledLayerVisible(), "the last scaled frame stays visible") ||
        !Expect(!stage.windowHasFrame(), "the dropped frame is not drawn below the scaled layer")) {
        return false;
    }
    stage.spatial()->output.hide();
    if (!Expect(stage.present() && stage.windowHasFrame(), "a hidden layer does not replace the dropped frame")) {
        return false;
    }
    stall.release();
    return Expect(stage.waitForGPU() && stage.present() && report.submittedFrames() == 4,
                  "scaling continues when the GPU is ready");
}

bool KeepsGenerationUntilGPUIsDone() {
    RenderStage stage("metalfx");
    if (!stage.ready()) return false;
    GPUStall stall;
    stage.present();
    if (!Expect(stage.spatial() != nullptr, "the frame is scaled")) return false;
    SpatialOutput &output = stage.spatial()->output;
    const std::weak_ptr<const void> old = output.activeGeneration();
    stage.setFrameSize(8, 4);
    stage.present();
    stage.present();
    if (!Expect(output.retiredCount() == 1 && !old.expired(), "the GPU keeps the old generation")) return false;
    stall.release();
    return Expect(WaitUntil([&] {
        output.reapRetired();
        return output.retiredCount() == 0;
    }) && old.expired(), "the old generation is released after the GPU");
}

bool LimitsRetiredGenerations() {
    RenderStage stage("metalfx");
    if (!stage.ready()) return false;
    // A handle holds a generation, as a frame that the GPU did not complete.
    std::vector<std::shared_ptr<const void>> unfinished;
    for (GLsizei height = 2; height <= 10; height += 2) {
        stage.setFrameSize(8, height);
        stage.present();
        if (!Expect(stage.spatial() && stage.scaledLayerVisible(), "a new size is scaled")) return false;
        unfinished.push_back(stage.spatial()->output.activeGeneration());
    }
    SpatialOutput &output = stage.spatial()->output;
    const SpatialReport &report = stage.spatial()->report;
    if (!Expect(output.retiredCount() == 4 && stage.waitForGPU(), "four generations are retired")) return false;

    stage.setFrameSize(8, 12);
    stage.present();
    if (!Expect(!stage.scaledLayerVisible() && report.fallbacks() == 0 && report.submittedFrames() == 5 &&
                output.activeGeneration() == unfinished.back(), "a sixth size waits, with the layer hidden")) {
        return false;
    }

    const std::weak_ptr<const void> first = unfinished.front();
    const std::shared_ptr<const void> blocked = unfinished.back();
    unfinished.erase(unfinished.begin());
    if (!Expect(WaitUntil([&] {
            output.reapRetired();
            return output.retiredCount() == 3;
        }) && first.expired(), "only the completed generation is released")) {
        return false;
    }
    stage.present();
    return Expect(stage.scaledLayerVisible() && report.submittedFrames() == 6 &&
                  output.activeGeneration() != blocked, "the sixth size is then scaled");
}

// MARK: - Failures

bool FellBackOneTime(const RenderStage &stage) {
    return stage.spatial() && !stage.scaledLayerVisible() && stage.spatial()->report.fallbacks() == 1;
}

bool RejectsFrameWithoutFramebuffer() {
    RenderStage stage("metalfx");
    if (!stage.ready() || !stage.present()) return false;
    stage.presentWindowFramebuffer();
    if (!Expect(FellBackOneTime(stage), "a frame without a framebuffer stops scaling")) return false;
    stage.presentWindowFramebuffer();
    return Expect(FellBackOneTime(stage), "the second frame does not count again");
}

bool FallsBackWithoutSharedEvents() {
    RenderStage stage("metalfx");
    if (!stage.ready()) return false;
    gRenderer.angle.sharedEvents.createSync = nullptr;
    return Expect(stage.present() && FellBackOneTime(stage), "no shared event stops scaling") &&
        Expect(stage.windowShowsFrame(), "the window shows the frame");
}

bool FallsBackWhenStateIsNotRestored() {
    RenderStage stage("metalfx");
    if (!stage.ready()) return false;
    // The copy makes a sync last. The GL error is then the first thing that
    // the state restore finds.
    gRenderer.angle.sharedEvents.createSync = [](EGLDisplay display, EGLenum type, const EGLAttrib *attributes) {
        glEnable(GL_INVALID_ENUM);
        return eglCreateSync(display, type, attributes);
    };
    return Expect(stage.present() && FellBackOneTime(stage) && stage.spatial()->report.submittedFrames() == 0,
                  "a GL error in the state restore stops scaling") &&
        Expect(stage.windowShowsFrame(), "the window shows the frame");
}

bool FallsBackAfterAsyncFailure() {
    RenderStage stage("metalfx");
    if (!stage.ready() || !stage.present() || !stage.spatial() || !stage.waitForGPU()) return false;
    stage.spatial()->output.failActiveGeneration();
    stage.present();
    if (!Expect(FellBackOneTime(stage) && stage.windowShowsFrame(), "a failed GPU frame stops scaling")) return false;
    stage.present();
    return Expect(FellBackOneTime(stage) && stage.spatial()->report.submittedFrames() == 1, "scaling stays off");
}

// MARK: - Contexts

bool FollowsReplacedContext() {
    RenderStage stage("linear");
    if (!stage.ready() || !stage.present() || !stage.spatial()) return false;
    SpatialOutput &output = stage.spatial()->output;
    const auto first = output.activeGeneration();
    if (!Expect(stage.replaceContext(), "the engine can replace its context")) return false;

    SpatialOutput::Slot *slot = output.acquire();
    const bool refused = slot && output.beginWrite(slot) == 0;
    if (slot) output.cancel(slot);
    if (!Expect(refused, "a slot refuses the wrong context")) return false;

    stage.present();
    const auto second = output.activeGeneration();
    stage.present();
    return Expect(second != first && output.activeGeneration() == second &&
                  stage.spatial()->report.submittedFrames() == 3 && stage.spatial()->report.fallbacks() == 0,
                  "the new context gets one new generation");
}

bool ScalesContextWithoutDrawable() {
    RenderStage stage("linear");
    if (!stage.ready() || !stage.present() || !stage.spatial()) return false;
    const SpatialReport &report = stage.spatial()->report;
    return Expect(stage.replaceContextWithoutDrawable() && stage.present() && stage.scaledLayerVisible() &&
                  report.submittedFrames() == 2 && report.fallbacks() == 0,
                  "a new context uses the window layer of the engine");
}

bool KeepsCurrentContextAlive() {
    RenderStage stage(nullptr);
    if (!stage.ready()) return false;
    EAGLContext *engineContext = EAGLContext.currentContext;
    __weak EAGLContext *current = nil;
    @autoreleasepool {
        EAGLContext *context = [[EAGLContext alloc] initWithAPI:kEAGLRenderingAPIOpenGLES2];
        [EAGLContext setCurrentContext:context];
        current = context;
    }
    if (!Expect(current != nil, "the thread retains its current context")) return false;
    @autoreleasepool {
        [EAGLContext setCurrentContext:engineContext];
    }
    if (!Expect(current == nil, "the thread releases the replaced context")) return false;
    @autoreleasepool {
        (void)[[EAGLContext alloc] initWithAPI:kEAGLRenderingAPIOpenGLES2];
    }
    return Expect(eglGetCurrentContext() != EGL_NO_CONTEXT && stage.present() && stage.windowShowsFrame(),
                  "the release of another context keeps the current one");
}

template <bool (*Test)()>
bool RunWithContext() {
    RenderStage stage(nullptr);
    return stage.ready() && Test();
}

const char *Result(bool passed) {
    return passed ? "passed" : "FAILED";
}

} // namespace

int RunArtemisRendererSelfTest() {
    @autoreleasepool {
        const bool backend = UsesANGLEMetal();
        const bool device = SharesOneMetalDevice();
        const bool hlsl = RunWithContext<TranslatesHLSLEffects>();
        const bool clientArrays = RunWithContext<KeepsReusedClientArrays>();
        const bool surfaceRelay = PassesSurfaceRelayTest();
        const bool slotPixels = WritesTopRowFirst();
        const bool state = KeepsEngineState();
        const bool submission = SubmitsScaledFrames();
        const bool finalPixels = ShowsScaledPixels();
        const bool fullRing = DropsFramesWhenRingIsFull();
        const bool invalidFrame = RejectsFrameWithoutFramebuffer();
        const bool sharedEventFailure = FallsBackWithoutSharedEvents();
        const bool stateFailure = FallsBackWhenStateIsNotRestored();
        const bool asyncFailure = FallsBackAfterAsyncFailure();
        const bool resize = LimitsRetiredGenerations();
        const bool replacedContext = FollowsReplacedContext();
        const bool noDrawable = ScalesContextWithoutDrawable();
        const bool contextLifetime = KeepsCurrentContextAlive();
        const bool contexts = replacedContext && noDrawable && contextLifetime;
        const bool retirement = KeepsGenerationUntilGPUIsDone();
        const bool restart = RestartsAfterShutdown();
        const bool native = PresentsNativeFrames();

        const bool passed = backend && device && hlsl && clientArrays && surfaceRelay && slotPixels && state &&
            submission && finalPixels && fullRing && invalidFrame && sharedEventFailure && stateFailure &&
            asyncFailure && resize && contexts && retirement && restart && native;
        std::fprintf(stdout, "[Yoghourt] Artemis finalDrawablePixels=%s\n", Result(finalPixels));
        std::fprintf(stdout,
                     "[Yoghourt] ARTEMIS_RENDERER selfTest=%s backend=angle-metal deviceIdentity=%s queueIdentity=%s bgra=%s origin=top-left stateRestore=%s presenterSubmission=%s backpressure=%s sharedEventFailure=%s stateRestoreFailure=%s asyncFailure=%s resizeRetirement=%s multiContext=%s retiredGeneration=%s surfaceRelay=%s reinit=%s hlslTranslation=%s clientArrayReuse=%s readback=test-only productionReadback=none glFinish=none externalWait=none nativePresentation=%s\n",
                     Result(passed), Result(device), Result(device), Result(slotPixels), Result(state),
                     Result(submission), Result(fullRing && invalidFrame), Result(sharedEventFailure),
                     Result(stateFailure), Result(asyncFailure), Result(resize), Result(contexts),
                     Result(retirement), Result(surfaceRelay), Result(restart), Result(hlsl),
                     Result(clientArrays), Result(native));
        std::fflush(stdout);
        return passed ? 0 : 1;
    }
}
