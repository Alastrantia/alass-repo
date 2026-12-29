"""The connection of Tonearm to YouTube, with a server on this computer.

YouTube refuses a client that is slow in the handshake. So the app selects the encryption that is
the fastest one for an iPhone 4, and checks the certificate later, but before it sends a request.
"""
import datetime
import os
import socket
import ssl
import subprocess
import threading

import pytest
from cryptography import x509
from cryptography.hazmat.primitives import hashes, serialization
from cryptography.hazmat.primitives.asymmetric import rsa
from cryptography.x509.oid import ExtendedKeyUsageOID, NameOID

from programs import compile_for_mac

NOT_TRUSTED = -9807  # errSSLXCertChainInvalid


def make_certificate(folder, host):
    """Write a certificate that signs itself: root.cer for the app, server.pem for the server."""
    key = rsa.generate_private_key(65537, 2048)
    name = x509.Name([x509.NameAttribute(NameOID.COMMON_NAME, host)])
    now, day = datetime.datetime.now(datetime.UTC), datetime.timedelta(days=1)
    certificate = (x509.CertificateBuilder().subject_name(name).issuer_name(name).public_key(key.public_key())
                   .serial_number(x509.random_serial_number()).not_valid_before(now - day).not_valid_after(now + 9 * day)
                   .add_extension(x509.SubjectAlternativeName([x509.DNSName(host)]), critical=False)
                   .add_extension(x509.ExtendedKeyUsage([ExtendedKeyUsageOID.SERVER_AUTH]), critical=False)
                   .sign(key, hashes.SHA256()))
    (folder / "root.cer").write_bytes(certificate.public_bytes(serialization.Encoding.DER))
    (folder / "server.pem").write_bytes(certificate.public_bytes(serialization.Encoding.PEM) + key.private_bytes(
        serialization.Encoding.PEM, serialization.PrivateFormat.PKCS8, serialization.NoEncryption()))


class Server:
    """Accepts one client. Then `cipher` and `received` tell what the client did."""

    def __init__(self, certificate):
        self.context = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
        self.context.maximum_version = ssl.TLSVersion.TLSv1_2
        self.context.set_ciphers("ECDHE-RSA-AES128-SHA:AES128-SHA:@SECLEVEL=0")  # the first one is the slow one
        self.context.load_cert_chain(certificate)
        self.socket = socket.create_server(("127.0.0.1", 0))
        self.port = self.socket.getsockname()[1]
        self.cipher, self.received = None, b""
        self.thread = threading.Thread(target=self._run, daemon=True)
        self.thread.start()

    def _run(self):
        try:
            with self.context.wrap_socket(self.socket.accept()[0], server_side=True) as client:
                self.cipher = client.cipher()[0]
                self.received = client.recv(100)
        except OSError:
            pass  # the client closed the connection


@pytest.fixture(scope="module")
def program():
    frameworks = [word for name in ("Foundation", "Security") for word in ("-framework", name)]
    return compile_for_mac("connection", ["tests/unit/programs/connection.m", "packages/tonearm/src/core/TAConnection.m"],
                           "-fsanitize=address", *frameworks,
                           headers=[f"packages/tonearm/src/{name}" for name in ("core", "youtube", "audio")])


@pytest.mark.parametrize("host, is_trusted, status, received", [
    ("www.youtube.com", True, 0, b"secret"),
    ("www.youtube.com", False, NOT_TRUSTED, b""),
    ("www.example.com", True, NOT_TRUSTED, b""),
], ids=["good", "unknown root", "wrong name"])
def test_no_request_before_the_certificate_check(program, tmp_path, host, is_trusted, status, received):
    make_certificate(tmp_path, host)
    if not is_trusted:
        (tmp_path / "root.cer").unlink()
    server = Server(tmp_path / "server.pem")
    result = subprocess.run([program, str(server.port)], env={**os.environ, "ALASS_CERTIFICATES": str(tmp_path)},
                            capture_output=True, text=True, timeout=20)
    server.thread.join(5)
    assert result.stdout == f"{status}\n", result.stderr
    assert server.cipher == "AES128-SHA"
    assert server.received == received
