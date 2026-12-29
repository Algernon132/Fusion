#include "session.h"
#include <string.h>

static int partnerPixels(int i) {
    int pixels = 0;
    for (int j = 0; j < WIDTH*HEIGHT; ++j)
        if ((video[i][j] & 0xffffff) == 0x841884) ++pixels;
    return pixels;
}

int main(int argc, char **argv) {
    if (argc != 2) return 2;
    FILE *file = fopen(argv[1], "rb");
    const char *error = startSession(file);
    if (file) fclose(file);
    if (error) { fprintf(stderr, "%s\n", error); return 2; }
    unsigned frozen = 0;
    int start = -1, x[2] = {0};
    for (int n = 0; n < 1100; ++n) {
        if (paired() && start < 0) {
            start = n;
            for (int i = 0; i < 2; ++i) x[i] = positionX(i);
        }
        int t = start < 0 ? -1 : n - start;
        if (t == 160 && !markPair()) return 9;
        if (t == 75) setDirect(false);
        if (t == 145) setDirect(true);
        if (!advanceSession(t >= 270 ? KEY(LEFT) : 0, t >= 180 && t < 215 ? KEY(RIGHT) : 0)) return 3;
        int16_t audio[4096];
        takeAudio(audio, 2048);
        if (t == 90) frozen = poseCount();
        if (t == 140 && (!frozen || poseCount() != frozen)) return 6;
        if (t == 245 && poseCount() - frozen < 180) return 7;
        if ((t == 140 || t == 245) && (partnerPixels(0) < 20 || partnerPixels(1) < 20))
            return 8;
        if (t == 245 && !memcmp(video[0], video[1], sizeof video[0])) return 5;
        if (t == 245 && (positionX(0) != x[0] || positionX(1) <= x[1])) return 4;
        if (t > 200 && paired() && arrived() && room(0) == 3 && room(1) == 3) {
            for (int tick = 0; tick < 12; ++tick) if (!advanceSession(0, 0)) return 17;
            if (!retryPair(false) || room(0) != 3 || room(1) != 3) return 10;
            if (!retryPair(true) || room(0) != 0 || room(1) != 0) return 11;
            for (int step = 0; step < 540; ++step) {
                if (!advanceSession(KEY(LEFT), 0)) return 12;
                if (arrived() && room(0) == 3 && room(1) == 3 && paired()) break;
                if (step == 539) return 13;
            }
            if (!retryPair(true) || retryCount() != 3) return 14;
            for (int step = 0; step < 120; ++step)
                if (!advanceSession(0, 0)) return 15;
            if (!paired() || room(0) || room(1)) return 16;
            endSession();
            printf("PASS direct/cable swap, partner pixels, independent movement, paired bookmark and corridor retry (%u direct reads)\n", poseCount());
            return 0;
        }
    }
    return 1;
}
