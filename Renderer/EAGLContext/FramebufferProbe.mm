// The build gate forbids a CPU readback in the other renderer files.
#include "FramebufferProbe.h"

#import <Foundation/Foundation.h>

#include <cstdlib>
#include <cstring>

namespace artemis_renderer {

void ProbeFramebuffer(GLuint framebuffer) {
    static int logged = 0;
    const char *debug = getenv("YOGHOURT_ARTEMIS_RENDERER_DEBUG");
    if (!debug || strcmp(debug, "1") != 0 || logged >= 3) return;
    ++logged;
    GLint previousFramebuffer = 0;
    glGetIntegerv(GL_FRAMEBUFFER_BINDING, &previousFramebuffer);
    glBindFramebuffer(GL_FRAMEBUFFER, framebuffer);
    GLint attachedRenderbuffer = 0;
    glGetFramebufferAttachmentParameteriv(GL_FRAMEBUFFER, GL_COLOR_ATTACHMENT0,
                                          GL_FRAMEBUFFER_ATTACHMENT_OBJECT_NAME, &attachedRenderbuffer);
    GLubyte pixel[4] = {};
    glReadPixels(0, 0, 1, 1, GL_RGBA, GL_UNSIGNED_BYTE, pixel);
    NSLog(@"[compat] source FBO %u attachmentRBO=%d pixel=%02x%02x%02x%02x status=0x%x error=0x%x",
          framebuffer, attachedRenderbuffer, pixel[0], pixel[1], pixel[2], pixel[3],
          glCheckFramebufferStatus(GL_FRAMEBUFFER), glGetError());
    glBindFramebuffer(GL_FRAMEBUFFER, static_cast<GLuint>(previousFramebuffer));
}

} // namespace artemis_renderer
