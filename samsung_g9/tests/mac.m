// Exercise only pure helpers. Never open a display or invoke the CLI.
#include <assert.h>
#define main g9_main
#include "../macos/g9.m"
#undef main

static void checkReplies(void) {
    // A captured HDMI 2 response, including the unused twelfth byte.
    uint8_t input[12] = {0x6e, 0x88, 2, 0, 0x60, 0, 0, 0x32, 0, 0x12, 0xf4, 0};
    assert(unpack(input, INPUT, 0x51) == 0x12);
    assert(unpack(input, LAYOUT, 0x51) == -1); // stale response
    input[1] = 0x51;                           // dock echoed the subaddress
    assert(unpack(input, INPUT, 0x51) == 0x12);
    input[10] ^= 1;
    assert(unpack(input, INPUT, 0x51) == -1); // incorrect checksum

    uint8_t empty[12] = {0x6e, 0x80, 0xbe};
    assert(unpack(empty, LAYOUT, 0x51) == -1);
    uint8_t panes[12] = {0x6e, 0x88, 2, 0, 0xe3, 0, 0, 0, 1, 2, 0x54, 0};
    assert(unpack(panes, PANES, 0x51) == 0x0102);
}

static void checkModes(void) {
    assert(isGame((State){0x3900, 0x0f}));
    assert(!isGame((State){0x3900, 0x12}));
    assert(!isGame((State){0x3901, 0x0f}));
    assert(isWork((State){0x3901, 0x0102}));
    assert(isWork((State){0x3951, 0x0102})); // PiP position bits persist
    assert(!isWork((State){0x3903, 0x0102}));
    assert(!isWork((State){0x3901, 0x1002}));
    assert(!isWork(unknown) && !isGame(unknown));
}

static void checkPanes(void) {
    assert(nextPane(0x1000) == RIGHT_HDMI3); // DP + HDMI 1
    assert(nextPane(0x1002) == LEFT_HDMI2);  // DP + HDMI 3
    assert(nextPane(0x0110) == RIGHT_HDMI3); // HDMI 2 + DP
    assert(nextPane(0x0201) == -1);          // reversed
    assert(nextPane(0x0301) == -1);          // unknown input
    assert(nextPane(0x0101) == -1);          // duplicate input

    // Every supported pair reaches HDMI 2 + HDMI 3 in at most two changes.
    // Keep DP (0x10 in E3) until the last change so the PC can still issue it.
    for (int left = 0; left <= 16; ++left) {
        for (int right = 0; right <= 16; ++right) {
            if (!validInput(left) || !validInput(right) || left == right) continue;
            int pair = (left << 8) | right;
            if (pair == 0x0201) continue;
            for (int i = 0; i < 2 && pair != HDMI_PAIR; ++i) {
                int cmd = nextPane(pair);
                assert(cmd == 0x0001 || cmd == 0x0102);
                pair = cmd == 0x0001 ? (pair & 255) | 0x0100 : (pair & 0xff00) | 2;
                assert((pair >> 8) != (pair & 255));
                if ((left == 16 || right == 16) && pair != HDMI_PAIR)
                    assert((pair >> 8) == 16 || (pair & 255) == 16);
            }
            assert(pair == 0x0102 && nextPane(pair) == 0);
        }
    }
}

int main(void) {
    checkReplies();
    checkModes();
    checkPanes();
    puts("Mac DDC replies, modes and pane transitions passed.");
    return 0;
}
