#!/usr/bin/env python3
"""RIMEVIGIL (order 14978) - original procedural audio generator.

Pure Python standard library (wave/math/random/struct). No samples, no
third-party material: every sound is synthesised from sine/saw/noise here.
Usage:  python3 tools/gen_audio.py <out_dir>
The canonical generated files live in reference/audio (and starter/audio).
"""
import math
import os
import random
import struct
import sys
import wave

SR = 22050


def clamp(v, lo=-1.0, hi=1.0):
    return lo if v < lo else (hi if v > hi else v)


class Buf:
    def __init__(self, dur):
        self.n = max(1, int(round(dur * SR)))
        self.d = [0.0] * self.n

    def add(self, start, seq, gain=1.0):
        s = int(round(start * SR))
        for i, v in enumerate(seq):
            j = s + i
            if 0 <= j < self.n:
                self.d[j] += v * gain

    def write(self, path, peak=0.9):
        mx = max(1e-9, max(abs(x) for x in self.d))
        scale = min(peak / mx, 1.0) if mx > peak else 1.0
        frames = bytearray()
        for x in self.d:
            v = int(clamp(x * scale) * 32767.0)
            frames += struct.pack("<h", v)
        with wave.open(path, "wb") as w:
            w.setnchannels(1)
            w.setsampwidth(2)
            w.setframerate(SR)
            w.writeframes(bytes(frames))


def sine(freq, dur, amp=0.5, attack=0.004, decay=8.0, phase=0.0, vib=0.0, vib_hz=5.0):
    n = int(dur * SR)
    out = []
    for i in range(n):
        t = i / SR
        env = min(1.0, t / attack if attack > 0 else 1.0) * math.exp(-decay * t)
        f = freq * (1.0 + vib * math.sin(2 * math.pi * vib_hz * t))
        ph = 2 * math.pi * f * t + phase
        out.append(amp * env * math.sin(ph))
    return out


def sweep(f0, f1, dur, amp=0.5, shape="sine", attack=0.004, decay=6.0, curve=1.0):
    n = int(dur * SR)
    out = []
    ph = 0.0
    for i in range(n):
        t = i / SR
        u = (i / max(1, n - 1)) ** curve
        f = f0 + (f1 - f0) * u
        ph += 2 * math.pi * f / SR
        if shape == "sine":
            v = math.sin(ph)
        elif shape == "saw":
            v = 2.0 * ((ph / (2 * math.pi)) % 1.0) - 1.0
        elif shape == "square":
            v = 1.0 if math.sin(ph) >= 0 else -1.0
        elif shape == "tri":
            v = 2.0 * abs(2.0 * ((ph / (2 * math.pi)) % 1.0) - 1.0) - 1.0
        else:
            v = math.sin(ph)
        env = min(1.0, t / attack if attack > 0 else 1.0) * math.exp(-decay * t)
        out.append(amp * env * v)
    return out


def noise(dur, amp=0.5, decay=10.0, attack=0.002, seed=1, lowpass=0.0, highpass=0.0):
    r = random.Random(seed)
    n = int(dur * SR)
    out = []
    prev = 0.0
    for i in range(n):
        t = i / SR
        x = r.uniform(-1.0, 1.0)
        if lowpass > 0.0:
            prev = prev + lowpass * (x - prev)
            x = prev
        if highpass > 0.0:
            x = x - highpass * 0.0
        env = min(1.0, t / attack if attack > 0 else 1.0) * math.exp(-decay * t)
        out.append(amp * env * x)
    return out


def seq_add(buf, parts):
    for p in parts:
        buf.add(p[0], p[1], p[2] if len(p) > 2 else 1.0)


def chime(freq, dur, amp=0.25, decay=5.0):
    return sine(freq, dur, amp, 0.006, decay) + [0.0] * 0


def arp(notes, step, amp=0.22, decay=4.5, tail=0.6):
    parts = []
    for i, f in enumerate(notes):
        s = sine(f, tail + (len(notes) - i) * step, amp, 0.008, decay)
        parts.append((i * step, s))
    return parts


