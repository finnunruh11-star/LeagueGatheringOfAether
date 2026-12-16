"""Synthesizes Yareli's sounds (characters/yareli/sfx/*.wav): water, bubbles and pressure, made from noise, pitch
glides and resonant pings. Nothing is sampled or copied: every sound is built here from scratch.

    python yareli_sounds.py [out_dir]            needs numpy; writes 16-bit mono 44.1 kHz files
    python yareli_sounds.py --report             also prints each sound's length, loudness, where it starts and peaks
    python yareli_sounds.py --only=hit,shot_1    only these

The kit plays them with "sound" events at the game moment they belong to (see scripts/combat/yareli_kit.gd), and
YareliFx plays the four board movement sounds from how she is seen to move. So every file starts on its event:
nothing here has lead-in silence. `riptide_warn` is exactly as long as Riptide's warning (0.75 s) and `riptide_pull`
as long as its pull (1.0 s), so the three Riptide sounds hand over to each other.
Deterministic: every noise source has a fixed seed.
To use other audio, replace a file with one of the same name (.wav) - keep it as short.
"""
import os
import sys
import wave

import numpy as np

SR = 44100


def n_(sec):
    return int(round(sec * SR))


def t_(sec):
    return np.arange(n_(sec)) / SR


def noise(sec, seed):
    return np.random.default_rng(seed).uniform(-1.0, 1.0, n_(sec))


def band(x, lo=None, hi=None, soft=0.3):
    """Zero-phase filter in the frequency domain; the edges roll off smoothly over `soft` of the cutoff."""
    spec = np.fft.rfft(x)
    f = np.fft.rfftfreq(len(x), 1.0 / SR)
    g = np.ones_like(f)
    if lo:
        g *= np.clip((f - lo * (1 - soft)) / (2 * lo * soft), 0.0, 1.0)
    if hi:
        g *= np.clip((hi * (1 + soft) - f) / (2 * hi * soft), 0.0, 1.0)
    g = g * g * (3 - 2 * g)
    return np.fft.irfft(spec * g, len(x))


def decay(sec, tau, attack=0.0005):
    t = t_(sec)
    e = np.exp(-t / tau)
    if attack > 0:
        e *= np.clip(t / attack, 0.0, 1.0)
    return e


def hump(sec, center, width):
    return np.exp(-0.5 * ((t_(sec) - center) / width) ** 2)


def rise(sec, peak, up, down):
    """Swells exponentially up to `peak` seconds, then drops."""
    t = t_(sec)
    return np.where(t < peak, np.exp((t - peak) / up), np.exp(-(t - peak) / down))


def swell(sec, attack, release):
    """Fades in over `attack` seconds and out over the last `release` seconds (smooth)."""
    t = t_(sec)
    a = np.clip(t / max(attack, 1e-6), 0.0, 1.0)
    r = np.clip((sec - t) / max(release, 1e-6), 0.0, 1.0)
    return (a * a * (3 - 2 * a)) * (r * r * (3 - 2 * r))


def glide(sec, f0, f1, curve=1.0):
    """A frequency (Hz) over time, from f0 to f1 (curve < 1: most of the glide happens early; > 1: late)."""
    u = (t_(sec) / sec) ** curve
    return f0 * (f1 / f0) ** u


def osc(f):
    """A sine that follows the frequency curve `f` (Hz per sample)."""
    return np.sin(2 * np.pi * np.cumsum(f) / SR)


def tone(sec, f):
    return np.sin(2 * np.pi * f * t_(sec))


def sweep(sec, f0, f1, curve=1.0):
    return osc(glide(sec, f0, f1, curve))


def at(sec, start, x):
    """`x` placed `start` seconds into a buffer of `sec` seconds."""
    out = np.zeros(n_(sec))
    i = n_(start)
    j = min(i + len(x), len(out))
    if j > i:
        out[i:j] = x[:j - i]
    return out


def bloop(sec, f0, f1, tau, curve=0.7, attack=0.0012):
    """One bubble: a sine whose pitch glides from f0 to f1 (upward: a bubble rising), dying away with `tau`."""
    return osc(glide(sec, f0, f1, curve)) * decay(sec, tau, attack)


def bubbles(sec, seed, count, t0, t1, lo, hi, up=(1.25, 1.9), length=(0.025, 0.07), fade=0.0):
    """A scatter of `count` bubbles between t0 and t1 seconds: random pitch (lo..hi Hz), each gliding up by `up`.
    With `fade` the later ones are quieter (a splash settling)."""
    rng = np.random.default_rng(seed)
    out = np.zeros(n_(sec))
    for _ in range(count):
        start = rng.uniform(t0, t1)
        f = lo * (hi / lo) ** rng.random()
        d = rng.uniform(*length)
        amp = rng.uniform(0.45, 1.0)
        if fade > 0.0:
            amp *= np.exp(-(start - t0) / fade)
        b = bloop(d, f, f * rng.uniform(*up), d * 0.38) * amp
        i = n_(start)
        j = min(i + len(b), len(out))
        if j > i:
            out[i:j] += b[:j - i]
    return out


