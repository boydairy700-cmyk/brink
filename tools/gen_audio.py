import numpy as np
import wave, os, sys

SR = 44100
OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "audio")
os.makedirs(OUT, exist_ok=True)
rng = np.random.default_rng(7)


def t_axis(dur):
    return np.arange(int(SR * dur)) / SR


def env(dur, attack=0.002, tau=0.1):
    t = t_axis(dur)
    a = np.clip(t / max(attack, 1e-6), 0, 1)
    return a * np.exp(-t / tau)


def lowpass(x, cutoff, sr=SR):
    # one-pole, cutoff may be scalar or array
    if np.isscalar(cutoff):
        a = np.exp(-2 * np.pi * cutoff / sr)
        y = np.empty_like(x)
        acc = 0.0
        for i in range(len(x)):
            acc = (1 - a) * x[i] + a * acc
            y[i] = acc
        return y
    y = np.empty_like(x)
    acc = 0.0
    for i in range(len(x)):
        a = np.exp(-2 * np.pi * cutoff[i] / sr)
        acc = (1 - a) * x[i] + a * acc
        y[i] = acc
    return y


def highpass(x, cutoff, sr=SR):
    return x - lowpass(x, cutoff, sr)


def noise(dur):
    return rng.standard_normal(int(SR * dur))


def norm(x, peak=0.85):
    m = np.max(np.abs(x))
    if m < 1e-9:
        return x
    return x / m * peak


def soft(x, drive=1.5):
    return np.tanh(x * drive) / np.tanh(drive)


def save(name, x, peak=0.9):
    x = norm(x, peak)
    data = (np.clip(x, -1, 1) * 32767).astype(np.int16)
    path = os.path.join(OUT, name + ".wav")
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(data.tobytes())
    print(name, len(data) / SR, "s")


# --- graze: sharp, dangerous, short -----------------------------------------
d = 0.20
n = noise(d)
hp = highpass(n, 2200)
body = hp * env(d, 0.0008, 0.028)
t = t_axis(d)
chirp = np.sin(2 * np.pi * (2400 * t - 900 * t * t / d)) * env(d, 0.0008, 0.030) * 0.55
click = np.zeros(int(SR * d))
for off, f in ((0.0, 3300.0), (0.009, 4600.0)):
    i = int(SR * off)
    seg = np.sin(2 * np.pi * f * t_axis(0.006)) * env(0.006, 0.0002, 0.0018)
    click[i:i + len(seg)] += seg
air = lowpass(noise(d), 900) * env(d, 0.004, 0.075) * 0.5
save("graze", soft(body * 1.0 + chirp + click * 0.8 + air, 1.8), 0.85)

# --- slow: the world dropping away ------------------------------------------
d = 0.62
t = t_axis(d)
cut = 5200 * np.exp(-t / 0.16) + 180
sweep = lowpass(noise(d), cut) * env(d, 0.02, 0.22)
sub = np.sin(2 * np.pi * (150 * t - 55 * t * t / d)) * env(d, 0.01, 0.28) * 0.8
save("slow", soft(sweep * 1.3 + sub, 1.2), 0.55)

# --- death ------------------------------------------------------------------
d = 1.3
t = t_axis(d)
sub = np.sin(2 * np.pi * (120 * np.exp(-t / 0.30) * t + 34 * t)) * env(d, 0.002, 0.34)
crack = highpass(noise(d), 1400) * env(d, 0.0006, 0.06)
ring = (np.sin(2 * np.pi * 1180 * t) * 0.5 + np.sin(2 * np.pi * 1725 * t) * 0.35) * env(d, 0.001, 0.13)
grind = lowpass(noise(d), 400) * env(d, 0.01, 0.10) * 0.6
save("death", soft(sub * 1.2 + crack * 0.9 + ring * 0.6 + grind, 1.6), 0.92)

# --- start ------------------------------------------------------------------
d = 0.45
t = t_axis(d)
rise = np.sin(2 * np.pi * (300 * t + 620 * t * t / d)) * env(d, 0.02, 0.20)
air = highpass(noise(d), 1800) * env(d, 0.02, 0.12) * 0.35
save("start", soft(rise + air, 1.1), 0.6)

# --- ui click ---------------------------------------------------------------
d = 0.07
t = t_axis(d)
c = np.sin(2 * np.pi * 1750 * t) * env(d, 0.0004, 0.008)
c += highpass(noise(d), 3000) * env(d, 0.0004, 0.004) * 0.6
save("ui", c, 0.5)

# --- wind loop (seamless 4 s) ----------------------------------------------
d = 4.6
t = t_axis(d)
brown = np.cumsum(noise(d))
brown = highpass(brown, 40)
brown = lowpass(brown, 520)
hiss = lowpass(highpass(noise(d), 2500), 7000)
mod = 0.75 + 0.25 * np.sin(2 * np.pi * 0.5 * t) * np.sin(2 * np.pi * 0.25 * t + 1.0)
x = brown * 0.9 + hiss * 0.10
x = x * mod
# crossfade tail into head for a seamless loop
L = int(SR * 4.0)
xf = int(SR * 0.35)
y = x[:L].copy()
tail = x[L:L + xf]
fade = np.linspace(0, 1, xf)
y[:xf] = y[:xf] * fade + tail * (1 - fade)
save("wind", y, 0.55)
print("done ->", OUT)
