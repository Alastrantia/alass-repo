"""The HTTPS client in shared/net, with a small server on this computer."""
import datetime
import json
import socket
import ssl
import subprocess
import threading
import time

import pytest
from cryptography import x509
from cryptography.hazmat.primitives import hashes, serialization
from cryptography.hazmat.primitives.asymmetric import ec
from cryptography.x509.oid import NameOID

import mbedtls
from programs import compile_for_mac

OFFLINE, INTERRUPTED, NOT_TRUSTED, PROTOCOL = 1, 2, 3, 4  # HTTPSError
NOW = datetime.datetime.now(datetime.UTC)
DAY = datetime.timedelta(days=1)


# ---- certificates ----

class Authority:
    """Makes certificates for the servers in these tests."""

    def __init__(self, name):
        self.key = ec.generate_private_key(ec.SECP256R1())
        self.name = x509.Name([x509.NameAttribute(NameOID.COMMON_NAME, name)])
        self.certificate = self._sign(self.name, self.key, NOW - DAY, NOW + 9 * DAY, is_authority=True)

    def _sign(self, name, key, start, end, is_authority=False, host=None):
        builder = (x509.CertificateBuilder().subject_name(name).issuer_name(self.name).public_key(key.public_key())
                   .serial_number(x509.random_serial_number()).not_valid_before(start).not_valid_after(end)
                   .add_extension(x509.BasicConstraints(ca=is_authority, path_length=None), critical=True))
        if host:
            builder = builder.add_extension(x509.SubjectAlternativeName([x509.DNSName(host)]), critical=False)
        return builder.sign(self.key, hashes.SHA256())

    def server_file(self, folder, name, host="localhost", start=NOW - DAY, end=NOW + 9 * DAY):
        """Write a certificate for a server, with its private key."""
        key = ec.generate_private_key(ec.SECP256R1())
        certificate = self._sign(x509.Name([x509.NameAttribute(NameOID.COMMON_NAME, host)]), key, start, end, host=host)
        path = folder / f"{name}.pem"
        path.write_bytes(certificate.public_bytes(serialization.Encoding.PEM) + key.private_bytes(
            serialization.Encoding.PEM, serialization.PrivateFormat.PKCS8, serialization.NoEncryption()))
        return path


# ---- the server ----

def chunk(text):
    return f"{len(text):x}\r\n{text}\r\n".encode()


HEAD = b"HTTP/1.1 200 OK\r\nX-Test: Yes \r\n"
ANSWERS = {  # each part is sent on its own. A number is a pause in seconds.
    "/length": [HEAD + b"Content-Length: 11\r\n\r\nhello", .05, b" world and more"],
    "/chunks": [HEAD + b"Transfer-Encoding: chunked\r\n\r\n", chunk("one "), .05, chunk("two ")[:4], .05,
                chunk("two ")[4:], chunk("three"), b"0\r\n\r\n"],
    "/no-length": [HEAD + b"\r\nuntil ", .05, b"the end"],
    "/break": [HEAD + b"Transfer-Encoding: chunked\r\n\r\n", chunk("half"), b"20\r\nhal"],
    "/silence": [HEAD + b"Transfer-Encoding: chunked\r\n\r\n", chunk("then nothing"), 3],
    "/long": [HEAD + b"Content-Length: 300000\r\n\r\n", b"0123456789" * 30000],
    "/slow": [HEAD + b"Transfer-Encoding: chunked\r\n\r\n", *[chunk("tick "), .1] * 20, b"0\r\n\r\n"],
    "/mail": [b"220 This is a server for something else\r\n\r\n"],
}


class Server:
    def __init__(self, certificate, ciphers="ECDHE+CHACHA20"):
        self.context = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
        self.context.load_cert_chain(certificate)
        self.context.maximum_version = ssl.TLSVersion.TLSv1_2
        self.context.set_ciphers(ciphers)
        self.socket = socket.create_server(("127.0.0.1", 0))
        self.port = self.socket.getsockname()[1]
        self.connections = []  # (encryption, True if the client used its old session)
        threading.Thread(target=self._run, daemon=True).start()

    def _run(self):
        while True:
            client, _ = self.socket.accept()
            threading.Thread(target=self._answer, args=[client], daemon=True).start()

    def _answer(self, client):
        try:
            with self.context.wrap_socket(client, server_side=True) as connection:
                self.connections.append((connection.cipher()[0], connection.session_reused))
                request = b""
                while b"\r\n\r\n" not in request:
                    request += connection.recv(4096)
                for part in ANSWERS[request.split()[1].decode()]:
                    time.sleep(part) if isinstance(part, float | int) else connection.sendall(part)
        except (ssl.SSLError, OSError):
            pass  # the client did not accept the certificate, or it closed the connection


