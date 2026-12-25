#include "GLCompatTest.h"

#include "../EAGLContext/ANGLE.h"

#import <Foundation/Foundation.h>

#include <cstdio>
#include <cstdlib>

extern "C" void ygShaderSource(GLuint, GLsizei, const GLchar* const*, const GLint*);
extern "C" void ygVertexAttribPointer(GLuint, GLint, GLenum, GLboolean, GLsizei, const void*);
extern "C" void ygDrawElements(GLenum, GLsizei, GLenum, const void*);

namespace {
GLuint CompileShader(GLenum type, const char* source) {
    GLuint shader = glCreateShader(type);
    ygShaderSource(shader, 1, &source, nullptr);
    glCompileShader(shader);
    GLint compiled = GL_FALSE;
    glGetShaderiv(shader, GL_COMPILE_STATUS, &compiled);
    if (compiled) return shader;
    char log[4096] = {};
    glGetShaderInfoLog(shader, sizeof(log), nullptr, log);
    fprintf(stderr, "[ArtemisGL] self-test shader compile failed: %s\n", log);
    glDeleteShader(shader);
    return 0;
}

GLuint LinkProgram(GLuint vertex, GLuint fragment) {
    if (!vertex || !fragment) return 0;
    GLuint program = glCreateProgram();
    glAttachShader(program, vertex);
    glAttachShader(program, fragment);
    glBindAttribLocation(program, 0, "position");
    glLinkProgram(program);
    GLint linked = GL_FALSE;
    glGetProgramiv(program, GL_LINK_STATUS, &linked);
    if (linked) return program;
    char log[4096] = {};
    glGetProgramInfoLog(program, sizeof(log), nullptr, log);
    fprintf(stderr, "[ArtemisGL] self-test shader link failed: %s\n", log);
    glDeleteProgram(program);
    return 0;
}

} // namespace

bool TranslatesHLSLEffects() {
    const char* vertexSource = R"(
attribute vec2 position;
varying vec2 resultCoord0;
varying vec2 resultCoord1;
void main() {
    resultCoord0 = position * 0.5 + 0.5;
    resultCoord1 = resultCoord0;
    gl_Position = vec4(position, 0.0, 1.0);
}
)";
    const char* representativeEffect = R"(
texture textureBack;
texture textureFore;
sampler samplerBack;
sampler samplerFore;
float progress;
void vs() {}
void ps(in float2 texCoord0 : TEXCOORD0, out float4 result : COLOR0) {
    float4 back = tex2D(samplerBack, texCoord0);
    float4 fore = tex2D(samplerFore, texCoord0);
    result = back * (1.0 - progress) + fore * progress;
}
)";
    const GLuint vertex = CompileShader(GL_VERTEX_SHADER, vertexSource);
    auto compileEffect = [&](const char* source, const char* name) {
        GLuint fragment = CompileShader(GL_FRAGMENT_SHADER, source);
        GLuint program = LinkProgram(vertex, fragment);
        const bool passed = program != 0;
        fprintf(stdout, "[Yoghourt] ARTEMIS_GL hlslEffect=%s result=%s\n",
            name, passed ? "passed" : "FAILED");
        if (program) glDeleteProgram(program);
        if (fragment) glDeleteShader(fragment);
        return passed;
    };
    bool passed = compileEffect(representativeEffect, "representative-crossfade");
    const char* directory = std::getenv("YOGHOURT_ARTEMIS_HLSL_TEST_DIR");
    if (directory && directory[0]) {
        NSString* root = [NSString stringWithUTF8String:directory];
        NSArray<NSString*>* files = root ? [[NSFileManager defaultManager]
            subpathsOfDirectoryAtPath:root error:nil] : nil;
        size_t tested = 0;
        for (NSString* file in [files sortedArrayUsingSelector:@selector(compare:)]) {
            if (![file.pathExtension.lowercaseString isEqualToString:@"hlsl"]) continue;
            NSString* path = [root stringByAppendingPathComponent:file];
            NSMutableData* source = [[NSData dataWithContentsOfFile:path] mutableCopy];
            if (source) [source appendBytes:"" length:1];
            else fprintf(stderr, "[ArtemisGL] could not read HLSL effect: %s\n",
                path.fileSystemRepresentation);
            ++tested;
            const bool effectPassed = source && compileEffect(
                static_cast<const char*>(source.bytes), file.UTF8String);
            passed = effectPassed && passed;
        }
        if (!tested) {
            fprintf(stderr, "[ArtemisGL] no HLSL effects in %s\n", directory);
            passed = false;
        }
    }
    if (vertex) glDeleteShader(vertex);
    return passed;
}

