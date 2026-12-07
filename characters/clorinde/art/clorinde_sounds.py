"""Synthesizes Clorinde's sounds (characters/clorinde/sfx/*.wav) from noise, pitch sweeps and resonant pings.

    python clorinde_sounds.py [out_dir]          needs numpy; writes 16-bit mono 44.1 kHz files
    python clorinde_sounds.py --report           also prints each sound's length, loudness and where its peak is

Her abilities play them with "sound" effects (see character.json), each at the game moment it belongs to: the
wind-up sounds (cock, swing, draw, coil) start with the cast, the others on the hit frame, the landing, the cut.
So every file starts with its event: nothing here has lead-in silence except `shade`, whose cut lands 0.12 s in
(like the Shade's drawn cut). Deterministic: every noise source has a fixed seed.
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


def tone(sec, f):
    return np.sin(2 * np.pi * f * t_(sec))


def sweep(sec, f0, f1, curve=1.0):
    """A sine gliding from f0 to f1 (curve < 1: most of the glide happens early)."""
    u = (t_(sec) / sec) ** curve
    return np.sin(2 * np.pi * np.cumsum(f0 * (f1 / f0) ** u) / SR)


def buzz(sec, seed, hz):
    """Noise chopped at `hz`: the sizzle of electricity."""
    return noise(sec, seed) * (0.5 + 0.5 * np.sign(tone(sec, hz)))


def crackle(sec, seed, rate, tau):
    """Sparse random clicks: `rate` per second at first, thinning out and getting quieter with `tau`."""
    rng = np.random.default_rng(seed)
    t = t_(sec)
    fall = np.exp(-t / tau)
    return (rng.random(len(t)) < rate / SR * fall) * rng.uniform(-1.0, 1.0, len(t)) * np.sqrt(fall)


def at(sec, start, x):
    """`x` placed `start` seconds into a buffer of `sec` seconds."""
    out = np.zeros(n_(sec))
    i = n_(start)
    j = min(i + len(x), len(out))
    out[i:j] = x[:j - i]
    return out


def click(sec, seed, f1, f2):
    """A small metallic click (a hammer, a latch)."""
    return band(noise(sec, seed), 2200, 9000) * decay(sec, 0.004) + 0.6 * tone(sec, f1) * decay(sec, 0.012) + 0.4 * tone(sec, f2) * decay(sec, 0.009)


def swish(sec, seed, center, width):
    """Air cut by a blade: three bands of noise, the higher ones a little later."""
    low = band(noise(sec, seed), 450, 1500) * hump(sec, center, width * 1.2)
    mid = band(noise(sec, seed + 1), 1500, 4200) * hump(sec, center + 0.6 * width, width)
    high = band(noise(sec, seed + 2), 4200, 10000) * hump(sec, center + 1.1 * width, width * 0.8)
    return 0.55 * low + 0.8 * mid + 0.55 * high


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


# ------------------------------------------------------------------------------ sounds ---

def shot():
    """A pistol shot of Electro: crack, body, a low thump and a short falling zing."""
    L = 0.26
    crack = band(noise(L, 1), lo=1400) * decay(L, 0.016)
    body = band(noise(L, 2), 300, 2200) * decay(L, 0.042)
    thump = sweep(L, 210, 58, 0.5) * decay(L, 0.034, 0.001)
    zing = sweep(L, 3400, 1500, 0.6) * decay(L, 0.045, 0.002)
    tail = band(noise(L, 3), 700, 6000) * decay(L, 0.085)
    return finish(crack + 0.75 * body + 0.95 * thump + 0.22 * zing + 0.14 * tail, 2.2)


def cock():
    """Q's wind-up: the hammer comes back."""
    L = 0.16
    return finish(0.7 * at(L, 0.0, click(0.08, 21, 2300, 4100)) + at(L, 0.055, click(0.1, 22, 2900, 5200)), 1.5)


def flash():
    """Q: the flashbang - a bang, burning crackle, and the ring it leaves in the ears."""
    L = 0.95
    bang = noise(L, 11) * decay(L, 0.028)
    body = band(noise(L, 12), 160, 2600) * decay(L, 0.085)
    thump = sweep(L, 150, 40, 0.5) * decay(L, 0.075, 0.001)
    fizz = band(crackle(L, 13, 2600, 0.12), lo=2500)
    ring = (tone(L, 3150) + 0.8 * tone(L, 3168) + 0.7 * tone(L, 4720) + 0.5 * tone(L, 6290)) * decay(L, 0.26, 0.004)
    return finish(bang + 0.8 * body + thump + 0.5 * fizz + 0.14 * ring, 2.6)


