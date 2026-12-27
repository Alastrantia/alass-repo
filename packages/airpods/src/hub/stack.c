#include "stack.h"
#include <dlfcn.h>
#include <mach-o/dyld.h>
#include <stddef.h>
#include <string.h>

enum {
    Lock,
    Unlock,
    Connect,
    Disconnect,
    Send,
    SendMedia,
    BufferNew,
    BufferAdd,
    BufferFree,
    FunctionCount
};

// BTServer exports no symbols, so the hub must know the address of each function. The first eight
// bytes make sure that the address is correct. If one of them is different, the hub does nothing.
typedef struct {
    uint32_t address;
    uint8_t firstBytes[8];
} Function;

static const Function builds[][FunctionCount] = {
    // iPhone 4 and iPhone 4S, iOS 6.1.3 (armv7)
    {
        [Lock] = {0xe25f4, {0x4c, 0xf2, 0x80, 0x20, 0xc0, 0xf2, 0x07, 0x00}},
        [Unlock] = {0xe2604, {0x4c, 0xf2, 0x70, 0x20, 0xc0, 0xf2, 0x07, 0x00}},
        [Connect] = {0xfb4f8, {0xf0, 0xb5, 0x03, 0xaf, 0x2d, 0xe9, 0x00, 0x0d}},
        [Disconnect] = {0xfbb54, {0x90, 0xb5, 0x01, 0xaf, 0x81, 0xb0, 0x69, 0x46}},
        [Send] = {0xfa450, {0xf0, 0xb5, 0x03, 0xaf, 0x2d, 0xe9, 0x00, 0x0d}},
        [SendMedia] = {0xf50d0, {0xf0, 0xb5, 0x03, 0xaf, 0x2d, 0xe9, 0x00, 0x0d}},
        [BufferNew] = {0xcd874, {0x90, 0xb5, 0x04, 0x46, 0x01, 0xaf, 0x04, 0xeb}},
        [BufferAdd] = {0xcdc44, {0xb0, 0xb5, 0x05, 0x46, 0x14, 0x46, 0x65, 0x20}},
        [BufferFree] = {0xcda5c, {0x90, 0xb5, 0x01, 0xaf, 0x04, 0x46, 0xff, 0xf7}},
    },
    // iPhone 5, iOS 6.1.3 and 6.1.4 (armv7s)
    {
        [Lock] = {0xe2724, {0x4c, 0xf2, 0x20, 0x10, 0xc0, 0xf2, 0x07, 0x00}},
        [Unlock] = {0xe2734, {0x4c, 0xf2, 0x10, 0x10, 0xc0, 0xf2, 0x07, 0x00}},
        [Connect] = {0xfb514, {0xf0, 0xb5, 0x03, 0xaf, 0x2d, 0xe9, 0x00, 0x0d}},
        [Disconnect] = {0xfbb6c, {0x90, 0xb5, 0x01, 0xaf, 0x81, 0xb0, 0x69, 0x46}},
        [Send] = {0xfa460, {0xf0, 0xb5, 0x03, 0xaf, 0x2d, 0xe9, 0x00, 0x0d}},
        [SendMedia] = {0xf50d0, {0xf0, 0xb5, 0x03, 0xaf, 0x2d, 0xe9, 0x00, 0x0d}},
        [BufferNew] = {0xcdaec, {0x90, 0xb5, 0x04, 0x46, 0x0c, 0x21, 0x04, 0xeb}},
        [BufferAdd] = {0xcdeb4, {0xb0, 0xb5, 0x05, 0x46, 0x14, 0x46, 0x65, 0x20}},
        [BufferFree] = {0xcdcd0, {0x90, 0xb5, 0x01, 0xaf, 0x04, 0x46, 0xff, 0xf7}},
    },
};
static const Function *build;
static uintptr_t slide; // iOS moves the program in memory by this distance at each start

// BTServer is Thumb code. The lowest bit of the address tells the processor to use Thumb mode.
#define CALL(function, result, ...) ((result (*)(__VA_ARGS__))(build[function].address + slide + 1))

static bool Matches(const Function *functions) {
    for (int i = 0; i < FunctionCount; i++) {
        const void *code = (const void *)(functions[i].address + slide);
        if (memcmp(code, functions[i].firstBytes, sizeof functions[i].firstBytes)) return false;
    }
    return true;
}

bool StackFind(void) {
    const struct mach_header *program = _dyld_get_image_header(0);
    if (program->filetype != MH_EXECUTE) return false;
    slide = _dyld_get_image_vmaddr_slide(0);
    for (size_t i = 0; i < sizeof builds / sizeof *builds && !build; i++) {
        if (Matches(builds[i])) build = builds[i];
    }
    return build != NULL;
}

void StackLock(void) {
    CALL(Lock, void, void)();
}

void StackUnlock(void) {
    CALL(Unlock, void, void)();
}

int StackConnect(ConnectedCallback connected, ClosedCallback closed, DataCallback data, int psm,
                 const uint8_t address[6], ChannelID *channel, const uint32_t *security) {
    const void *defaultParameters = NULL;
    return CALL(Connect, int, ConnectedCallback, ClosedCallback, DataCallback, int, const uint8_t *,
                const void *, ChannelID *, const void *)(connected, closed, data, psm, address,
                                                         defaultParameters, channel, security);
}

int StackDisconnect(ChannelID channel) {
    return CALL(Disconnect, int, ChannelID)(channel);
}

int StackSend(ChannelID channel, const uint8_t *data, int length, WrittenCallback written) {
    const int noMemory = 0x6a; // the error number that the stack itself uses
    void *buffer = CALL(BufferNew, void *, int)(1);
    if (!buffer) return noMemory;
    const int copyData = 0; // the stack makes its own copy, so the caller can free `data`
    int error =
        CALL(BufferAdd, int, void *, const void *, int, int)(buffer, data, length, copyData);
    if (!error) {
        error = CALL(Send, int, WrittenCallback, ChannelID, int, void *, int)(written, channel, 0,
                                                                              buffer, 0);
    }
    if (error) StackFreeBuffer(buffer);
    return error;
}

void StackFreeBuffer(void *buffer) {
    CALL(BufferFree, void, void *)(buffer);
}

// ---- packets of music ----

static void (*changeMedia)(MediaPacket *packet);
static int (*originalSendMedia)(int stream, MediaPacket *packet);

static int ChangeAndSendMedia(int stream, MediaPacket *packet) {
    changeMedia(packet);
    return originalSendMedia(stream, packet);
}

bool StackChangeMedia(void (*change)(MediaPacket *packet)) {
    void *substrate =
        dlopen("/Library/Frameworks/CydiaSubstrate.framework/CydiaSubstrate", RTLD_NOW);
    void (*hook)(void *, void *, void **) = substrate ? dlsym(substrate, "MSHookFunction") : NULL;
    if (!hook) return false;
    changeMedia = change;
    hook((void *)(build[SendMedia].address + slide + 1), ChangeAndSendMedia,
         (void **)&originalSendMedia);
    return originalSendMedia != NULL;
}
