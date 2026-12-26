/* What Steam's own library reads of the controllers on this Mac: each one it opens, with the connection and the driver it took
 * it for, and each button and axis as it changes, under the library's names, with the clock. The other listener beside it is
 * gc-listen.swift, for macOS's Game Controller framework. docs/game-controller-plan.md §3c.
 *
 *   clang -O1 -o /tmp/sdl-listen Scripts/pad-check/sdl-listen.c && /tmp/sdl-listen [SECONDS] [LIBRARY]
 *
 * SECONDS 600 unless given; LIBRARY Steam's libSDL3.dylib unless given. Control-C ends it.
 *
 * What it does: it loads the library file from Steam's folder into this small program of our own and calls its public
 * functions (SDL 3's), so the code that reads the controller here is the code that reads it in Steam. The library opens each
 * controller as Steam does, beside Steam and any game, and asks it what a game's opening asks (a DualShock 4's address and sensors).
 * What it does not do: it starts no Steam, changes no file or setting of Steam's, goes to no network, opens no window, and is not
 * Steam Input: what Steam makes of a button afterwards (its layouts, the Xbox controller it shows a game) is not seen here.
 * No header of the library's is needed: the few functions used are declared here as SDL 3 publishes them. */
#include <dlfcn.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/time.h>
#include <time.h>
#include <unistd.h>

typedef struct { uint8_t data[16]; } GUID;
typedef struct Pad Pad;
enum { INIT_GAMEPAD = 0x2000, BUTTONS = 26, AXES = 6, MOST = 8 };

static bool (*Init)(uint32_t);
static bool (*SetHint)(const char *, const char *);
static const char *(*GetError)(void);
static const char *(*GetRevision)(void);
static uint32_t *(*GetJoysticks)(int *);
static const char *(*GetJoystickNameForID)(uint32_t);
static GUID (*GetJoystickGUIDForID)(uint32_t);
static bool (*IsGamepad)(uint32_t);
static Pad *(*OpenGamepad)(uint32_t);
static void (*CloseGamepad)(Pad *);
static bool (*GamepadConnected)(Pad *);
static const char *(*GetGamepadSerial)(Pad *);
static void (*UpdateGamepads)(void);
static bool (*GetGamepadButton)(Pad *, int);
static int16_t (*GetGamepadAxis)(Pad *, int);
static const char *(*GetGamepadStringForButton)(int);
static const char *(*GetGamepadStringForAxis)(int);
static void (*Free)(void *);

static void say(const char *who, const char *what) {
    struct timeval t; gettimeofday(&t, NULL);
    struct tm l; localtime_r(&t.tv_sec, &l);
    printf("%02d:%02d:%02d.%03d %s: %s\n", l.tm_hour, l.tm_min, l.tm_sec, (int)(t.tv_usec / 1000), who, what);
}

static struct { uint32_t id; Pad *pad; bool down[BUTTONS]; int16_t axis[AXES]; double said[AXES]; } pads[MOST];

static double now(void) { struct timespec t; clock_gettime(CLOCK_MONOTONIC, &t); return t.tv_sec + t.tv_nsec / 1e9; }

static void look(void) {
    int n = 0;
    uint32_t *ids = GetJoysticks(&n);
    for (int i = 0; ids && i < n; i++) {
        int free_ = -1; bool known = false;
        for (int k = 0; k < MOST; k++) { if (pads[k].id == ids[i]) known = true; else if (!pads[k].id && free_ < 0) free_ = k; }
        if (known || free_ < 0) continue;
        memset(&pads[free_], 0, sizeof pads[free_]);
        pads[free_].id = ids[i];
        GUID g = GetJoystickGUIDForID(ids[i]);
        int bus = g.data[0] | g.data[1] << 8, driver = g.data[14];
        char line[300];
        snprintf(line, sizeof line, "FOUND %s (%02x%02x:%02x%02x), connection %s, read by %s", GetJoystickNameForID(ids[i]) ?: "?",
                 g.data[5], g.data[4], g.data[9], g.data[8], bus == 3 ? "a cable" : bus == 5 ? "Bluetooth" : "another",
                 driver == 'h' ? "its own driver" : driver == 'm' ? "macOS's framework" : driver == 'v' ? "a virtual one" : "a map of places");
        say("Steam's library", line);
        if (!IsGamepad(ids[i])) { say("Steam's library", "  not a game pad to it"); continue; }
        pads[free_].pad = OpenGamepad(ids[i]);
        if (!pads[free_].pad) { snprintf(line, sizeof line, "  did not open: %s", GetError()); say("Steam's library", line); continue; }
        snprintf(line, sizeof line, "  OPENED, serial number %s", GetGamepadSerial(pads[free_].pad) ?: "none");
        say("Steam's library", line);
    }
    /* One that is gone gives its place back. */
    for (int k = 0; k < MOST; k++) {
        bool there = false;
        for (int i = 0; ids && i < n; i++) if (ids[i] == pads[k].id) there = true;
        if (!pads[k].id || there) continue;
        say("Steam's library", "GONE");
        if (pads[k].pad) CloseGamepad(pads[k].pad);
        memset(&pads[k], 0, sizeof pads[k]);
    }
    if (ids) Free(ids);
}

