// ANGLE entry points and constants that the SDK headers do not have.
#pragma once

#ifndef GL_APICALL
#define GL_APICALL
#endif
#ifndef GL_APIENTRY
#define GL_APIENTRY
#endif
#include <cstddef> // gl2.h uses ptrdiff_t.
#include <GLES2/gl2.h>
#include <EGL/egl.h>
#include <EGL/eglext.h>
#include <EGL/eglext_angle.h>

#ifndef GL_RGBA8_OES
#define GL_RGBA8_OES 0x8058
#endif
#define GL_READ_FRAMEBUFFER 0x8CA8
#define GL_DRAW_FRAMEBUFFER 0x8CA9
#define GL_READ_FRAMEBUFFER_BINDING 0x8CAA
#define EGL_DRAW 0x3059
#define EGL_READ 0x305A

extern "C" {
EGLDisplay eglGetPlatformDisplayEXT(EGLenum platform, void *nativeDisplay, const EGLint *attributes);
EGLBoolean eglInitialize(EGLDisplay display, EGLint *major, EGLint *minor);
EGLBoolean eglTerminate(EGLDisplay display);
EGLint eglGetError(void);
EGLBoolean eglQueryDisplayAttribEXT(EGLDisplay display, EGLint name, EGLAttrib *value);
EGLBoolean eglQueryDeviceAttribEXT(EGLDeviceEXT device, EGLint name, EGLAttrib *value);
const char *eglQueryDeviceStringEXT(EGLDeviceEXT device, EGLint name);
EGLBoolean eglChooseConfig(EGLDisplay display, const EGLint *attributes, EGLConfig *configs,
                           EGLint configCount, EGLint *foundCount);
EGLContext eglCreateContext(EGLDisplay display, EGLConfig config, EGLContext share, const EGLint *attributes);
EGLBoolean eglDestroyContext(EGLDisplay display, EGLContext context);
EGLSurface eglCreateWindowSurface(EGLDisplay display, EGLConfig config, EGLNativeWindowType window,
                                  const EGLint *attributes);
EGLBoolean eglMakeCurrent(EGLDisplay display, EGLSurface draw, EGLSurface read, EGLContext context);
EGLSurface eglGetCurrentSurface(EGLint which);
EGLBoolean eglSwapBuffers(EGLDisplay display, EGLSurface surface);
EGLSync eglCreateSync(EGLDisplay display, EGLenum type, const EGLAttrib *attributes);
EGLBoolean eglDestroySync(EGLDisplay display, EGLSync sync);
EGLBoolean eglWaitSync(EGLDisplay display, EGLSync sync, EGLint flags);
void *eglCopyMetalSharedEventANGLE(EGLDisplay display, EGLSync sync);
// ANGLE Metal gives an OpenGL ES 3.0 context, also for client version 2.
void glBlitFramebuffer(GLint sourceX0, GLint sourceY0, GLint sourceX1, GLint sourceY1,
                       GLint targetX0, GLint targetY0, GLint targetX1, GLint targetY1,
                       GLbitfield mask, GLenum filter);
}
