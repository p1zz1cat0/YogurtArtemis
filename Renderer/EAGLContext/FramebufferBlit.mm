#include "FramebufferBlit.h"

#import <Foundation/Foundation.h>

namespace artemis_renderer {

SavedBlitState::SavedBlitState() {
    glGetIntegerv(GL_FRAMEBUFFER_BINDING, &drawFramebuffer_);
    glGetIntegerv(GL_READ_FRAMEBUFFER_BINDING, &readFramebuffer_);
    glGetBooleanv(GL_COLOR_WRITEMASK, colorMask_);
    scissor_ = glIsEnabled(GL_SCISSOR_TEST);
}

bool SavedBlitState::restore() const {
    glBindFramebuffer(GL_DRAW_FRAMEBUFFER, static_cast<GLuint>(drawFramebuffer_));
    glBindFramebuffer(GL_READ_FRAMEBUFFER, static_cast<GLuint>(readFramebuffer_));
    glColorMask(colorMask_[0], colorMask_[1], colorMask_[2], colorMask_[3]);
    scissor_ ? glEnable(GL_SCISSOR_TEST) : glDisable(GL_SCISSOR_TEST);
    return glGetError() == GL_NO_ERROR;
}

bool BlitColor(const FramebufferView &source, const FramebufferView &target, RowOrder rows) {
    while (glGetError() != GL_NO_ERROR) {}
    glBindFramebuffer(GL_READ_FRAMEBUFFER, source.name);
    glBindFramebuffer(GL_DRAW_FRAMEBUFFER, target.name);
    const GLenum readStatus = glCheckFramebufferStatus(GL_READ_FRAMEBUFFER);
    const GLenum drawStatus = glCheckFramebufferStatus(GL_DRAW_FRAMEBUFFER);
    GLenum error = GL_NO_ERROR;
    if (readStatus == GL_FRAMEBUFFER_COMPLETE && drawStatus == GL_FRAMEBUFFER_COMPLETE) {
        glDisable(GL_SCISSOR_TEST);
        glColorMask(GL_TRUE, GL_TRUE, GL_TRUE, GL_TRUE);
        const bool sameSize = source.width == target.width && source.height == target.height;
        const bool reversed = rows == RowOrder::reversed;
        glBlitFramebuffer(0, 0, source.width, source.height,
                          0, reversed ? target.height : 0, target.width, reversed ? 0 : target.height,
                          GL_COLOR_BUFFER_BIT, sameSize ? GL_NEAREST : GL_LINEAR);
        error = glGetError();
        if (error == GL_NO_ERROR) return true;
    }
    static bool reported = false;
    if (!reported) {
        reported = true;
        NSLog(@"[compat] blit FBO %u -> %u failed: read=0x%x draw=0x%x error=0x%x",
              source.name, target.name, readStatus, drawStatus, error);
    }
    return false;
}

} // namespace artemis_renderer
