"""Synthesises every item sound of the match: python3 build.py

All original, made from noise and tones, so there is nothing to license. Writes *.ogg next to this
file. Upload them to Roblox, give the universe access and put the ids into
src/client/Match/Items/SoundIds.luau (same names). Needs numpy, scipy, soundfile.
"""

from pathlib import Path

import numpy as np
import soundfile as sf
from scipy.signal import butter, sosfilt

RATE = 44100
HERE = Path(__file__).parent
rng = np.random.default_rng(7)


def t(seconds):
    return np.arange(int(seconds * RATE)) / RATE


def noise(seconds):
    return rng.standard_normal(int(seconds * RATE))


def band(x, low, high):
    if low <= 0:
        return sosfilt(butter(2, high, "low", fs=RATE, output="sos"), x)
    if high >= RATE / 2:
        return sosfilt(butter(2, low, "high", fs=RATE, output="sos"), x)
    return sosfilt(butter(2, [low, high], "band", fs=RATE, output="sos"), x)


def decay(x, seconds, attack=0.001):
    k = np.arange(len(x)) / RATE
    return x * np.minimum(k / attack, 1) * np.exp(-k * 6.9 / seconds)


def swell(x, peak=0.4, power=2.0):
    """Rises to peak (share of the length) and falls: whooshes, breaths."""
    k = np.linspace(0, 1, len(x))
    return x * np.where(k < peak, k / peak, (1 - k) / (1 - peak)) ** power


def mix(length, *parts):
    out = np.zeros(int(length * RATE))
    for at, x in parts:
        i = int(at * RATE)
        n = min(len(x), len(out) - i)
        out[i : i + n] += x[:n]
    return out


def click(freq, seconds=0.03, body=0.6):
    """A small mechanical tick: a burst of noise plus a ringing piece of metal."""
    k = t(seconds * 3)
    ring = sum(np.sin(2 * np.pi * freq * r * k + r) / (i + 1) for i, r in enumerate((1, 1.51, 2.73)))
    return decay(band(noise(seconds * 3), freq * 0.7, min(freq * 4, 16000)), seconds) + body * decay(
        ring, seconds * 1.6
    )


def metal(freqs, seconds):
    k = t(seconds * 1.2)
    out = np.zeros(len(k))
    for i, f in enumerate(freqs):
        out += np.sin(2 * np.pi * f * k + i) * np.exp(-k * 6.9 / (seconds / (1 + i * 0.35))) / (i + 1) ** 0.6
    return out


def thump(start, end, seconds):
    k = t(seconds)
    freq = end + (start - end) * np.exp(-k * 30)
    return decay(np.sin(2 * np.pi * np.cumsum(freq) / RATE), seconds)


def crush(x, drive):
    return np.tanh(x * drive)


def echo(x, tail, wet, low=300, high=2600):
    """Open forest: a smeared, dull tail with a few separate returns."""
    length = int(tail * RATE)
    wash = band(rng.standard_normal(length), low, high) * np.exp(-np.arange(length) / RATE * 6.9 / tail)
    n = len(x) + length
    size = 1 << int(np.ceil(np.log2(n)))
    out = np.fft.irfft(np.fft.rfft(x, size) * np.fft.rfft(wash, size), size)[:n]
    out *= wet * np.abs(x).max() / max(np.abs(out).max(), 1e-9)
    out[: len(x)] += x
    for at, gain in ((0.21, 0.16), (0.37, 0.1), (0.62, 0.05)):
        i = int(at * RATE)
        m = min(len(x), n - i)
        out[i : i + m] += band(x, 0, 1500)[:m] * gain
    return out


def shot(crack, boom, length, low):
    x = mix(
        length,
        (0, crush(decay(band(noise(0.12), 900, 15000), crack), 4)),
        (0.001, 1.4 * crush(decay(band(noise(0.5), 90, 1500), boom), 5)),
        (0, 1.5 * thump(190, low, boom * 1.3)),
    )
    return echo(crush(x, 1.4), 1.5, 0.3)


def rounds(count, gap, freq):
    return [(i * gap + rng.uniform(0, gap / 3), 0.5 * click(freq * rng.uniform(0.9, 1.15), 0.05, 1)) for i in range(count)]


def hiss(seconds, low, high, attack=0.03, release=0.1):
    x = band(noise(seconds), low, high)
    k = t(seconds)
    return x * np.minimum(k / attack, 1) * np.minimum((seconds - k) / release, 1)


def ripple(seconds, rate, low, high):
    """Cloth and bandage: uneven rustling."""
    k = t(seconds)
    grains = np.clip(np.interp(k, np.arange(0, seconds + 1 / rate, 1 / rate), rng.random(int(seconds * rate) + 2)[: len(np.arange(0, seconds + 1 / rate, 1 / rate))]), 0, 1) ** 3
    return band(noise(seconds), low, high) * grains


