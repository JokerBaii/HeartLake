#!/usr/bin/env python3
"""Exercise account revocation with a disposable account on a local HeartLake instance."""
import argparse
import base64
import json
import os
import secrets
import socket
import urllib.error
import urllib.request
import uuid


def binding():
    return {"device_id": str(uuid.uuid4()), "device_secret": secrets.token_hex(32)}


def check(port, prefix):
    def call(path, data=None, token=None, expected=200, method=None):
        headers = {"Content-Type": "application/json"}
        if token:
            headers["Authorization"] = "Bearer " + token
        req = urllib.request.Request(
            f"http://127.0.0.1:{port}{prefix}/api/{path}",
            json.dumps(data).encode() if data else None, headers, method=method)
        try:
            result = urllib.request.urlopen(req, timeout=10)
        except urllib.error.HTTPError as exc:
            result = exc
        with result:
            if result.status != expected:
                raise AssertionError(f"{path.split('/')[0]} expected {expected}, received {result.status}")
            return json.load(result).get("data", {})

    def revoked(session):
        call("account/info", token=session["token"], expected=401)
        call("auth/refresh", {"refresh_token": session["refresh_token"]}, expected=401)

    first = binding()
    current = call("auth/anonymous", first)
    key = current["recovery_key"]
    uid = current["user_id"]
    try:
        assert key.startswith("HL1-")
        other = call("auth/anonymous", first)
        assert uid == other["user_id"]
        with socket.create_connection(("127.0.0.1", port), timeout=5) as sock:
            nonce = base64.b64encode(os.urandom(16)).decode()
            sock.sendall((
                f"GET {prefix}/ws/broadcast?token={other['token']} HTTP/1.1\r\n"
                f"Host: 127.0.0.1:{port}\r\nUpgrade: websocket\r\nConnection: Upgrade\r\n"
                f"Sec-WebSocket-Version: 13\r\nSec-WebSocket-Key: {nonce}\r\n\r\n").encode())
            reply = b""
            while b'auth_success' not in reply:
                chunk = sock.recv(4096)
                assert chunk and len(reply) < 8192
                reply += chunk
            assert reply.startswith(b"HTTP/1.1 101")
            call("account/devices/" + other["session_id"], token=current["token"], method="DELETE")
            assert sock.recv(1) in (b"", b"\x88")
        revoked(other)
        call("account/info", token=current["token"])
        print("device removal and WebSocket close OK")
        second = binding()
        previous = current
        current = call("auth/recover", dict(second, recovery_key=key))
        assert current["user_id"] == uid
        revoked(previous)
        print("recovery and revocation OK")
        for path in ("account/deactivate", "auth/delete-account"):
            call(path, {"confirmation": "DEACTIVATE"}, current["token"])
            revoked(current)
            previous = current
            current = call("auth/anonymous", second)
            assert current["user_id"] == uid
            revoked(previous)
        refreshed = call("auth/refresh", {"refresh_token": current["refresh_token"]})
        call("account/info", token=refreshed["token"])
        print("deactivation, reactivation and refresh OK")
    finally:
        call("account/delete-permanent", {"confirmation": "DELETE"}, current["token"])
    revoked(current)
    print("permanent deletion OK")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--port", type=int, default=8080)
    parser.add_argument("--prefix", default="")
    args = parser.parse_args()
    check(args.port, args.prefix.rstrip("/"))
