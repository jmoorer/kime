#!/usr/bin/env python3
"""Synthesizes every sound effect and the music loop into assets/sfx/. Stdlib only."""
import math, os, random, struct, wave

RATE = 32000
OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "sfx")
random.seed(7)


def save(name, data, gain=0.9):
    peak = max(1e-6, max(abs(x) for x in data))
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(b"".join(struct.pack("<h", int(x / peak * gain * 32767)) for x in data))


def noise(dur, lp_from, lp_to, env):
    out, y = [], 0.0
    n = int(dur * RATE)
    for i in range(n):
        u = i / n
        a = 1 - math.exp(-2 * math.pi * (lp_from + (lp_to - lp_from) * u) / RATE)
        y += a * (random.uniform(-1, 1) - y)
        out.append(y * env(u))
    return out


def tone(dur, f_from, f_to, env, shape=math.sin):
    out, phase = [], 0.0
    n = int(dur * RATE)
    for i in range(n):
        u = i / n
        phase += 2 * math.pi * (f_from * (f_to / f_from) ** u) / RATE
        out.append(shape(phase) * env(u))
    return out


def mix(*parts):
    out = [0.0] * max(len(p) for _, p in parts)
    for g, p in parts:
        peak = max(1e-6, max(abs(x) for x in p))
        for i, x in enumerate(p):
            out[i] += g * x / peak
    return [math.tanh(x * 1.3) for x in out]


decay = lambda k: (lambda u: math.exp(-k * u) * min(1, u * 200))
swell = lambda u: math.sin(math.pi * u) ** 2
square = lambda p: 1.0 if math.sin(p) > 0 else -1.0

os.makedirs(OUT, exist_ok=True)
save("whoosh", noise(0.16, 900, 3500, swell), 0.4)
save("whoosh_heavy", noise(0.28, 300, 2200, swell), 0.6)
save("hit_light", mix((1, noise(0.12, 6000, 700, decay(9))), (0.8, tone(0.12, 260, 90, decay(7)))), 0.75)
save("hit_mid", mix((1, noise(0.22, 5000, 400, decay(8))), (1.2, tone(0.22, 170, 48, decay(5)))), 0.9)
save("hit_heavy", mix((1, noise(0.5, 7000, 150, decay(7))), (1.4, tone(0.5, 120, 32, decay(4))),
                      (0.5, noise(0.06, 12000, 8000, decay(5)))), 1.0)
save("block", mix((1, noise(0.1, 2500, 600, decay(10))), (0.6, tone(0.1, 520, 380, decay(8), square))), 0.55)
save("perfect", mix((1, tone(0.5, 880, 1760, decay(5))), (0.6, tone(0.5, 1320, 2640, decay(6))),
                    (0.3, noise(0.3, 9000, 3000, swell))), 0.6)
save("dash", noise(0.2, 2500, 400, swell), 0.45)
save("jump", mix((1, noise(0.15, 700, 2400, swell)), (0.3, tone(0.12, 180, 360, decay(6)))), 0.35)
save("land", mix((1, noise(0.14, 900, 200, decay(8))), (0.7, tone(0.14, 110, 55, decay(7)))), 0.45)
save("thud", mix((1, noise(0.35, 1500, 100, decay(7))), (1.3, tone(0.35, 90, 34, decay(5)))), 0.8)
save("teleport", mix((1, tone(0.25, 1600, 200, decay(5))), (0.6, noise(0.25, 500, 7000, swell))), 0.5)
save("charge", mix((1, tone(0.6, 70, 140, swell, square)), (1, noise(0.6, 400, 1800, swell))), 0.3)
save("burst", mix((1, tone(0.6, 900, 110, decay(3))), (1, noise(0.6, 4000, 500, decay(3)))), 0.75)
save("super", mix((1, tone(0.9, 110, 880, lambda u: u ** 0.5 * (1 - u ** 8))),
                  (0.7, tone(0.9, 165, 1320, swell, square)), (1, noise(0.9, 200, 8000, lambda u: u * (1 - u ** 8)))), 0.8)
save("ko", mix((1.3, tone(1.4, 90, 24, decay(3))), (1, noise(1.4, 5000, 60, decay(4)))), 1.0)
save("ui", tone(0.09, 660, 990, decay(5)), 0.35)
save("no_ki", tone(0.14, 180, 140, decay(4), square), 0.2)
save("gong", mix(*[(g, tone(2.2, f, f * 0.995, decay(k))) for g, f, k in
                   [(1, 98, 3), (0.7, 147, 4), (0.5, 233, 5), (0.35, 311, 6), (0.2, 466, 8)]],
                 (0.4, noise(0.3, 3000, 200, decay(6)))), 0.8)

# Music: an upbeat taiko and plucked pentatonic loop, 8 bars at 132 bpm.
bpm = 132
beat = 60 / bpm
song = [0.0] * int(RATE * beat * 32)


def place(sample, at, gain):
    start = int(at * beat * RATE)
    for i, x in enumerate(sample):
        song[(start + i) % len(song)] += x * gain


def pluck(freq, dur):
    period = int(RATE / freq)
    buf = [random.uniform(-1, 1) for _ in range(period)]
    out = []
    for i in range(int(dur * RATE)):
        v = buf[i % period]
        buf[i % period] = (v + buf[(i + 1) % period]) * 0.497
        out.append(v)
    return out


kick = mix((1.2, tone(0.28, 130, 45, decay(6))), (0.3, noise(0.05, 3000, 500, decay(6))))
tom = mix((1, tone(0.2, 210, 95, decay(6))), (0.4, noise(0.1, 2000, 300, decay(8))))
hat = noise(0.05, 11000, 9000, decay(7))
scale = [220.0, 261.63, 293.66, 329.63, 392.0, 440.0, 523.25, 587.33]
melody = [[0, 2, 3, 5, 4, 3, 2, 3], [5, 5, 6, 7, 5, 4, 3, 2], [0, 2, 3, 5, 6, 5, 4, 5], [7, 6, 5, 4, 3, 2, 3, 0]]
for bar in range(8):
    b = bar * 4
    for hit in (0, 1.5, 2, 3):
        place(kick, b + hit, 0.55)
    for hit in (1, 3.5, 3.75) if bar % 2 else (1, 3):
        place(tom, b + hit, 0.35)
    for k in range(8):
        place(hat, b + k * 0.5, 0.07)
    root = [110.0, 110.0, 87.31, 98.0][bar % 4]
    for k in range(8):
        place(pluck(root, beat * 0.6), b + k * 0.5, 0.22 if k % 2 == 0 else 0.13)
    line = melody[(bar // 2) % 4]
    for k in range(4):
        place(pluck(scale[line[k + 4 * (bar % 2)]] * 2, beat * 1.4), b + k + (0.5 if k == 2 else 0), 0.2)
save("music", [math.tanh(x) for x in song], 0.7)
print("ok")
