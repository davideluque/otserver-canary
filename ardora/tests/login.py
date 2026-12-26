#!/usr/bin/env python3
"""Logs in like an 8.60 client: login.py <login port> <account> [<game port> <character>]; the password comes from the input.

Prints the characters, each with the port of the world as the server tells it to a client. With a game port and a character it also enters the world, stays a moment and logs out.
Needs nothing but Python, openssl and this repository. Exit 0: it worked. Exit 1: the server's refusal.
"""
import os
import re
import socket
import struct
import subprocess
import sys
import time
import zlib

KEY = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "key.pem")
MASK, DELTA = 0xFFFFFFFF, 0x9E3779B9
WINDOWS, VERSION = 2, 860


def modulus():
    shown = subprocess.run(["openssl", "rsa", "-in", KEY, "-noout", "-modulus"], capture_output=True, text=True, check=True).stdout
    return int(re.search(r"Modulus=([0-9A-F]+)", shown)[1], 16)


def text(value):
    return struct.pack("<H", len(value)) + value.encode("latin1")


def locked(key, content):
    block = (b"\0" + struct.pack("<4I", *key) + content).ljust(128, b"\0")
    return pow(int.from_bytes(block, "big"), 65537, modulus()).to_bytes(128, "big")


def encrypt(data, key):
    data = struct.pack("<H", len(data)) + data
    out = b""
    for a, b in struct.iter_unpack("<II", data.ljust(-(-len(data) // 8) * 8, b"\0")):
        total = 0
        for _ in range(32):
            a = a + (((b << 4 ^ b >> 5) + b) ^ (total + key[total & 3])) & MASK
            total = total + DELTA & MASK
            b = b + (((a << 4 ^ a >> 5) + a) ^ (total + key[total >> 11 & 3])) & MASK
        out += struct.pack("<II", a, b)
    return out


def decrypt(data, key):
    out = b""
    for a, b in struct.iter_unpack("<II", data):
        total = DELTA * 32 & MASK
        for _ in range(32):
            b = b - (((a << 4 ^ a >> 5) + a) ^ (total + key[total >> 11 & 3])) & MASK
            total = total - DELTA & MASK
            a = a - (((b << 4 ^ b >> 5) + b) ^ (total + key[total & 3])) & MASK
        out += struct.pack("<II", a, b)
    return out[2:2 + struct.unpack_from("<H", out)[0]]


def send(connection, body):
    packet = struct.pack("<I", zlib.adler32(body)) + body
    connection.sendall(struct.pack("<H", len(packet)) + packet)


def receive(connection):
    def exactly(size):
        data = b""
        while len(data) < size:
            part = connection.recv(size - len(data))
            if not part:
                sys.exit("closed without an answer")
            data += part
        return data
    return exactly(struct.unpack("<H", exactly(2))[0])[4:]


def string(data, at=0):
    size = struct.unpack_from("<H", data, at)[0]
    return data[at + 2:at + 2 + size].decode("latin1"), at + 2 + size


def characters(port, account, password):
    key = struct.unpack("<4I", os.urandom(16))
    with socket.create_connection(("127.0.0.1", port), 20) as connection:
        send(connection, struct.pack("<BHHIII", 1, WINDOWS, VERSION, 0x44363843, 0x53363843, 0x50363843) + locked(key, text(account) + text(password)))
        data = decrypt(receive(connection), key)
    at, names = 0, []
    while at < len(data):
        kind, at = data[at], at + 1
        if kind in (0x0A, 0x0B):
            sys.exit("refused: " + string(data, at)[0])
        elif kind == 0x14:  # the message of the day
            _, at = string(data, at)
        elif kind == 0x64:
            count, at = data[at], at + 1
            for _ in range(count):
                name, at = string(data, at)
                _, at = string(data, at)
                names.append((name, struct.unpack_from("<H", data, at + 4)[0]))  # after the address: the world's port
                at += 6
            return names
        else:
            sys.exit(f"unknown answer 0x{kind:02x}")
    return names


def visit(port, account, password, character):
    key = struct.unpack("<4I", os.urandom(16))
    with socket.create_connection(("127.0.0.1", port), 30) as connection:
        kind, stamp, chance = struct.unpack("<BIB", receive(connection)[2:8])
        if kind != 0x1F:
            sys.exit("no greeting from the world")
        send(connection, struct.pack("<BHH", 0x0A, WINDOWS, VERSION)
             + locked(key, b"\0" + text(account) + text(character) + text(password) + struct.pack("<IB", stamp, chance)))
        first = decrypt(receive(connection), key)
        if first[0] in (0x14, 0x16):
            sys.exit("refused: " + string(first, 1)[0])
        if first[0] != 0x0A:
            sys.exit(f"unknown answer from the world 0x{first[0]:02x}")
        time.sleep(2)
        send(connection, encrypt(b"\x14", key))
        time.sleep(1)


def main():
    account, password = sys.argv[2], sys.stdin.readline().rstrip("\n")
    listed = characters(int(sys.argv[1]), account, password)
    print("\n".join(f"{name} {port}" for name, port in listed))
    if len(sys.argv) > 4:
        if sys.argv[4] not in dict(listed):
            sys.exit(f"this account has no character {sys.argv[4]}")
        visit(int(sys.argv[3]), account, password, sys.argv[4])
        print(f"{sys.argv[4]} was in the world")


if __name__ == "__main__":
    main()
