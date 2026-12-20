#!/usr/bin/env python3
"""Generate every sound and music loop for BEEJU, procedurally.

Pure standard library (no numpy). All audio is original synthesis:
sine/FM tones, Karplus-Strong plucks, filtered noise and simple reverb.
Music layers share one tonal centre (D, Bhupali-like pentatonic D E F# A B)
and a drone, so layers stay consonant even if they start out of sync.

Usage: python3 scripts/gen_audio.py
Writes apps/beeju_game/assets/sounds/*.wav and assets/music/*.wav.
"""
import math
import os
import random
import struct
import wave

SR = 22050
ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'apps', 'beeju_game', 'assets')
SOUNDS = os.path.join(ROOT, 'sounds')
MUSIC = os.path.join(ROOT, 'music')
TAU = 2 * math.pi
rnd = random.Random(7)

D3 = 146.83
# Bhupali-like pentatonic on D: Sa Re Ga Pa Dha (semitones)
SCALE = [0, 2, 4, 7, 9]


def note(degree, octave=0, base=D3):
    o, d = divmod(degree, 5)
    return base * 2 ** ((SCALE[d] + 12 * (o + octave)) / 12)


def buf(seconds):
    return [0.0] * int(seconds * SR)


def write(path, b, peak=0.85):
    m = max(1e-9, max(abs(x) for x in b))
    g = peak / m
    with wave.open(path, 'wb') as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(b''.join(struct.pack('<h', int(max(-1, min(1, x * g)) * 32767)) for x in b))


def env_ad(i, n, a, total):
    t = i / SR
    if t < a:
        return t / a
    return math.exp(-(t - a) * total)


def tone(b, t0, dur, f, amp=0.5, a=0.005, decay=6.0, harm=((1, 1.0),), f_end=None, vib=0.0, wrap=False):
    n = int(dur * SR)
    s0 = int(t0 * SR)
    L = len(b)
    ph = 0.0
    for i in range(n):
        k = s0 + i
        if k >= L:
            if not wrap:
                break
            k %= L
        fr = f if f_end is None else f + (f_end - f) * (i / n)
        if vib:
            fr *= 1 + vib * math.sin(TAU * 5.2 * i / SR) * min(1, i / (0.25 * SR))
        ph += TAU * fr / SR
        e = env_ad(i, n, a, decay)
        if i > n - 200:
            e *= (n - i) / 200
        s = 0.0
        for h, ha in harm:
            s += ha * math.sin(ph * h)
        b[k] += amp * e * s


def noise(b, t0, dur, amp=0.3, a=0.002, decay=10.0, lp=0.3, hp=0.0, wrap=False):
    n = int(dur * SR)
    s0 = int(t0 * SR)
    L = len(b)
    y = 0.0
    yh = 0.0
    for i in range(n):
        k = s0 + i
        if k >= L:
            if not wrap:
                break
            k %= L
        x = rnd.uniform(-1, 1)
        y += lp * (x - y)
        out = y
        if hp:
            yh += hp * (y - yh)
            out = y - yh
        e = env_ad(i, n, a, decay)
        if i > n - 100:
            e *= (n - i) / 100
        b[k] += amp * e * out


def pluck(b, t0, f, amp=0.5, dur=1.6, damp=0.996, wrap=True):
    """Karplus-Strong plucked string (santoor-like)."""
    p = max(2, int(SR / f))
    line = [rnd.uniform(-1, 1) for _ in range(p)]
    n = int(dur * SR)
    s0 = int(t0 * SR)
    L = len(b)
    idx = 0
    for i in range(n):
        k = s0 + i
        if k >= L:
            if not wrap:
                break
            k %= L
        nxt = (idx + 1) % p
        v = line[idx]
        line[idx] = damp * 0.5 * (v + line[nxt])
        idx = nxt
        fade = 1.0 if i < n - 400 else (n - i) / 400
        b[k] += amp * v * fade


