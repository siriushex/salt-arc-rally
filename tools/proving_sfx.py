#!/usr/bin/env python3
"""Synthesises the proving-ground sound set (all original, procedural).

Loops are built from FFT-filtered noise and whole-cycle pulse trains, so they
repeat seamlessly. One-shots use envelopes, resonant modes and a one-pole
sweep filter. Output: 16-bit mono WAV in assets/proving_sfx/.

    python3 tools/proving_sfx.py [out_dir]
"""
import sys, wave, pathlib
import numpy as np

SR = 32000
rng = np.random.default_rng(1977)
OUT = pathlib.Path(sys.argv[1] if len(sys.argv) > 1 else "assets/proving_sfx")
OUT.mkdir(parents=True, exist_ok=True)


def save(name, x, peak=0.89):
    x = np.asarray(x, dtype=np.float64)
    m = np.max(np.abs(x)) or 1.0
    x = x / m * peak
    data = (x * 32767).astype(np.int16)
    with wave.open(str(OUT / f"{name}.wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(data.tobytes())


def t_axis(sec):
    return np.arange(int(SR * sec)) / SR


def band_noise(sec, lo, hi, tilt=0.0):
    """Periodic band-limited noise (seamless loop)."""
    n = int(SR * sec)
    spec = np.fft.rfft(rng.standard_normal(n))
    f = np.fft.rfftfreq(n, 1 / SR)
    mask = ((f >= lo) & (f <= hi)).astype(float)
    # soft edges
    mask *= np.clip((f - lo * 0.7) / (lo * 0.3 + 1), 0, 1) * np.clip((hi * 1.3 - f) / (hi * 0.3 + 1), 0, 1)
    if tilt:
        mask *= (np.maximum(f, 1) / max(lo, 1)) ** tilt
    return np.fft.irfft(spec * mask, n)


def periodic_lfo(sec, rate_lo, rate_hi, count=6):
    """Random smooth modulation that loops over `sec`."""
    t = t_axis(sec)
    out = np.zeros_like(t)
    for _ in range(count):
        cycles = rng.integers(max(1, int(rate_lo * sec)), max(2, int(rate_hi * sec)) + 1)
        out += np.sin(2 * np.pi * cycles * t / sec + rng.uniform(0, 2 * np.pi)) / count
    return out


def onepole(x, cut):
    """Time-varying one-pole low-pass; cut in Hz (scalar or array)."""
    cut = np.broadcast_to(np.asarray(cut, dtype=float), x.shape)
    a = np.exp(-2 * np.pi * cut / SR)
    y = np.zeros_like(x)
    s = 0.0
    for i in range(len(x)):
        s = (1 - a[i]) * x[i] + a[i] * s
        y[i] = s
    return y


def env(t, attack, decay):
    return np.minimum(t / max(attack, 1e-4), 1.0) * np.exp(-np.maximum(t - attack, 0) / decay)


def place(dst, src, at):
    i = int(at * SR)
    j = min(len(dst), i + len(src))
    if i < len(dst):
        dst[i:j] += src[: j - i]


# ---------------------------------------------------------------- loops
def engine(name, formants, rough, bright):
    sec = 1.0
    fire = 50  # pulses per second at the reference pitch (≈1500 rpm 4-cyl)
    t = t_axis(sec)
    out = np.zeros_like(t)
    tp = t_axis(1.0 / fire)
    for k in range(fire):
        amp = 1.0 + rng.uniform(-rough, rough)
        pulse = np.zeros_like(tp)
        for f, a, tau in formants:
            pulse += a * np.sin(2 * np.pi * f * (1 + rng.uniform(-0.02, 0.02)) * tp) * np.exp(-tp / tau)
        place(out, pulse * amp, k / fire)
    out += 0.55 * np.sin(2 * np.pi * 50 * t) + 0.25 * np.sin(2 * np.pi * 25 * t + 0.6)
    burble = band_noise(sec, 70, 500) * (0.5 + 0.5 * np.sin(2 * np.pi * 50 * t)) ** 2
    out += burble * 0.35 * bright / (np.std(burble) + 1e-9) * np.std(out) * 0.25
    hiss = band_noise(sec, 1200, 5000)
    out += hiss / (np.std(hiss) + 1e-9) * np.std(out) * 0.04 * bright
    save(name, out)


def gravel():
    sec = 2.0
    out = band_noise(sec, 1800, 9000) * 0.25
    n = len(out)
    for _ in range(int(sec * 420)):
        L = rng.integers(40, 220)
        burst = rng.standard_normal(L) * np.exp(-np.arange(L) / (L * 0.25))
        i = rng.integers(0, n - L)
        out[i:i + L] += burst * rng.uniform(0.3, 1.2)
    lo = band_noise(sec, 120, 600) * 0.6
    out = out / np.std(out) + lo / np.std(lo) * 0.35
    save("tyre_gravel", out)


def mud():
    sec = 2.0
    t = t_axis(sec)
    base = band_noise(sec, 60, 700, tilt=-0.5)
    base = base / np.std(base) * (0.6 + 0.4 * periodic_lfo(sec, 2, 7))
    out = base * 0.5
    n = len(out)
    for _ in range(int(sec * 9)):
        L = int(SR * rng.uniform(0.04, 0.11))
        tt = np.arange(L) / SR
        f0, f1 = rng.uniform(220, 420), rng.uniform(70, 120)
        f = f0 * (f1 / f0) ** (tt / tt[-1])
        ph = 2 * np.pi * np.cumsum(f) / SR
        plop = np.sin(ph) * env(tt, 0.004, 0.03) * rng.uniform(0.6, 1.4)
        i = rng.integers(0, n - L)
        out[i:i + L] += plop * 1.4
    save("mud_loop", out)


def water():
    sec = 2.0
    out = band_noise(sec, 250, 4500, tilt=-0.3)
    out = out / np.std(out) * (0.55 + 0.45 * periodic_lfo(sec, 4, 15, 8))
    n = len(out)
    for _ in range(int(sec * 28)):
        L = int(SR * rng.uniform(0.015, 0.05))
        tt = np.arange(L) / SR
        f0 = rng.uniform(500, 1800)
        f = f0 * (1 + tt * 30)
        ph = 2 * np.pi * np.cumsum(f) / SR
        i = rng.integers(0, n - L)
        out[i:i + L] += np.sin(ph) * env(tt, 0.002, 0.012) * rng.uniform(0.3, 1.0)
    save("water_loop", out)


def grass():
    sec = 2.0
    out = band_noise(sec, 1800, 11000)
    out = out / np.std(out) * (0.5 + 0.5 * periodic_lfo(sec, 3, 9, 6)) ** 2
    save("grass_loop", out)


def skid():
    sec = 1.0
    t = t_axis(sec)
    jitter = periodic_lfo(sec, 18, 45, 6)
    ph = 2 * np.pi * np.cumsum(1050 + 70 * jitter) / SR
    tone = np.sin(ph) + 0.35 * np.sin(2 * ph) + 0.15 * np.sin(3.02 * ph)
    noise = band_noise(sec, 600, 3500)
    out = tone * (0.7 + 0.3 * periodic_lfo(sec, 6, 20)) + noise / np.std(noise) * 0.45
    save("tyre_skid", out)


def wind():
    sec = 2.0
    out = band_noise(sec, 90, 900, tilt=-0.8)
    out = out / np.std(out) * (0.7 + 0.3 * periodic_lfo(sec, 1, 4))
    save("wind_loop", out)


def winch():
    sec = 1.0
    t = t_axis(sec)
    f = 160
    saw = sum(np.sin(2 * np.pi * f * k * t) / k for k in range(1, 9))
    whine = np.sin(2 * np.pi * 1440 * t) * 0.18 + np.sin(2 * np.pi * 2880 * t) * 0.05
    ripple = (0.5 + 0.5 * np.sign(np.sin(2 * np.pi * 40 * t))) * 0.25
    gear = band_noise(sec, 2000, 6000) * 0.08
    out = saw * (0.75 + ripple) + whine + gear / np.std(gear) * 0.12
    save("winch_loop", out)


# ------------------------------------------------------------- one-shots
def metal(name, size, dur):
    t = t_axis(dur)
    out = np.zeros_like(t)
    modes = np.array([187, 431, 769, 1213, 1877, 2690]) * rng.uniform(0.8, 1.2) / size
    for i, f in enumerate(modes):
        out += np.sin(2 * np.pi * f * t + rng.uniform(0, 6)) * np.exp(-t / (dur * rng.uniform(0.15, 0.4))) / (1 + i * 0.6)
    crunch = rng.standard_normal(len(t)) * env(t, 0.001, 0.05)
    crunch = onepole(crunch, 3500)
    thump = np.sin(2 * np.pi * 60 / size * t) * env(t, 0.002, 0.07)
    out = out * 0.6 + crunch * 3.0 + thump * 1.4
    save(name, out)


def heavy_crash():
    dur = 1.4
    out = np.zeros(int(SR * dur))
    for k in range(5):
        t = t_axis(0.7)
        part = np.zeros_like(t)
        for f in rng.uniform(150, 2400, 6):
            part += np.sin(2 * np.pi * f * t) * np.exp(-t / rng.uniform(0.05, 0.3))
        part += onepole(rng.standard_normal(len(t)), 2500) * env(t, 0.001, 0.08) * 4
        place(out, part * rng.uniform(0.5, 1.0), k * rng.uniform(0.02, 0.07))
    t = t_axis(dur)
    out += np.sin(2 * np.pi * 48 * t) * env(t, 0.003, 0.12) * 3.0
    # tinkling debris tail
    for _ in range(25):
        tt = t_axis(0.05)
        place(out, np.sin(2 * np.pi * rng.uniform(2000, 6000) * tt) * env(tt, 0.001, 0.012) * 0.4, rng.uniform(0.15, 1.1))
    save("crash_heavy", out)


def thud(name, f0, dur):
    t = t_axis(dur)
    f = f0 * (0.6 + 0.4 * np.exp(-t / 0.05))
    ph = 2 * np.pi * np.cumsum(f) / SR
    out = np.sin(ph) * env(t, 0.002, dur * 0.3) * 1.6
    out += onepole(rng.standard_normal(len(t)), 400) * env(t, 0.001, 0.05) * 6
    tick = np.sin(2 * np.pi * 1300 * t) * env(t, 0.0005, 0.012) * 0.3
    save(name, out + tick)


def wood():
    dur = 0.7
    t = t_axis(dur)
    out = np.zeros_like(t)
    for k in range(rng.integers(3, 6)):
        L = int(SR * 0.006)
        b = rng.standard_normal(L) * np.exp(-np.arange(L) / (L * 0.2))
        place(out, b * 2.0, k * rng.uniform(0.006, 0.02))
    splinter = band_noise(dur, 1500, 7000) * env(t, 0.005, 0.12)
    out += splinter / np.std(splinter) * 0.25
    out += np.sin(2 * np.pi * 145 * t) * env(t, 0.001, 0.06) * 0.8
    out += np.sin(2 * np.pi * 410 * t) * env(t, 0.001, 0.03) * 0.4
    save("wood_crack", out)


def glass():
    dur = 1.1
    t = t_axis(dur)
    burst = band_noise(dur, 2000, 13000) * env(t, 0.001, 0.05)
    out = burst / np.std(burst[:2000]) * 0.5
    for k in range(70):
        at = rng.exponential(0.18)
        if at > dur - 0.1:
            continue
        tt = t_axis(0.09)
        f = rng.uniform(2800, 9500)
        ping = (np.sin(2 * np.pi * f * tt) + 0.4 * np.sin(2 * np.pi * f * 2.7 * tt)) * env(tt, 0.0005, rng.uniform(0.01, 0.04))
        place(out, ping * rng.uniform(0.2, 0.7) * np.exp(-at * 2), at)
    save("glass_shatter", out)


def splash(name, dur, size):
    t = t_axis(dur)
    n = rng.standard_normal(len(t))
    cut = 6500 * np.exp(-t / (dur * 0.35)) + 500
    body = onepole(n, cut) * env(t, 0.008, dur * 0.3)
    out = body * 3.0
    out += np.sin(2 * np.pi * 70 * size * t) * env(t, 0.004, 0.06) * 0.6
    for _ in range(int(40 * dur)):
        tt = t_axis(0.05)
        f0 = rng.uniform(500, 1600)
        ph = 2 * np.pi * np.cumsum(f0 * (1 + tt * 25)) / SR
        place(out, np.sin(ph) * env(tt, 0.002, 0.015) * 0.35, rng.uniform(0.05, dur * 0.9))
    save(name, out)


def bush():
    dur = 0.6
    t = t_axis(dur)
    n = band_noise(dur, 1500, 8000)
    jitter = np.abs(band_noise(dur, 5, 40))
    out = n / np.std(n) * (jitter / np.std(jitter)) * env(t, 0.02, 0.18)
    for _ in range(4):
        L = int(SR * 0.004)
        place(out, rng.standard_normal(L) * 1.5, rng.uniform(0.02, 0.35))
    save("bush_rustle", out)


def clack():
    dur = 0.25
    t = t_axis(dur)
    out = np.zeros_like(t)
    for k in range(2):
        tt = t_axis(0.12)
        c = onepole(rng.standard_normal(len(tt)), 4000) * env(tt, 0.0005, 0.006) * 5
        c += np.sin(2 * np.pi * rng.uniform(700, 1100) * tt) * env(tt, 0.0005, 0.02)
        place(out, c, k * rng.uniform(0.03, 0.08))
    save("rock_clack", out)


def cone():
    dur = 0.3
    t = t_axis(dur)
    out = np.sin(2 * np.pi * 310 * t) * env(t, 0.001, 0.05) + 0.5 * np.sin(2 * np.pi * 720 * t) * env(t, 0.001, 0.03)
    out += onepole(rng.standard_normal(len(t)), 2000) * env(t, 0.0005, 0.01) * 2
    save("plastic_knock", out)


def hook():
    dur = 0.5
    t = t_axis(dur)
    out = np.sin(2 * np.pi * 2210 * t) * env(t, 0.0005, 0.12) + 0.6 * np.sin(2 * np.pi * 3120 * t) * env(t, 0.0005, 0.08)
    out += np.sin(2 * np.pi * 5400 * t) * env(t, 0.0005, 0.03) * 0.3
    save("hook_clink", out)


def snap():
    dur = 0.8
    t = t_axis(dur)
    crack = band_noise(dur, 1500, 12000) * env(t, 0.0003, 0.03)
    out = crack / np.std(crack[:800]) * 0.9
    f = 420 * np.exp(-t / 0.3) + 120
    out += np.sin(2 * np.pi * np.cumsum(f) / SR) * env(t, 0.002, 0.25) * 0.7
    save("rope_snap", out)


def creak():
    dur = 1.0
    t = t_axis(dur)
    rate = 28 + 40 * t / dur
    ph = np.cumsum(rate) / SR
    pulses = (np.diff(np.floor(ph), prepend=0) > 0).astype(float)
    res = np.zeros_like(t)
    for f, tau in [(620, 0.01), (1350, 0.006), (240, 0.02)]:
        k = np.sin(2 * np.pi * f * t[:600]) * np.exp(-t[:600] / tau)
        res += np.convolve(pulses, k)[: len(t)]
    out = res * env(t, 0.05, 0.6)
    save("creak", out)


def cough():
    dur = 1.2
    out = np.zeros(int(SR * dur))
    for k, at in enumerate([0.0, 0.17, 0.42, 0.75]):
        tt = t_axis(0.12)
        b = onepole(rng.standard_normal(len(tt)), 900) * env(tt, 0.002, 0.03) * 6
        b += np.sin(2 * np.pi * 70 * tt) * env(tt, 0.002, 0.04)
        place(out, b * (1.0 - k * 0.2), at)
    save("engine_cough", out)


if __name__ == "__main__":
    engine("engine_low", [(95, 1.0, 0.006), (210, 0.6, 0.004), (430, 0.25, 0.002)], 0.18, 0.6)
    engine("engine_high", [(110, 0.8, 0.005), (260, 0.8, 0.004), (620, 0.5, 0.002), (1250, 0.2, 0.001)], 0.12, 1.4)
    gravel(); mud(); water(); grass(); skid(); wind(); winch()
    metal("metal_hit_1", 1.0, 0.5); metal("metal_hit_2", 0.7, 0.4); metal("metal_hit_3", 1.4, 0.7)
    heavy_crash()
    thud("thud", 62, 0.35); thud("bump_stop", 95, 0.18)
    wood(); glass(); splash("splash_big", 1.4, 1.0); splash("splash_small", 0.45, 1.6)
    bush(); clack(); cone(); hook(); snap(); creak(); cough()
    print("written", len(list(OUT.glob("*.wav"))), "files to", OUT)