def swing():
    """W's wind-up: the blade is swept back, air building."""
    L = 0.3
    air = band(noise(L, 51), 400, 2600) * rise(L, 0.2, 0.06, 0.02)
    return finish(air + 0.25 * sweep(L, 300, 620, 1.5) * rise(L, 0.2, 0.07, 0.02), 1.2)


def cut():
    """W: the cut and the crescent of lightning leaving the blade."""
    L = 0.5
    sizzle = band(buzz(L, 55, 104), 2000, 8000) * at(L, 0.03, decay(L, 0.11, 0.004))
    sting = at(L, 0.03, (sweep(0.4, 1500, 700, 0.6) + 0.5 * sweep(0.4, 2250, 1050, 0.6)) * decay(0.4, 0.09, 0.003))
    low = sweep(L, 180, 80, 0.5) * decay(L, 0.04, 0.001)
    return finish(swish(L, 52, 0.03, 0.026) + 0.42 * sizzle + 0.24 * sting + 0.35 * low, 1.7)


def fizz():
    """W: the crescent burns out."""
    L = 0.24
    return finish(band(noise(L, 61), 2200, 9000) * decay(L, 0.06, 0.004) + 0.7 * band(crackle(L, 62, 1500, 0.08), lo=2500), 1.2)


def shade():
    """W: the Nightvigil Shade - a swell out of nothing, its cut 0.12 s in, a thin ring after it."""
    L = 0.38
    swell = band(noise(L, 101), 500, 3800) * rise(L, 0.12, 0.035, 0.02)
    snick = at(L, 0.12, band(noise(0.1, 102), 2800, 9000) * decay(0.1, 0.012))
    ghost = (tone(L, 659) + 0.5 * tone(L, 988)) * hump(L, 0.13, 0.05)
    ping = at(L, 0.12, (tone(0.22, 3050) + 0.5 * tone(0.22, 4575)) * decay(0.22, 0.04, 0.002))
    return finish(0.8 * swell + 0.9 * snick + 0.12 * ghost + 0.18 * ping, 1.4)


def draw():
    """E's wind-up: the pistol slides out, is cocked, and starts to hum."""
    L = 0.3
    slide = band(noise(L, 31), 700, 3200) * hump(L, 0.05, 0.028)
    whine = (sweep(L, 320, 1500, 1.4) + 0.4 * sweep(L, 640, 3000, 1.4)) * hump(L, 0.17, 0.05)
    clicks = 0.9 * at(L, 0.09, click(0.1, 32, 2500, 4300)) + at(L, 0.135, click(0.1, 33, 3000, 5400))
    return finish(0.5 * slide + clicks + 0.22 * whine, 1.5)


def vigil():
    """E: Night Vigil begins - a snap of lightning with a bright ring."""
    L = 0.55
    snap = band(noise(L, 41), lo=1800) * decay(L, 0.01)
    zap = (sweep(L, 1900, 520, 0.5) + 0.5 * sweep(L, 3800, 1040, 0.5)) * decay(L, 0.06, 0.001)
    sizzle = band(buzz(L, 42, 118), 1500, 7500) * decay(L, 0.12, 0.002)
    crk = band(crackle(L, 43, 1800, 0.14), lo=2000)
    bell = (tone(L, 1760) + 0.6 * tone(L, 2637) + 0.3 * tone(L, 3520)) * decay(L, 0.16, 0.003)
    return finish(0.8 * snap + 0.7 * zap + 0.45 * sizzle + 0.5 * crk + 0.2 * bell, 1.8)


def coil():
    """E recast's wind-up: the blade charges."""
    L = 0.2
    whine = (sweep(L, 420, 2400, 1.6) + 0.45 * sweep(L, 840, 4800, 1.6)) * rise(L, 0.125, 0.05, 0.012)
    crk = band(crackle(L, 71, 2400, 0.3), lo=2500) * rise(L, 0.125, 0.06, 0.012)
    return finish(whine + 0.5 * crk, 1.4)


