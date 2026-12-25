#pragma once

// Tests of the GL functions that replace the engine calls. Both need a
// current GLES context.

// Compiles the built-in effect, and each .hlsl file in
// YOGHOURT_ARTEMIS_HLSL_TEST_DIR.
bool TranslatesHLSLEffects();
// Two draws that use the same client memory keep their own vertex data. Draws
// into the window framebuffer, which must be 8x8.
bool KeepsReusedClientArrays();
