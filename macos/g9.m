// Apple Silicon, Samsung Odyssey Neo G9 G95NC. One-shot DDC/CI control.
// Private IOKit functions used by Mac display utilities, not a stable Apple API.
#import <Cocoa/Cocoa.h>
#import <IOKit/IOKitLib.h>
#include <sys/file.h>
#include <unistd.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>

extern CFTypeRef IOAVServiceCreateWithService(CFAllocatorRef, io_service_t);
extern IOReturn IOAVServiceCopyEDID(CFTypeRef, CFDataRef *);
extern IOReturn IOAVServiceWriteI2C(CFTypeRef, uint32_t, uint32_t, void *, uint32_t);
extern IOReturn IOAVServiceReadI2C(CFTypeRef, uint32_t, uint32_t, void *, uint32_t);

enum {
    LAYOUT = 0xe2,
    PANES = 0xe3,
    INPUT = 0x60,
    DP = 0x0f,
    HDMI_PAIR = 0x0102,
    LEFT_HDMI2 = 0x0001,
    RIGHT_HDMI3 = 0x0102
};
typedef enum { STATUS, WORK, GAME } Action;
typedef struct {
    int layout, detail;
} State;
static bool verbose;
static const State unknown = {-1, -1};
static const char *failure =
    "Cannot reach the G95NC. Wake the Mac and monitor, check the dock and try again.";
static double now(void) { return NSProcessInfo.processInfo.systemUptime; }

static bool matches(const uint8_t *b, size_t n) {
    if (n < 128 || memcmp(b, "\000\377\377\377\377\377\377\000", 8) || b[8] != 0x4c || b[9] != 0x2d)
        return false;
    // The dock reports product 0x73d3. A different layout may change the ID.
    if (b[10] == 0xd3 && b[11] == 0x73) return true;
    for (int i = 54; i <= 108; i += 18) {
        if (b[i] || b[i + 1] || b[i + 3] != 0xfc) continue;
        for (int j = i + 5; j <= i + 13; j++)
            if (!memcmp(b + j, "G95NC", 5)) return true;
    }
    return false;
}

static NSArray *channels(void) {
    NSMutableArray *result = [NSMutableArray array];
    io_iterator_t it = 0;
    if (IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("DCPAVServiceProxy"),
                                     &it))
        return result;
    io_service_t svc;
    while ((svc = IOIteratorNext(it))) {
        id loc =
            CFBridgingRelease(IORegistryEntryCreateCFProperty(svc, CFSTR("Location"), NULL, 0));
        CFTypeRef av = [loc isEqual:@"External"] ? IOAVServiceCreateWithService(NULL, svc) : NULL;
        IOObjectRelease(svc);
        if (!av) continue;
        CFDataRef data = NULL;
        if (!IOAVServiceCopyEDID(av, &data) && data &&
            matches(CFDataGetBytePtr(data), CFDataGetLength(data)))
            [result addObject:(__bridge id)av];
        if (data) CFRelease(data);
        CFRelease(av);
    }
    IOObjectRelease(it);
    return result;
}

static int unpack(uint8_t *b, int code, uint8_t addr) {
    // Some bridges echo the subaddress in place of the length byte.
    if (b[1] == addr) b[1] = 0x88;
    if (b[0] != 0x6e || b[1] != 0x88 || b[2] != 2 || b[3] || b[4] != code) return -1;
    uint8_t x = 0x50;
    for (int i = 0; i < 11; i++)
        x ^= b[i];
    return x ? -1 : ((int)b[8] << 8) | b[9];
}
static int readOne(CFTypeRef av, uint8_t code, uint8_t addr) {
    uint8_t q[] = {0x82, 1, code, (uint8_t)(0x6e ^ addr ^ 0x82 ^ 1 ^ code)}, answer[12] = {0};
    // The 107044 works best with two GET requests followed by a 40 ms wait.
    for (int i = 0; i < 2; i++) {
        usleep(12000);
        if (IOAVServiceWriteI2C(av, 0x37, addr, q, sizeof q)) return -1;
    }
    usleep(40000);
    if (IOAVServiceReadI2C(av, 0x37, addr, answer, sizeof answer)) return -1;
    return unpack(answer, code, addr);
}
static int readAny(NSArray *links, int code, int round) {
    for (id obj in [links reverseObjectEnumerator]) {
        uint8_t addr = round % 3 == 2 ? 0x50 : 0x51;
        int v = readOne((__bridge CFTypeRef)obj, code, addr);
        if (v < 0 || (code == LAYOUT && (v >> 8) != 0x39) || (code == INPUT && !v)) continue;
        return v;
    }
    return -1;
}

