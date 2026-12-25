#include "ANGLERuntime.h"

#include <cstdio>
#include <cstring>

namespace artemis_renderer {

bool ANGLERuntime::start() {
    if (started_) return *started_;
    started_ = false;
    if (!openDisplay() || !findMetalDevice() || !chooseConfig()) return false;

    shareContext = makeContext();
    if (shareContext == EGL_NO_CONTEXT) {
        fprintf(stderr, "EGL: share context creation failed\n");
        return false;
    }
    printf("EGL: share context created\n");
    started_ = true;
    return true;
}

bool ANGLERuntime::openDisplay() {
    const char *clientExtensions = eglQueryString(EGL_NO_DISPLAY, EGL_EXTENSIONS);
    if (!clientExtensions || !strstr(clientExtensions, "EGL_ANGLE_platform_angle_metal")) {
        fprintf(stderr, "EGL: ANGLE Metal platform unavailable\n");
        return false;
    }
    const EGLint attributes[] = {
        EGL_PLATFORM_ANGLE_TYPE_ANGLE, EGL_PLATFORM_ANGLE_TYPE_METAL_ANGLE,
        EGL_NONE,
    };
    display = eglGetPlatformDisplayEXT(EGL_PLATFORM_ANGLE_ANGLE, EGL_DEFAULT_DISPLAY, attributes);
    if (display == EGL_NO_DISPLAY) {
        fprintf(stderr, "EGL: no display\n");
        return false;
    }
    EGLint major = 0, minor = 0;
    if (!eglInitialize(display, &major, &minor)) {
        fprintf(stderr, "EGL: init failed\n");
        return false;
    }
    printf("EGL %d.%d initialized\n", major, minor);

    const char *extensions = eglQueryString(display, EGL_EXTENSIONS);
    if (!extensions || !strstr(extensions, "EGL_ANGLE_iosurface_client_buffer") ||
        !strstr(extensions, "EGL_ANGLE_metal_shared_event_sync")) {
        fprintf(stderr, "EGL: required ANGLE Metal IOSurface/shared-event extensions unavailable\n");
        return false;
    }
    return true;
}

bool ANGLERuntime::findMetalDevice() {
    EGLAttrib deviceAttribute = 0, metalAttribute = 0;
    if (!eglQueryDisplayAttribEXT(display, EGL_DEVICE_EXT, &deviceAttribute)) {
        fprintf(stderr, "EGL: could not query ANGLE device\n");
        return false;
    }
    const auto device = reinterpret_cast<EGLDeviceEXT>(deviceAttribute);
    const char *extensions = eglQueryDeviceStringEXT(device, EGL_EXTENSIONS);
    if (!extensions || !strstr(extensions, "EGL_ANGLE_device_metal") ||
        !eglQueryDeviceAttribEXT(device, EGL_METAL_DEVICE_ANGLE, &metalAttribute)) {
        fprintf(stderr, "EGL: could not query ANGLE Metal device\n");
        return false;
    }
    metalDevice = (__bridge id<MTLDevice>)reinterpret_cast<void *>(metalAttribute);
    metalQueue = [metalDevice newCommandQueue];
    if (!metalDevice || !metalQueue) {
        fprintf(stderr, "EGL: ANGLE Metal device or SpatialPresenter queue unavailable\n");
        return false;
    }
    return true;
}

bool ANGLERuntime::chooseConfig() {
    const EGLint attributes[] = {
        EGL_SURFACE_TYPE, EGL_WINDOW_BIT | EGL_PBUFFER_BIT,
        EGL_RENDERABLE_TYPE, EGL_OPENGL_ES2_BIT,
        EGL_RED_SIZE, 8,
        EGL_GREEN_SIZE, 8,
        EGL_BLUE_SIZE, 8,
        EGL_ALPHA_SIZE, 8,
        EGL_DEPTH_SIZE, 24,
        EGL_STENCIL_SIZE, 8,
        EGL_NONE,
    };
    EGLint count = 0;
    if (!eglChooseConfig(display, attributes, &config, 1, &count) || count == 0) {
        fprintf(stderr, "EGL: no config found\n");
        return false;
    }
    return true;
}

EGLContext ANGLERuntime::makeContext() const {
    const EGLint attributes[] = {EGL_CONTEXT_CLIENT_VERSION, 2, EGL_NONE};
    return eglCreateContext(display, config, shareContext, attributes);
}

void ANGLERuntime::stop() {
    if (shareContext != EGL_NO_CONTEXT) eglDestroyContext(display, shareContext);
    if (display != EGL_NO_DISPLAY) eglTerminate(display);
    *this = {};
}

} // namespace artemis_renderer