def flute(b, t0, dur, f, amp=0.3, wrap=True):
    tone(b, t0, dur, f, amp, a=0.07, decay=1.2 / max(dur, 0.3), harm=((1, 1), (2, 0.18), (3, 0.06)), vib=0.006, wrap=wrap)
    noise(b, t0, min(dur, 0.25), amp * 0.12, a=0.03, decay=8, lp=0.5, hp=0.2, wrap=wrap)


def dha(b, t0, amp=0.6, wrap=True):
    tone(b, t0, 0.45, 170, amp, a=0.002, decay=7, f_end=92, harm=((1, 1), (2, 0.2)), wrap=wrap)
    noise(b, t0, 0.04, amp * 0.4, decay=60, lp=0.6, wrap=wrap)


def na(b, t0, amp=0.35, f=720, wrap=True):
    tone(b, t0, 0.18, f, amp, a=0.001, decay=22, harm=((1, 1), (2.7, 0.3)), wrap=wrap)
    noise(b, t0, 0.03, amp * 0.3, decay=90, lp=0.9, hp=0.5, wrap=wrap)


def shaker(b, t0, amp=0.12, wrap=True):
    noise(b, t0, 0.07, amp, a=0.01, decay=45, lp=0.95, hp=0.6, wrap=wrap)


def drone(b, f=D3 / 2, amp=0.22):
    """Tanpura-like drone: Pa-Sa-Sa-Sa' plucks with rich buzzing harmonics."""
    beat = len(b) / SR / 16
    seq = [f * 1.5, f * 2, f * 2, f]
    for i in range(16):
        ff = seq[i % 4]
        tone(b, i * beat, beat * 3.2, ff, amp, a=0.02, decay=0.8,
             harm=((1, 1), (2, 0.55), (3, 0.4), (4, 0.25), (5, 0.18), (6, 0.12), (7, 0.08)), wrap=True)


def reverb(b, mix=0.25, wrap=True):
    L = len(b)
    out = list(b)
    for d, g in ((1557, 0.62), (1617, 0.6), (1491, 0.64), (1422, 0.66)):
        y = [0.0] * L
        for _ in range(2):  # two passes for wrap-around tails
            for i in range(L):
                y[i] = b[i] + g * y[i - d]
        for i in range(L):
            out[i] += mix * 0.25 * y[i]
    return out


def lowpass(b, a):
    y = 0.0
    out = [0.0] * len(b)
    for _ in range(2):
        for i, x in enumerate(b):
            y += a * (x - y)
            out[i] = y
    return out


# ---------------------------------------------------------------- music
BPM = 96
BEAT = 60 / BPM
BARS = 8
LOOP = BARS * 4 * BEAT  # 20 s


def music_title():
    b = buf(LOOP)
    drone(b, amp=0.25)
    phrase = [(0, 4, 2), (4, 3, 1), (6, 4, 1), (8, 5, 3), (12, 4, 1), (14, 2, 2),
              (16, 3, 2), (18, 2, 1), (20, 1, 2), (24, 0, 4), (28, 2, 2), (30, 1, 2)]
    for beat, deg, ln in phrase:
        flute(b, beat * BEAT, ln * BEAT * 1.1, note(deg, 1), 0.32)
    return reverb(b, 0.5)