def whoosh(sec, seed, fc, width=0.45):
    """Noise whose band follows `fc` (Hz: a number, or a curve over the sound): a bank of half-octave bands
    cross-faded along the glide. Rushing water and air."""
    n = n_(sec)
    fc = np.asarray(fc, dtype=float)
    if fc.ndim == 0:
        fc = np.full(n, float(fc))
    elif len(fc) != n:
        fc = np.interp(np.linspace(0.0, 1.0, n), np.linspace(0.0, 1.0, len(fc)), fc)
    x = noise(sec, seed)
    out = np.zeros(n)
    for k in range(-2, 15):
        c = 180.0 * 2.0 ** (k / 2.0)
        w = np.exp(-0.5 * ((np.log2(fc) - np.log2(c)) / width) ** 2)
        if w.max() > 0.01:
            out += band(x, c / 1.25, c * 1.25, 0.2) * w
    return out


def bell(sec, f, tau, bend=0.0, partials=((1.0, 1.0), (2.76, 0.3), (5.4, 0.12))):
    """A small bell. With `bend` it starts that share flat and snaps up to pitch: a drop of water, not metal."""
    t = t_(sec)
    fall = 1.0 - bend * np.exp(-t / 0.007)
    out = np.zeros(len(t))
    for mult, amp in partials:
        out += amp * osc(f * mult * fall) * np.exp(-t / (tau / mult ** 0.6))
    return out * np.clip(t / 0.002, 0.0, 1.0)


def drip(sec, f, tau):
    """A drop of water as a note: bent up into pitch, soft partials."""
    return bell(sec, f, tau, 0.22, ((1.0, 1.0), (2.0, 0.22), (3.01, 0.1)))


def spray(sec, seed, tau, lo=3000, hi=11000, attack=0.002):
    """Fine spray: hissing noise that thins out."""
    return band(noise(sec, seed), lo, hi) * decay(sec, tau, attack)


def finish(x, drive=1.0, fade=0.012):
    """Removes DC, soft-clips for punch (`drive` > 1), fades the end out and normalizes."""
    x = x - np.mean(x)
    x = x / max(np.abs(x).max(), 1e-9)
    if drive > 1.0:
        x = np.tanh(x * drive) / np.tanh(drive)
    n = min(n_(fade), len(x))
    x[-n:] *= np.linspace(1.0, 0.0, n)
    x[:8] *= np.linspace(0.0, 1.0, 8)
    return 0.89 * x / max(np.abs(x).max(), 1e-9)


# ------------------------------------------------------------------------------ basic attacks ---

def _shot(k, seed):
    """A tide pistol: the jet leaving the nozzle, a short falling "pew" and the glug of the reservoir bulb."""
    L = 0.24
    jet = band(noise(L, seed), 1500 * k, 7500) * decay(L, 0.02)
    air = band(noise(L, seed + 1), 450, 2600) * decay(L, 0.036)
    pew = sweep(L, 1250 * k, 430 * k, 0.55) * decay(L, 0.032, 0.001)
    thump = sweep(L, 190, 84, 0.5) * decay(L, 0.026, 0.001)
    glug = at(L, 0.012, bloop(0.09, 420 * k, 1080 * k, 0.034))
    tail = bubbles(L, seed + 2, 4, 0.05, 0.14, 800 * k, 2300 * k, fade=0.05)
    return finish(0.9 * jet + 0.5 * air + 0.3 * pew + 0.5 * thump + 1.0 * glug + 0.4 * tail, 1.7)


def shot_1():
    """Basic attack, right pistol."""
    return _shot(1.0, 11)


def shot_2():
    """Basic attack, left pistol: the same pistol, a little higher."""
    return _shot(1.14, 21)


def hit():
    """A water shot landing: a small splash."""
    L = 0.26
    slap = band(noise(L, 31), 900, 5200) * decay(L, 0.034, 0.0015)
    mist = spray(L, 32, 0.055, 3500, 10000)
    pat = sweep(L, 240, 120, 0.5) * decay(L, 0.022, 0.001)
    drops = bubbles(L, 33, 5, 0.008, 0.11, 650, 1900, fade=0.06)
    return finish(0.9 * slap + 0.3 * mist + 0.45 * pat + 0.6 * drops, 1.5)