def make_all(out_dir):
    os.makedirs(out_dir, exist_ok=True)
    files = {}

    # --- pulse carbine: tight descending zap
    b = Buf(0.14)
    seq_add(b, [(0.0, sweep(980, 300, 0.12, 0.55, "saw", 0.002, 22.0), 0.7),
                (0.0, sine(180, 0.09, 0.35, 0.002, 30.0), 0.6),
                (0.0, noise(0.05, 0.25, 45.0, seed=11, lowpass=0.5), 0.5)])
    files["sfx_pulse.wav"] = b

    # --- scatter coil: noisy burst + thump
    b = Buf(0.26)
    seq_add(b, [(0.0, noise(0.24, 0.5, 14.0, seed=21, lowpass=0.35), 0.8),
                (0.0, sweep(260, 70, 0.2, 0.5, "sine", 0.002, 16.0), 0.8),
                (0.0, noise(0.05, 0.3, 50.0, seed=22), 0.6)])
    files["sfx_scatter.wav"] = b

    # --- lance rail: rising whine then crack
    b = Buf(0.42)
    seq_add(b, [(0.0, sweep(180, 2100, 0.10, 0.35, "saw", 0.01, 5.0, 0.6), 0.6),
                (0.09, noise(0.3, 0.55, 13.0, seed=31, highpass=1.0), 0.7),
                (0.09, sweep(1500, 140, 0.3, 0.5, "saw", 0.002, 14.0), 0.6),
                (0.09, sine(72, 0.3, 0.45, 0.003, 12.0), 0.7)])
    files["sfx_lance.wav"] = b

    # --- hit tick
    b = Buf(0.07)
    seq_add(b, [(0.0, sweep(1700, 800, 0.055, 0.4, "square", 0.001, 45.0), 0.5),
                (0.0, noise(0.04, 0.25, 60.0, seed=41), 0.5)])
    files["sfx_hit.wav"] = b

    # --- kill: crystal ping cascade
    b = Buf(0.34)
    seq_add(b, [(0.0, sweep(880, 240, 0.26, 0.5, "tri", 0.002, 13.0), 0.7),
                (0.0, sine(1320, 0.2, 0.2, 0.002, 18.0), 0.5),
                (0.03, noise(0.18, 0.2, 20.0, seed=51, lowpass=0.6), 0.5)])
    files["sfx_kill.wav"] = b

    # --- hurt: low thud
    b = Buf(0.34)
    seq_add(b, [(0.0, sweep(150, 62, 0.3, 0.6, "saw", 0.003, 10.0), 0.7),
                (0.0, noise(0.22, 0.4, 14.0, seed=61, lowpass=0.25), 0.8),
                (0.0, sine(55, 0.3, 0.4, 0.003, 11.0), 0.6)])
    files["sfx_hurt.wav"] = b

    # --- dash whoosh
    b = Buf(0.22)
    seq_add(b, [(0.0, noise(0.2, 0.45, 11.0, seed=71, lowpass=0.15), 0.8),
                (0.0, sweep(300, 1300, 0.16, 0.28, "sine", 0.01, 9.0), 0.7),
                (0.0, noise(0.05, 0.22, 40.0, seed=72), 0.4)])
    files["sfx_dash.wav"] = b

    # --- surge: big release
    b = Buf(0.95)
    seq_add(b, [(0.0, sweep(50, 28, 0.8, 0.7, "sine", 0.01, 4.5), 0.8),
                (0.0, sweep(160, 1200, 0.55, 0.3, "saw", 0.02, 5.0, 0.7), 0.5),
                (0.0, noise(0.8, 0.5, 5.0, seed=81, lowpass=0.1), 0.8),
                (0.05, sine(880, 0.7, 0.2, 0.02, 4.0, vib=0.01), 0.5),
                (0.10, sine(1320, 0.6, 0.15, 0.02, 5.0), 0.4)])
    files["sfx_surge.wav"] = b

    # --- overheat alarm
    b = Buf(0.42)
    seq_add(b, [(0.0, sweep(760, 700, 0.11, 0.4, "square", 0.004, 9.0), 0.6),
                (0.17, sweep(760, 700, 0.13, 0.4, "square", 0.004, 9.0), 0.6),
                (0.0, noise(0.3, 0.16, 10.0, seed=91, lowpass=0.4), 0.5)])
    files["sfx_overheat.wav"] = b

    # --- reload: two mechanical clicks
    b = Buf(0.34)
    seq_add(b, [(0.0, noise(0.035, 0.5, 70.0, seed=101), 0.6),
                (0.0, sweep(420, 200, 0.05, 0.35, "square", 0.001, 50.0), 0.4),
                (0.14, noise(0.04, 0.5, 65.0, seed=102), 0.6),
                (0.14, sweep(620, 340, 0.06, 0.35, "square", 0.001, 45.0), 0.4)])
    files["sfx_reload.wav"] = b

    # --- upgrade chime
    b = Buf(0.95)
    seq_add(b, arp([660.0, 880.0, 1320.0, 1760.0], 0.09, 0.25, 5.0, 0.65))
    seq_add(b, [(0.0, sine(220, 0.8, 0.2, 0.05, 3.0), 0.5)])
    files["sfx_upgrade.wav"] = b

    # --- boss phase horn
    b = Buf(1.35)
    seq_add(b, [(0.0, sweep(62, 44, 1.1, 0.55, "saw", 0.04, 1.6), 0.7),
                (0.0, sweep(93, 66, 1.0, 0.3, "saw", 0.05, 1.8), 0.5),
                (0.05, noise(1.0, 0.35, 3.0, seed=111, lowpass=0.08), 0.6),
                (0.25, sine(1046, 0.9, 0.12, 0.05, 3.0, vib=0.01), 0.4)])
    files["sfx_boss_phase.wav"] = b

    # --- victory arpeggio
    b = Buf(2.3)
    seq_add(b, arp([523.25, 659.25, 783.99, 1046.5, 1318.5, 1567.98], 0.14, 0.26, 2.2, 1.5))
    seq_add(b, [(0.0, sine(130.81, 2.0, 0.25, 0.06, 1.2), 0.6),
                (0.0, sine(196.0, 2.0, 0.2, 0.1, 1.2), 0.5),
                (0.56, sine(261.63, 1.7, 0.2, 0.05, 1.4), 0.5)])
    files["sfx_victory.wav"] = b

    # --- defeat drone
    b = Buf(1.9)
    seq_add(b, [(0.0, sweep(220, 48, 1.7, 0.55, "saw", 0.02, 1.4, 0.8), 0.6),
                (0.0, sweep(110, 34, 1.8, 0.5, "sine", 0.02, 1.2), 0.7),
                (0.0, noise(1.6, 0.3, 1.8, seed=121, lowpass=0.05), 0.6),
                (0.1, sine(196, 1.4, 0.12, 0.05, 1.6, vib=0.02, vib_hz=4.0), 0.4)])
    files["sfx_defeat.wav"] = b

    # --- UI click
    b = Buf(0.06)
    seq_add(b, [(0.0, sine(1000, 0.05, 0.4, 0.001, 55.0), 0.5),
                (0.0, noise(0.02, 0.25, 90.0, seed=131), 0.4)])
    files["sfx_click.wav"] = b

    # --- ambient loop "music_hearth.wav": 24 s, 4 chords x 6 s, quantised partials
    dur = 24.0
    b = Buf(dur)
    chords = [
        [110.0, 165.0, 220.0, 264.0],
        [88.0, 132.0, 176.0, 220.0],
        [132.0, 198.0, 264.0, 330.0],
        [99.0, 148.5, 198.0, 247.5],
    ]
    n = b.n
    seg = 6.0
    xf = 1.5
    for ci, chord in enumerate(chords):
        c0 = ci * seg
        for vi, f in enumerate(chord):
            amp = [0.30, 0.20, 0.16, 0.10][vi]
            ph = [0.0, 0.7, 1.9, 2.6][vi]
            for i in range(int((seg + xf) * SR)):
                t = i / SR
                # envelope: 1.5 s fade-in, 1.5 s fade-out (overlap with next chord)
                if t < xf:
                    env = t / xf
                elif t > seg:
                    env = max(0.0, 1.0 - (t - seg) / xf)
                else:
                    env = 1.0
                tt = c0 + t
                if tt >= dur:
                    break
                j = int(tt * SR)
                vib = 1.0 + 0.0025 * math.sin(2 * math.pi * (0.13 + 0.02 * vi) * tt)
                val = math.sin(2 * math.pi * f * tt * vib + ph)
                val += 0.25 * math.sin(2 * math.pi * f * 2.0 * tt + ph * 0.5)
                b.d[j] += 0.085 * env * amp * val
    # sparse bells (pentatonic-ish, all integer multiples of 1/24 Hz)
    bells = [(1.5, 330.0), (4.5, 396.0), (7.5, 264.0), (10.5, 352.0), (12.5, 396.0),
             (15.75, 297.0), (18.0, 330.0), (20.25, 220.0), (22.5, 264.0)]
    for st, f in bells:
        for i in range(int(2.5 * SR)):
            tt = i / SR
            j = int((st + tt) * SR)
            if j >= n:
                break
            env = min(1.0, tt / 0.02) * math.exp(-2.2 * tt)
            val = math.sin(2 * math.pi * f * tt) + 0.35 * math.sin(2 * math.pi * f * 2.004 * tt) \
                + 0.15 * math.sin(2 * math.pi * f * 3.003 * tt)
            b.d[j] += 0.11 * env * val
    # wind: slowly modulated low-passed noise, faded at loop edges
    r = random.Random(14978)
    lp = 0.0
    for i in range(n):
        t = i / SR
        lp += 0.02 * (r.uniform(-1, 1) - lp)
        env = min(1.0, t / 0.3) * min(1.0, (dur - t) / 0.3)
        mod = 0.5 + 0.5 * math.sin(2 * math.pi * t / 8.0 + 0.6)
        b.d[i] += 0.16 * env * (0.35 + 0.65 * mod) * lp
    files["music_hearth.wav"] = b

    order = ["sfx_pulse.wav", "sfx_scatter.wav", "sfx_lance.wav", "sfx_hit.wav",
             "sfx_kill.wav", "sfx_hurt.wav", "sfx_dash.wav", "sfx_surge.wav",
             "sfx_overheat.wav", "sfx_reload.wav", "sfx_upgrade.wav",
             "sfx_boss_phase.wav", "sfx_victory.wav", "sfx_defeat.wav",
             "sfx_click.wav", "music_hearth.wav"]
    for name in order:
        buf = files[name]
        peak = 0.72 if name != "music_hearth.wav" else 0.6
        buf.write(os.path.join(out_dir, name), peak=peak)
        print("wrote %s %.3fs" % (name, buf.n / SR))


if __name__ == "__main__":
    make_all(sys.argv[1] if len(sys.argv) > 1 else "audio")
