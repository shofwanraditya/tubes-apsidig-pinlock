#!/usr/bin/env python3
"""
Golden model sistem kunci PIN (pin_lock_core) dan pembangkit test vector.

Model bekerja pada level kejadian (event-level): sebuah tombol ditekan pada
waktu t (ms), atau waktu berjalan sampai t. Model menghasilkan state, jumlah
digit di buffer, dan jumlah percobaan salah yang diharapkan setelah setiap
operasi. Testbench membaca berkas vektor ini dan membandingkannya dengan DUT.

Pemakaian:
    python3 pin_lock_model.py [--seed N] [--random N] [--out FILE]
"""
import argparse
import random

from sha256_vectors import pin_hash

# Kode state (harus sama dengan enum state_t di pin_lock_ctrl.sv)
S_IDLE, S_ENTRY, S_CHECK, S_UNLOCKED, S_WRONG, S_LOCKOUT, S_SET_PIN, S_HASH = range(8)
STATE_NAMES = ["IDLE", "ENTRY", "CHECK", "UNLOCKED", "WRONG", "LOCKOUT", "SET_PIN", "HASH"]

# Kode tombol (sama dengan keypad_scanner.sv)
KEY_A, KEY_B, KEY_C, KEY_D, KEY_STAR, KEY_HASH = 10, 11, 12, 13, 14, 15
KEY_CHARS = "0123456789ABCD*#"

# Parameter simulasi (harus sama dengan parameter DUT di testbench)
SIM_PARAMS = dict(PIN_LEN=4, DEFAULT_PIN=[1, 2, 3, 4], MAX_TRIES=3,
                  ENTRY_TO_MS=400, UNLOCK_MS=300, ERR_MS=150, LOCK_MS=600,
                  SALT=b"APSISDIG")

# Waktu satu operasi tekan tombol di testbench
HOLD_MS = 25          # lama tombol ditahan
GAP_MS = 25           # jeda setelah dilepas
PRESS_MS = HOLD_MS + GAP_MS
KEY_LATENCY_MS = 8    # perkiraan jeda scan + debounce sampai key_valid
GUARD_MS = 20         # margin agar tidak ada batas waktu yang ambigu


class PinLockModel:
    """Model referensi perilaku FSM pin_lock_ctrl + pin_lock_datapath."""

    def __init__(self, p):
        self.p = p
        self.state = S_IDLE
        self.entry = []
        # Yang disimpan core hanyalah hash SHA-256(SALT || PIN ASCII).
        # self.pin (teks asli) hanya diketahui penguji untuk menyusun vektor.
        self.pin = list(p["DEFAULT_PIN"])
        self.pin_hash = pin_hash(self.pin, p["SALT"])
        self.tries = 0
        self.t_ref = 0          # waktu timer terakhir dinolkan (ms)

    # Batas waktu state saat ini (None = tidak ada timeout yang berpengaruh)
    def limit(self):
        return {S_ENTRY: self.p["ENTRY_TO_MS"], S_SET_PIN: self.p["ENTRY_TO_MS"],
                S_UNLOCKED: self.p["UNLOCK_MS"], S_WRONG: self.p["ERR_MS"],
                S_LOCKOUT: self.p["LOCK_MS"]}.get(self.state)

    def expiry(self):
        lim = self.limit()
        return None if lim is None else self.t_ref + lim

    def _goto(self, st, t):
        if st != self.state:
            self.t_ref = t
        self.state = st

    def advance(self, t):
        """Jalankan semua timeout yang jatuh tempo sampai waktu t."""
        while True:
            e = self.expiry()
            if e is None or e > t:
                return
            if self.state in (S_ENTRY, S_SET_PIN):
                self.entry = []
            if self.state == S_LOCKOUT:
                self.tries = 0
            self._goto(S_IDLE, e)

    def _push(self, k, t):
        if len(self.entry) < self.p["PIN_LEN"]:
            self.entry.append(k)
        self.t_ref = t          # setiap digit menolkan timer

    def key(self, k, t):
        """Terapkan satu tombol pada waktu t."""
        self.advance(t)
        st, digit = self.state, k <= 9
        if st == S_IDLE:
            if digit:
                self.entry = []
                self._goto(S_ENTRY, t)
                self._push(k, t)
        elif st == S_ENTRY:
            if digit:
                self._push(k, t)
            elif k == KEY_STAR:
                self.entry = []
                self._goto(S_IDLE, t)
            elif k == KEY_HASH:
                self._check(t)
        elif st == S_UNLOCKED:
            if k in (KEY_D, KEY_STAR):
                self._goto(S_IDLE, t)
            elif k == KEY_A:
                self.entry = []
                self._goto(S_SET_PIN, t)
        elif st == S_SET_PIN:
            if digit:
                self._push(k, t)
            elif k == KEY_HASH and len(self.entry) == self.p["PIN_LEN"]:
                self.pin = list(self.entry)
                self.pin_hash = pin_hash(self.entry, self.p["SALT"])
                self.entry = []
                self._goto(S_IDLE, t)
            elif k == KEY_STAR:
                self.entry = []
                self._goto(S_UNLOCKED, t)
        # S_WRONG dan S_LOCKOUT mengabaikan semua tombol

    def _check(self, t):
        # S_HASH dan S_CHECK hanya berlangsung beberapa puluh siklus clock,
        # jadi pada level kejadian keduanya selesai seketika.
        ok = (len(self.entry) == self.p["PIN_LEN"] and
              pin_hash(self.entry, self.p["SALT"]) == self.pin_hash)
        self.entry = []
        if ok:
            self.tries = 0
            self._goto(S_UNLOCKED, t)
        elif self.tries == self.p["MAX_TRIES"] - 1:
            self.tries += 1
            self._goto(S_LOCKOUT, t)
        else:
            self.tries += 1
            self._goto(S_WRONG, t)