def _toxo_shot(k, seed):
    """An Overdrive shot: the same pistol under far more pressure - a crack, a bright falling zing, a hard jet."""
    L = 0.24
    crack = band(noise(L, seed), lo=2200) * decay(L, 0.009)
    jet = band(noise(L, seed + 1), 600, 4200) * decay(L, 0.026)
    zing = (sweep(L, 4300 * k, 1300 * k, 0.5) + 0.45 * sweep(L, 6450 * k, 1950 * k, 0.5)) * decay(L, 0.034, 0.0008)
    thump = sweep(L, 250, 66, 0.45) * decay(L, 0.03, 0.001)
    snap = at(L, 0.006, bloop(0.045, 950 * k, 2300 * k, 0.014))
    hiss = spray(L, seed + 2, 0.06, 4500, 12000, 0.004)
    return finish(crack + 0.7 * jet + 0.5 * zing + 0.85 * thump + 0.4 * snap + 0.22 * hiss, 2.3)


def toxo_shot_1():
    """Overdrive attack, right pistol."""
    return _toxo_shot(1.0, 41)


def toxo_shot_2():
    """Overdrive attack, left pistol."""
    return _toxo_shot(1.1, 51)


def toxo_hit():
    """An Overdrive shot landing: a sharp snap and a hot sizzle of spray."""
    L = 0.2
    snap = band(noise(L, 61), lo=2500) * decay(L, 0.008)
    burst = band(noise(L, 62), 1300, 8000) * decay(L, 0.03, 0.001)
    zap = sweep(L, 2700, 850, 0.5) * decay(L, 0.022, 0.0008)
    pat = sweep(L, 300, 110, 0.5) * decay(L, 0.018, 0.001)
    drops = bubbles(L, 63, 3, 0.012, 0.07, 1400, 3200, fade=0.04)
    return finish(snap + 0.8 * burst + 0.4 * zap + 0.5 * pat + 0.35 * drops, 2.0)


def ricochet():
    """An Overdrive shot skipping off its target: two bright pings and the whine of it flying on."""
    L = 0.32
    tick = band(noise(L, 71), lo=3000) * decay(L, 0.005)
    ping1 = bell(0.14, 2350, 0.03, 0.18, ((1.0, 1.0), (1.5, 0.4), (2.52, 0.2)))
    ping2 = bell(0.22, 3140, 0.05, 0.14, ((1.0, 1.0), (1.5, 0.35), (2.52, 0.15)))
    skip = at(L, 0.0, ping1) + 0.9 * at(L, 0.042, ping2)
    whine = at(L, 0.042, (sweep(0.27, 3700, 1750, 0.8) + 0.35 * sweep(0.27, 5550, 2625, 0.8)) * decay(0.27, 0.085, 0.004))
    wet = at(L, 0.042, band(noise(0.1, 72), 2000, 9000) * decay(0.1, 0.012))
    return finish(0.7 * tick + skip + 0.34 * whine + 0.4 * wet, 1.5)


# ----------------------------------------------------------------------------------- Overdrive ---

def overdrive_on():
    """Q: the pistols are pumped up - pressure builds, bubbles race, a valve snaps open."""
    L = 0.6
    peak = 0.36
    t = t_(L)
    up = np.clip(t / peak, 0.0, 1.0)
    pump = (osc(glide(L, 170, 980, 1.7)) + 0.5 * osc(glide(L, 255, 1470, 1.7)) + 0.25 * osc(glide(L, 340, 1960, 1.7))) \
        * rise(L, peak, 0.11, 0.035)
    hiss = whoosh(L, 81, glide(L, 900, 7000, 1.3), 0.5) * rise(L, peak, 0.13, 0.05)
    fizz = bubbles(L, 82, 26, 0.0, peak, 500, 1500, fade=0.0)
    fizz *= 0.35 + 0.65 * up                      # the bubbling grows with the pressure...
    fizz += bubbles(L, 83, 16, peak * 0.55, peak, 1500, 3400)   # ...and gets finer
    kick = sweep(L, 150, 70, 0.5) * decay(L, 0.02, 0.001)      # the event itself: a pump being hit
    valve = at(L, peak, band(noise(0.2, 84), lo=2000) * decay(0.2, 0.012))
    chord = at(L, peak, (bell(0.24, 1320, 0.07, 0.1) + 0.7 * bell(0.24, 1980, 0.06, 0.1) + 0.4 * bell(0.24, 2640, 0.05, 0.1)))
    after = at(L, peak, spray(0.24, 85, 0.07, 4000, 12000))
    return finish(0.7 * pump + 0.55 * hiss + 0.5 * fizz + 0.6 * kick + 0.9 * valve + 0.5 * chord + 0.35 * after, 1.8, 0.03)


