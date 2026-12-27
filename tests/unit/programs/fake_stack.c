// A stand-in for the Bluetooth stack of BTServer (packages/airpods/src/hub/stack.h). The test in
// Python decides what the "AirPods" do, and reads what the hub sent to them.
#include "stack.h"
#include <pthread.h>
#include <stdlib.h>
#include <string.h>

enum { MaximumSent = 1024, MaximumLength = 256 };

static pthread_mutex_t lock;
static ConnectedCallback connected;
static ClosedCallback closed;
static DataCallback received;
static WrittenCallback written;
static int connectError, sendError, connectCount, disconnectCount, lockDepth, callsWithoutLock;
static struct {
    int length;
    uint8_t data[MaximumLength];
} sent[MaximumSent];
static int sentCount;
static const ChannelID Channel = 0x41;

// ---- for the hub ----

bool StackFind(void) {
    pthread_mutexattr_t recursive;
    pthread_mutexattr_init(&recursive);
    pthread_mutexattr_settype(&recursive, PTHREAD_MUTEX_RECURSIVE);
    pthread_mutex_init(&lock, &recursive);
    return true;
}

bool StackChangeMedia(void (*change)(MediaPacket *packet)) {
    return true;
}

void StackLock(void) {
    pthread_mutex_lock(&lock);
    lockDepth++;
}

void StackUnlock(void) {
    lockDepth--;
    pthread_mutex_unlock(&lock);
}

int StackConnect(ConnectedCallback newConnected, ClosedCallback newClosed, DataCallback newReceived,
                 int psm, const uint8_t address[6], ChannelID *channel, const uint32_t *security) {
    if (!lockDepth) callsWithoutLock++;
    connected = newConnected;
    closed = newClosed;
    received = newReceived;
    connectCount++;
    if (!connectError) *channel = Channel;
    return connectError;
}

int StackDisconnect(ChannelID channel) {
    if (!lockDepth) callsWithoutLock++;
    disconnectCount++;
    return 0;
}

int StackSend(ChannelID channel, const uint8_t *data, int length, WrittenCallback newWritten) {
    if (!lockDepth) callsWithoutLock++;
    if (sendError) return sendError;
    if (sentCount == MaximumSent || length > MaximumLength) abort();
    memcpy(sent[sentCount].data, data, length);
    sent[sentCount++].length = length;
    written = newWritten;
    return 0;
}

void StackFreeBuffer(void *buffer) {
    free(buffer);
}

// ---- for the test ----

void FakeSetErrors(int newConnectError, int newSendError) {
    connectError = newConnectError;
    sendError = newSendError;
}

void FakeConnected(int result) {
    StackLock();
    connected(Channel, 672, 1000, result);
    StackUnlock();
}

void FakeClosed(int reason) {
    StackLock();
    closed(Channel, reason);
    StackUnlock();
}

void FakeReceived(const uint8_t *data, int length) {
    StackLock();
    received(Channel, data, length);
    StackUnlock();
}

// The stack sent the packet. The hub can send the next one now.
void FakeWritten(void) {
    StackLock();
    written(Channel, malloc(1), 0, 0);
    StackUnlock();
}

int FakeSentCount(void) {
    return sentCount;
}

int FakeSent(int index, uint8_t *data) {
    memcpy(data, sent[index].data, sent[index].length);
    return sent[index].length;
}

int FakeCounter(int which) {
    const int counters[] = {connectCount, disconnectCount, callsWithoutLock};
    return counters[which];
}