class VectorGen:
    """Menyusun operasi (tekan/tunggu) dan hasil yang diharapkan."""

    def __init__(self, p):
        self.m = PinLockModel(p)
        self.t = 0
        self.ops = []

    def _record(self, op, arg, note):
        m = self.m
        self.ops.append((op, arg, m.state, len(m.entry), m.tries, note))

    def wait(self, ms, note=""):
        end = self.t + ms
        # Geser akhir tunggu agar tidak berada dekat batas timeout
        while True:
            probe = PinLockModel(self.m.p)
            probe.__dict__.update({k: (list(v) if isinstance(v, list) else v)
                                   for k, v in self.m.__dict__.items()})
            hit = False
            while True:
                e = probe.expiry()
                if e is None or e > end + GUARD_MS:
                    break
                if abs(e - end) < GUARD_MS:
                    hit = True
                    break
                probe.advance(e)
            if not hit:
                break
            end += GUARD_MS * 2
        self.m.advance(end)
        self._record(1, end - self.t, note)
        self.t = end

    def press(self, k, note=""):
        e = self.m.expiry()
        if e is not None and self.t - GUARD_MS <= e <= self.t + PRESS_MS + GUARD_MS:
            self.wait(e - self.t + GUARD_MS * 2, "geser agar jauh dari timeout")
        self.m.key(k, self.t + KEY_LATENCY_MS)
        self.t += PRESS_MS
        self.m.advance(self.t)
        self._record(0, k, note)

    def keys(self, s, note=""):
        for ch in s:
            self.press(KEY_CHARS.index(ch), note)


def directed(g, p):
    """Skenario terarah: setiap state dan transisi FSM dilewati."""
    g.keys("A#B", "tombol non-digit di IDLE diabaikan")
    g.keys("1234#", "PIN benar -> UNLOCKED")
    g.wait(p["UNLOCK_MS"] + 60, "relock otomatis")
    g.keys("1111#", "PIN salah -> WRONG")
    g.wait(p["ERR_MS"] + 60, "WRONG -> IDLE")
    g.keys("12*", "batal dengan *")
    g.keys("98", "isi sebagian")
    g.wait(p["ENTRY_TO_MS"] + 60, "timeout input -> IDLE")
    g.keys("12#", "PIN pendek -> WRONG (salah ke-2)")
    g.wait(p["ERR_MS"] + 60)
    g.keys("0000#", "salah ke-3 -> LOCKOUT")
    g.keys("1234#", "tombol diabaikan selama LOCKOUT")
    g.wait(p["LOCK_MS"] + 60, "LOCKOUT selesai, tries = 0")
    g.keys("1234#", "PIN benar")
    g.keys("B", "tombol B diabaikan saat UNLOCKED")
    g.keys("D", "kunci manual dengan D")
    g.keys("1234#*", "buka lalu kunci dengan *")
    g.keys("1234#A", "masuk SET_PIN")
    g.keys("56#", "# dengan PIN belum lengkap diabaikan")
    g.keys("78#", "PIN baru 5678 disimpan")
    g.keys("1234#", "PIN lama ditolak")
    g.wait(p["ERR_MS"] + 60)
    g.keys("567890#", "digit lebih dari PIN_LEN diabaikan, PIN 5678 benar")
    g.keys("A12*", "batal SET_PIN -> UNLOCKED")
    g.keys("A9", "SET_PIN lalu diam")
    g.wait(p["ENTRY_TO_MS"] + 60, "timeout SET_PIN -> IDLE, PIN tetap")
    g.keys("5678#", "PIN 5678 masih berlaku")
    g.keys("A1234#", "kembalikan PIN ke 1234")


def random_ops(g, p, n, rng):
    """Urutan acak dengan bobot ke arah PIN yang benar."""
    for _ in range(n):
        r = rng.random()
        if r < 0.25:
            g.keys("".join(str(d) for d in g.m.pin) + "#", "acak: PIN benar")
        elif r < 0.75:
            g.press(rng.randrange(16), "acak: tombol")
        else:
            g.wait(rng.choice([30, 100, 200, 350, 500, 700]), "acak: tunggu")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--seed", type=int, default=2026)
    ap.add_argument("--random", type=int, default=250)
    ap.add_argument("--out", default="../vectors/pin_lock_vectors.txt")
    a = ap.parse_args()

    p = SIM_PARAMS
    g = VectorGen(p)
    directed(g, p)
    random_ops(g, p, a.random, random.Random(a.seed))

    with open(a.out, "w") as f:
        f.write(f"{len(g.ops)}\n")
        for op, arg, st, cnt, tries, _ in g.ops:
            f.write(f"{op} {arg} {st} {cnt} {tries}\n")
    with open(a.out.replace(".txt", "_readable.txt"), "w") as f:
        f.write("# no  op     arg   exp_state  cnt tries  catatan\n")
        for i, (op, arg, st, cnt, tries, note) in enumerate(g.ops):
            opn = "PRESS" if op == 0 else "WAIT"
            argn = KEY_CHARS[arg] if op == 0 else f"{arg}ms"
            f.write(f"{i:4d}  {opn:5s}  {argn:>5s}  {STATE_NAMES[st]:9s}  {cnt:3d} {tries:5d}  {note}\n")
    print(f"{len(g.ops)} vektor ditulis ke {a.out} (total waktu {g.t} ms)")


if __name__ == "__main__":
    main()
