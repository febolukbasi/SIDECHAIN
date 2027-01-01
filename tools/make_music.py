#!/usr/bin/env python3
"""Composes and renders the included soundtrack. All original, all synthesized here.

Needs: pip install numpy scipy soundfile
Usage: python3 tools/make_music.py [track name ...]
"""
import sys
from multiprocessing import Pool
from pathlib import Path

import numpy as np
import soundfile as sf
from scipy.signal import butter, fftconvolve, sosfilt

SR = 44100
OUT = Path(__file__).resolve().parent.parent / "music"


def hz(note):
    return 440.0 * 2 ** ((note - 69) / 12)


def filt(x, kind, cutoff, order=2):
    return sosfilt(butter(order, cutoff, kind, fs=SR, output="sos"), x, axis=0)


def saw(freq, n, phase=0.0):
    """Saw wave with its steps rounded off (polyBLEP) to avoid harsh aliasing."""
    dt = np.broadcast_to(np.asarray(freq, float) / SR, n)
    p = (phase + np.cumsum(dt)) % 1.0
    y = 2 * p - 1
    a = p < dt
    t = p[a] / dt[a]
    y[a] -= t + t - t * t - 1
    b = p > 1 - dt
    t = (p[b] - 1) / dt[b]
    y[b] -= t * t + t + t + 1
    return y


def decay(n, seconds):
    return np.exp(-np.arange(n) / SR / seconds)