def overdrive_off():
    """Overdrive runs out: the pressure lets go."""
    L = 0.36
    sigh = whoosh(L, 91, glide(L, 5200, 1100, 0.7), 0.5) * decay(L, 0.1, 0.006)
    fall = (sweep(L, 900, 240, 0.7) + 0.4 * sweep(L, 1350, 360, 0.7)) * decay(L, 0.09, 0.004)
    glugs = bubbles(L, 92, 3, 0.07, 0.24, 320, 620, (0.7, 0.9), (0.05, 0.08))
    return finish(sigh + 0.4 * fall + 0.5 * glugs, 1.2, 0.03)


def charge_ready():
    """The Toxocyst charge reached 4 (or 8): two quick drops, the second higher."""
    L = 0.34
    a = drip(0.2, 1174.7, 0.06)
    b = drip(0.26, 1760.0, 0.075)
    fizz = bubbles(L, 101, 5, 0.0, 0.12, 1800, 3600)
    return finish(0.8 * at(L, 0.0, a) + at(L, 0.075, b) + 0.18 * fizz, 1.1, 0.04)


# ------------------------------------------------------------------------------------ Merulina ---

def mount():
    """W: water surges up and becomes the board; its tide core hums as it takes her weight."""
    L = 0.72
    surge = whoosh(L, 111, glide(L, 320, 3000, 0.55), 0.6) * rise(L, 0.07, 0.03, 0.16)
    swellup = sweep(L, 70, 190, 0.6) * rise(L, 0.08, 0.035, 0.12)
    crown = band(noise(L, 112), 1200, 7000) * at(L, 0.07, decay(L, 0.09, 0.004))
    drops = bubbles(L, 113, 12, 0.03, 0.4, 500, 2000, fade=0.16)
    hum = (tone(L, 146.8) + 0.6 * tone(L, 220.2) + 0.3 * tone(L, 293.9)) * swell(L, 0.18, 0.4) * (0.75 + 0.25 * tone(L, 5.5))
    ting = at(L, 0.1, drip(0.4, 880.0, 0.14))
    return finish(surge + 0.5 * swellup + 0.6 * crown + 0.5 * drops + 0.18 * hum + 0.22 * ting, 1.5, 0.08)


def dismount():
    """W again: she steps off and the board dissolves into water."""
    L = 0.52
    sigh = whoosh(L, 121, glide(L, 3800, 700, 0.8), 0.6) * decay(L, 0.15, 0.02)
    rng = np.random.default_rng(122)
    drops = np.zeros(n_(L))
    for i in range(6):                      # drops running down: each one lower and softer
        f = 1500.0 * 0.8 ** i * rng.uniform(0.95, 1.05)
        drops += (0.9 ** i) * at(L, 0.02 + 0.052 * i + rng.uniform(-0.008, 0.008), bloop(0.07, f, f * 0.72, 0.026))
    settle = sweep(L, 200, 90, 0.6) * decay(L, 0.07, 0.012)
    return finish(0.8 * sigh + 0.6 * drops + 0.35 * settle, 1.1, 0.06)


def board_break():
    """Merulina is destroyed: a hard crack, the shell splitting, and all her water coming down."""
    L = 0.78
    snap = noise(L, 131) * decay(L, 0.007)
    rng = np.random.default_rng(132)
    shell = np.zeros(n_(L))
    for f, tau in ((520, 0.04), (870, 0.032), (1340, 0.026), (2110, 0.02), (3260, 0.014)):
        shell += osc(f * (1.0 + 0.02 * np.cumsum(rng.uniform(-1, 1, n_(L))) / 400.0)) * decay(L, tau, 0.0006)
    split = at(L, 0.045, band(noise(0.1, 133), 1500, 9000) * decay(0.1, 0.01)) + 0.7 * at(L, 0.085, band(noise(0.1, 134), 900, 6000) * decay(0.1, 0.014))
    thud = sweep(L, 150, 44, 0.5) * decay(L, 0.075, 0.001)
    splash = band(noise(L, 135), 500, 6000) * at(L, 0.03, decay(L, 0.19, 0.012))
    rain = band(noise(L, 136), lo=3200) * at(L, 0.1, decay(L, 0.24, 0.03)) * (0.6 + 0.4 * np.abs(band(noise(L, 137), hi=40)) / 0.2).clip(0, 1.6)
    drops = bubbles(L, 138, 14, 0.08, 0.6, 380, 1700, fade=0.22)
    return finish(snap + 0.55 * shell + 0.8 * split + 0.95 * thud + 0.8 * splash + 0.3 * rain + 0.45 * drops, 2.4, 0.08)


