// The tests with a stand-in server need no encryption. test_https.py tests shared/net/TLS.c.
#include "TLS.h"
#include <stddef.h>

bool TLSAddRoot(const void *certificate, size_t length) {
    return true;
}
TLS *TLSStart(int socket, const char *host, double timeout, TLSResult *result) {
    *result = TLSHandshakeFailure;
    return NULL;
}
ssize_t TLSRead(TLS *tls, void *buffer, size_t capacity, double timeout) {
    return -1;
}
bool TLSWrite(TLS *tls, const void *data, size_t length) {
    return false;
}
void TLSFree(TLS *tls) {
}