static void read_(int k) {
    char line[120];
    for (int b = 0; b < BUTTONS; b++) {
        bool down = GetGamepadButton(pads[k].pad, b);
        if (down == pads[k].down[b]) continue;
        pads[k].down[b] = down;
        const char *name = GetGamepadStringForButton(b);
        snprintf(line, sizeof line, "%s %s", name ?: "?", down ? "down" : "up");
        say("Steam's library", line);
    }
    for (int a = 0; a < AXES; a++) {
        int16_t v = GetGamepadAxis(pads[k].pad, a);
        /* A hundredth of the way, twice a second at most, and at once as it comes to rest. */
        bool rest = abs(v) < 400, was = abs(pads[k].axis[a]) < 400;
        if (abs(v - pads[k].axis[a]) < 328 || (rest && was) || (!rest && now() - pads[k].said[a] < 0.5)) continue;
        pads[k].axis[a] = v; pads[k].said[a] = now();
        const char *name = GetGamepadStringForAxis(a);
        snprintf(line, sizeof line, "%s %.2f", name ?: "?", v / 32767.0);
        say("Steam's library", line);
    }
}

int main(int argc, char **argv) {
    setvbuf(stdout, NULL, _IOLBF, 0);
    double seconds = argc > 1 ? atof(argv[1]) : 600;
    char path[1024];
    snprintf(path, sizeof path, "%s/Library/Application Support/Steam/Steam.AppBundle/Steam/Contents/MacOS/libSDL3.dylib", getenv("HOME") ?: "");
    if (argc > 2) snprintf(path, sizeof path, "%s", argv[2]);
    void *lib = dlopen(path, RTLD_NOW | RTLD_LOCAL);
    if (!lib) { fprintf(stderr, "Not loaded: %s\n", dlerror()); return 1; }
#define TAKE(f) if (!(*(void **)&f = dlsym(lib, "SDL_" #f))) { fprintf(stderr, "The library has no SDL_%s.\n", #f); return 1; }
    TAKE(SetHint) TAKE(GetError) TAKE(GetRevision) TAKE(GetJoysticks) TAKE(GetJoystickNameForID) TAKE(GetJoystickGUIDForID) TAKE(IsGamepad)
    TAKE(OpenGamepad) TAKE(CloseGamepad) TAKE(GamepadConnected) TAKE(GetGamepadSerial) TAKE(UpdateGamepads) TAKE(GetGamepadButton)
    TAKE(GetGamepadAxis) TAKE(GetGamepadStringForButton) TAKE(GetGamepadStringForAxis) TAKE(Init)
    *(void **)&Free = dlsym(lib, "SDL_free");
    if (!Free) { fprintf(stderr, "The library has no SDL_free.\n"); return 1; }
    SetHint("SDL_JOYSTICK_ALLOW_BACKGROUND_EVENTS", "1");      /* no window, so always in the background */
    SetHint("SDL_MAC_BACKGROUND_APP", "1");                    /* no icon in the Dock */
    if (!Init(INIT_GAMEPAD)) { fprintf(stderr, "Not started: %s\n", GetError()); return 1; }
    char line[200];
    snprintf(line, sizeof line, "listening (%s)", GetRevision());
    say("Steam's library", line);
    for (double end = now() + seconds, looked = 0; now() < end; usleep(2000)) {
        UpdateGamepads();
        if (now() - looked > 0.25) { looked = now(); look(); }
        for (int k = 0; k < MOST; k++) if (pads[k].pad && GamepadConnected(pads[k].pad)) read_(k);
    }
    say("Steam's library", "end");
    return 0;
}