def board_hit():
    """Damage that Merulina took for her: a dull knock on the shell."""
    L = 0.19
    thud = sweep(L, 175, 72, 0.5) * decay(L, 0.042, 0.001)
    knock = (tone(L, 415) + 0.5 * tone(L, 655)) * decay(L, 0.014, 0.0008)
    dull = band(noise(L, 141), hi=650) * decay(L, 0.028, 0.001)
    blip = at(L, 0.02, bloop(0.05, 640, 980, 0.016))
    return finish(thud + 0.5 * knock + 0.6 * dull + 0.22 * blip, 1.9)


def board_heal():
    """Merulina is mended: three soft drops running upward."""
    L = 0.52
    notes = at(L, 0.0, drip(0.3, 880.0, 0.1)) + 0.9 * at(L, 0.07, drip(0.3, 1108.7, 0.1)) + 0.85 * at(L, 0.14, drip(0.36, 1318.5, 0.13))
    wash = whoosh(L, 151, glide(L, 1500, 4200, 1.0), 0.5) * hump(L, 0.14, 0.09)
    fizz = bubbles(L, 152, 6, 0.02, 0.26, 1400, 2800)
    return finish(notes + 0.16 * wash + 0.14 * fizz, 1.0, 0.06)


def board_accel():
    """The board takes off from a standstill: the core spins up, water rushes out behind."""
    L = 0.5
    rush = whoosh(L, 161, glide(L, 380, 2400, 0.8), 0.55) * hump(L, 0.17, 0.1)
    core = (osc(glide(L, 105, 262, 0.8)) + 0.5 * osc(glide(L, 157.5, 393, 0.8))) * hump(L, 0.2, 0.12)
    push = sweep(L, 130, 70, 0.5) * decay(L, 0.03, 0.002)
    drops = bubbles(L, 162, 5, 0.03, 0.25, 600, 1700, fade=0.1)
    return finish(rush + 0.24 * core + 0.3 * push + 0.3 * drops, 1.2, 0.1)


def board_carve():
    """A sharp turn: the rail bites and throws a sheet of spray."""
    L = 0.46
    sheet = whoosh(L, 171, glide(L, 5200, 1500, 0.6), 0.55) * rise(L, 0.035, 0.014, 0.12)
    bite = band(noise(L, 172), 2500, 9000) * decay(L, 0.02, 0.002)
    lean = sweep(L, 210, 120, 0.7) * rise(L, 0.05, 0.02, 0.1) * (0.7 + 0.3 * tone(L, 23))
    drops = bubbles(L, 173, 6, 0.08, 0.34, 900, 2400, fade=0.12)
    return finish(sheet + 0.45 * bite + 0.2 * lean + 0.3 * drops, 1.3, 0.08)


def board_glide():
    """Cruising: the core's hum and water slipping by. Calm - it is played again and again."""
    L = 0.95
    lap = np.abs(band(noise(L, 181), hi=5))
    water = whoosh(L, 182, 900 + 500 * hump(L, 0.45, 0.25), 0.7) * swell(L, 0.22, 0.5) * (0.6 + 0.4 * lap / lap.max())
    hum = (tone(L, 130.8) + 0.5 * tone(L, 196.2) + 0.25 * tone(L, 261.6)) * swell(L, 0.25, 0.55) * (0.8 + 0.2 * tone(L, 4.2))
    return finish(water + 0.26 * hum, 1.0, 0.15)


def board_stop():
    """A hard brake: the tail digs in, a wall of spray, the core winds down."""
    L = 0.42
    wall = band(noise(L, 191), 700, 6500) * decay(L, 0.085, 0.004)
    scrape = whoosh(L, 192, glide(L, 3200, 800, 0.6), 0.5) * decay(L, 0.11, 0.004)
    core = (sweep(L, 265, 88, 0.6) + 0.4 * sweep(L, 397, 132, 0.6)) * decay(L, 0.11, 0.004)
    dig = sweep(L, 160, 60, 0.5) * decay(L, 0.035, 0.001)
    drops = bubbles(L, 193, 6, 0.04, 0.3, 500, 1700, fade=0.1)
    return finish(0.9 * wall + 0.5 * scrape + 0.4 * core + 0.6 * dig + 0.4 * drops, 1.6, 0.06)


# ---------------------------------------------------------------------------------- Sea Snares ---

