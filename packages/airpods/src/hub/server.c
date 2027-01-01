// The hub: it lets SpringBoard, Settings and the `pods` tool use the control channel of the
// AirPods. Substrate loads this library into BTServer, the Bluetooth daemon.
#include "channel.h"
#include "hub_protocol.h"
#include "log.h"
#include "media_time.h"
#include "stack.h"
#include <errno.h>
#include <fcntl.h>
#include <poll.h>
#include <pthread.h>
#include <stdarg.h>
#include <stdio.h>
#include <string.h>
#include <sys/socket.h>
#include <sys/stat.h>
#include <sys/un.h>
#include <syslog.h>
#include <time.h>
#include <unistd.h>

#define MAX_CLIENTS 8

typedef struct {
    int socket; // -1 if this place is free
    int length;
    uint8_t data[HUB_HEADER_SIZE + HUB_MAX_DATA];
} Client;

static Client clients[MAX_CLIENTS];

// Keep the last lines: if the file is full, it replaces the older file.
static void WriteToFile(const char *line) {
    enum { MaximumSize = 64 * 1024 };
    static pthread_mutex_t mutex = PTHREAD_MUTEX_INITIALIZER;
    pthread_mutex_lock(&mutex);
    struct stat status;
    if (!stat(LOG_FILE, &status) && status.st_size > MaximumSize) rename(LOG_FILE, LOG_FILE ".old");
    FILE *file = fopen(LOG_FILE, "a");
    if (file) {
        time_t now = time(NULL);
        struct tm local;
        char text[32];
        strftime(text, sizeof text, "%Y-%m-%d %H:%M:%S", localtime_r(&now, &local));
        fprintf(file, "%s %s\n", text, line);
        fclose(file);
    }
    pthread_mutex_unlock(&mutex);
}

void Log(const char *format, ...) {
    char line[400];
    va_list arguments;
    va_start(arguments, format);
    vsnprintf(line, sizeof line, format, arguments);
    va_end(arguments);
    syslog(LOG_NOTICE, "airpods: %s", line);
    WriteToFile(line);
}

// ---- to the clients (the channel holds its mutex) ----

static void Tell(int client, uint8_t type, const void *data, int length) {
    uint8_t message[HUB_HEADER_SIZE + HUB_MAX_DATA];
    if (length > HUB_MAX_DATA) return;
    message[0] = type;
    message[1] = length;
    message[2] = length >> 8;
    memcpy(message + HUB_HEADER_SIZE, data, length);
    int size = HUB_HEADER_SIZE + length;
    // The sockets do not block. If a client does not read its messages, disconnect it.
    if (write(client, message, size) != size) shutdown(client, SHUT_RDWR);
}

static void Broadcast(int exceptClient, uint8_t type, const void *data, int length) {
    for (int i = 0; i < MAX_CLIENTS; i++) {
        int client = clients[i].socket;
        if (client >= 0 && client != exceptClient) Tell(client, type, data, length);
    }
}

// ---- from the clients ----

static void AddClient(int client) {
    Client *place = NULL;
    for (int i = 0; i < MAX_CLIENTS && !place; i++) {
        if (clients[i].socket < 0) place = &clients[i];
    }
    if (!place) {
        close(client);
        return;
    }
    int on = 1, bufferSize = 65536;
    fcntl(client, F_SETFL, O_NONBLOCK);
    fcntl(client, F_SETFD, FD_CLOEXEC);
    setsockopt(client, SOL_SOCKET, SO_NOSIGPIPE, &on, sizeof on);
    setsockopt(client, SOL_SOCKET, SO_SNDBUF, &bufferSize, sizeof bufferSize);

    ChannelMutexLock();
    place->socket = client;
    place->length = 0;
    ChannelReplay(client);
    ChannelMutexUnlock();
}

static void RemoveClient(Client *client) {
    ChannelMutexLock();
    close(client->socket);
    client->socket = -1;
    ChannelMutexUnlock();
}

static void ReadClient(Client *client) {
    ssize_t count =
        read(client->socket, client->data + client->length, sizeof client->data - client->length);
    if (count < 0 && (errno == EAGAIN || errno == EINTR)) return;
    if (count <= 0) {
        RemoveClient(client);
        return;
    }
    client->length += count;
    while (client->length >= HUB_HEADER_SIZE) {
        int length = client->data[1] | client->data[2] << 8;
        if (length > HUB_MAX_DATA) {
            RemoveClient(client);
            return;
        }
        int size = HUB_HEADER_SIZE + length;
        if (client->length < size) return; // the rest comes later
        ChannelHandle(client->socket, client->data[0], client->data + HUB_HEADER_SIZE, length);
        client->length -= size;
        memmove(client->data, client->data + size, client->length);
    }
}

// ---- the server thread ----

static int Listen(void) {
    struct sockaddr_un name = {.sun_family = AF_UNIX, .sun_path = HUB_SOCKET};
    unlink(HUB_SOCKET);
    int server = socket(AF_UNIX, SOCK_STREAM, 0);
    if (server < 0 || bind(server, (void *)&name, sizeof name) || listen(server, MAX_CLIENTS)) {
        Log("cannot listen on %s: %s", HUB_SOCKET, strerror(errno));
        return -1;
    }
    chmod(HUB_SOCKET, 0666); // Settings and SpringBoard are not root
    return server;
}

static void *RunServer(void *unused) {
    int server = Listen();
    if (server < 0) return NULL;
    Log("ready");
    for (;;) {
        struct pollfd events[MAX_CLIENTS + 1] = {{server, POLLIN}};
        for (int i = 0; i < MAX_CLIENTS; i++)
            events[i + 1] = (struct pollfd){clients[i].socket, POLLIN};
        if (poll(events, MAX_CLIENTS + 1, -1) < 0) continue;

        if (events[0].revents) {
            int client = accept(server, NULL, NULL);
            if (client >= 0) AddClient(client);
        }
        for (int i = 0; i < MAX_CLIENTS; i++) {
            if (events[i + 1].fd >= 0 && events[i + 1].revents) ReadClient(&clients[i]);
        }
    }
}

__attribute__((constructor)) static void Start(void) {
    if (!StackFind()) {
        Log("this Bluetooth daemon is not known, the hub stays off");
        return;
    }
    for (int i = 0; i < MAX_CLIENTS; i++)
        clients[i].socket = -1;
    if (!MediaTimeStart()) Log("Substrate is missing, the music can stop after a gap");
    ChannelStart((ChannelListener){.broadcast = Broadcast, .tell = Tell});

    pthread_t thread;
    pthread_attr_t attributes;
    pthread_attr_init(&attributes);
    pthread_attr_setdetachstate(&attributes, PTHREAD_CREATE_DETACHED);
    pthread_create(&thread, &attributes, RunServer, NULL);
}
