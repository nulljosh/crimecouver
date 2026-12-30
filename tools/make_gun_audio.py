#!/usr/bin/env python3
"""Guns and fists, synthesized from scratch like the rest of the game's sound, so it is all original and CC0.
One report per gun (crack, blast, chest thump, the slap back off the buildings), reload, dry click, punch,
rounds hitting walls and bodies, and a car door. Usage: uvx --with numpy --with soundfile python tools/make_gun_audio.py"""
import os
import numpy as np
import soundfile as sf

SR = 44100
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "godot", "assets", "audio")
R = np.random.default_rng(604)


def t(sec):
    return np.arange(int(sec * SR)) / SR


def noise(sec, lo=20.0, hi=20000.0):
    """White noise kept between lo and hi Hz (soft shoulders, so it doesn't whistle)."""
    n = int(sec * SR)
    f = np.fft.rfftfreq(n, 1 / SR)
    keep = 1 / np.sqrt(1 + (lo / np.maximum(f, 1)) ** 4) / np.sqrt(1 + (f / hi) ** 4)
    x = np.fft.irfft(np.fft.rfft(R.standard_normal(n)) * keep, n)
    return x / max(1e-9, np.abs(x).max())


def env(x, tau, attack=0.0004):
    s = np.arange(len(x)) / SR
    return x * np.minimum(1, s / attack) * np.exp(-s / tau)


def thump(sec, f0, f1, tau):
    """A sine falling from f0 to f1: the part you feel."""
    s = t(sec)
    f = f1 + (f0 - f1) * np.exp(-s / (tau * 0.6))
    return env(np.sin(2 * np.pi * np.cumsum(f) / SR), tau, 0.001)


def clack(freqs, tau=0.009, amp=1.0):
    """Metal on metal."""
    s = t(tau * 8)
    x = sum(np.sin(2 * np.pi * f * s + R.random() * 6) * (0.8 ** i) for i, f in enumerate(freqs))
    x = x / len(freqs) + 0.7 * noise(tau * 8, 2000, 9000)
    return amp * env(x, tau, 0.0002)


def mix(length, *parts):
    """parts: (at seconds, gain, samples)."""
    out = np.zeros(int(length * SR))
    for at, g, x in parts:
        i = int(at * SR)
        n = min(len(x), len(out) - i)
        if n > 0:
            out[i:i + n] += g * x[:n]
    return out


def write(name, x, level=0.92):
    x = x / max(1e-9, np.abs(x).max()) * level
    fade = int(0.01 * SR)
    x[-fade:] *= np.linspace(1, 0, fade)
    sf.write(os.path.join(OUT, name + ".ogg"), x, SR, format="OGG", subtype="VORBIS")
    print("wrote %-12s %.2f s  rms %.3f" % (name, len(x) / SR, np.sqrt((x ** 2).mean())))


def shot(length, crack, blast_tau, lo, hi, boom, tail_tau, tail_gain, echoes, drive=2.6, extra=()):
    body = mix(0.6,
               (0, crack, env(noise(0.03, 1800, 16000), 0.004, 0.0001)),
               (0.001, 1.0, env(noise(0.5, lo, hi), blast_tau)),
               (0.001, boom[3], thump(0.5, boom[0], boom[1], boom[2])))
    body = np.tanh(body / np.abs(body).max() * drive)  # squashed hard: a report is louder than anything should be
    tail = env(noise(length, 90, 1700), tail_tau, 0.02)
    parts = [(0, 1.0, body), (0.012, tail_gain, tail)]
    for k, (at, g) in enumerate(echoes):  # the street throwing it back
        slap = env(noise(0.25, 200, 2600 - 500 * k), 0.035, 0.003)
        parts.append((at, g, slap))
    return mix(length, *parts, *extra)


