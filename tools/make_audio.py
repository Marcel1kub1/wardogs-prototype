#!/usr/bin/env python3
"""Make the small mono WAV sounds for the prototype. No downloads.

Every sound is built from noise and sine tones, with a 3 ms attack and a fade
out. Files are peak normalised to about -6 dBFS so nothing clips.

Run from the project folder:  python3 tools/make_audio.py
"""

import math
import os
import random
import struct
import wave

RATE = 22050
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "audio")
TAU = math.pi * 2.0


def _envelope(t, length, attack=0.003):
    if t < attack:
        return t / attack
    tail = length - t
    fade = min(1.0, tail / min(0.06, length * 0.4))
    return max(0.0, fade)


def _write(name, samples, peak=0.5):
    top = max(1e-9, max(abs(s) for s in samples))
    scale = min(peak / top, 1.0)
    path = os.path.join(OUT, name + ".wav")
    with wave.open(path, "wb") as handle:
        handle.setnchannels(1)
        handle.setsampwidth(2)
        handle.setframerate(RATE)
        frames = bytearray()
        for value in samples:
            clipped = max(-1.0, min(1.0, value * scale))
            frames += struct.pack("<h", int(clipped * 32767))
        handle.writeframes(bytes(frames))
    print("%-18s %6.1f KB" % (name + ".wav", os.path.getsize(path) / 1024.0))


def _noise_burst(length, decay, lowpass=0.0, seed=1):
    rng = random.Random(seed)
    out = []
    lp = 0.0
    for i in range(int(length * RATE)):
        t = i / RATE
        white = rng.uniform(-1.0, 1.0)
        lp += (white - lp) * lowpass if lowpass > 0.0 else white
        out.append(lp * math.exp(-t * decay) * _envelope(t, length))
    return out


def _tone(length, start_hz, end_hz, decay=6.0, wobble=0.0):
    out = []
    phase = 0.0
    for i in range(int(length * RATE)):
        t = i / RATE
        hz = start_hz + (end_hz - start_hz) * (t / length)
        if wobble > 0.0:
            hz *= 1.0 + wobble * math.sin(TAU * 7.0 * t)
        phase += TAU * hz / RATE
        out.append(math.sin(phase) * math.exp(-t * decay) * _envelope(t, length))
    return out


def _add(a, b, gain=1.0):
    size = max(len(a), len(b))
    out = [0.0] * size
    for i, value in enumerate(a):
        out[i] += value
    for i, value in enumerate(b):
        out[i] += value * gain
    return out


def rifle_shot():
    length = 0.24
    crack = _noise_burst(length, 45.0, seed=3)
    # Brighten the crack: subtract a soft low pass.
    rng = random.Random(3)
    lp = 0.0
    bright = []
    for i, value in enumerate(crack):
        t = i / RATE
        white = rng.uniform(-1.0, 1.0)
        lp += (white - lp) * 0.25
        bright.append((white - lp) * math.exp(-t * 40.0) * _envelope(t, length))
    thump = _tone(length, 95.0, 55.0, decay=22.0)
    return _add(bright, thump, 1.6)


def heavy_shot():
    length = 0.42
    body = _noise_burst(length, 18.0, lowpass=0.18, seed=7)
    thump = _tone(length, 70.0, 38.0, decay=10.0)
    tail = _noise_burst(length, 9.0, lowpass=0.05, seed=11)
    return _add(_add(body, thump, 2.2), tail, 0.6)


def hit_click():
    length = 0.05
    tick = _noise_burst(length, 180.0, seed=13)
    tone = _tone(length, 1800.0, 1400.0, decay=90.0)
    return _add(tick, tone, 1.2)


def kill_thud():
    length = 0.24
    thud = _tone(length, 110.0, 55.0, decay=18.0)
    noise = _noise_burst(length, 30.0, lowpass=0.1, seed=17)
    return _add(thud, noise, 0.5)


def reload_click():
    length = 0.42
    out = []
    for start in (0.0, 0.18):
        click = _noise_burst(0.05, 160.0, seed=19)
        ring = _tone(0.05, 900.0, 700.0, decay=80.0)
        part = _add(click, ring, 0.7)
        offset = int(start * RATE)
        while len(out) < offset + len(part):
            out.append(0.0)
        for i, value in enumerate(part):
            out[offset + i] += value
    for i in range(len(out)):
        out[i] *= _envelope(i / RATE, length)
    return out


def step(loud):
    length = 0.11 if loud else 0.09
    noise = _noise_burst(length, 70.0 if loud else 90.0,
                         lowpass=0.22 if loud else 0.16, seed=23 if loud else 29)
    tone = _tone(length, 120.0 if loud else 150.0, 60.0,
                 decay=45.0, wobble=0.0)
    return _add(noise, tone, 0.8 if loud else 0.4)


def engine_loop():
    length = 1.0
    out = []
    for i in range(int(length * RATE)):
        t = i / RATE
        hum = (0.55 * math.sin(TAU * 55.0 * t)
               + 0.28 * math.sin(TAU * 110.0 * t)
               + 0.14 * math.sin(TAU * 165.0 * t)
               + 0.06 * math.sin(TAU * 220.0 * t))
        pulse = 1.0 + 0.16 * math.sin(TAU * 27.0 * t)
        out.append(hum * pulse)
    return out


def jeep_break():
    length = 0.6
    rumble = _noise_burst(length, 8.0, lowpass=0.06, seed=31)
    crunch = _noise_burst(length, 25.0, seed=37)
    metal = _add(_tone(length, 420.0, 380.0, decay=12.0),
                 _tone(length, 730.0, 640.0, decay=15.0), 0.6)
    return _add(_add(rumble, crunch, 0.7), metal, 0.5)


def break_rumble():
    length = 0.5
    rumble = _noise_burst(length, 11.0, lowpass=0.07, seed=41)
    crunch = _noise_burst(length, 35.0, seed=43)
    return _add(rumble, crunch, 0.6)


def beep(hz, length):
    tone = _tone(length, hz, hz, decay=5.0)
    return tone


def round_end():
    return _tone(0.7, 220.0, 110.0, decay=4.0)


def main():
    os.makedirs(OUT, exist_ok=True)
    _write("rifle_shot", rifle_shot(), 0.52)
    _write("heavy_shot", heavy_shot(), 0.55)
    _write("hit_click", hit_click(), 0.42)
    _write("kill_thud", kill_thud(), 0.5)
    _write("reload_click", reload_click(), 0.4)
    _write("step_soft", step(False), 0.3)
    _write("step_loud", step(True), 0.45)
    _write("engine_loop", engine_loop(), 0.5)
    _write("jeep_break", jeep_break(), 0.55)
    _write("break_rumble", break_rumble(), 0.5)
    _write("beep_low", beep(660.0, 0.14), 0.35)
    _write("beep_fight", beep(990.0, 0.28), 0.4)
    _write("round_end", round_end(), 0.4)
    _write("test_beep", beep(880.0, 0.18), 0.35)


if __name__ == "__main__":
    main()