def lunge():
    """E recast: she lunges - rushing air, a falling zing, crackle."""
    L = 0.46
    zing = (sweep(L, 2300, 850, 0.7) + 0.4 * sweep(L, 4600, 1700, 0.7)) * decay(L, 0.11, 0.004)
    crk = band(crackle(L, 75, 2200, 0.1), lo=2500)
    push = sweep(L, 160, 70, 0.6) * decay(L, 0.05, 0.002)
    return finish(swish(L, 76, 0.07, 0.05) + 0.25 * zing + 0.4 * crk + 0.5 * push, 1.7)


def land():
    """E recast: the lunge lands - a foot planted, the blade ringing."""
    L = 0.32
    thud = sweep(L, 120, 46, 0.5) * decay(L, 0.05, 0.001)
    dirt = band(noise(L, 81), 150, 900) * decay(L, 0.035)
    ring = (tone(L, 2900) + 0.6 * tone(L, 4370) + 0.35 * tone(L, 6100)) * decay(L, 0.075, 0.002)
    zap = band(noise(L, 82), 2500, 8000) * decay(L, 0.03)
    return finish(thud + 0.6 * dirt + 0.16 * ring + 0.3 * zap, 1.8)


def pact():
    """E recast at full Bond: one of the three cuts - a sharp, bright "shing"."""
    L = 0.24
    hiss = band(noise(L, 91), 2600, 8500) * hump(L, 0.02, 0.012)
    ping = (tone(L, 3100) + 0.7 * tone(L, 4650) + 0.4 * tone(L, 6200)) * decay(L, 0.05, 0.002)
    chk = sweep(L, 260, 120, 0.5) * decay(L, 0.014, 0.001)
    return finish(0.9 * hiss + 0.3 * ping + 0.5 * chk, 1.5)


def blink():
    """R: one flicker."""
    L = 0.11
    zap = (sweep(L, 2800, 650, 0.5) + 0.4 * sweep(L, 5600, 1300, 0.5)) * decay(L, 0.022, 0.0008)
    tick = band(noise(L, 111), lo=3000) * decay(L, 0.004)
    return finish(0.8 * zap + 0.6 * tick, 1.4)


def lightfall():
    """R: the last bolt - a crack of thunder that rolls away."""
    L = 1.2
    snap = noise(L, 121) * decay(L, 0.012)
    crack = band(noise(L, 122), 200, 3200) * decay(L, 0.13, 0.001)
    wobble = band(noise(L, 124), hi=14)
    roll = band(noise(L, 123), hi=260)
    roll = roll / np.abs(roll).max() * decay(L, 0.42, 0.03) * (0.55 + 0.45 * np.abs(wobble) / np.abs(wobble).max())
    sizzle = band(buzz(L, 125, 97), 2500, 9000) * decay(L, 0.2, 0.002)
    low = sweep(L, 95, 38, 0.5) * decay(L, 0.16, 0.002)
    return finish(snap + 0.9 * crack + 1.1 * roll + 0.3 * sizzle + 0.8 * low, 2.4, 0.08)


def bond():
    """Passive: her Bond of Life is paid off - two small bells."""
    L = 0.62

    def bell(sec, f):
        return (tone(sec, f) + 0.35 * tone(sec, f * 2.76) + 0.2 * tone(sec, f * 5.4)) * decay(sec, 0.17, 0.003)
    return finish(0.8 * at(L, 0.0, bell(0.5, 987.77)) + at(L, 0.085, bell(0.5, 1479.98)), 1.0, 0.05)


SOUNDS = [shot, cock, flash, swing, cut, fizz, shade, draw, vigil, coil, lunge, land, pact, blink, lightfall, bond]


def main(out_dir, report):
    os.makedirs(out_dir, exist_ok=True)
    for make in SOUNDS:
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
            print(f"{make.__name__:10s} {len(x) / SR:5.2f}s  rms {20 * np.log10(np.sqrt(np.mean(x * x))):6.1f} dB  loudest at {np.argmax(env) / SR * 1000:4.0f} ms  "
                  f"centre {np.sum(f * spec) / np.sum(spec):5.0f} Hz  end {20 * np.log10(max(np.abs(x[-n_(0.02):]).max(), 1e-6)):6.1f} dB  {os.path.getsize(path) // 1024} KB")


if __name__ == "__main__":
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    here = os.path.dirname(os.path.abspath(__file__))
    main(args[0] if args else os.path.join(here, "..", "sfx"), "--report" in sys.argv)
