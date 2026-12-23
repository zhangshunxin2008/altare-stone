#!/usr/bin/env python3
"""Forward a loopback TCP listener through Tailscale's local SOCKS5 proxy."""

import ipaddress
import os
import select
import socket
import socketserver
import struct


LISTEN_HOST = "127.0.0.1"
LISTEN_PORT = int(os.environ.get("TAILNET_PROXY_LISTEN_PORT", "2222"))
SOCKS_HOST = "127.0.0.1"
SOCKS_PORT = 1055
TARGET_HOST = os.environ.get(
    "TAILNET_PROXY_TARGET_HOST",
    os.environ.get("OPPO_TAILNET_HOST", "100.70.139.47"),
)
TARGET_PORT = int(
    os.environ.get(
        "TAILNET_PROXY_TARGET_PORT",
        os.environ.get("OPPO_TAILNET_SSH_PORT", "22"),
    )
)


def receive_exact(connection: socket.socket, length: int) -> bytes:
    chunks = bytearray()
    while len(chunks) < length:
        chunk = connection.recv(length - len(chunks))
        if not chunk:
            raise ConnectionError("The SOCKS5 proxy closed the connection.")
        chunks.extend(chunk)
    return bytes(chunks)


def encode_target(address: str, port: int) -> bytes:
    try:
        packed_address = ipaddress.IPv4Address(address).packed
        return b"\x01" + packed_address + struct.pack("!H", port)
    except ipaddress.AddressValueError:
        encoded_host = address.encode("idna")
        if len(encoded_host) > 255:
            raise ValueError("The target hostname is too long for SOCKS5.")
        return b"\x03" + bytes([len(encoded_host)]) + encoded_host + struct.pack("!H", port)


def open_through_socks() -> socket.socket:
    upstream = socket.create_connection((SOCKS_HOST, SOCKS_PORT), timeout=10)
    upstream.settimeout(10)

    upstream.sendall(b"\x05\x01\x00")
    if receive_exact(upstream, 2) != b"\x05\x00":
        raise ConnectionError("The local SOCKS5 proxy rejected no-authentication mode.")

    request = b"\x05\x01\x00" + encode_target(TARGET_HOST, TARGET_PORT)
    upstream.sendall(request)
    reply = receive_exact(upstream, 4)
    if reply[0] != 5 or reply[1] != 0:
        raise ConnectionError(f"The local SOCKS5 proxy could not connect (reply {reply[1]}).")

    address_type = reply[3]
    if address_type == 1:
        receive_exact(upstream, 4)
    elif address_type == 3:
        receive_exact(upstream, receive_exact(upstream, 1)[0])
    elif address_type == 4:
        receive_exact(upstream, 16)
    else:
        raise ConnectionError("The local SOCKS5 proxy returned an invalid address type.")
    receive_exact(upstream, 2)

    upstream.settimeout(None)
    return upstream


def relay(client: socket.socket, upstream: socket.socket) -> None:
    peers = {client: upstream, upstream: client}
    readable = set(peers)
    while readable:
        ready, _, _ = select.select(list(readable), [], [])
        for source in ready:
            destination = peers[source]
            data = source.recv(65536)
            if data:
                destination.sendall(data)
                continue
            readable.remove(source)
            try:
                destination.shutdown(socket.SHUT_WR)
            except OSError:
                pass


class ForwardHandler(socketserver.BaseRequestHandler):
    def handle(self) -> None:
        upstream = None
        try:
            upstream = open_through_socks()
            relay(self.request, upstream)
        except (OSError, ConnectionError, ValueError):
            # The SSH client receives the closed socket and reports the exact
            # failure. Avoid logging connection contents or target secrets.
            return
        finally:
            if upstream is not None:
                upstream.close()


class ForwardServer(socketserver.ThreadingTCPServer):
    allow_reuse_address = True
    daemon_threads = True


def main() -> None:
    with ForwardServer((LISTEN_HOST, LISTEN_PORT), ForwardHandler) as server:
        server.serve_forever()


if __name__ == "__main__":
    main()
