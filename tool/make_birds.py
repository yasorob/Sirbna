"""Makes the bird sounds in assets/sounds/birds.

Every sound is drawn here, note by note, so nobody else owns any of them.
Needs numpy and ffmpeg. The same seed gives the same sounds.
"""

import os
import subprocess

import numpy as np

RATE = 44100
OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "sounds", "birds")


def note(seconds, path, harmonics=(1, 0.18, 0.05), wobble=(0, 0), attack=0.12, breath=0.0, rng=None):
    """One whistle. [path] is its pitch in Hz over time, joined smoothly."""
    n = int(seconds * RATE)
    t = np.linspace(0, 1, n)
    at = np.linspace(0, 1, len(path))
    pitch = np.exp(np.interp(t, at, np.log(path)))
    # Round the corners, as a throat does.
    k = max(3, n // 12)
    pad = np.pad(pitch, k, mode="edge")
    pitch = np.convolve(pad, np.hanning(k) / np.hanning(k).sum(), "same")[k:-k]
    rate, depth = wobble
    pitch = pitch * (1 + depth * np.sin(2 * np.pi * rate * t * seconds))
    phase = 2 * np.pi * np.cumsum(pitch) / RATE
    wave = sum(a * np.sin(phase * (i + 1)) for i, a in enumerate(harmonics))
    if breath:
        noise = rng.normal(0, 1, n)
        wave = wave + breath * np.convolve(noise, [0.5, -0.5], "same")
    rise = np.clip(t / attack, 0, 1)
    fall = np.clip((1 - t) / 0.45, 0, 1)
    return wave * np.sin(rise * np.pi / 2) ** 2 * np.sin(fall * np.pi / 2) ** 1.5


def rest(seconds):
    return np.zeros(int(seconds * RATE))


def bulbul(rng, size):
    """Low, round and bubbling."""
    tunes = [
        [(1900, 2500), (2300, 1750), (2100, 2700, 2250)],
        [(2400, 1800), (1900, 2350), (2600, 2000), (1800, 2200)],
        [(1750, 2100), (2050, 2550), (2500, 2050, 2300)],
        [(2200, 2650, 2100), (1850, 2250), (2450, 1900)],
    ]
    parts = []
    for path in tunes[rng.integers(4)][: 3 if size == "chat" else 4]:
        shift = rng.uniform(0.95, 1.06)
        parts += [note(rng.uniform(0.1, 0.16), [p * shift for p in path], (1, 0.3, 0.12, 0.04)), rest(rng.uniform(0.025, 0.055))]
    return parts


def canary(rng, size):
    """A quick trill that rolls up or down."""
    base = rng.uniform(3000, 3700)
    count = 7 if size == "chat" else 13
    lean = rng.choice([-1, 1]) * rng.uniform(0.012, 0.028)
    parts = [note(0.12, [base * 0.85, base * 1.1], (1, 0.1)), rest(0.04)]
    for i in range(count):
        f = base * (1 + lean * i)
        parts += [note(0.045, [f * 1.16, f * 0.9], (1, 0.12), attack=0.2) * (0.55 + 0.45 * np.sin(np.pi * (i + 1) / (count + 1))), rest(0.018)]
    parts += [rest(0.03), note(0.17, [base * 1.2, base * 0.95, base * 1.05], (1, 0.1))]
    return parts


def sparrow(rng, size):
    """Short, bright cheeps."""
    parts = []
    for _ in range(int(rng.integers(2, 4)) if size == "chat" else int(rng.integers(4, 6))):
        f = rng.uniform(3300, 4300)
        parts += [note(rng.uniform(0.06, 0.095), [f * 0.8, f * 1.15, f * 0.86], (1, 0.35, 0.16, 0.06), breath=0.03, rng=rng) * rng.uniform(0.75, 1), rest(rng.uniform(0.07, 0.15))]
    return parts


def dove(rng, size):
    """A soft coo. The overtones carry it on a phone's small speaker."""
    f = rng.uniform(560, 640)
    voice = (1, 0.55, 0.3, 0.14, 0.06)
    parts = [
        note(0.16, [f * 0.94, f * 1.04], voice, (26, 0.018), 0.25), rest(0.05),
        note(0.36, [f * 1.05, f * 1.22, f], voice, (24, 0.022), 0.25), rest(0.07),
        note(0.26, [f * 1.02, f * 0.9], voice, (22, 0.018), 0.25),
    ]
    if size != "chat":
        parts += [rest(0.07), note(0.24, [f, f * 0.88], voice, (22, 0.018), 0.25), rest(0.06), note(0.3, [f * 1.06, f * 0.86], voice, (22, 0.02), 0.25)]
    return parts


def nightingale(rng, size):
    """Slow whistles that grow, then a flourish."""
    f = rng.uniform(2000, 2500)
    parts = []
    for i in range(2 if size == "chat" else 4):
        parts += [note(0.13, [f, f * 1.05, f], (1, 0.14, 0.04), attack=0.3) * (0.45 + 0.18 * i), rest(0.05)]
    g = f * rng.uniform(1.25, 1.5)
    for i in range(5 if size == "chat" else 9):
        up = i % 2 == 0
        parts += [note(0.05, [g * (0.8 if up else 1.2), g * (1.2 if up else 0.85)], (1, 0.2, 0.05), attack=0.2), rest(0.012)]
    parts += [rest(0.02), note(0.2, [g * 1.05, g * 1.35, g * 0.95], (1, 0.14))]
    return parts


BIRDS = {"bulbul": bulbul, "canary": canary, "sparrow": sparrow, "dove": dove, "nightingale": nightingale}


def finish(parts, tail=0.22):
    wave = np.concatenate([rest(0.012), *parts, rest(tail)])
    # A little open air around it.
    out = wave.copy()
    for delay, gain in ((0.031, 0.16), (0.053, 0.1), (0.083, 0.07), (0.127, 0.04)):
        d = int(delay * RATE)
        out[d:] += gain * wave[:-d]
    # Bring all birds to about the same loudness, without clipping.
    loud = np.sqrt(np.mean(out[np.abs(out) > 0.02] ** 2))
    out = out * (0.3 / loud)
    return np.tanh(out * 1.05) * 0.86


def save(name, wave):
    raw = (np.clip(wave, -1, 1) * 32767).astype("<i2").tobytes()
    subprocess.run(
        ["ffmpeg", "-y", "-loglevel", "error", "-f", "s16le", "-ar", str(RATE), "-ac", "1", "-i", "-",
         "-map_metadata", "-1", "-c:a", "libmp3lame", "-b:a", "64k", os.path.join(OUT, name + ".mp3")],
        input=raw, check=True,
    )


def main():
    os.makedirs(OUT, exist_ok=True)
    for b, (bird, sing) in enumerate(BIRDS.items()):
        for k, (kind, count) in enumerate((("chat", 4), ("place", 4), ("ring", 2))):
            for i in range(count):
                rng = np.random.default_rng([b, k, i, 7])
                if kind == "ring":
                    # Two calls and a pause. It is played in a loop.
                    parts = [*sing(rng, "place"), rest(0.3), *sing(rng, "place")]
                    save(f"{bird}_ring_{i + 1}", finish(parts, 1.1))
                else:
                    save(f"{bird}_{kind}_{i + 1}", finish(sing(rng, kind)))
    save("silence", rest(0.2))


if __name__ == "__main__":
    main()
