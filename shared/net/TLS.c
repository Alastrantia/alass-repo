#include "TLS.h"
#include <errno.h>
#include <fcntl.h>
#include <mbedtls/platform_time.h>
#include <mbedtls/ssl.h>
#include <poll.h>
#include <pthread.h>
#include <stdlib.h>
#include <string.h>
#include <sys/socket.h>
#include <sys/time.h>
#include <unistd.h>

struct TLS {
    int socket;
    double deadline; // a read stops at this time
    mbedtls_ssl_context ssl;
};

static mbedtls_x509_crt roots;
static pthread_mutex_t lock = PTHREAD_MUTEX_INITIALIZER; // for the saved session

// The session of the last connection. With it, the next handshake to the same host is short: the
// server and the client already know a secret, and the certificate was already checked.
static mbedtls_ssl_session savedSession;
static char savedHost[256];

static double Now(void) {
    struct timeval time;
    gettimeofday(&time, NULL);
    return time.tv_sec + time.tv_usec / 1e6;
}

// ---- what Mbed TLS needs from the system ----

mbedtls_ms_time_t mbedtls_ms_time(void) {
    return Now() * 1000;
}

static int RandomBytes(void *context, unsigned char *buffer, size_t length) {
    static int file = -1;
    if (file < 0) file = open("/dev/urandom", O_RDONLY | O_CLOEXEC);
    while (length) {
        ssize_t count = read(file, buffer, length);
        if (count <= 0) return -1;
        buffer += count;
        length -= count;
    }
    return 0;
}

static int Send(void *context, const unsigned char *data, size_t length) {
    TLS *tls = context;
    ssize_t count;
    do {
        count = send(tls->socket, data, length, 0);
    } while (count < 0 && errno == EINTR);
    return count < 0 ? MBEDTLS_ERR_SSL_CONN_EOF : (int)count;
}

static int Receive(void *context, unsigned char *buffer, size_t capacity) {
    TLS *tls = context;
    for (;;) {
        double left = tls->deadline - Now();
        if (left <= 0) return MBEDTLS_ERR_SSL_TIMEOUT;
        struct pollfd entry = {tls->socket, POLLIN, 0};
        int ready = poll(&entry, 1, (int)(left * 1000) + 1);
        if (ready < 0 && errno != EINTR) return MBEDTLS_ERR_SSL_CONN_EOF;
        if (ready <= 0) continue;
        ssize_t count = recv(tls->socket, buffer, capacity, 0);
        if (count >= 0) return (int)count;
        if (errno != EINTR && errno != EAGAIN) return MBEDTLS_ERR_SSL_CONN_EOF;
    }
}

// ---- the settings ----

// ChaCha20 first: the A4 chip has no instructions for AES.
static const int suites[] = {MBEDTLS_TLS_ECDHE_ECDSA_WITH_CHACHA20_POLY1305_SHA256,
                             MBEDTLS_TLS_ECDHE_RSA_WITH_CHACHA20_POLY1305_SHA256,
                             MBEDTLS_TLS_ECDHE_ECDSA_WITH_AES_128_GCM_SHA256,
                             MBEDTLS_TLS_ECDHE_RSA_WITH_AES_128_GCM_SHA256,
                             MBEDTLS_TLS_ECDHE_ECDSA_WITH_AES_256_GCM_SHA384,
                             MBEDTLS_TLS_ECDHE_RSA_WITH_AES_256_GCM_SHA384,
                             0};

static mbedtls_ssl_config settings;

static void MakeSettings(void) {
    mbedtls_ssl_config_init(&settings);
    mbedtls_ssl_config_defaults(&settings, MBEDTLS_SSL_IS_CLIENT, MBEDTLS_SSL_TRANSPORT_STREAM,
                                MBEDTLS_SSL_PRESET_DEFAULT);
    mbedtls_ssl_conf_rng(&settings, RandomBytes, NULL);
    mbedtls_ssl_conf_ciphersuites(&settings, suites);
    mbedtls_ssl_conf_ca_chain(&settings, &roots, NULL);
    mbedtls_ssl_conf_authmode(&settings, MBEDTLS_SSL_VERIFY_REQUIRED);
    mbedtls_ssl_conf_session_tickets(&settings, MBEDTLS_SSL_SESSION_TICKETS_ENABLED);
    mbedtls_ssl_session_init(&savedSession);
}

