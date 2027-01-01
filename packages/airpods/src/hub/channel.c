#include "channel.h"
#include "hub_protocol.h"
#include "log.h"
#include "stack.h"
#include <pthread.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#define AIRPODS_PSM 0x1001 // the L2CAP port of the control channel

// The first bytes of a packet: 04 00 04 00, then the operation (2 bytes).
enum {
    PacketMark = 0x04,
    OperationSetting = 0x09,
    OperationSource = 0x0E,
    OperationRouting = 0x11, // another device wants the AirPods
    OperationRename = 0x1A,
    OperationDevices = 0x2E,
};

typedef struct Packet {
    struct Packet *next;
    int length;
    uint8_t data[];
} Packet;

typedef enum { Down, Opening, Up, Closing } State;

// The mutex protects all variables below. The stack can hold its own lock when it calls us, and we
// lock the mutex then. Thus never take the lock of the stack while you hold the mutex.
static pthread_mutex_t mutex = PTHREAD_MUTEX_INITIALIZER;
static ChannelListener listener;
static State state;
static bool isFake;             // a test opened the channel, there are no AirPods
static bool closesAfterOpening; // see Close
static ChannelID channel;
static uint8_t address[6];
static uint16_t maximumPacketSize;
static Packet *waiting;  // packets that wait for the stack
static bool isSending;   // the stack permits only one packet at a time
static Packet *received; // the last packet of each kind, for clients that connect later

void ChannelMutexLock(void) {
    pthread_mutex_lock(&mutex);
}

void ChannelMutexUnlock(void) {
    pthread_mutex_unlock(&mutex);
}

void ChannelStart(ChannelListener newListener) {
    listener = newListener;
}

// ---- lists of packets ----

static void Append(Packet **list, const uint8_t *data, int length) {
    Packet *packet = malloc(sizeof *packet + length);
    packet->next = NULL;
    packet->length = length;
    memcpy(packet->data, data, length);
    while (*list)
        list = &(*list)->next;
    *list = packet;
}

static void Clear(Packet **list) {
    while (*list) {
        Packet *packet = *list;
        *list = packet->next;
        free(packet);
    }
}

// Two packets are of the same kind if they have the same operation. For settings, the number of the
// setting must also be the same.
static bool IsSameKind(const Packet *packet, const uint8_t *data, int length) {
    int end = data[4] == OperationSetting && length > 6 ? 7 : 5;
    return packet->length >= end && !memcmp(packet->data + 4, data + 4, end - 4);
}

static void Remember(const uint8_t *data, int length) {
    if (length < 6 || data[0] != PacketMark) return;
    for (Packet **link = &received; *link;) {
        Packet *packet = *link;
        if (IsSameKind(packet, data, length)) {
            *link = packet->next;
            free(packet);
        } else {
            link = &packet->next;
        }
    }
    Append(&received, data, length);
}

// ---- changes of the state (the caller holds the mutex) ----

static void Reset(void) {
    state = Down;
    isFake = isSending = closesAfterOpening = false;
    channel = 0;
    Clear(&waiting);
    Clear(&received);
}

static void BroadcastNumber(uint8_t type, int number) {
    uint8_t data[2] = {number, number >> 8};
    listener.broadcast(-1, type, data, sizeof data);
}

static void MakeOpenedMessage(uint8_t message[8]) {
    memcpy(message, address, 6);
    message[6] = maximumPacketSize;
    message[7] = maximumPacketSize >> 8;
}

static void SetOpen(uint16_t packetSize) {
    state = Up;
    maximumPacketSize = packetSize;
    uint8_t message[8];
    MakeOpenedMessage(message);
    listener.broadcast(-1, HubOpened, message, sizeof message);
}

static void SetClosed(int reason) {
    bool wasDown = state == Down;
    Reset();
    if (!wasDown) BroadcastNumber(HubClosed, reason);
}

// Most problems come from other devices that use the same AirPods. Keep these packets in the log.
static void LogDevices(const uint8_t *data, int length) {
    enum { MaximumBytes = 48 };
    if (length < 6 || data[0] != PacketMark) return;
    int operation = data[4];
    if (operation != OperationSource && operation != OperationRouting &&
        operation != OperationDevices)
        return;
    char text[2 * MaximumBytes + 1] = "";
    for (int i = 6; i < length && i < 6 + MaximumBytes; i++)
        snprintf(text + 2 * (i - 6), 3, "%02x", data[i]);
    Log("packet %#x: %s", operation, text);
}

static void Receive(const uint8_t *data, int length) {
    LogDevices(data, length);
    Remember(data, length);
    listener.broadcast(-1, HubPacket, data, length);
}

void ChannelReplay(int client) {
    if (state != Up) return;
    uint8_t message[8];
    MakeOpenedMessage(message);
    listener.tell(client, HubOpened, message, sizeof message);
    for (Packet *packet = received; packet; packet = packet->next)
        listener.tell(client, HubPacket, packet->data, packet->length);
}

// ---- send (the caller holds the lock of the stack, but not the mutex) ----

static void SendNext(void);

static void DidWrite(ChannelID id, void *buffer, uint16_t length, int result) {
    StackFreeBuffer(buffer);
    pthread_mutex_lock(&mutex);
    isSending = false;
    pthread_mutex_unlock(&mutex);
    SendNext();
}

static void SendNext(void) {
    pthread_mutex_lock(&mutex);
    Packet *packet = NULL;
    if (state == Up && !isFake && !isSending && waiting) {
        packet = waiting;
        waiting = packet->next;
        isSending = true;
    }
    ChannelID target = channel;
    pthread_mutex_unlock(&mutex);
    if (!packet) return;

    int error = StackSend(target, packet->data, packet->length, DidWrite);
    if (error) {
        Log("cannot send %d bytes: %#x", packet->length, error);
        pthread_mutex_lock(&mutex);
        isSending = false;
        pthread_mutex_unlock(&mutex);
    }
    free(packet);
}

