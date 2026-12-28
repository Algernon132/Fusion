#include "session.h"
#include <string.h>
int main(int argc, char **argv) {
    if (argc != 2) return 2;
    FILE *file = fopen(argv[1], "rb");
    const char *error = startSession(file);
    if (file) fclose(file);
    if (error) { fprintf(stderr, "%s\n", error); return 2; }
    int start = -1, x[2] = {0};
    for (int n = 0; n < 1100; ++n) {
        if (paired() && start < 0) {
            start = n;
            for (int i = 0; i < 2; ++i) x[i] = positionX(i);
        }
        int t = start < 0 ? -1 : n - start;
        if (!advanceSession(t >= 270 ? KEY(LEFT) : 0, t >= 180 && t < 215 ? KEY(RIGHT) : 0)) return 3;
        int16_t audio[4096];
        takeAudio(audio, 2048);
        if (!(n%100)) fprintf(stderr,"%d: %d %d x %d %d paired %d rate %u\n",n,room(0),room(1),positionX(0),positionX(1),paired(),sampleRate());
        if (t == 245) fprintf(stderr,"start %d %d current %d %d\n",x[0],x[1],positionX(0),positionX(1));
        if (t == 245 && !memcmp(video[0], video[1], sizeof video[0])) return 5;
        if (t == 245 && (positionX(0) != x[0] || positionX(1) <= x[1])) return 4;
        if (t > 200 && paired() && arrived() && room(0) == 3 && room(1) == 3) {
            endSession();
            puts("PASS independent movement and paired corridor arrival");
            return 0;
        }
    }
    return 1;
}
