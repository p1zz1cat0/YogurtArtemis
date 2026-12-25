#pragma once

// Selects the directory of the game data. Call one time, before
// ArtemisStatic::Launch: the engine threads read the result without a lock.
void ArtemisSetGameRoot(const char* path);