def guns():
    write("shot_pistol", shot(0.95, 1.1, 0.038, 250, 7500, (190, 62, 0.05, 0.9), 0.20, 0.20, [(0.11, 0.16), (0.23, 0.09)],
                              extra=[(0.055, 0.14, clack([2300, 3700, 5100]))]))
    write("shot_smg", shot(0.5, 1.0, 0.024, 350, 8500, (210, 80, 0.032, 0.7), 0.09, 0.17, [(0.09, 0.10)],
                           extra=[(0.038, 0.16, clack([2600, 4100], 0.006))]))
    write("shot_shotgun", shot(1.5, 0.9, 0.095, 110, 5200, (130, 40, 0.13, 1.3), 0.34, 0.30, [(0.14, 0.22), (0.31, 0.12)], 3.2,
                               extra=[(0.46, 0.30, clack([900, 1500, 2400], 0.016)), (0.62, 0.36, clack([1100, 1900, 3100], 0.014))]))
    write("shot_rifle", shot(1.1, 1.5, 0.042, 300, 9500, (180, 55, 0.06, 1.0), 0.26, 0.24, [(0.12, 0.20), (0.27, 0.12)], 3.0,
                             extra=[(0.05, 0.10, clack([2000, 3200, 4700], 0.007))]))
    write("shot_sniper", shot(2.2, 1.7, 0.085, 130, 9000, (150, 34, 0.17, 1.4), 0.55, 0.34,
                              [(0.17, 0.30), (0.39, 0.20), (0.68, 0.11)], 3.4,
                              extra=[(0.85, 0.22, clack([1400, 2500, 3900], 0.012)), (1.05, 0.26, clack([1700, 2900], 0.012))]))
    whoosh = noise(0.9, 300, 3500) * np.interp(t(0.9), [0, 0.05, 0.25, 0.9], [0, 1, 0.45, 0])
    write("shot_launcher", mix(1.2, (0, 1.0, np.tanh(2.2 * thump(0.8, 150, 38, 0.17))), (0, 0.5, env(noise(0.3, 60, 900), 0.08)),
                               (0.03, 0.55, whoosh)))


def rest():
    write("reload", mix(1.05, (0.02, 0.7, clack([1800, 3000], 0.006)),
                        (0.07, 0.25, noise(0.16, 700, 4500) * np.hanning(int(0.16 * SR))),
                        (0.52, 0.2, noise(0.09, 900, 5000) * np.hanning(int(0.09 * SR))),
                        (0.60, 1.0, clack([520, 1300, 2700], 0.014)),
                        (0.83, 0.8, clack([1500, 2600, 4200], 0.009)), (0.90, 1.0, clack([1200, 2100, 3600], 0.012))), 0.7)
    write("empty", mix(0.16, (0, 1.0, clack([2100, 3500, 5200], 0.005)), (0.028, 0.4, clack([1600, 2400], 0.004))), 0.6)
    swish = noise(0.14, 500, 2600) * np.hanning(int(0.14 * SR))
    write("punch", mix(0.4, (0, 0.25, swish), (0.10, 1.0, thump(0.25, 170, 65, 0.05)),
                       (0.10, 0.8, env(noise(0.12, 120, 1800), 0.022)), (0.10, 0.35, env(noise(0.05, 2000, 6000), 0.006))), 0.85)
    grit = noise(0.35, 1500, 9000) * (R.random(int(0.35 * SR)) > 0.985) * np.exp(-t(0.35) / 0.1) * 4
    write("hit_wall", mix(0.4, (0, 1.0, env(noise(0.08, 900, 11000), 0.009, 0.0002)), (0, 0.5, thump(0.1, 500, 150, 0.018)),
                          (0.015, 0.6, grit)), 0.8)
    s = t(0.45)
    f = 1300 + 2100 * np.exp(-s / 0.11) + 60 * np.sin(2 * np.pi * 37 * s)
    write("ricochet", mix(0.45, (0, 0.6, env(noise(0.05, 1500, 9000), 0.006)),
                          (0.004, 0.5, env(np.sin(2 * np.pi * np.cumsum(f) / SR), 0.13, 0.004))), 0.6)
    write("hit_body", mix(0.22, (0, 1.0, env(noise(0.2, 90, 900), 0.028)), (0, 0.8, thump(0.2, 140, 70, 0.035)),
                          (0.004, 0.25, env(noise(0.06, 1200, 4000), 0.012))), 0.8)
    write("door", mix(0.5, (0, 0.35, clack([900, 1700, 2900], 0.008)), (0.075, 1.0, thump(0.3, 120, 55, 0.06)),
                      (0.075, 0.7, env(noise(0.2, 80, 1400), 0.035)), (0.08, 0.25, clack([600, 1100], 0.02))), 0.85)


if __name__ == "__main__":
    guns()
    rest()