bool TLSAddRoot(const void *certificate, size_t length) {
    return mbedtls_x509_crt_parse_der(&roots, certificate, length) == 0;
}

// ---- the connection ----

static void UseSavedSession(TLS *tls, const char *host) {
    pthread_mutex_lock(&lock);
    if (!strcmp(host, savedHost)) mbedtls_ssl_set_session(&tls->ssl, &savedSession);
    pthread_mutex_unlock(&lock);
}

static void SaveSession(TLS *tls, const char *host) {
    pthread_mutex_lock(&lock);
    mbedtls_ssl_session_free(&savedSession);
    bool isSaved = mbedtls_ssl_get_session(&tls->ssl, &savedSession) == 0;
    strlcpy(savedHost, isSaved ? host : "", sizeof savedHost);
    pthread_mutex_unlock(&lock);
}

static TLSResult ResultOfError(int error) {
    switch (error) {
    case MBEDTLS_ERR_X509_CERT_VERIFY_FAILED:
    case MBEDTLS_ERR_SSL_BAD_CERTIFICATE:
        return TLSNotTrusted;
    case MBEDTLS_ERR_SSL_CONN_EOF:
    case MBEDTLS_ERR_SSL_TIMEOUT:
        return TLSNoConnection;
    default:
        return TLSHandshakeFailure;
    }
}

TLS *TLSStart(int socket, const char *host, double timeout, TLSResult *result) {
    static pthread_once_t once = PTHREAD_ONCE_INIT;
    pthread_once(&once, MakeSettings);
    TLS *tls = calloc(1, sizeof *tls);
    tls->socket = socket;
    tls->deadline = Now() + timeout;
    mbedtls_ssl_init(&tls->ssl);
    int error = mbedtls_ssl_setup(&tls->ssl, &settings);
    if (!error) error = mbedtls_ssl_set_hostname(&tls->ssl, host);
    if (!error) {
        mbedtls_ssl_set_bio(&tls->ssl, tls, Send, Receive, NULL);
        UseSavedSession(tls, host);
        do {
            error = mbedtls_ssl_handshake(&tls->ssl);
        } while (error == MBEDTLS_ERR_SSL_WANT_READ || error == MBEDTLS_ERR_SSL_WANT_WRITE);
    }
    *result = error ? ResultOfError(error) : TLSSuccess;
    if (error) {
        TLSFree(tls);
        return NULL;
    }
    SaveSession(tls, host);
    return tls;
}

ssize_t TLSRead(TLS *tls, void *buffer, size_t capacity, double timeout) {
    tls->deadline = Now() + timeout;
    for (;;) {
        int count = mbedtls_ssl_read(&tls->ssl, buffer, capacity);
        if (count >= 0) return count;
        if (count == MBEDTLS_ERR_SSL_PEER_CLOSE_NOTIFY) return 0;
        if (count != MBEDTLS_ERR_SSL_WANT_READ && count != MBEDTLS_ERR_SSL_WANT_WRITE) return -1;
    }
}

bool TLSWrite(TLS *tls, const void *data, size_t length) {
    const unsigned char *rest = data;
    while (length) {
        int count = mbedtls_ssl_write(&tls->ssl, rest, length);
        if (count == MBEDTLS_ERR_SSL_WANT_READ || count == MBEDTLS_ERR_SSL_WANT_WRITE) continue;
        if (count < 0) return false;
        rest += count;
        length -= count;
    }
    return true;
}

void TLSFree(TLS *tls) {
    if (!tls) return;
    mbedtls_ssl_close_notify(&tls->ssl);
    mbedtls_ssl_free(&tls->ssl);
    free(tls);
}
