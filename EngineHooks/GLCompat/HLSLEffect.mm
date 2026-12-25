#include "HLSLEffect.h"

#include <regex>
#include <set>
#include <sstream>

namespace {

struct Effect {
    std::string declarations;
    // The statements of ps(), without the braces.
    std::string pixelBody;
};

struct Uniforms {
    std::string glsl;
    std::set<std::string> textures;
};

void ReplaceAll(std::string& text, const std::string& from, const std::string& to) {
    for (size_t position = 0; (position = text.find(from, position)) != std::string::npos; position += to.size()) {
        text.replace(position, from.size(), to);
    }
}

std::string WithGLSLTypes(const std::string& text) {
    static const std::regex vectorType("\\bfloat([234])\\b");
    return std::regex_replace(text, vectorType, "vec$1");
}

std::optional<Effect> SplitEffect(const std::string& source) {
    const size_t vertexShader = source.find("void vs");
    const size_t pixelShader = source.find("void ps");
    if (vertexShader == std::string::npos || pixelShader == std::string::npos) return std::nullopt;
    const size_t open = source.find('{', pixelShader);
    if (open == std::string::npos) return std::nullopt;
    int depth = 0;
    for (size_t index = open; index < source.size(); ++index) {
        if (source[index] == '{') ++depth;
        if (source[index] == '}' && --depth == 0) {
            return Effect{source.substr(0, vertexShader), source.substr(open + 1, index - open - 1)};
        }
    }
    return std::nullopt;
}

// GLSL ES has no separate sampler objects, so the sampler lines go away.
Uniforms TranslateDeclarations(const std::string& declarations) {
    static const std::regex texture("^\\s*texture\\s+([A-Za-z_][A-Za-z0-9_]*)\\s*;");
    static const std::regex number(
        "^\\s*(const\\s+)?float([234])?\\s+[A-Za-z_][A-Za-z0-9_]*"
        "(\\s*\\[[0-9]+\\])?(\\s*=.*)?;");
    Uniforms uniforms;
    std::istringstream lines(declarations);
    std::string line;
    while (std::getline(lines, line)) {
        std::smatch match;
        if (std::regex_search(line, match, texture)) {
            const std::string name = match[1];
            if (uniforms.textures.insert(name).second) uniforms.glsl += "uniform sampler2D " + name + ";\n";
        } else if (std::regex_search(line, number)) {
            const std::string declaration = WithGLSLTypes(line.substr(line.find_first_not_of(" \t\r")));
            uniforms.glsl += (declaration.starts_with("const ") ? "" : "uniform ") + declaration + "\n";
        }
    }
    return uniforms;
}

std::optional<std::string> TranslateBody(std::string body, const std::set<std::string>& textures) {
    body = WithGLSLTypes(body);
    ReplaceAll(body, "texCoord0", "resultCoord0");
    ReplaceAll(body, "texCoord1", "resultCoord1");
    // samplerBack reads textureBack.
    const std::string prefix = "texture";
    for (const std::string& texture : textures) {
        if (!texture.starts_with(prefix)) continue;
        ReplaceAll(body, "tex2D(sampler" + texture.substr(prefix.size()) + ",", "texture2D(" + texture + ",");
    }
    static const std::regex output("(^|\\n)([ \\t]*)result\\s*=");
    body = std::regex_replace(body, output, "$1$2gl_FragColor =");

    for (const char* unsupported : {"tex2D(", "samplerBack", "samplerFore", "samplerMask", "samplerUser",
                                    "float2", "float3", "float4", "result ="}) {
        if (body.contains(unsupported)) return std::nullopt;
    }
    if (!body.contains("gl_FragColor")) return std::nullopt;
    return body;
}

} // namespace

std::optional<std::string> TranslateHLSLEffect(const std::string& source) {
    const auto effect = SplitEffect(source);
    if (!effect) return std::nullopt;
    const Uniforms uniforms = TranslateDeclarations(effect->declarations);
    const auto body = TranslateBody(effect->pixelBody, uniforms.textures);
    if (!body) return std::nullopt;
    return "precision highp float;\nvarying vec2 resultCoord0;\nvarying vec2 resultCoord1;\n" +
        uniforms.glsl + "\nvoid main()\n{\n" + *body + "\n}\n";
}