def make():
    s = {}
    s["revolver_shot"] = shot(0.05, 0.2, 0.6, 62)
    s["shotgun_shot"] = shot(0.08, 0.36, 0.9, 42)
    s["dry_fire"] = mix(0.16, (0, click(2300)), (0.035, 0.5 * click(1400)))
    s["revolver_open"] = mix(0.7, (0, click(1700, 0.04)), (0.07, 0.6 * click(900, 0.05)), (0.12, 0.25 * ripple(0.25, 90, 2500, 9000)), *[(0.3 + a, x * 0.7) for a, x in rounds(6, 0.035, 3400)])
    s["revolver_close"] = mix(0.35, (0, 0.4 * ripple(0.1, 90, 2000, 8000)), (0.08, 1.2 * click(1250, 0.06)), (0.095, thump(260, 130, 0.07)))
    s["round_in"] = mix(0.22, (0, 0.35 * ripple(0.06, 80, 2500, 9000)), (0.05, click(3100, 0.025)), (0.09, 0.7 * click(1500, 0.03)))
    s["shotgun_open"] = mix(0.6, (0, click(1200, 0.05)), (0.05, 0.4 * ripple(0.15, 70, 700, 5000)), (0.2, 1.2 * thump(210, 95, 0.12)), (0.2, 0.8 * click(700, 0.07)))
    s["shotgun_close"] = mix(0.45, (0, 0.3 * ripple(0.08, 70, 700, 5000)), (0.09, 1.5 * click(820, 0.09)), (0.09, 1.4 * thump(240, 90, 0.13)), (0.13, 0.5 * click(2100)))
    s["shell_in"] = mix(0.3, (0, 0.4 * ripple(0.08, 60, 900, 6000)), (0.08, 0.9 * thump(420, 260, 0.05)), (0.09, 0.8 * click(1050, 0.04)))
    s["equip"] = mix(0.4, (0, 0.8 * swell(ripple(0.24, 45, 500, 5500), 0.5, 1)), (0.2, 0.35 * click(1500, 0.03)))
    s["holster"] = mix(0.35, (0, 0.8 * swell(ripple(0.28, 40, 350, 3500), 0.4, 1)))
    s["hit_dirt"] = mix(0.4, (0, 1.2 * thump(170, 70, 0.1)), (0, decay(band(noise(0.35), 200, 2600), 0.14)), (0.05, 0.35 * decay(ripple(0.3, 120, 1200, 6000), 0.25)))
    s["hit_wood"] = mix(0.35, (0, crush(decay(band(noise(0.1), 700, 6000), 0.04), 3)), (0, metal((310, 520, 870), 0.12)), (0.02, 0.4 * decay(ripple(0.25, 140, 1800, 8000), 0.18)))
    s["hit_metal"] = mix(0.7, (0, crush(decay(band(noise(0.08), 1500, 14000), 0.03), 3)), (0, 0.8 * metal((1130, 1710, 2590, 3980), 0.45)))
    s["hit_stone"] = mix(0.35, (0, crush(decay(band(noise(0.15), 1200, 12000), 0.05), 3)), (0, thump(300, 140, 0.06)), (0.03, 0.4 * decay(ripple(0.25, 150, 2500, 10000), 0.2)))
    s["hit_flesh"] = mix(0.35, (0, 1.5 * thump(150, 55, 0.13)), (0, decay(band(noise(0.3), 150, 1400), 0.12)), (0.015, 0.5 * decay(band(noise(0.2), 1500, 5000), 0.05)))
    s["swing_light"] = swell(band(noise(0.24), 900, 4200), 0.45, 2.2)
    s["swing_heavy"] = swell(band(noise(0.42), 250, 1700), 0.5, 2.2)
    s["parry"] = mix(1.0, (0, crush(decay(band(noise(0.1), 900, 14000), 0.04), 4)), (0, 1.1 * metal((640, 1010, 1730, 2480, 3650), 0.8)), (0, thump(230, 90, 0.12)))
    s["shovel_break"] = mix(0.9, (0, crush(decay(band(noise(0.25), 400, 7000), 0.09), 4)), (0.04, crush(decay(band(noise(0.2), 600, 9000), 0.06), 3)), (0.1, 0.5 * metal((480, 910, 1560), 0.5)), (0.3, 0.5 * click(900, 0.06)), (0.46, 0.35 * click(1200, 0.05)))
    s["spray"] = hiss(0.85, 2600, 15000, 0.02, 0.16) + 0.25 * hiss(0.85, 600, 2500, 0.02, 0.16)
    s["shutter"] = mix(0.3, (0, 0.8 * click(2600, 0.02)), (0.03, 0.4 * swell(band(noise(0.06), 1500, 7000), 0.5, 1)), (0.09, click(1900, 0.03)), (0.0, 0.5 * decay(band(noise(0.12), 200, 1500), 0.06)))
    k = t(0.5)
    s["flash_ready"] = 0.6 * swell(np.sin(2 * np.pi * (1500 * k + 3000 * k**2)), 0.8, 1.2) + mix(0.5, (0.42, 0.3 * click(2500)))
    s["bandage"] = mix(2.0, *[(i * 0.46, swell(ripple(0.42, 55, 700, 6500), 0.5, 0.8)) for i in range(4)])
    s["trap_set"] = mix(0.9, (0, 0.5 * ripple(0.4, 28, 500, 4000)), (0.12, 0.6 * click(700, 0.06)), (0.32, 0.6 * click(760, 0.06)), (0.62, 1.2 * click(560, 0.1)), (0.62, thump(200, 80, 0.12)))
    s["trap_snap"] = mix(1.1, (0, crush(decay(band(noise(0.12), 700, 14000), 0.05), 5)), (0, 1.2 * metal((390, 720, 1240, 2050, 3300), 0.75)), (0, 1.5 * thump(260, 70, 0.16)), (0.09, 0.4 * metal((520, 1330), 0.3)))
    s["net_fall"] = mix(0.9, (0, swell(ripple(0.5, 50, 300, 3500), 0.7, 1.4)), (0.38, 1.4 * thump(140, 55, 0.18)), (0.38, decay(ripple(0.45, 80, 300, 4000), 0.4)))
    s["pin_pull"] = mix(0.35, (0, 0.6 * click(3300, 0.03)), (0.05, 0.4 * ripple(0.1, 100, 3000, 12000)), (0.14, metal((4100, 5600, 7300), 0.16) * 0.5), (0.14, 0.6 * click(2700, 0.03)))
    s["smoke_hiss"] = mix(5.0, (0, crush(decay(band(noise(0.3), 200, 5000), 0.15), 2)), (0.03, 0.8 * decay(hiss(4.9, 1200, 9000, 0.05, 1.5), 9, 0.05)), (0.03, 0.4 * decay(hiss(4.9, 200, 900, 0.1, 1.5), 9, 0.05)))
    s["radio_click"] = mix(0.16, (0, click(1500, 0.015, 0.2)), (0.02, 0.5 * hiss(0.09, 700, 3600, 0.004, 0.04)))
    # Loops: the last quarter second fades into the first.
    n = int(2.2 * RATE)
    static = band(rng.standard_normal(n), 500, 3300) * (0.55 + 0.45 * band(rng.standard_normal(n), 0, 14) / 0.02 * 0.05).clip(0.2, 1.1)
    pops = np.zeros(n)
    pops[rng.integers(0, n, 60)] = rng.uniform(-9, 9, 60)
    static = crush(0.6 * static + band(pops, 600, 4000), 1.2)
    f = int(0.2 * RATE)
    ramp = np.linspace(0, 1, f)
    static[:f] = static[:f] * ramp + static[-f:] * (1 - ramp)
    s["radio_static"] = static[:-f]
    k = t(0.8)
    boing = np.sin(2 * np.pi * (170 * k + 14 * np.sin(2 * np.pi * 19 * k) / 19)) * np.exp(-k * 7)
    s["spring_bang"] = mix(0.9, (0, crush(decay(band(noise(0.2), 250, 6000), 0.07), 4)), (0, 1.4 * thump(280, 60, 0.18)), (0.03, 0.7 * boing), (0.03, 0.25 * metal((910, 1430, 2210), 0.5)))
    k = t(3.0)
    s["ear_ring"] = (np.sin(2 * np.pi * 3950 * k) + 0.4 * np.sin(2 * np.pi * 4007 * k)) * np.minimum(k / 0.03, 1) * np.exp(-k * 1.5) * 0.5
    return s


for name, wave in make().items():
    wave = wave - wave.mean()
    if name != "radio_static":  # a loop must not fade
        edge = min(len(wave) // 4, int(0.02 * RATE))
        wave[-edge:] *= np.linspace(1, 0, edge)
    wave = 0.89 * wave / np.abs(wave).max()
    assert np.isfinite(wave).all(), name
    sf.write(HERE / f"{name}.ogg", wave.astype("float32"), RATE, format="OGG", subtype="VORBIS")
    print(f"{name}.ogg {len(wave) / RATE:.2f} s")
