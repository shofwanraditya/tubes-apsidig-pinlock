#!/usr/bin/env python3
"""
Golden model SHA-256 satu blok + pembangkit test vector untuk sha256_core_tb.

Referensi: hashlib (implementasi SHA-256 standar). Juga menyediakan fungsi
pin_hash() yang dipakai golden model kunci PIN, dan mencetak nilai parameter
DEFAULT_HASH untuk PIN/SALT tertentu.

Pemakaian:
    python3 sha256_vectors.py                       # tulis vektor uji
    python3 sha256_vectors.py --pin 1234 --salt APSISDIG   # cetak DEFAULT_HASH
"""
import argparse
import hashlib
import random
import struct


def pad_one_block(msg: bytes) -> bytes:
    """Padding SHA-256 untuk pesan <= 55 byte (hasil tepat 64 byte)."""
    assert len(msg) <= 55, "pesan harus muat dalam satu blok"
    return msg + b"\x80" + b"\x00" * (55 - len(msg)) + struct.pack(">Q", len(msg) * 8)


def pin_message(pin_digits, salt: bytes) -> bytes:
    """Pesan yang di-hash core: SALT (8 byte) diikuti digit PIN dalam ASCII."""
    return salt + bytes(ord("0") + d for d in pin_digits)


def pin_hash(pin_digits, salt: bytes) -> bytes:
    return hashlib.sha256(pin_message(pin_digits, salt)).digest()


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--pin")
    ap.add_argument("--salt", default="APSISDIG")
    ap.add_argument("--seed", type=int, default=256)
    ap.add_argument("--count", type=int, default=40)
    ap.add_argument("--out", default="../vectors/sha256_vectors.txt")
    a = ap.parse_args()

    if a.pin:
        salt = a.salt.encode()
        h = pin_hash([int(c) for c in a.pin], salt)
        print(f"SALT        = 64'h{salt.hex()}")
        print(f"DEFAULT_HASH = 256'h{h.hex()}")
        return

    rng = random.Random(a.seed)
    msgs = [b"", b"abc", b"APSISDIG1234", bytes(55)]
    msgs += [bytes(rng.randrange(256) for _ in range(rng.randrange(56)))
             for _ in range(a.count)]
    with open(a.out, "w") as f:
        f.write(f"{len(msgs)}\n")
        for m in msgs:
            f.write(f"{pad_one_block(m).hex()} {hashlib.sha256(m).hexdigest()}\n")
    print(f"{len(msgs)} vektor SHA-256 ditulis ke {a.out}")


if __name__ == "__main__":
    main()
