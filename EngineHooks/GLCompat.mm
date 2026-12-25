// The GL functions that the Artemis static library calls in place of the
// real ones. intercepted_symbols.txt connects them to the engine calls.
#include <cstddef>
#define GL_APICALL
#define GL_APIENTRY
#include <GLES2/gl2.h>

#include "GLCompat/HLSLEffect.h"

#include <algorithm>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <string>

// MARK: - Shaders

namespace {

std::string JoinSource(GLsizei count, const GLchar* const* strings, const GLint* lengths) {
    std::string source;
    for (GLsizei index = 0; index < count; ++index) {
        if (!strings[index]) continue;
        const bool hasLength = lengths && lengths[index] >= 0;
        source.append(strings[index], hasLength ? static_cast<size_t>(lengths[index]) : std::strlen(strings[index]));
    }
    return source;
}

void TraceShader(const std::string& source) {
    if (!std::getenv("YOGHOURT_ARTEMIS_SHADER_TRACE")) return;
    std::fputs("[ArtemisGL] shader source begin\n", stderr);
    std::fwrite(source.data(), 1, source.size(), stderr);
    std::fputs("\n[ArtemisGL] shader source end\n", stderr);
    std::fflush(stderr);
}

} // namespace

// A PC release has effects in HLSL. The iOS engine sends them to GL without
// a change.
extern "C" void ygShaderSource(GLuint shader, GLsizei count, const GLchar* const* strings, const GLint* lengths) {
    const std::string source = JoinSource(count, strings, lengths);
    const auto translated = source.contains("void main") ? std::nullopt : TranslateHLSLEffect(source);
    if (!translated) {
        TraceShader(source);
        glShaderSource(shader, count, strings, lengths);
        return;
    }
    std::fprintf(stderr, "[ArtemisGL] translated legacy HLSL effect to GLSL (%zu -> %zu bytes)\n",
                 source.size(), translated->size());
    const GLchar* text = translated->c_str();
    const GLint length = static_cast<GLint>(translated->size());
    glShaderSource(shader, 1, &text, &length);
}

// MARK: - Client arrays

// The engine draws only from client-side vertex arrays and reuses the same
// memory for different quads. ANGLE Metal can then draw a quad with vertex data
// from an earlier draw, so a texture appears at the wrong position. Copy the
// vertex and index data of each draw into buffer objects before the draw.
namespace {

struct ClientAttribute {
    GLint size = 0;
    GLenum type = GL_FLOAT;
    GLboolean normalized = GL_FALSE;
    GLsizei stride = 0;
    const void* pointer = nullptr;

    void pointTo(GLuint location, const void* data) const {
        glVertexAttribPointer(location, size, type, normalized, stride, data);
    }
};

constexpr GLuint kMaxClientAttributes = 8;
ClientAttribute gClientAttributes[kMaxClientAttributes];

GLsizei ComponentBytes(GLenum type) {
    switch (type) {
    case GL_BYTE:
    case GL_UNSIGNED_BYTE: return 1;
    case GL_SHORT:
    case GL_UNSIGNED_SHORT: return 2;
    default: return 4;
    }
}

GLuint MaxIndex(GLsizei count, GLenum type, const void* indices) {
    switch (type) {
    case GL_UNSIGNED_BYTE: return *std::max_element((const GLubyte*)indices, (const GLubyte*)indices + count);
    case GL_UNSIGNED_SHORT: return *std::max_element((const GLushort*)indices, (const GLushort*)indices + count);
    default: return *std::max_element((const GLuint*)indices, (const GLuint*)indices + count);
    }
}

bool UsesClientMemory(GLuint location) {
    GLint enabled = 0;
    glGetVertexAttribiv(location, GL_VERTEX_ATTRIB_ARRAY_ENABLED, &enabled);
    return enabled && gClientAttributes[location].pointer;
}

void UploadVertices(GLuint location, GLuint buffer, GLuint maxIndex) {
    const ClientAttribute& attribute = gClientAttributes[location];
    const GLsizei vertexBytes = attribute.size * ComponentBytes(attribute.type);
    const GLsizei stride = attribute.stride ? attribute.stride : vertexBytes;
    glBindBuffer(GL_ARRAY_BUFFER, buffer);
    glBufferData(GL_ARRAY_BUFFER, static_cast<GLsizeiptr>(maxIndex) * stride + vertexBytes,
                 attribute.pointer, GL_STREAM_DRAW);
    attribute.pointTo(location, nullptr);
}

} // namespace

extern "C" void ygVertexAttribPointer(GLuint index, GLint size, GLenum type, GLboolean normalized,
                                      GLsizei stride, const void* pointer) {
    if (index < kMaxClientAttributes) gClientAttributes[index] = {size, type, normalized, stride, pointer};
    glVertexAttribPointer(index, size, type, normalized, stride, pointer);
}

extern "C" void ygDrawElements(GLenum mode, GLsizei count, GLenum type, const void* indices) {
    if (count <= 0 || !indices) {
        glDrawElements(mode, count, type, indices);
        return;
    }
    static GLuint vertexBuffers[kMaxClientAttributes];
    static GLuint indexBuffer;
    if (!indexBuffer) {
        glGenBuffers(kMaxClientAttributes, vertexBuffers);
        glGenBuffers(1, &indexBuffer);
    }

    const GLuint maxIndex = MaxIndex(count, type, indices);
    bool uploaded[kMaxClientAttributes] = {};
    for (GLuint location = 0; location < kMaxClientAttributes; ++location) {
        uploaded[location] = UsesClientMemory(location);
        if (uploaded[location]) UploadVertices(location, vertexBuffers[location], maxIndex);
    }
    glBindBuffer(GL_ELEMENT_ARRAY_BUFFER, indexBuffer);
    glBufferData(GL_ELEMENT_ARRAY_BUFFER, static_cast<GLsizeiptr>(count) * ComponentBytes(type), indices, GL_STREAM_DRAW);

    glDrawElements(mode, count, type, nullptr);

    // The engine sets each pointer one time and expects client arrays later.
    glBindBuffer(GL_ELEMENT_ARRAY_BUFFER, 0);
    glBindBuffer(GL_ARRAY_BUFFER, 0);
    for (GLuint location = 0; location < kMaxClientAttributes; ++location) {
        if (uploaded[location]) gClientAttributes[location].pointTo(location, gClientAttributes[location].pointer);
    }
}
