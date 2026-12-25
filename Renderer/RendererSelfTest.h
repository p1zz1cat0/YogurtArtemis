#pragma once

// Runs `ArtemisPlayer --renderer-self-test`. Prints one ARTEMIS_RENDERER line
// for the build gate. Returns the process exit status.
int RunArtemisRendererSelfTest();
