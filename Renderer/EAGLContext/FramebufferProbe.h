#pragma once

#include "ANGLE.h"

namespace artemis_renderer {

// Logs the attachment and the first pixel of a frame, for the first three
// frames. Does nothing without YOGHOURT_ARTEMIS_RENDERER_DEBUG=1.
void ProbeFramebuffer(GLuint framebuffer);

} // namespace artemis_renderer