// Only the two layouts, the two Mac inputs and full-screen DP can be requested.
static bool sendSetting(int code, int value, int attempt) {
    if (!((code == LAYOUT && (value == 0 || value == 1)) || (code == INPUT && value == DP) ||
          (code == PANES && (value == LEFT_HDMI2 || value == RIGHT_HDMI3))))
        return false;
    NSArray *links = channels();
    uint8_t addr = attempt == 1 ? 0x50 : 0x51;
    for (id obj in (attempt == 1 ? links.objectEnumerator : links.reverseObjectEnumerator)) {
        CFTypeRef av = (__bridge CFTypeRef)obj;
        int v = readOne(av, LAYOUT, 0x51);
        if (v < 0 || (v >> 8) != 0x39 || (v & 14) != 0) continue;
        if (code == INPUT && (v & 1)) continue;
        if (code == PANES && !(v & 1)) continue;
        if (code == LAYOUT && (v & 1) == value) return true;
        uint8_t q[] = {0x84, 3, (uint8_t)code, (uint8_t)(value >> 8), (uint8_t)value, 0};
        q[5] = 0x6e ^ addr;
        for (int i = 0; i < 5; i++)
            q[5] ^= q[i];
        usleep(100000);
        printf("Request 0x%02X = 0x%04X via 0x%02X\n", code, value, addr);
        // A single acknowledged write sometimes left the old state. As with GET,
        // repeat the same absolute target once, then wait for the monitor.
        IOReturn first = IOAVServiceWriteI2C(av, 0x37, addr, q, sizeof q);
        usleep(12000);
        IOReturn second = IOAVServiceWriteI2C(av, 0x37, addr, q, sizeof q);
        if (!first || !second) return true;
    }
    return false;
}
static State sample(int round) {
    @autoreleasepool {
        NSArray *links = channels();
        int layout = readAny(links, LAYOUT, round);
        if (layout < 0) return unknown;
        usleep(110000);
        int detail = readAny(links, (layout & 1) ? PANES : INPUT, round);
        return (State){layout, detail};
    }
}
static bool isWork(State s) {
    return s.layout >= 0 && (s.layout & 15) == 1 && s.detail == HDMI_PAIR;
}
static bool isGame(State s) { return s.layout >= 0 && !(s.layout & 1) && s.detail == DP; }
static void show(State s) {
    if (s.layout < 0) {
        puts("No valid G95NC layout response.");
        return;
    }
    printf("E2=0x%04X  %s=", s.layout, (s.layout & 1) ? "E3" : "60");
    if (s.detail < 0)
        printf("unavailable");
    else
        printf("0x%04X", s.detail);
    if (isWork(s))
        puts("  Work  |  HDMI 2 left, HDMI 3 right, 50/50");
    else if (isGame(s))
        puts("  Game  |  DisplayPort, full screen");
    else if (s.layout & 1)
        puts("  Split or picture-in-picture");
    else
        puts("  Single input");
}
typedef enum { ANY, SINGLE, SPLIT, LEFT_READY, RIGHT_READY, GOAL_GAME } Goal;