def bubble_cast():
    """E: a bubble swells at the muzzle and is let go."""
    L = 0.36
    grow = bloop(L, 210, 640, 0.07, 0.8, 0.004)
    skin = 0.4 * bloop(L, 420, 1280, 0.05, 0.8, 0.004)
    puff = band(noise(L, 201), 700, 4200) * decay(L, 0.05, 0.003)
    go = at(L, 0.09, whoosh(0.27, 202, glide(0.27, 700, 2600, 0.7), 0.5) * decay(0.27, 0.07, 0.01))
    pips = bubbles(L, 203, 4, 0.1, 0.24, 1100, 2400, fade=0.08)
    return finish(grow + skin + 0.5 * puff + 0.5 * go + 0.4 * pips, 1.4, 0.05)


def bubble_hover():
    """The bubble hangs in the air and waits: a wobbling, watery warble."""
    L = 0.9
    t = t_(L)
    wob = 1.0 + 0.07 * np.sin(2 * np.pi * 6.3 * t) + 0.03 * np.sin(2 * np.pi * 9.7 * t + 1.0)
    body = osc(520.0 * wob) + 0.45 * osc(780.0 * wob) + 0.2 * osc(1302.0 * wob)
    body *= swell(L, 0.07, 0.4) * (0.72 + 0.28 * np.sin(2 * np.pi * 6.3 * t + 0.6))
    glub = bubbles(L, 211, 7, 0.02, 0.6, 600, 1500, fade=0.3)
    air = band(noise(L, 212), 1500, 5000) * swell(L, 0.1, 0.5)
    return finish(body + 0.45 * glub + 0.1 * air, 1.0, 0.12)


def bubble_lock():
    """A hovering bubble found its enemy: a wet ping and its echo."""
    L = 0.32
    ping = drip(0.26, 1568.0, 0.07) + 0.3 * drip(0.26, 3136.0, 0.04)
    tick = band(noise(L, 221), lo=3500) * decay(L, 0.004)
    return finish(at(L, 0.0, ping) + 0.42 * at(L, 0.11, ping) + 0.4 * tick, 1.1, 0.04)


def bubble_hit():
    """The bubble closes around its target: a gulp, a wet slap and bubbling."""
    L = 0.56
    gulp = sweep(L, 520, 130, 0.5) * decay(L, 0.07, 0.002)
    slap = band(noise(L, 231), 400, 3600) * decay(L, 0.06, 0.002)
    deep = band(noise(L, 232), hi=420) * decay(L, 0.09, 0.004)
    churn = bubbles(L, 233, 14, 0.05, 0.42, 300, 1250, (1.2, 1.7), (0.035, 0.09), 0.17)
    mist = spray(L, 234, 0.07, 3500, 9000, 0.003)
    return finish(gulp + 0.8 * slap + 0.6 * deep + 0.7 * churn + 0.22 * mist, 1.7, 0.06)


def bubble_pop():
    """A bubble that found nobody bursts."""
    L = 0.2
    tick = noise(L, 241) * decay(L, 0.003)
    pop = bloop(L, 880, 1950, 0.016, 0.6)
    mist = spray(L, 242, 0.04, 3000, 10000, 0.002)
    pips = bubbles(L, 243, 3, 0.02, 0.09, 1500, 3000, fade=0.05)
    return finish(0.7 * tick + pop + 0.4 * mist + 0.3 * pips, 1.3)


# ------------------------------------------------------------------------------------- passive ---

def guardian():
    """Merulina Guardian: water runs back to her as a chime that climbs."""
    L = 0.85
    notes = np.zeros(n_(L))
    for i, f in enumerate((783.99, 987.77, 1174.66, 1567.98)):
        notes += (0.75 + 0.08 * i) * at(L, 0.075 * i, drip(0.6, f, 0.16 + 0.03 * i))
    wash = whoosh(L, 251, glide(L, 900, 5200, 0.8), 0.55) * rise(L, 0.25, 0.1, 0.12)
    fizz = bubbles(L, 252, 9, 0.0, 0.3, 1200, 3000)
    low = sweep(L, 196, 392, 0.7) * hump(L, 0.14, 0.09)
    return finish(notes + 0.22 * wash + 0.14 * fizz + 0.2 * low, 1.1, 0.1)


def flow_on():
    """Critical Flow starts: a soft shimmer, like light on moving water."""
    L = 0.62
    t = t_(L)
    glint = np.zeros(len(t))
    for i, f in enumerate((2093.0, 2637.0, 3136.0, 3951.0)):
        glint += (0.9 ** i) * (tone(L, f) + tone(L, f * 1.004)) * (0.6 + 0.4 * np.sin(2 * np.pi * (10.5 + 1.7 * i) * t + i))
    glint *= rise(L, 0.07, 0.03, 0.2)
    air = band(noise(L, 261), 5000, 11000) * rise(L, 0.07, 0.03, 0.14)
    run = sweep(L, 800, 1650, 0.8) * rise(L, 0.07, 0.03, 0.07)
    return finish(glint + 0.3 * air + 0.22 * run, 1.0, 0.1)


