#!/usr/bin/env python3
"""Logs in like an 8.60 client and prints the characters: login.py <port> <account>; the password comes from the input.

Needs nothing but Python and this repository. Exit 0: the characters. Exit 1: the server's refusal.
"""
import os
import re
import socket
import struct
import subprocess
import sys
import zlib

KEY = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "key.pem")
MASK, DELTA = 0xFFFFFFFF, 0x9E3779B9


def modulus():
    shown = subprocess.run(["openssl", "rsa", "-in", KEY, "-noout", "-modulus"], capture_output=True, text=True, check=True).stdout
    return int(re.search(r"Modulus=([0-9A-F]+)", shown)[1], 16)


def text(value):
    return struct.pack("<H", len(value)) + value.encode("latin1")


def decrypt(data, key):
    out = b""
    for at in range(0, len(data) - 7, 8):
        a, b = struct.unpack_from("<II", data, at)
        total = DELTA * 32 & MASK
        for _ in range(32):
            b = b - (((a << 4 ^ a >> 5) + a) ^ (total + key[total >> 11 & 3])) & MASK
            total = total - DELTA & MASK
            a = a - (((b << 4 ^ b >> 5) + b) ^ (total + key[total & 3])) & MASK
        out += struct.pack("<II", a, b)
    return out[2:2 + struct.unpack_from("<H", out)[0]]


def receive(connection, size):
    data = b""
    while len(data) < size:
        part = connection.recv(size - len(data))
        if not part:
            sys.exit("closed without an answer")
        data += part
    return data


def main():
    port, account, password = int(sys.argv[1]), sys.argv[2], sys.stdin.readline().rstrip("\n")
    key = struct.unpack("<4I", os.urandom(16))
    secret = (b"\0" + struct.pack("<4I", *key) + text(account) + text(password)).ljust(128, b"\0")
    locked = pow(int.from_bytes(secret, "big"), 65537, modulus()).to_bytes(128, "big")
    body = struct.pack("<BHHIII", 1, 2, 860, 0x44363843, 0x53363843, 0x50363843) + locked
    packet = struct.pack("<I", zlib.adler32(body)) + body
    with socket.create_connection(("127.0.0.1", port), 10) as connection:
        connection.sendall(struct.pack("<H", len(packet)) + packet)
        answer = receive(connection, struct.unpack("<H", receive(connection, 2))[0])
    data = decrypt(answer[4:], key)
    at = 0

    def string():
        nonlocal at
        size = struct.unpack_from("<H", data, at)[0]
        at += 2 + size
        return data[at - size:at].decode("latin1")

    while at < len(data):
        kind = data[at]
        at += 1
        if kind in (0x0A, 0x0B):
            sys.exit("refused: " + string())
        elif kind == 0x14:
            string()
        elif kind == 0x64:
            count = data[at]
            at += 1
            for _ in range(count):
                print(string())
                string()
                at += 6
            return
        else:
            sys.exit(f"unknown answer 0x{kind:02x}")


if __name__ == "__main__":
    main()
