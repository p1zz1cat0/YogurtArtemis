#include "RenderStage.h"

#import <QuartzCore/CAMetalLayer.h>
#import <objc/runtime.h>

#include <chrono>
#include <cstdlib>
#include <thread>

// Keeps the last drawable texture. It must not have instance variables: the
// scaled layer changes to this class after its creation.
@interface SelfTestLayer : CAMetalLayer <EAGLDrawable>
@property(nonatomic, readonly) id<MTLTexture> lastTexture;
@end

@implementation SelfTestLayer
- (id<CAMetalDrawable>)nextDrawable {
    id<CAMetalDrawable> drawable = [super nextDrawable];
    objc_setAssociatedObject(self, @selector(lastTexture), drawable.texture, OBJC_ASSOCIATION_RETAIN);
    return drawable;
}

- (id<MTLTexture>)lastTexture {
    return objc_getAssociatedObject(self, @selector(lastTexture));
}

- (void)addSublayer:(CALayer *)layer {
    if (object_getClass(layer) == CAMetalLayer.class) object_setClass(layer, SelfTestLayer.class);
    [super addSublayer:layer];
}
@end

namespace artemis_renderer {

namespace {
constexpr int kWindowSize = 8;
constexpr const char *kScalerVariable = "YOGHOURT_SPATIAL_SCALER";
} // namespace

RenderStage::RenderStage(const char *scaler) {
    requestScaler(scaler);
    layer_ = [SelfTestLayer layer];
    layer_.frame = CGRectMake(0, 0, kWindowSize, kWindowSize);
    layer_.contentsScale = 1;
    layer_.drawableSize = CGSizeMake(kWindowSize, kWindowSize);
    layer_.pixelFormat = MTLPixelFormatBGRA8Unorm;
    layer_.framebufferOnly = NO;
    makeContext();
    ready_ = attachEngineFramebuffer(layer_);
}

RenderStage::~RenderStage() {
    [EAGLContext setCurrentContext:nil];
    context_ = nil;
    replacedContext_ = nil;
    ShutdownRenderer();
    unsetenv(kScalerVariable);
}

// MARK: - Input

void RenderStage::requestScaler(const char *scaler) {
    scaler ? setenv(kScalerVariable, scaler, 1) : unsetenv(kScalerVariable);
}

void RenderStage::makeContext() {
    context_ = [[EAGLContext alloc] initWithAPI:kEAGLRenderingAPIOpenGLES2];
}

bool RenderStage::attachEngineFramebuffer(id<EAGLDrawable> drawable) {
    if (!context_ || ![EAGLContext setCurrentContext:context_]) return false;
    GLuint renderbuffer = 0;
    glGenFramebuffers(1, &framebuffer_);
    glGenRenderbuffers(1, &renderbuffer);
    glBindFramebuffer(GL_FRAMEBUFFER, framebuffer_);
    glBindRenderbuffer(GL_RENDERBUFFER, renderbuffer);
    if (!drawable) {
        glRenderbufferStorage(GL_RENDERBUFFER, GL_RGBA8_OES, width_, height_);
    } else if (![context_ renderbufferStorage:GL_RENDERBUFFER fromDrawable:drawable]) {
        return false;
    }
    glFramebufferRenderbuffer(GL_FRAMEBUFFER, GL_COLOR_ATTACHMENT0, GL_RENDERBUFFER, renderbuffer);
    return gRenderer.engineWidth == kWindowSize && gRenderer.engineHeight == kWindowSize &&
        glCheckFramebufferStatus(GL_FRAMEBUFFER) == GL_FRAMEBUFFER_COMPLETE;
}

void RenderStage::setFrameSize(GLsizei width, GLsizei height) {
    width_ = width;
    height_ = height;
    glRenderbufferStorage(GL_RENDERBUFFER, GL_RGBA8_OES, width, height);
}

bool RenderStage::replaceContext() {
    replacedContext_ = context_;
    makeContext();
    return attachEngineFramebuffer(layer_);
}

bool RenderStage::replaceContextWithoutDrawable() {
    replacedContext_ = context_;
    makeContext();
    return attachEngineFramebuffer(nil);
}

void RenderStage::drawFrame() {
    const GLsizei halfWidth = width_ / 2, halfHeight = height_ / 2;
    const auto fill = [&](int column, int row, float red, float green, float blue) {
        glScissor(column * halfWidth, row * halfHeight, halfWidth, halfHeight);
        glClearColor(red, green, blue, 1);
        glClear(GL_COLOR_BUFFER_BIT);
    };
    glViewport(0, 0, width_, height_);
    glEnable(GL_SCISSOR_TEST);
    fill(0, 0, 1, 0, 0);
    fill(1, 0, 0, 1, 0);
    fill(0, 1, 0, 0, 1);
    fill(1, 1, 1, 1, 1);
}

bool RenderStage::present() {
    glBindFramebuffer(GL_FRAMEBUFFER, framebuffer_);
    drawFrame();
    return [context_ presentRenderbuffer:GL_RENDERBUFFER];
}

bool RenderStage::presentWindowFramebuffer() {
    glBindFramebuffer(GL_FRAMEBUFFER, 0);
    return [context_ presentRenderbuffer:GL_RENDERBUFFER];
}

// MARK: - Observation

bool RenderStage::scaledLayerVisible() const {
    CALayer *scaled = layer_.sublayers.firstObject;
    return scaled && !scaled.hidden;
}

bool RenderStage::scaledLayerShowsFrame() const {
    return ShowsFrame(static_cast<SelfTestLayer *>(layer_.sublayers.firstObject).lastTexture);
}

bool RenderStage::windowShowsFrame() const {
    glFinish();
    return ShowsFrame(layer_.lastTexture);
}

bool RenderStage::windowHasFrame() const {
    return layer_.lastTexture != nil;
}

bool RenderStage::waitForGPU() const {
    return WaitUntil([this] { return spatial() && spatial()->output.inFlight() == 0; });
}

bool WaitUntil(const std::function<bool()> &condition) {
    const auto deadline = std::chrono::steady_clock::now() + std::chrono::seconds(5);
    while (!condition()) {
        if (std::chrono::steady_clock::now() > deadline) return false;
        std::this_thread::sleep_for(std::chrono::milliseconds(1));
    }
    return true;
}

bool ShowsFrame(id<MTLTexture> texture) {
    constexpr NSUInteger kRowBytes = kWindowSize * 4;
    if (texture.width != kWindowSize || texture.height != kWindowSize) return false;
    id<MTLBuffer> pixels = [gRenderer.angle.metalDevice newBufferWithLength:kRowBytes * kWindowSize
                                                                    options:MTLResourceStorageModeShared];
    id<MTLCommandBuffer> commands = [gRenderer.angle.metalQueue commandBuffer];
    id<MTLBlitCommandEncoder> blit = [commands blitCommandEncoder];
    [blit copyFromTexture:texture
                     sourceSlice:0
                     sourceLevel:0
                    sourceOrigin:MTLOriginMake(0, 0, 0)
                      sourceSize:MTLSizeMake(kWindowSize, kWindowSize, 1)
                        toBuffer:pixels
               destinationOffset:0
          destinationBytesPerRow:kRowBytes
        destinationBytesPerImage:kRowBytes * kWindowSize];
    [blit endEncoding];
    [commands commit];
    [commands waitUntilCompleted];

    const auto isBGR = [&](int x, int y, uint8_t blue, uint8_t green, uint8_t red) {
        const auto *pixel = static_cast<const uint8_t *>(pixels.contents) + y * kRowBytes + x * 4;
        return pixel[0] == blue && pixel[1] == green && pixel[2] == red && pixel[3] == 255;
    };
    return commands.status == MTLCommandBufferStatusCompleted &&
        isBGR(1, 1, 255, 0, 0) && isBGR(6, 1, 255, 255, 255) &&
        isBGR(1, 6, 0, 0, 255) && isBGR(6, 6, 0, 255, 0);
}

// MARK: - Faults

GPUStall::GPUStall() : gate_([gRenderer.angle.metalDevice newSharedEvent]) {
    id<MTLCommandBuffer> blocked = [gRenderer.angle.metalQueue commandBuffer];
    [blocked encodeWaitForEvent:gate_ value:1];
    [blocked commit];
}

void GPUStall::release() {
    gate_.signaledValue = 1;
}

} // namespace artemis_renderer