@pytest.fixture(scope="module")
def authority():
    return Authority("Test Root")


@pytest.fixture(scope="module")
def folder(tmp_path_factory, authority):
    folder = tmp_path_factory.mktemp("https")
    (folder / "root.cer").write_bytes(authority.certificate.public_bytes(serialization.Encoding.DER))
    return folder


@pytest.fixture(scope="module")
def get(folder):
    library = mbedtls.build("unit", ["clang", "-O2", "-g"])
    program = compile_for_mac(
        "https", ["tests/unit/programs/https.m", "shared/net/HTTPSRequest.m", "shared/net/TLS.c"],
        *mbedtls.FLAGS, library, "-framework", "Foundation", "-fsanitize=address,undefined", headers=["shared/net"])

    def get(server, *paths, host="localhost"):
        output = subprocess.run([program, folder / "root.cer", str(server.port), host, *paths],
                                capture_output=True, text=True, timeout=20)
        assert output.returncode == 0, output.stderr
        return json.loads(output.stdout)
    return get


@pytest.fixture(scope="module")
def server(authority, folder):
    return Server(authority.server_file(folder, "good"))


# ---- the tests ----

@pytest.mark.parametrize("path, body", [("/length", "hello world"), ("/chunks", "one two three"),
                                        ("/no-length", "until the end"), ("/long", "0123456789" * 30000)])
def test_the_body_is_complete(get, server, path, body):
    answer = get(server, path)
    assert (answer["error"], answer["status"], answer["headers"]["x-test"]) == (0, 200, "Yes")
    assert answer["body"] == body


def test_the_parts_come_immediately(get, server):
    assert get(server, "/chunks")["parts"] >= 3


@pytest.mark.parametrize("path, body", [("/break", "halfhal"), ("/silence", "then nothing")])
def test_an_incomplete_answer_is_an_error(get, server, path, body):
    answer = get(server, path)
    assert (answer["error"], answer["body"]) == (INTERRUPTED, body)


def test_an_answer_that_is_not_http_is_an_error(get, server):
    assert get(server, "/mail")["error"] == PROTOCOL


def test_cancel_stops_immediately_and_is_the_end(get, server):
    answer = get(server, "/slow", "cancel")
    assert (answer["body"], "ended" in answer) == ("tick ", False)


def test_the_second_connection_uses_the_session_of_the_first(get, server):
    server.connections.clear()
    get(server, "/length", "/length")
    assert [is_short for _, is_short in server.connections] == [False, True]


@pytest.mark.parametrize("ciphers", ["ECDHE-ECDSA-CHACHA20-POLY1305", "ECDHE-ECDSA-AES128-GCM-SHA256",
                                     "ECDHE-ECDSA-AES256-GCM-SHA384"])
def test_each_encryption_works(get, folder, server, ciphers):
    other = Server(folder / "good.pem", ciphers)
    assert get(other, "/length")["body"] == "hello world"
    assert other.connections[0][0] == ciphers


def test_wrong_certificates_are_refused(get, authority, folder):
    stranger = Authority("Test Root")  # the same name, but a different key
    files = {
        "expired": authority.server_file(folder, "expired", start=NOW - 9 * DAY, end=NOW - DAY),
        "future": authority.server_file(folder, "future", start=NOW + DAY),
        "other host": authority.server_file(folder, "other", host="example.com"),
        "stranger": stranger.server_file(folder, "stranger"),
    }
    results = {name: get(Server(file), "/length") for name, file in files.items()}
    assert {name: result["error"] for name, result in results.items()} == dict.fromkeys(files, NOT_TRUSTED)
    assert not any(result["body"] for result in results.values())


def test_old_encryption_is_refused(get, authority, folder):
    old = Server(folder / "good.pem", "ECDHE+AES:!AESGCM:!CHACHA20:@SECLEVEL=0")  # with CBC, not authenticated
    assert get(old, "/length")["error"] == PROTOCOL