# ------------------------------------------------------------------------------------- Riptide ---

def riptide_cast():
    """R: a pistol fires a heavy shot of water into the sky."""
    L = 0.46
    boom = sweep(L, 210, 58, 0.5) * decay(L, 0.05, 0.001)
    jet = band(noise(L, 271), 500, 5000) * decay(L, 0.05, 0.001)
    crack = band(noise(L, 272), lo=2500) * decay(L, 0.01)
    fly = (sweep(L, 700, 2700, 0.7) + 0.4 * sweep(L, 1050, 4050, 0.7)) * decay(L, 0.16, 0.012)
    air = at(L, 0.03, whoosh(0.43, 273, glide(0.43, 900, 4500, 0.7), 0.5) * decay(0.43, 0.14, 0.02))
    glug = at(L, 0.015, bloop(0.08, 380, 900, 0.03))
    return finish(boom + 0.8 * jet + 0.6 * crack + 0.3 * fly + 0.4 * air + 0.5 * glug, 2.0, 0.06)


def riptide_warn():
    """Riptide's warning: 0.75 s of water gathering - it only ever rises, and stops dead where the pull begins."""
    L = 0.75
    t = t_(L)
    k = t / L
    grow = 0.12 + 0.88 * k ** 1.8
    rush = whoosh(L, 281, glide(L, 260, 2600, 1.2), 0.6) * grow
    tone_f = glide(L, 110, 440, 1.5)
    beat = 0.6 + 0.4 * np.sin(2 * np.pi * np.cumsum(4.0 + 14.0 * k ** 2) / SR)       # a flutter that speeds up
    drone = (osc(tone_f) + 0.5 * osc(tone_f * 1.5) + 0.3 * osc(tone_f * 2.0)) * grow * beat
    fizz = bubbles(L, 282, 30, 0.0, 0.73, 400, 1500) * (0.25 + 0.75 * k)
    fizz += bubbles(L, 283, 22, 0.4, 0.73, 1200, 3200) * k
    plunk = bloop(0.09, 300, 700, 0.03)                       # the event: the first drop lands
    return finish(rush + 0.55 * drone + 0.45 * fizz + 0.5 * at(L, 0.0, plunk), 1.5, 0.012)


def riptide_pull():
    """Riptide's pull: 1.0 s of whirlpool, turning faster and faster until it is sucked shut."""
    L = 1.0
    t = t_(L)
    k = t / L
    turn = np.cumsum(3.2 + 8.5 * k ** 1.6) / SR               # turns per second, speeding up
    lfo = np.sin(2 * np.pi * turn)
    env = swell(L, 0.03, 0.07) * (0.55 + 0.45 * k)
    whirl = whoosh(L, 291, 700.0 * 2.0 ** (0.9 * lfo + 0.9 * k), 0.5) * (0.62 + 0.38 * lfo) * env
    under = band(noise(L, 292), hi=170)
    under = under / np.abs(under).max() * env * (0.7 + 0.3 * lfo)
    drain = (osc(glide(L, 140, 330, 1.6)) + 0.4 * osc(glide(L, 210, 495, 1.6))) * env * (0.6 + 0.4 * lfo)
    gurgle = bubbles(L, 293, 34, 0.0, 0.95, 260, 1100, (1.1, 1.5), (0.04, 0.1)) * (0.4 + 0.6 * k)
    suck = at(L, 0.86, sweep(0.14, 500, 2600, 1.4) * rise(0.14, 0.12, 0.05, 0.008))
    return finish(whirl + 0.9 * under + 0.4 * drain + 0.5 * gurgle + 0.3 * suck, 1.6, 0.02)


def riptide_burst():
    """Riptide erupts: a deep boom, a column of water going up, and all of it raining back down."""
    L = 1.15
    boom = sweep(L, 100, 36, 0.5) * decay(L, 0.19, 0.002)
    punch = sweep(L, 260, 70, 0.4) * decay(L, 0.035, 0.001)
    blast = noise(L, 301) * decay(L, 0.02)
    body = band(noise(L, 302), 180, 3200) * decay(L, 0.2, 0.002)
    column = whoosh(L, 303, glide(L, 500, 4200, 0.4), 0.7) * decay(L, 0.16, 0.01)
    patter = np.abs(band(noise(L, 304), hi=30))
    rain = band(noise(L, 305), lo=2800) * at(L, 0.16, decay(L, 0.34, 0.08)) * (0.5 + 0.5 * patter / patter.max())
    drops = bubbles(L, 306, 26, 0.14, 1.0, 320, 1700, fade=0.34)
    return finish(boom + 0.7 * punch + 0.9 * blast + 0.9 * body + 0.6 * column + 0.34 * rain + 0.5 * drops, 2.5, 0.1)


