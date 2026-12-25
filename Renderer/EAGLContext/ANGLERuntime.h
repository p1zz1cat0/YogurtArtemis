#pragma once

#import <Metal/Metal.h>

#include "ANGLE.h"

#include <IOSurfaceRing.h>

#include <optional>

namespace artemis_renderer {

// The ANGLE Metal display of the process, and the objects that all contexts
// and the scaled output use.
struct ANGLERuntime {
    EGLDisplay display = EGL_NO_DISPLAY;
    EGLConfig config = nullptr;
    EGLContext shareContext = EGL_NO_CONTEXT;
    // The device that ANGLE uses. Layers and textures must be on it.
    id<MTLDevice> metalDevice = nil;
    id<MTLCommandQueue> metalQueue = nil;
    yoghourt_surface_relay::EGLSharedEventAPI sharedEvents{
        eglCreateSync, eglDestroySync, eglWaitSync, eglCopyMetalSharedEventANGLE};

    // Tries one time. A later call returns the same result until stop().
    bool start();
    // A context in the share group, or EGL_NO_CONTEXT.
    EGLContext makeContext() const;
    void stop();

private:
    bool openDisplay();
    bool findMetalDevice();
    bool chooseConfig();

    std::optional<bool> started_;
};

} // namespace artemis_renderer