bool KeepsReusedClientArrays() {
    const char* vertexSource =
        "attribute vec2 position; void main() { gl_Position = vec4(position, 0.0, 1.0); }";
    const char* fragmentSource =
        "precision highp float; uniform vec4 color; void main() { gl_FragColor = color; }";
    GLuint vertex = CompileShader(GL_VERTEX_SHADER, vertexSource);
    GLuint fragment = CompileShader(GL_FRAGMENT_SHADER, fragmentSource);
    GLuint program = LinkProgram(vertex, fragment);
    bool passed = program != 0;
    if (program) {
        glBindFramebuffer(GL_FRAMEBUFFER, 0);
        glBindBuffer(GL_ARRAY_BUFFER, 0);
        glBindBuffer(GL_ELEMENT_ARRAY_BUFFER, 0);
        glViewport(0, 0, 8, 8);
        glDisable(GL_BLEND);
        glDisable(GL_SCISSOR_TEST);
        glDisable(GL_DEPTH_TEST);
        glDisable(GL_STENCIL_TEST);
        glClearColor(0, 0, 0, 1);
        glClear(GL_COLOR_BUFFER_BIT);
        glUseProgram(program);
        GLfloat vertices[] = {-0.875f, -0.5f, -0.375f, -0.5f,
                             -0.875f, 0.5f, -0.375f, 0.5f};
        const GLushort indices[] = {0, 1, 2, 2, 1, 3};
        const GLint color = glGetUniformLocation(program, "color");
        ygVertexAttribPointer(0, 2, GL_FLOAT, GL_FALSE, 0, vertices);
        glEnableVertexAttribArray(0);
        glUniform4f(color, 1, 0, 0, 1);
        ygDrawElements(GL_TRIANGLES, 6, GL_UNSIGNED_SHORT, indices);
        for (size_t index = 0; index < 8; index += 2) vertices[index] += 1.25f;
        glUniform4f(color, 0, 1, 0, 1);
        ygDrawElements(GL_TRIANGLES, 6, GL_UNSIGNED_SHORT, indices);
        GLubyte pixels[8 * 8 * 4] = {};
        glReadPixels(0, 0, 8, 8, GL_RGBA, GL_UNSIGNED_BYTE, pixels);
        auto pixelIs = [&](int x, int y, int red, int green) {
            const GLubyte* pixel = pixels + (y * 8 + x) * 4;
            return std::abs(int(pixel[0]) - red) <= 2 &&
                std::abs(int(pixel[1]) - green) <= 2 && pixel[2] <= 2;
        };
        passed = pixelIs(1, 3, 255, 0) && pixelIs(6, 3, 0, 255) &&
            pixelIs(4, 3, 0, 0) && pixelIs(1, 0, 0, 0) && glGetError() == GL_NO_ERROR;
        glDisableVertexAttribArray(0);
        ygVertexAttribPointer(0, 2, GL_FLOAT, GL_FALSE, 0, nullptr);
        glUseProgram(0);
    }
    if (program) glDeleteProgram(program);
    if (fragment) glDeleteShader(fragment);
    if (vertex) glDeleteShader(vertex);
    return passed;
}
