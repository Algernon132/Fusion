#pragma once
#include <stdio.h>
#include <stdint.h>
#include <stdbool.h>
#include <mgba/internal/gba/input.h>

#define KEY(k) (1u << GBA_KEY_##k)
enum { WIDTH = 240, HEIGHT = 160 };
extern uint32_t video[2][WIDTH * HEIGHT];
const char *startSession(FILE *file);
bool advanceSession(unsigned p1, unsigned p2);
bool paired(void);
int room(int player);
bool arrived(void);
int positionX(int player);
unsigned sampleRate(void);
size_t takeAudio(int16_t *samples, size_t frames);
void endSession(void);
void setDirect(bool value);
unsigned poseCount(void);
bool markPair(void);
bool retryPair(bool manual);
unsigned retryCount(void);
bool pairKnockedOut(void);

struct PlaytestInfo {
    unsigned area, room, event, visit, stabilizers;
    bool morph;
};
struct PlaytestInfo playtestInfo(int player);