// ---- open and close ----

// The stack asks which service a channel is for. It uses the encryption rules of that service.
// These are the numbers of three services in the stack. If one does not work, use the next one.
static const uint32_t security[][6] = {
    {0x00040003, 0x1000}, // service discovery: works with the AirPods Pro 2
    {0x00040003, 0x0019}, // music
    {0x00040003, 0x110E}, // remote control
};
enum { SecurityCount = sizeof security / sizeof *security };
static int securityIndex;
static bool isSecurityCorrect; // the AirPods accepted this one before

static void SetFailed(int error) {
    if (!isSecurityCorrect) securityIndex = (securityIndex + 1) % SecurityCount;
    Reset();
    BroadcastNumber(HubFailed, error);
}

// The caller holds the lock of the stack, and the state is Closing.
static void Disconnect(ChannelID target) {
    int error = StackDisconnect(target);
    if (!error) return; // the stack calls DidClose later
    Log("cannot close the channel: %#x", error);
    pthread_mutex_lock(&mutex);
    SetClosed(error);
    pthread_mutex_unlock(&mutex);
}

// The stack calls these three functions. It holds its own lock then.
static void DidConnect(ChannelID id, uint16_t outMTU, uint16_t inMTU, int result) {
    Log("channel %#x: result %#x, packet size %d", id, result, outMTU);
    pthread_mutex_lock(&mutex);
    bool mustClose = !result && closesAfterOpening;
    if (result) {
        SetFailed(result);
    } else {
        isSecurityCorrect = true;
        channel = id;
        if (mustClose)
            state = Closing;
        else
            SetOpen(outMTU);
    }
    pthread_mutex_unlock(&mutex);
    if (mustClose)
        Disconnect(id);
    else
        SendNext();
}

static void DidClose(ChannelID id, int reason) {
    Log("channel %#x closed: %#x", id, reason);
    pthread_mutex_lock(&mutex);
    SetClosed(reason);
    pthread_mutex_unlock(&mutex);
}

static void DidReceive(ChannelID id, const uint8_t *data, uint16_t length) {
    pthread_mutex_lock(&mutex);
    Receive(data, length);
    pthread_mutex_unlock(&mutex);
}

static void Open(int client, const uint8_t *newAddress) {
    pthread_mutex_lock(&mutex);
    bool isFree = state == Down;
    closesAfterOpening = false;
    ChannelReplay(client); // if it is open already, this client does not know it
    if (isFree) {
        state = Opening;
        memcpy(address, newAddress, sizeof address);
    }
    pthread_mutex_unlock(&mutex);
    if (!isFree) return;

    StackLock();
    static ChannelID id; // static, because the stack writes to it later
    int error = StackConnect(DidConnect, DidClose, DidReceive, AIRPODS_PSM, address, &id,
                             security[securityIndex]);
    if (!error) {
        pthread_mutex_lock(&mutex);
        if (state == Opening) channel = id;
        pthread_mutex_unlock(&mutex);
    }
    StackUnlock();

    if (error) {
        Log("cannot open the channel: %#x", error);
        pthread_mutex_lock(&mutex);
        SetFailed(error);
        pthread_mutex_unlock(&mutex);
    }
}

// The stack cannot close a channel that is not open yet. Then DidConnect does it. If nobody closes
// it, the channel holds the Bluetooth connection, and other devices cannot use the AirPods.
static void Close(void) {
    pthread_mutex_lock(&mutex);
    bool wasFake = isFake;
    ChannelID target = channel;
    bool isUp = state == Up && !wasFake;
    if (wasFake) SetClosed(0);
    if (isUp) state = Closing;
    if (state == Opening) closesAfterOpening = true;
    pthread_mutex_unlock(&mutex);

    if (!isUp) return;
    StackLock();
    Disconnect(target);
    StackUnlock();
}

static void Send(int client, const uint8_t *data, int length) {
    pthread_mutex_lock(&mutex);
    if (state == Up) {
        if (!isFake) Append(&waiting, data, length);
        // The AirPods do not report these changes. Tell the other clients, or they show old values.
        bool isSetting = length > 6 && data[0] == PacketMark &&
                         (data[4] == OperationSetting || data[4] == OperationRename);
        if (isSetting) {
            Remember(data, length);
            listener.broadcast(client, HubPacket, data, length);
        }
    }
    pthread_mutex_unlock(&mutex);

    StackLock();
    SendNext();
    StackUnlock();
}

// ---- tests without AirPods ----

static void HandleFake(uint8_t type, const uint8_t *data, int length) {
    pthread_mutex_lock(&mutex);
    if (type == HubFakeOpen && length == 8 && state == Down) {
        isFake = true;
        memcpy(address, data, sizeof address);
        SetOpen(data[6] | data[7] << 8);
    } else if (type == HubFakePacket && isFake) {
        Receive(data, length);
    } else if (type == HubFakeClose && isFake) {
        SetClosed(length >= 2 ? data[0] | data[1] << 8 : 0);
    }
    pthread_mutex_unlock(&mutex);
}

void ChannelHandle(int client, uint8_t type, const uint8_t *data, int length) {
    if (type == HubConnect && length == sizeof address) {
        Open(client, data);
    } else if (type == HubClose) {
        Close();
    } else if (type == HubSend && length > 0) {
        Send(client, data, length);
    } else if (type == HubNote) {
        Log("%.*s", length, (const char *)data);
    } else {
        HandleFake(type, data, length);
    }
}