# ------------------------------------------------------------------------------ death, respawn ---

def death():
    """She falls: three drops going down, the last one into still water."""
    L = 0.95
    notes = at(L, 0.0, drip(0.5, 880.0, 0.13)) + 0.9 * at(L, 0.15, drip(0.5, 659.25, 0.14)) + 0.9 * at(L, 0.31, drip(0.62, 440.0, 0.2))
    fall = sweep(L, 300, 82, 0.8) * swell(L, 0.05, 0.5) * 0.9
    plash = at(L, 0.31, band(noise(0.4, 311), 500, 4200) * decay(0.4, 0.07, 0.004))
    drops = bubbles(L, 312, 8, 0.33, 0.8, 300, 900, (0.6, 0.85), (0.05, 0.1), 0.25)
    return finish(notes + 0.18 * fall + 0.4 * plash + 0.4 * drops, 1.1, 0.12)


def spawn():
    """She rises out of a splash: water thrown up, bubbles climbing, a bright chord."""
    L = 0.85
    plash = band(noise(L, 321), 600, 6000) * decay(L, 0.09, 0.003)
    up = whoosh(L, 322, glide(L, 400, 3200, 0.6), 0.6) * decay(L, 0.16, 0.01)
    push = sweep(L, 90, 200, 0.6) * decay(L, 0.08, 0.004)
    rng = np.random.default_rng(323)
    climb = np.zeros(n_(L))
    for i in range(7):
        f = 520.0 * 1.19 ** i * rng.uniform(0.97, 1.03)
        climb += at(L, 0.04 + 0.04 * i, bloop(0.07, f, f * 1.5, 0.026))
    notes = at(L, 0.12, drip(0.5, 523.25, 0.15)) + 0.9 * at(L, 0.2, drip(0.5, 783.99, 0.16)) + 0.9 * at(L, 0.28, drip(0.57, 1046.5, 0.2))
    return finish(0.8 * plash + 0.5 * up + 0.5 * push + 0.45 * climb + 0.75 * notes, 1.3, 0.1)


SOUNDS = [shot_1, shot_2, hit, toxo_shot_1, toxo_shot_2, toxo_hit, ricochet, overdrive_on, overdrive_off, charge_ready,
    mount, dismount, board_break, board_hit, board_heal, board_accel, board_carve, board_glide, board_stop,
    bubble_cast, bubble_hover, bubble_lock, bubble_hit, bubble_pop, guardian, flow_on,
    riptide_cast, riptide_warn, riptide_pull, riptide_burst, death, spawn]


def main(out_dir, report, only):
    os.makedirs(out_dir, exist_ok=True)
    for make in SOUNDS:
        if only and make.__name__ not in only:
            continue
        x = make()
        path = os.path.join(out_dir, make.__name__ + ".wav")
        with wave.open(path, "wb") as fh:
            fh.setnchannels(1)
            fh.setsampwidth(2)
            fh.setframerate(SR)
            fh.writeframes((np.clip(x, -1.0, 1.0) * 32767.0).astype("<i2").tobytes())
        if report:
            win = n_(0.005)
            env = np.sqrt(np.convolve(x * x, np.ones(win) / win, "same"))
            spec = np.abs(np.fft.rfft(x)) ** 2
            f = np.fft.rfftfreq(len(x), 1.0 / SR)
            heard = np.argmax(env > 0.1 * env.max()) / SR * 1000
            print(f"{make.__name__:14s} {len(x) / SR:5.2f}s  peak {20 * np.log10(np.abs(x).max()):5.1f} dB  rms {20 * np.log10(np.sqrt(np.mean(x * x))):6.1f} dB  "
                  f"heard from {heard:3.0f} ms  loudest at {np.argmax(env) / SR * 1000:4.0f} ms  centre {np.sum(f * spec) / np.sum(spec):5.0f} Hz  "
                  f"end {20 * np.log10(max(np.abs(x[-n_(0.02):]).max(), 1e-6)):6.1f} dB  {os.path.getsize(path) // 1024} KB")


if __name__ == "__main__":
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    only = []
    for a in sys.argv[1:]:
        if a.startswith("--only="):
            only = a[7:].split(",")
    here = os.path.dirname(os.path.abspath(__file__))
    main(args[0] if args else os.path.join(here, "..", "sfx"), "--report" in sys.argv, only)