def shape(n, attack, release):
    env = np.ones(n)
    a, r = min(int(attack * SR), n // 2), min(int(release * SR), n // 2)
    if a:
        env[:a] = np.linspace(0, 1, a)
    if r:
        env[-r:] *= np.linspace(1, 0, r) ** 1.5
    return env


class Song:
    def __init__(self, name, tempo, sections, seed):
        """tempo: BPM, or a list with one BPM per bar. sections: (bars, 'parts that play')."""
        self.name = name
        self.rng = np.random.default_rng(seed)
        self.parts = [set(parts.split()) for bars, parts in sections for _ in range(bars)]
        self.place = [(i, bars) for bars, _ in sections for i in range(bars)]
        self.bars = len(self.parts)
        per_bar = tempo if isinstance(tempo, list) else [tempo] * self.bars
        self.beat_times = np.concatenate([[0], np.cumsum(np.repeat([60 / b for b in per_bar], 4))])
        self.size = int((self.beat_times[-1] + 3) * SR)
        self.bus = {}
        self.kicks = []

    def time(self, bar, step=0.0):
        """Seconds at a sixteenth-note step within a bar."""
        return float(np.interp(bar * 4 + step / 4, np.arange(len(self.beat_times)), self.beat_times))

    def add(self, bus, at, sound, level=1.0, pan=0.0):
        if bus not in self.bus:
            self.bus[bus] = np.zeros((self.size, 2))
        i = int(round(at * SR))
        if sound.ndim == 1:
            sound = np.stack([sound * (1 - max(pan, 0)), sound * (1 + min(pan, 0))], 1)
        n = min(len(sound), self.size - i)
        if n > 0:
            self.bus[bus][i:i + n] += sound[:n] * level

    def noise(self, n):
        return self.rng.standard_normal(n)

    # Drums

    def kick(self, at, level=1.0, low=48, high=170, length=0.3):
        n = int(length * SR)
        pitch = low + (high - low) * decay(n, 0.028)
        x = np.sin(2 * np.pi * np.cumsum(pitch) / SR) * decay(n, length * 0.42) * shape(n, 0.001, 0.03)
        x[:200] += self.noise(200) * 0.25 * np.linspace(1, 0, 200)
        self.add("drums", at, np.tanh(x * 1.8), level * 0.8)
        self.kicks.append((at, level))

    def snare(self, at, level=1.0, tone=195, length=0.2):
        n = int(length * 1.8 * SR)
        body = np.sin(2 * np.pi * np.cumsum(tone * (1 + 0.5 * decay(n, 0.012))) / SR) * decay(n, 0.07)
        hiss = filt(filt(self.noise(n), "high", 1400), "low", 11000) * decay(n, length * 0.42)
        x = np.tanh(body * 0.9 + hiss * 0.55) * shape(n, 0.0005, 0.02)
        self.add("drums", at, x, level * 0.62)
        self.add("space", at, x, level * 0.16)

    def hat(self, at, level=1.0, length=0.035, pan=0.0):
        n = int(length * 5 * SR)
        self.add("tops", at, filt(self.noise(n), "high", 7800) * decay(n, length), level * 0.16, pan)

    def crash(self, at, level=1.0):
        n = int(2.6 * SR)
        x = np.stack([filt(self.noise(n), "high", 4200) for _ in range(2)], 1) * decay(n, 0.7)[:, None]
        self.add("tops", at, x, level * 0.13)

    def impact(self, at):
        n = int(2.2 * SR)
        x = np.sin(2 * np.pi * np.cumsum(34 + 60 * decay(n, 0.12)) / SR) * decay(n, 0.6)
        self.add("drums", at, x, 0.45)
        self.crash(at, 1.2)

    def riser(self, start, end, level=1.0):
        n = int((end - start) * SR)
        ramp = np.linspace(0, 1, n)
        bands = [filt(self.noise(n), "band", [f, f * 2.2]) for f in (500, 1500, 4200)]
        x = sum(b * np.clip(1 - np.abs(ramp * 2 - i), 0, 1) for i, b in enumerate(bands)) * ramp ** 1.6
        x += 0.25 * saw(220 * 2 ** (ramp * 2), n) * ramp ** 3
        self.add("fx", start, x, level * 0.22)

    # Notes

    def pad(self, at, length, notes, level=1.0, cutoff=1500, attack=0.25):
        n = int((length + 0.5) * SR)
        env = shape(n, attack, 0.6)[:, None]
        x = np.zeros((n, 2))
        for note in notes:
            for k in range(6):
                detune = 1 + (k - 2.5) * 0.0032
                x[:, k % 2] += saw(hz(note) * detune, n, self.rng.random())
        x = filt(x, "low", cutoff) * env
        self.add("pad", at, x, level * 0.045)
        self.add("space", at, x, level * 0.018)

    def pluck(self, at, note, level=1.0, length=0.35, pan=0.0, bright=3.0, bus="lead"):
        """Two-operator FM: glassy when bright, soft when not."""
        n = int(length * 4 * SR)
        t = np.arange(n) / SR
        f = hz(note)
        mod = np.sin(2 * np.pi * f * 2.0 * t) * bright * decay(n, length * 0.35)
        x = np.sin(2 * np.pi * f * t + mod) * decay(n, length) * shape(n, 0.002, 0.03)
        self.add(bus, at, x, level * 0.17, pan)
        self.add("space", at, x, level * 0.1)

    def lead(self, at, length, note, level=1.0, cutoff=3800):
        n = int((length + 0.12) * SR)
        t = np.arange(n) / SR
        wobble = 1 + 0.004 * np.sin(2 * np.pi * 5.2 * t) * np.clip(t * 3 - 0.5, 0, 1)
        x = np.stack([saw(hz(note) * d * wobble, n, self.rng.random()) + 0.5 * saw(hz(note) * d * wobble / 2, n) for d in (0.997, 1.003)], 1)
        x = filt(x, "low", cutoff) * shape(n, 0.012, 0.12)[:, None]
        self.add("lead", at, x, level * 0.1)
        self.add("space", at, x, level * 0.07)

    def sub(self, at, length, note, level=1.0):
        n = int(length * SR)
        t = np.arange(n) / SR
        x = np.sin(2 * np.pi * hz(note) * t) + 0.18 * np.sin(4 * np.pi * hz(note) * t)
        self.add("bass", at, x * shape(n, 0.006, 0.03), level * 0.34)

    def reese(self, at, length, note, level=1.0, wobble=0.0, drive=1.5, cutoff=900):
        """Detuned saws that swirl. `wobble` is filter movements per second."""
        n = int(length * SR)
        t = np.arange(n) / SR
        x = np.stack([saw(hz(note) * d, n, self.rng.random()) for d in (0.991, 1.0, 1.009)])
        sides = np.stack([x[0] + x[1], x[1] + x[2]], 1) * 0.5
        dark = filt(sides, "low", cutoff * 0.35)
        open_ = filt(sides, "low", cutoff * 2.2)
        m = (0.5 - 0.5 * np.cos(2 * np.pi * wobble * t) if wobble else np.full(n, 0.35))[:, None]
        y = filt(np.tanh((dark * (1 - m) + open_ * m) * drive), "high", 85) * shape(n, 0.004, 0.025)[:, None]
        self.add("bass", at, y, level * 0.24)

    def acid(self, at, length, note, level=1.0, open_=0.5):
        n = int(length * SR)
        x = saw(hz(note), n)
        low = filt(x, "low", 350)
        center = 400 + 2600 * open_
        ring = filt(x, "band", [center * 0.85, center * 1.15]) * decay(n, 0.11)
        self.add("bass", at, np.tanh((low + ring * 2.4) * 1.6) * shape(n, 0.003, 0.02), level * 0.2)

    def finish(self, duck=0.6, recover=0.16, loud=1.0):
        """Ducks everything musical on each kick, adds space, then masters."""
        gain = np.ones(self.size)
        n = int(recover * 2.2 * SR)
        curve = 1 - duck * np.exp(-np.arange(n) / SR / recover * 1.6)
        for at, level in self.kicks:
            i = int(at * SR)
            m = min(n, self.size - i)
            if m > 0 and level > 0.5:
                gain[i:i + m] = np.minimum(gain[i:i + m], curve[:m])
        tail = int(1.9 * SR)
        room = np.stack([filt(self.noise(tail), "low", 6500) for _ in range(2)], 1) * decay(tail, 0.42)[:, None]
        room /= np.sqrt((room ** 2).sum(0))
        mix = np.zeros((self.size, 2))
        for name, x in self.bus.items():
            if name == "space":
                x = np.stack([fftconvolve(filt(x[:, c], "high", 260), room[:, c])[:self.size] for c in range(2)], 1)
            mix += x if name in ("drums", "tops", "fx") else x * gain[:, None]
        mix = filt(mix, "high", 28)
        mix /= np.percentile(np.abs(mix), 99.7)
        mix = np.tanh(mix * 1.05 * loud)
        fade = int(2.5 * SR)
        mix[-fade:] *= np.linspace(1, 0, fade)[:, None] ** 2
        mix *= 0.89 / np.abs(mix).max()
        return mix


def chord_at(chords, bar, each=1):
    return chords[bar // each % len(chords)]


def undertow():
    s = Song("Undertow", 174, [
        (8, "pad keys"), (8, "pad keys hats sub"), (4, "pad keys hats build"), (4, "pad build rise"),
        (16, "drums hats sub reese pad keys"), (8, "drums hats sub reese pad keys lead"),
        (8, "pad keys"), (4, "pad keys hats build"), (4, "pad build rise"),
        (16, "drums hats sub reese pad lead keys"), (8, "drums hats sub reese pad lead"), (8, "pad keys")], 11)
    chords = [(41, [53, 60, 63, 67, 68]), (37, [53, 56, 60, 61, 65]), (44, [51, 56, 60, 63, 67]), (39, [55, 58, 63, 65, 70])]
    tune = [(0, 72, 6), (6, 75, 4), (12, 79, 4), (16, 77, 6), (22, 75, 2), (24, 72, 8)]
    for bar in range(s.bars):
        p, (i, total) = s.parts[bar], s.place[bar]
        root, notes = chord_at(chords, bar, 2)
        step = lambda x: s.time(bar, x)
        if "pad" in p and bar % 2 == 0:
            s.pad(step(0), step(32) - step(0), notes, 1.0, 2400 if "drums" in p else 1100 + 140 * i)
        if "keys" in p:
            for k, x in enumerate((0, 3, 6, 10, 12, 14)):
                if s.rng.random() < 0.82:
                    s.pluck(step(x), notes[(k * 2 + bar) % 5] + 12, 0.9 if x == 0 else 0.55, 0.3, (-1) ** k * 0.4, 1.8)
        if "hats" in p:
            for x in range(0, 16, 2):
                s.hat(step(x + (0.22 if x % 4 else 0)), 1.0 if x % 4 == 2 else 0.5, 0.03 if x != 14 else 0.09, 0.2)
        if "drums" in p:
            if i == 0:
                s.impact(step(0))
            s.kick(step(0)); s.kick(step(10), 0.9)
            s.snare(step(4)); s.snare(step(12))
            for x in (7, 9, 15):
                if s.rng.random() < 0.6:
                    s.snare(step(x), 0.16, 230, 0.07)
            if i % 8 == 7:
                for x in (13, 14, 15):
                    s.snare(step(x), 0.5, 215, 0.1)
        if "sub" in p:
            for x, d in ((0, 5.5), (6, 3.5), (10, 5.5)):
                s.sub(step(x), step(x + d) - step(x), root if x != 6 else root + 7, 0.95)
        if "reese" in p:
            s.reese(step(0), step(15.5) - step(0), root + 12, 0.5, 0, 1.3, 700)
        if "lead" in p and bar % 2 == 0:
            for x, n, d in tune:
                s.lead(step(x), step(x + d) - step(x), n + (0 if bar % 4 else -5 if x == 24 else 0), 0.65, 3000)
        if "build" in p:
            for x in range(0, 16, 4 if i < 2 else 2):
                s.snare(step(x), 0.25 + 0.1 * i, 210, 0.09)
        if "rise" in p and i == 0:
            s.riser(step(0), s.time(bar + total), 1.0)
    return s.finish(0.35, 0.12)


def redline():
    s = Song("Redline Ritual", 176, [
        (8, "drone hats"), (8, "drone hats stab kickroll"), (4, "drone build"), (4, "build rise"),
        (16, "drums hats growl sub"), (16, "drums hats growl sub stab"),
        (8, "drone stab"), (4, "drone build"), (4, "build rise"),
        (16, "drums hats growl2 sub"), (8, "drums hats growl2 sub stab"), (4, "drone")], 23)
    roots = [38, 38, 39, 36]
    for bar in range(s.bars):
        p, (i, total) = s.parts[bar], s.place[bar]
        root = roots[bar // 2 % 4]
        step = lambda x: s.time(bar, x)
        if "drone" in p and bar % 4 == 0:
            s.pad(step(0), step(64) - step(0), [38, 50, 57, 63], 1.3, 900)
            s.reese(step(0), step(63) - step(0), 38, 0.45, 0.35, 1.2, 500)
        if "hats" in p:
            for x in range(16):
                s.hat(step(x), (1.0 if x % 4 == 2 else 0.35) * (0.7 + 0.3 * s.rng.random()), 0.02 if x % 8 != 6 else 0.1, -0.2)
        if "kickroll" in p:
            s.kick(step(0), 0.8)
            s.kick(step(8), 0.5)
        if "drums" in p:
            if i == 0:
                s.impact(step(0))
            s.kick(step(0), 1.1, 50, 200, 0.24); s.kick(step(10), 1.0, 50, 200, 0.2)
            if bar % 2:
                s.kick(step(7), 0.8, 50, 200, 0.16)
            s.snare(step(4), 1.15, 205, 0.19); s.snare(step(12), 1.15, 205, 0.19)
            if i % 8 == 7:
                for x in (8, 10, 11, 14, 15):
                    s.snare(step(x), 0.55, 225, 0.1)
        if "sub" in p:
            s.sub(step(0), step(9) - step(0), root, 0.9)
            s.sub(step(10), step(15.6) - step(10), root, 0.9)
        beat_hz = 1 / (step(4) - step(0))
        if "growl" in p:
            pattern = [(0, 3, 1), (3, 3, 2), (6, 2, 1), (8, 2, 4), (11, 3, 2), (14, 2, 1)] if bar % 2 == 0 else [(0, 6, 3), (6, 4, 1), (10, 6, 4)]
            for x, d, w in pattern:
                s.reese(step(x), step(x + d * 0.94) - step(x), root + 12, 1.15, w * beat_hz, 3.2, 1500)
        if "growl2" in p:
            for k, (x, d) in enumerate([(0, 2), (2, 2), (6, 1), (7, 3), (10, 2), (12, 1), (13, 3)]):
                s.reese(step(x), step(x + d * 0.9) - step(x), root + (12 if k % 3 else 24), 1.15, (1 + (k + bar) % 4) * beat_hz, 3.6, 2100)
        if "stab" in p and bar % 2 == 0:
            for x in (3, 6, 22):
                for n in (62, 65, 69, 74):
                    s.lead(step(x), 0.11, n, 0.55, 5200)
        if "build" in p:
            for x in range(0, 16, [4, 4, 2, 1][min(i, 3)]):
                s.snare(step(x), 0.35 + 0.1 * i, 200 + 12 * i, 0.08)
        if "rise" in p and i == 0:
            s.riser(step(0), s.time(bar + total), 1.3)
    return s.finish(0.45, 0.1, 1.15)


def last_train():
    s = Song("Last Train to Halcyon", 104, [
        (4, "pad arp"), (8, "pad arp bass hats"), (8, "pad arp bass drums hats"), (2, "pad build rise"),
        (12, "pad arp bass drums hats lead"), (6, "pad arp"), (4, "pad arp bass build rise"),
        (12, "pad arp bass drums hats lead"), (4, "pad arp")], 5)
    chords = [(45, [57, 60, 64, 69]), (41, [57, 60, 65, 69]), (48, [55, 60, 64, 67]), (43, [55, 59, 62, 67])]
    tune = [[(0, 76, 6), (6, 74, 2), (8, 72, 4), (12, 74, 4)], [(0, 72, 8), (8, 69, 8)], [(0, 76, 6), (6, 79, 2), (8, 76, 8)], [(0, 74, 10), (10, 71, 3), (13, 74, 3)]]
    for bar in range(s.bars):
        p, (i, total) = s.parts[bar], s.place[bar]
        root, notes = chord_at(chords, bar)
        step = lambda x: s.time(bar, x)
        if "pad" in p:
            s.pad(step(0), step(16) - step(0), notes, 1.1, 1700, 0.08)
        if "arp" in p:
            for x in range(16):
                s.pluck(step(x), notes[[0, 2, 1, 3][x % 4]] + 12, 0.6 if x % 4 else 0.85, 0.16, 0.5 * np.sin(x), 2.4)
        if "bass" in p:
            for x in range(0, 16, 2):
                s.reese(step(x), step(x + 1.7) - step(x), root - 12 + (12 if x % 4 == 2 else 0), 1.1, 0, 1.4, 1000)
                s.sub(step(x), step(x + 1.7) - step(x), root - 12, 0.5)
        if "drums" in p:
            if i == 0:
                s.crash(step(0))
            s.kick(step(0)); s.kick(step(8)); s.kick(step(10 if bar % 2 else 7), 0.7)
            s.snare(step(4), 1.1, 180, 0.26); s.snare(step(12), 1.1, 180, 0.26)
            if i % 4 == 3:
                for x in (13, 14, 15):
                    s.snare(step(x), 0.5, 150 - x * 2, 0.14)
        if "hats" in p:
            for x in range(0, 16, 2):
                s.hat(step(x), 0.9 if x % 4 == 2 else 0.5, 0.04, 0.15)
        if "lead" in p:
            for x, n, d in tune[bar % 4]:
                s.lead(step(x), step(x + d) - step(x), n, 0.95)
        if "build" in p:
            for x in range(0, 16, 4 if i < total - 1 else 2):
                s.snare(step(x), 0.5, 170, 0.12)
        if "rise" in p and i == 0:
            s.riser(step(0), s.time(bar + total), 0.9)
    return s.finish(0.4, 0.16)


def concrete_bloom():
    s = Song("Concrete Bloom", 124, [
        (8, "kick hats"), (8, "kick hats bass clap"), (8, "pluck pad"), (4, "pluck pad build rise"),
        (16, "kick hats bass clap stab pluck"), (8, "pad pluck"), (4, "pad build rise"),
        (16, "kick hats bass clap stab pluck pad"), (4, "kick hats")], 31)
    chords = [(36, [60, 63, 67, 70, 74]), (44, [60, 63, 67, 68, 72]), (39, [58, 63, 67, 70, 74]), (46, [58, 62, 65, 69, 72])]
    for bar in range(s.bars):
        p, (i, total) = s.parts[bar], s.place[bar]
        root, notes = chord_at(chords, bar)
        step = lambda x: s.time(bar, x)
        if "kick" in p:
            if i == 0 and "stab" in p:
                s.impact(step(0))
            for x in (0, 4, 8, 12):
                s.kick(step(x), 1.0, 50, 190, 0.28)
        if "clap" in p:
            for x in (4, 12):
                s.snare(step(x), 0.75, 320, 0.15)
        if "hats" in p:
            for x in range(0, 16, 2):
                s.hat(step(x), 1.15 if x % 4 == 2 else 0.35, 0.085 if x % 4 == 2 else 0.02)
            for x in (3, 11):
                s.hat(step(x), 0.45, 0.02, 0.5)
        if "pad" in p:
            s.pad(step(0), step(16) - step(0), notes, 1.0, 900 + 110 * i, 0.1)
        if "stab" in p:
            for x in (2, 5, 8, 11, 14):
                s.pad(step(x), 0.0, notes, 1.5, 3200, 0.005)
        if "bass" in p:
            for x in (2, 6, 10, 14, 15):
                s.sub(step(x), step(x + 1.6) - step(x), root, 0.9)
                s.reese(step(x), step(x + 1.3) - step(x), root, 0.7, 0, 1.6, 800)
        if "pluck" in p:
            for k, x in enumerate((0, 3, 6, 9, 12, 14)):
                s.pluck(step(x), notes[(k * 3 + bar) % 5] + 12, 0.85, 0.22, 0.45 * (-1) ** k, 2.8)
        if "build" in p:
            for x in range(0, 16, [4, 4, 2, 1][min(i, 3)]):
                s.snare(step(x), 0.3 + 0.1 * i, 260, 0.08)
        if "rise" in p and i == 0:
            s.riser(step(0), s.time(bar + total))
    return s.finish(0.78, 0.2)


def slow_weather():
    s = Song("Slow Weather", 70, [(8, "pad"), (12, "pad bell"), (8, "pad bell sub"), (8, "pad")], 47)
    chords = [(40, [52, 59, 64, 68, 71]), (45, [57, 61, 64, 68, 76]), (37, [56, 61, 64, 68, 73]), (42, [57, 61, 66, 69, 73])]
    for bar in range(s.bars):
        p = s.parts[bar]
        root, notes = chord_at(chords, bar, 2)
        step = lambda x: s.time(bar, x)
        if bar % 2 == 0:
            s.pad(step(0), step(32) - step(0) + 1.5, notes, 1.4, 1300 + 500 * np.sin(bar / 5), 2.2)
            n = int((step(32) - step(0) + 2) * SR)
            s.add("pad", step(0), filt(s.noise(n), "band", [300, 900]) * shape(n, 3, 3), 0.018, np.sin(bar))
        if "bell" in p:
            for x in (0, 5, 11):
                if s.rng.random() < 0.7:
                    s.pluck(step(x + s.rng.random() * 0.8), notes[s.rng.integers(5)] + 12 * s.rng.integers(1, 3), 0.8, 1.1, s.rng.uniform(-0.6, 0.6), 1.2)
        if "sub" in p and bar % 2 == 0:
            s.sub(step(0), step(30) - step(0), root, 0.5)
    return s.finish(0, 0.1, 0.8)


def loose_bolts():
    sections = [(4, "hats acid"), (8, "drums hats"), (8, "drums hats acid"), (4, "pad build rise"),
                (16, "drums hats acid stab"), (8, "pad acid"), (4, "pad build rise"), (16, "drums hats acid stab lead"), (4, "drums")]
    tempo = [128] * 24 + [132] * 16 + list(np.linspace(132, 140, 12)) + [140] * 20
    s = Song("Loose Bolts", tempo, sections, 61)
    roots = [43, 43, 46, 41]
    line = [0, None, 12, 0, 3, None, 0, 10, None, 0, 12, None, 7, 0, None, 3]
    for bar in range(s.bars):
        p, (i, total) = s.parts[bar], s.place[bar]
        root = roots[bar // 2 % 4]
        step = lambda x: s.time(bar, x)
        if "drums" in p:
            if i == 0:
                s.impact(step(0))
            for x in ((0, 7, 10) if bar % 2 == 0 else (0, 3, 10)):
                s.kick(step(x), 1.0, 52, 180, 0.22)
            s.snare(step(4), 1.0, 210, 0.17); s.snare(step(12), 1.0, 210, 0.17)
            for x in (6, 9, 15):
                if s.rng.random() < 0.7:
                    s.snare(step(x), 0.22, 240, 0.06)
        if "hats" in p:
            for x in range(16):
                s.hat(step(x + (0.15 if x % 2 else 0)), 0.9 if x % 4 == 2 else 0.4, 0.022, 0.25 * np.sin(x))
        if "acid" in p:
            for x, n in enumerate(line):
                if n is not None:
                    s.acid(step(x), step(x + 0.9) - step(x), root + n, 1.1, 0.5 + 0.45 * np.sin((bar * 16 + x) / 21))
            s.sub(step(0), step(6) - step(0), root, 0.6)
        if "stab" in p:
            for x in (3, 11):
                for n in (55, 58, 62, 65):
                    s.lead(step(x), 0.13, n + (root - 43), 0.6, 4200)
        if "lead" in p and bar % 2 == 0:
            for x, n, d in ((0, 74, 4), (6, 77, 4), (12, 79, 8), (22, 74, 8)):
                s.lead(step(x), step(x + d) - step(x), n, 0.7)
        if "pad" in p:
            s.pad(step(0), step(16) - step(0), [55, 58, 62, 69], 1.2, 800 + 180 * i)
        if "build" in p:
            for x in range(0, 16, [4, 4, 2, 1][min(i, 3)]):
                s.snare(step(x), 0.35 + 0.1 * i, 220, 0.08)
        if "rise" in p and i == 0:
            s.riser(step(0), s.time(bar + total))
    return s.finish(0.5, 0.12, 1.05)


DISTRICTS = ["oldtown", "downtown", "hillside", "harbor", "highway", "raceway"]


def all_of_halcyon(sections=None):
    """Every district's sound in one key and tempo. Each part name is a district."""
    every = " ".join(DISTRICTS)
    s = Song("All of Halcyon", 116, sections or [
        (4, "hillside"), (8, "hillside oldtown"), (8, "hillside oldtown raceway"), (4, "hillside raceway build rise"),
        (16, "downtown harbor oldtown highway"), (8, "hillside raceway"), (4, "hillside raceway build rise"),
        (24, every), (4, "hillside")], 88)
    chords = [(45, [57, 60, 64, 67, 72]), (41, [57, 60, 65, 69, 72]), (36, [55, 60, 64, 67, 74]), (43, [55, 59, 62, 67, 74])]
    line = [0, None, 12, 0, 7, None, 0, 10, None, 0, 12, None, 7, 0, None, 7]
    tune = [(0, 76, 6), (6, 74, 2), (8, 72, 4), (12, 74, 4), (16, 76, 6), (22, 79, 2), (24, 74, 8)]
    for bar in range(s.bars):
        p, (i, total) = s.parts[bar], s.place[bar]
        root, notes = chord_at(chords, bar)
        step = lambda x: s.time(bar, x)
        if "oldtown" in p:
            for x, n in enumerate(line):
                if n is not None:
                    s.acid(step(x), step(x + 0.9) - step(x), root + n, 0.8, 0.5 + 0.4 * np.sin((bar * 16 + x) / 21))
        if "downtown" in p:
            for x in (0, 4, 8, 12):
                s.kick(step(x), 1.0, 50, 190, 0.28)
            for x in (2, 5, 11, 14):
                for n in notes[:4]:
                    s.pluck(step(x), n + 12, 0.4, 0.14, 0, 3.0, "stab")
        if "hillside" in p:
            s.pad(step(0), step(16) - step(0), notes, 1.0, 1500, 0.3)
            for x in (0, 5, 11):
                s.pluck(step(x), notes[(x + bar) % 5] + 24, 0.5, 1.0, 0.5 * np.sin(x + bar), 1.2, "bell")
        if "harbor" in p:
            s.sub(step(0), step(7) - step(0), root - 12 if root > 40 else root, 0.9)
            for k, x in enumerate((0, 6, 10)):
                s.reese(step(x), step(x + 3.4) - step(x), root, 0.9, (2, 4, 3)[k] * 116 / 60, 2.2, 1300)
        if "highway" in p:
            for x in (4, 12):
                s.snare(step(x), 0.9, 200, 0.2)
            for x in range(16):
                s.hat(step(x), 0.9 if x % 4 == 2 else 0.35, 0.03, 0.2 * np.sin(x))
            for x in (7, 9, 15):
                s.snare(step(x), 0.16, 235, 0.07)
        if "raceway" in p:
            for x in range(16):
                s.pluck(step(x), notes[[0, 2, 1, 3][x % 4]] + 12, 0.5, 0.16, 0.5 * np.sin(x), 2.4, "arp")
            if bar % 2 == 0:
                for x, n, d in tune:
                    s.lead(step(x), step(x + d) - step(x), n, 0.8)
        if "build" in p:
            for x in range(0, 16, [4, 4, 2, 1][min(i, 3)]):
                s.snare(step(x), 0.3 + 0.1 * i, 220, 0.08)
        if "rise" in p and i == 0:
            s.riser(step(0), s.time(bar + total))
        if i == 0 and "downtown" in p and not sections:
            s.impact(step(0))
    return s.finish(0.5, 0.16)


def stem(district):
    """One district's part as a seamless 16-bar loop. What rings past the end wraps to the start."""
    mix = all_of_halcyon([(32, district)])
    half = int(round(16 * 4 * 60 / 116 * SR))
    before = mix[half - 441:half].copy()
    mix = mix[half:2 * half]  # The second pass already contains the first one's tails.
    fade = np.linspace(0, 1, 441)[:, None]
    mix[-441:] = mix[-441:] * (1 - fade) + before * fade  # So the end runs straight into the start.
    path = OUT / "stems" / (district + ".ogg")
    path.parent.mkdir(exist_ok=True)
    write(path, mix * 0.5)  # Six of these play at once.
    return f"stem {district}: {len(mix) / SR:.2f} s, seam {np.abs(mix[0] - mix[-1]).max():.3f}"


TRACKS = {"All of Halcyon": all_of_halcyon, "Undertow": undertow, "Redline Ritual": redline, "Last Train to Halcyon": last_train,
          "Concrete Bloom": concrete_bloom, "Slow Weather": slow_weather, "Loose Bolts": loose_bolts}


def write(path, mix):
    with sf.SoundFile(path, "w", SR, 2, format="OGG", subtype="VORBIS") as f:
        for i in range(0, len(mix), SR):  # libsndfile crashes on very long single Vorbis writes.
            f.write(mix[i:i + SR])


def render(name):
    mix = TRACKS[name]()
    assert np.isfinite(mix).all()
    path = OUT / (name.lower().replace(" ", "_") + ".ogg")
    write(path, mix)
    rms = 20 * np.log10(np.sqrt((mix ** 2).mean()))
    return f"{name}: {len(mix) / SR:.0f} s, {rms:.1f} dB RMS, {path.stat().st_size / 1e6:.1f} MB"


if __name__ == "__main__":
    OUT.mkdir(exist_ok=True)
    with Pool(3) as pool:
        for line in pool.imap(render, sys.argv[1:] or list(TRACKS)):
            print(line, flush=True)
        if "All of Halcyon" in sys.argv[1:] or not sys.argv[1:]:
            for line in pool.imap(stem, DISTRICTS):
                print(line, flush=True)
