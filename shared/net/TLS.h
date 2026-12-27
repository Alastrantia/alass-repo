// TLS 1.2 with current encryption, for servers that do not accept iOS 6 anymore.
//
// iOS 6 knows no authenticated encryption (AES-GCM or ChaCha20). Many servers accept nothing else.
// This is a thin layer over Mbed TLS. The caller opens and closes the socket.
#pragma once
#include <stdbool.h>
#include <sys/types.h>

typedef struct TLS TLS;

typedef enum {
    TLSSuccess,
    TLSNoConnection,     // the connection broke, or the server did not answer in time
    TLSNotTrusted,       // no trusted root, a wrong name, or a wrong date
    TLSHandshakeFailure, // no common version or encryption
} TLSResult;

// Adds a trusted root certificate in DER format. Do this before the first connection.
bool TLSAddRoot(const void *certificate, size_t length);

// Does the handshake on an open socket and checks the certificate for this host name.
// Returns NULL if it fails. `timeout` is in seconds, for this handshake.
TLS *TLSStart(int socket, const char *host, double timeout, TLSResult *result);

// Waits until there is data. Returns the number of bytes, 0 at the end, or -1 for an error or if
// no data came for `timeout` seconds.
ssize_t TLSRead(TLS *tls, void *buffer, size_t capacity, double timeout);

bool TLSWrite(TLS *tls, const void *data, size_t length);

void TLSFree(TLS *tls);