def music_base():
    b = buf(LOOP)
    drone(b, amp=0.22)
    # gentle keherwa-like groove (8 beats): dha ge na ti na ka dhi na
    for bar in range(BARS * 4 // 4):
        t = bar * 4 * BEAT
        dha(b, t, 0.55)
        na(b, t + BEAT, 0.25, 820)
        na(b, t + 1.5 * BEAT, 0.18, 980)
        dha(b, t + 2 * BEAT, 0.35)
        na(b, t + 2.5 * BEAT, 0.2, 820)
        na(b, t + 3 * BEAT, 0.28, 720)
    return reverb(b, 0.18)


def music_mid():
    b = buf(LOOP)
    pattern = [0, 2, 4, 5, 4, 2, 3, 1]
    for i in range(BARS * 8):
        deg = pattern[i % 8] + (2 if (i // 16) % 2 else 0)
        pluck(b, i * BEAT / 2, note(deg, 1), 0.33 if i % 2 == 0 else 0.22)
    for i in range(BARS * 4 * 2):
        shaker(b, i * BEAT / 2 + BEAT / 4, 0.08)
    return reverb(b, 0.3)


def music_full():
    b = buf(LOOP)
    phrase = [(0, 7, 1), (1, 8, 1), (2, 9, 2), (4, 8, 1), (5, 7, 1), (6, 5, 2), (8, 7, 3), (11, 9, 1),
              (12, 10, 2), (14, 9, 2), (16, 8, 1), (17, 7, 1), (18, 6, 2), (20, 7, 4), (24, 5, 2),
              (26, 6, 1), (27, 7, 1), (28, 5, 4)]
    for beat, deg, ln in phrase:
        flute(b, beat * BEAT, ln * BEAT, note(deg, 0), 0.3)
    for bar in range(BARS):
        t = bar * 4 * BEAT
        for k in range(4):
            pluck(b, t + k * BEAT, note([0, 2, 3, 4][k], 0), 0.18, dur=1.0)
    for i in range(BARS * 16):
        shaker(b, i * BEAT / 4, 0.05 if i % 2 else 0.09)
    return reverb(b, 0.35)


def music_boss():
    b = buf(LOOP)
    # ominous low pulse on D with a flattened second (Komal Re) for tension
    for i in range(BARS * 8):
        t = i * BEAT / 2
        f = D3 / 2 if (i // 4) % 4 != 3 else D3 / 2 * 2 ** (1 / 12)
        tone(b, t, BEAT * 0.45, f, 0.45, a=0.004, decay=6, harm=((1, 1), (2, 0.6), (3, 0.35), (5, 0.15)), wrap=True)
    for bar in range(BARS):
        t = bar * 4 * BEAT
        dha(b, t, 0.8)
        dha(b, t + 1.5 * BEAT, 0.55)
        dha(b, t + 2 * BEAT, 0.7)
        na(b, t + 3 * BEAT, 0.3, 600)
        na(b, t + 3.5 * BEAT, 0.3, 640)
        for k in range(8):
            shaker(b, t + k * BEAT / 2, 0.07)
    for k, deg in enumerate([0, 1, 0, -1]):
        f = D3 * 2 ** ((deg if deg >= 0 else -2) / 12)
        tone(b, k * 8 * BEAT, 8 * BEAT, f, 0.12, a=1.5, decay=0.1, harm=((1, 1), (1.5, 0.5)), wrap=True)
    return reverb(b, 0.2)


def amb_city():
    b = buf(16)
    noise(b, 0, 16, 0.35, a=1, decay=0.0, lp=0.02, wrap=True)  # traffic rumble
    noise(b, 0, 16, 0.08, a=1, decay=0.0, lp=0.2, wrap=True)
    for t, f in ((2.1, 392), (6.8, 330), (11.4, 440), (13.2, 370)):  # distant two-tone horns
        tone(b, t, 0.35, f, 0.07, a=0.02, decay=1, harm=((1, 1), (2, 0.5), (3, 0.3)), wrap=True)
        tone(b, t + 0.4, 0.3, f * 1.12, 0.06, a=0.02, decay=1, harm=((1, 1), (2, 0.5), (3, 0.3)), wrap=True)
    return lowpass(b, 0.5)


def bird(b, t0, amp=0.18, f=2600, wrap=True):
    for k in range(rnd.randint(2, 4)):
        tone(b, t0 + k * 0.11, 0.08, f * rnd.uniform(0.9, 1.15), amp, a=0.005, decay=20,
             f_end=f * rnd.uniform(1.25, 1.5), wrap=wrap)


def amb_nature():
    b = buf(16)
    noise(b, 0, 16, 0.12, a=1, decay=0.0, lp=0.04, wrap=True)  # soft wind
    for t in (0.8, 3.3, 4.1, 7.0, 9.6, 12.2, 14.4):
        bird(b, t, 0.16, rnd.choice((2300, 2800, 3200)))
    for t in range(0, 16, 2):  # crickets
        for k in range(6):
            tone(b, t + 1 + k * 0.05, 0.03, 4400, 0.025, decay=40, wrap=True)
    return reverb(b, 0.3)


# ---------------------------------------------------------------- sfx
def sfx():
    out = {}

    b = buf(0.6)
    tone(b, 0.0, 0.2, 62, 0.9, a=0.004, decay=14, harm=((1, 1), (2, 0.3)))
    tone(b, 0.22, 0.25, 55, 0.7, a=0.004, decay=12, harm=((1, 1), (2, 0.3)))
    out['heartbeat'] = b

    b = buf(0.7)
    for k in range(5):
        noise(b, k * 0.045 + rnd.uniform(0, 0.02), 0.05, 0.5, decay=70, lp=0.8, hp=0.3)
    tone(b, 0.25, 0.4, 880, 0.3, a=0.01, decay=6, f_end=1320, harm=((1, 1), (2, 0.3)))
    out['seed_crack'] = b

    for i, f in ((1, 0.35), (2, 0.28)):
        b = buf(0.15)
        noise(b, 0, 0.12, 0.6, decay=40, lp=f)
        tone(b, 0, 0.08, 110 + 20 * i, 0.3, decay=40)
        out[f'footstep_{i}'] = b

    b = buf(0.25)
    tone(b, 0, 0.2, 520, 0.5, a=0.003, decay=14, f_end=900, harm=((1, 1), (2, 0.25)))
    out['pickup'] = b

    b = buf(0.6)
    for k, deg in enumerate((5, 7, 9)):
        tone(b, k * 0.07, 0.4, note(deg, 1), 0.4, a=0.003, decay=9, harm=((1, 1), (2, 0.3), (4, 0.1)))
    out['sort_correct'] = b

    b = buf(0.45)
    tone(b, 0, 0.18, 220, 0.4, a=0.004, decay=8, f_end=185, harm=((1, 1), (1.5, 0.4)))
    tone(b, 0.17, 0.25, 175, 0.4, a=0.004, decay=8, f_end=150, harm=((1, 1), (1.5, 0.4)))
    out['sort_wrong'] = b

    b = buf(1.0)
    for k, deg in enumerate((5, 6, 7, 8, 10)):
        tone(b, k * 0.06, 0.6, note(deg, 1), 0.33, a=0.003, decay=6, harm=((1, 1), (2, 0.3), (3, 0.1)))
    noise(b, 0.3, 0.5, 0.08, a=0.05, decay=5, lp=0.95, hp=0.7)
    out['combo'] = b

    b = buf(0.6)
    noise(b, 0, 0.25, 0.5, decay=14, lp=0.15)
    tone(b, 0.15, 0.4, 330, 0.35, a=0.01, decay=8, f_end=660)
    out['plant'] = b

    b = buf(1.0)
    for k in range(10):
        tone(b, k * 0.08 + rnd.uniform(0, 0.03), 0.12, rnd.uniform(500, 900), 0.2, decay=25, f_end=rnd.uniform(900, 1400))
    noise(b, 0, 1.0, 0.12, a=0.05, decay=1, lp=0.3)
    out['water_fill'] = b

    b = buf(0.5)
    noise(b, 0, 0.45, 0.6, a=0.003, decay=9, lp=0.55, hp=0.1)
    for k in range(4):
        tone(b, 0.05 + k * 0.05, 0.08, rnd.uniform(700, 1200), 0.15, decay=30, f_end=1600)
    out['splash'] = b

    b = buf(1.2)
    for k, deg in enumerate((0, 2, 4, 5, 7, 9)):
        pluck(b, k * 0.09, note(deg, 1), 0.4, dur=1.1 - k * 0.09, wrap=False)
    tone(b, 0, 1.0, 196, 0.12, a=0.3, decay=2, f_end=392)
    out['tree_grow'] = b

    b = buf(0.35)
    tone(b, 0, 0.12, 900, 0.5, a=0.004, decay=12, f_end=1500, harm=((1, 1), (2, 0.2)))
    tone(b, 0.13, 0.15, 1300, 0.45, a=0.004, decay=12, f_end=1100, harm=((1, 1), (2, 0.2)))
    out['beeju_chirp'] = b

    b = buf(0.7)
    for k, (f1, f2) in enumerate(((800, 1200), (1000, 1500), (1200, 1900))):
        tone(b, k * 0.14, 0.16, f1, 0.45, a=0.004, decay=10, f_end=f2, harm=((1, 1), (2, 0.2)), vib=0.02)
    out['beeju_happy'] = b

    b = buf(0.5)
    tone(b, 0, 0.4, 900, 0.5, a=0.003, decay=6, f_end=420, harm=((1, 1), (2, 0.3)), vib=0.04)
    out['beeju_hurt'] = b

    b = buf(0.8)
    tone(b, 0, 0.35, 600, 0.3, a=0.15, decay=1, f_end=900)
    noise(b, 0.38, 0.3, 0.7, a=0.002, decay=14, lp=0.7, hp=0.2)
    tone(b, 0.38, 0.12, 700, 0.3, decay=20, f_end=400)
    out['beeju_sneeze'] = b

    b = buf(2.5)
    noise(b, 0, 2.5, 0.6, a=0.6, decay=1.2, lp=0.03)
    tone(b, 0, 2.4, 55, 0.6, a=0.4, decay=1.0, f_end=41, harm=((1, 1), (2, 0.5), (3, 0.3)))
    tone(b, 0.2, 2.0, 110 * 2 ** (1 / 12), 0.2, a=0.5, decay=1.2, harm=((1, 1), (2, 0.4)))
    out['boss_arrival'] = b

    b = buf(0.8)
    noise(b, 0, 0.7, 0.6, a=0.08, decay=5, lp=0.08)
    tone(b, 0, 0.6, 140, 0.4, a=0.05, decay=5, f_end=70, harm=((1, 1), (2, 0.5)))
    out['boss_attack'] = b

    b = buf(0.5)
    noise(b, 0, 0.3, 0.5, decay=16, lp=0.5)
    tone(b, 0, 0.4, 260, 0.5, a=0.002, decay=10, f_end=130, harm=((1, 1), (1.5, 0.5)))
    out['boss_hit'] = b

    b = buf(2.6)
    noise(b, 0, 1.5, 0.5, a=0.01, decay=2.5, lp=0.1)
    tone(b, 0, 1.2, 180, 0.4, a=0.01, decay=2, f_end=50, harm=((1, 1), (2, 0.4)))
    for k, deg in enumerate((0, 2, 4, 7, 9, 10)):
        tone(b, 0.9 + k * 0.1, 1.4, note(deg, 1), 0.25, a=0.01, decay=2.5, harm=((1, 1), (2, 0.3)))
    out['boss_defeat'] = b

    b = buf(0.9)
    for h in (1, 1.5, 2):
        tone(b, 0, 0.85, 330 * h, 0.22, a=0.03, decay=3, f_end=330 * h * 1.06, vib=0.01)
    noise(b, 0, 0.3, 0.15, a=0.01, decay=10, lp=0.9, hp=0.5)
    out['shield'] = b

    b = buf(2.0)
    noise(b, 0, 1.2, 0.6, a=0.005, decay=3, lp=0.4)
    tone(b, 0, 1.6, 110, 0.5, a=0.005, decay=2.5, f_end=440, harm=((1, 1), (2, 0.5), (3, 0.3)))
    for k, deg in enumerate((0, 4, 7, 10, 12)):
        tone(b, 0.2 + k * 0.08, 1.5, note(deg, 1), 0.2, a=0.01, decay=2.2)
    out['energy_release'] = b

    b = buf(0.5)
    noise(b, 0, 0.45, 0.6, a=0.15, decay=6, lp=0.25, hp=0.05)
    out['whoosh'] = b

    b = buf(0.15)
    tone(b, 0, 0.12, 1320, 0.4, a=0.002, decay=30, harm=((1, 1), (2, 0.2)))
    out['ui_select'] = b

    b = buf(0.2)
    tone(b, 0, 0.12, 1760, 0.4, a=0.001, decay=40)
    noise(b, 0, 0.02, 0.2, decay=120, lp=0.9)
    out['countdown_tick'] = b

    b = buf(1.4)
    dha(b, 0, 0.7, wrap=False)
    for k, deg in enumerate((0, 4, 7)):
        tone(b, 0.1 + k * 0.12, 1.1, note(deg, 1), 0.3, a=0.01, decay=3, harm=((1, 1), (2, 0.3), (3, 0.1)))
    out['phase_start'] = b

    b = buf(0.6)
    bird(b, 0.02, 0.5, 2800, wrap=False)
    out['bird_chirp'] = b

    b = buf(3.0)
    seq = (0, 2, 4, 7, 9, 10, 12)
    for k, deg in enumerate(seq):
        flute(b, k * 0.13, 0.5 if k < len(seq) - 1 else 2.0, note(deg, 1), 0.3, wrap=False)
        pluck(b, k * 0.13, note(deg, 0), 0.25, dur=1.5, wrap=False)
    dha(b, 0, 0.6, wrap=False)
    dha(b, 0.91, 0.7, wrap=False)
    out['victory'] = reverb(b, 0.3, wrap=False)

    b = buf(0.6)
    for k in range(3):
        tone(b, k * 0.12, 0.1, 1800, 0.3, a=0.001, decay=40, harm=((1, 1), (2.4, 0.4)))
        noise(b, k * 0.12, 0.05, 0.3, decay=60, lp=0.6)
    tone(b, 0.38, 0.2, 660, 0.3, decay=10, f_end=880)
    out['repair'] = b

    b = buf(1.2)
    for k, deg in enumerate((4, 5, 7, 9)):
        pluck(b, k * 0.1, note(deg, 1), 0.4, dur=1.0, wrap=False)
    tone(b, 0.0, 1.0, 523, 0.12, a=0.2, decay=2, vib=0.01)
    out['rescue'] = b

    # loops (kept in sounds/)
    b = buf(3.0)
    noise(b, 0, 3.0, 0.4, a=0.01, decay=0, lp=0.35, hp=0.05, wrap=True)
    for k in range(24):
        t = rnd.uniform(0, 3)
        tone(b, t, 0.06, rnd.uniform(500, 1100), 0.12, decay=35, f_end=rnd.uniform(1100, 1700), wrap=True)
    out['water_pour'] = b

    b = buf(2.0)
    n = len(b)
    ph = 0.0
    for i in range(n):
        f = 220 + 25 * math.sin(TAU * 2 * i / n)
        ph += TAU * f / SR
        b[i] += 0.35 * (math.sin(ph) + 0.5 * math.sin(2 * ph) + 0.25 * math.sin(3 * ph + math.sin(TAU * 6 * i / n)))
        b[i] += 0.08 * math.sin(TAU * 1320 * i / SR) * (0.5 + 0.5 * math.sin(TAU * 8 * i / n))
    out['energy_charge'] = b
    return out


def main():
    os.makedirs(SOUNDS, exist_ok=True)
    os.makedirs(MUSIC, exist_ok=True)
    for name, b in sfx().items():
        write(os.path.join(SOUNDS, name + '.wav'), b, 0.8)
    for name, fn, pk in (('music_title', music_title, 0.6), ('music_base', music_base, 0.6),
                         ('music_mid', music_mid, 0.55), ('music_full', music_full, 0.55),
                         ('music_boss', music_boss, 0.7), ('amb_city', amb_city, 0.5),
                         ('amb_nature', amb_nature, 0.5)):
        write(os.path.join(MUSIC, name + '.wav'), fn(), pk)
        print('wrote', name)
    print('done')


if __name__ == '__main__':
    main()