static State observe(Goal goal, double seconds) {
    State last = unknown;
    double end = now() + seconds;
    for (int attempt = 0; now() < end && attempt < 18; attempt++) {
        State s = sample(attempt);
        if (verbose) show(s);
        bool good = s.layout >= 0 && s.detail >= 0;
        if (goal == SINGLE) good = good && !(s.layout & 1);
        if (goal == SPLIT || goal == LEFT_READY || goal == RIGHT_READY)
            good = good && (s.layout & 15) == 1;
        if (goal == LEFT_READY) good = good && (s.detail >> 8) == 1;
        if (goal == RIGHT_READY) good = good && (s.detail & 255) == 2;
        if (goal == GOAL_GAME) good = isGame(s);
        if (good && last.layout == s.layout && last.detail == s.detail) return s;
        if (good)
            last = s;
        else if (s.layout >= 0)
            last = unknown;
        usleep(340000);
    }
    return unknown;
}
// A transport ACK does not prove a change. Re-open the two paths after
// re-enumeration. Retry only if the panel still answers in the previous state.
static State change(State before, int code, int value, Goal goal) {
    for (int n = 0; n < 3; n++) {
        if (!sendSetting(code, value, n)) {
            usleep(350000);
            continue;
        }
        usleep(code == LAYOUT ? 1800000 : 900000);
        State s = observe(goal, code == LAYOUT ? 7.5 : 4.5);
        if (s.layout >= 0) {
            show(s);
            return s;
        }
        State check = observe(ANY, 2);
        if (check.layout < 0) break;
        show(check);
        if (check.layout != before.layout || check.detail != before.detail) return observe(goal, 2);
    }
    return unknown;
}
static bool validInput(int v) { return v == 0 || v == 1 || v == 2 || v == 16; }
static int nextPane(int pair) {
    int l = pair >> 8, r = pair & 255;
    if (!validInput(l) || !validInput(r) || l == r) return -1;
    if (pair == HDMI_PAIR) return 0;
    // Keep DP until last when possible. Never request two copies of one input.
    if (l == 2 && r == 1) return -1;
    if (l == 2 || (r == 16 && l != 1) || r == 2) return LEFT_HDMI2;
    return RIGHT_HDMI3;
}
static bool run(Action action) {
    State s = observe(ANY, 5);
    if (s.layout < 0) return false;
    show(s);
    if (action == STATUS || (action == WORK && isWork(s)) || (action == GAME && isGame(s)))
        return true;
    if ((s.layout & 14) != 0) {
        failure = "Select a 50/50 split once in the monitor menu, then try again.";
        return false;
    }
    if (action == WORK) {
        failure = "Work could not be confirmed. Wake the Mac and monitor. If necessary select HDMI "
                  "2 and try again.";
        if (!(s.layout & 1)) s = change(s, LAYOUT, 1, SPLIT);
        for (int i = 0; s.layout >= 0 && i < 2 && !isWork(s); i++) {
            int cmd = nextPane(s.detail);
            if (cmd <= 0) {
                failure = "Unexpected or reversed pane inputs. Choose HDMI 2 left and HDMI 3 right "
                          "in the G9 menu.";
                return false;
            }
            s = change(s, PANES, cmd, cmd == LEFT_HDMI2 ? LEFT_READY : RIGHT_READY);
        }
        return isWork(s);
    }
    if (s.layout & 1) {
        failure = "Could not confirm single mode. Check the monitor before selecting DisplayPort.";
        s = change(s, LAYOUT, 0, SINGLE);
        if (s.layout < 0) return false;
    }
    if (!isGame(s)) {
        failure = "Could not confirm DisplayPort. Check the monitor. If the PC is visible, the Mac "
                  "may have lost its control connection.";
        s = change(s, INPUT, DP, GOAL_GAME);
    }
    return isGame(s);
}

int main(int argc, char **argv) {
    @autoreleasepool {
        setbuf(stdout, NULL);
        verbose = getenv("G9_TRACE") != NULL;
        NSString *name = NSProcessInfo.processInfo.processName;
        bool app = [name isEqual:@"G9 Work"] || [name isEqual:@"G9 Game"];
        Action action = STATUS;
        if (app)
            action = [name isEqual:@"G9 Work"] ? WORK : GAME;
        else if (argc == 2 && !strcmp(argv[1], "work"))
            action = WORK;
        else if (argc == 2 && !strcmp(argv[1], "game"))
            action = GAME;
        else if (argc == 2 && !strcmp(argv[1], "diagnose"))
            verbose = true;
        else if (!(argc == 1 || (argc == 2 && !strcmp(argv[1], "status")))) {
            fprintf(stderr, "Usage: g9 [status|diagnose|game|work]\n");
            return 2;
        }
        NSString *path =
            [NSTemporaryDirectory() stringByAppendingPathComponent:@"g95nc-modes.lock"];
        int fd = open(path.fileSystemRepresentation, O_CREAT | O_RDWR | O_NOFOLLOW, 0600);
        if (fd < 0 || flock(fd, LOCK_EX | LOCK_NB)) {
            fprintf(stderr, "The display control is busy.\n");
            return 1;
        }
        bool ok = run(action);
        close(fd);
        if (!ok) {
            fprintf(stderr, "%s\n", failure);
            if (app) {
                [NSApplication sharedApplication];
                [NSApp setActivationPolicy:NSApplicationActivationPolicyAccessory];
                NSAlert *alert = [NSAlert new];
                alert.messageText = name;
                alert.informativeText = [NSString stringWithUTF8String:failure];
                [NSApp activateIgnoringOtherApps:YES];
                [alert runModal];
            }
        }
        return ok ? 0 : 1;
    }
}
