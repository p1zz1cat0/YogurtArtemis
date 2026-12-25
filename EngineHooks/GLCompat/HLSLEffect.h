#pragma once

#include <optional>
#include <string>

// Translates an effect file of the Windows engine to a GLSL fragment shader.
// No value when the source is not such an effect, or uses a function that
// has no translation.
std::optional<std::string> TranslateHLSLEffect(const std::string& source);
