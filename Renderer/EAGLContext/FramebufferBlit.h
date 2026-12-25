#pragma once

#include "ANGLE.h"

namespace artemis_renderer {

struct FramebufferView {
    GLuint name;
    GLsizei width;
    GLsizei height;
};

enum class RowOrder { same, reversed };

// The GL state that a blit changes: the framebuffer bindings, the scissor
// test and the color mask. Make it before the first change.
class SavedBlitState {
public:
    SavedBlitState();
    // Returns false when GL reports an error since the last blit.
    [[nodiscard]] bool restore() const;

private:
    GLint drawFramebuffer_ = 0;
    GLint readFramebuffer_ = 0;
    GLboolean colorMask_[4] = {};
    GLboolean scissor_ = GL_FALSE;
};

// Copies the color buffer in one GPU pass, with linear filtering when the
// sizes differ. Changes the state that SavedBlitState keeps. Logs only the
// first failure.
bool BlitColor(const FramebufferView &source, const FramebufferView &target, RowOrder rows);

} // namespace artemis_renderer
