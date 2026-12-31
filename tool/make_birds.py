"""Makes the bird sounds in assets/sounds/birds.

Every sound is drawn here, note by note, so nobody else owns any of them.
Needs numpy and ffmpeg. The same seed gives the same sounds.
"""

import os
import subprocess

import numpy as np

RATE = 44100
OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "sounds", "birds")


def note(seconds, path, harmonics=(1, 0.06), loud=1.0, waver=0.004):
    """One soft whistle. [path] is its pitch in Hz over time, joined smoothly.

    It swells and fades like a breath, so that nothing startles."""
    n = int(seconds * RATE)
    t = np.linspace(0, 1, n)
    at = np.linspace(0, 1, len(path))
    pitch = np.exp(np.interp(t, at, np.log(path)))
    k = max(3, n // 4)
    pad = np.pad(pitch, k, mode="edge")
    pitch = np.convolve(pad, np.hanning(k) / np.hanning(k).sum(), "same")[k:-k]
    pitch = pitch * (1 + waver * np.sin(2 * np.pi * 5.2 * t * seconds))
    phase = 2 * np.pi * np.cumsum(pitch) / RATE
    wave = sum(a * np.sin(phase * (i + 1)) for i, a in enumerate(harmonics))
    rise = np.clip(t / 0.35, 0, 1)
    fall = np.clip((1 - t) / 0.65, 0, 1)
    return loud * wave * (0.5 - 0.5 * np.cos(np.pi * rise)) * (0.5 - 0.5 * np.cos(np.pi * fall))


def rest(seconds):
    return np.zeros(int(seconds * RATE))


def bulbul(rng, size):
    """Round, low whistles that lean into each other."""
    tunes = [
        [(1050, 1320), (1320, 1180)],
        [(1320, 1050), (990, 1180)],
        [(1180, 1400), (1180, 1050)],
        [(990, 1250), (1400, 1250)],
    ]
    notes = tunes[rng.integers(4)]
    if size != "chat":
        notes = notes + [(1180, 1050, 1110)]
    shift = rng.uniform(0.96, 1.05)
    parts = []
    for i, path in enumerate(notes):
        parts += [note(rng.uniform(0.34, 0.42), [p * shift for p in path], (1, 0.1, 0.02), 1 - 0.15 * i), rest(0.09)]
    return parts


def canary(rng, size):
    """A slow rocking between two notes, dying away."""
    low = rng.uniform(1450, 1600)
    high = low * rng.choice([1.125, 1.2])
    count = 4 if size == "chat" else 6
    parts = []
    for i in range(count):
        f = high if i % 2 else low
        parts += [note(0.2, [f * 0.985, f], (1, 0.04), 0.9 - 0.45 * i / count), rest(0.025)]
    parts += [note(0.42, [low, low * 0.97], (1, 0.04), 0.5)]
    return parts


def sparrow(rng, size):
    """Two or three small, sleepy chirps."""
    parts = []
    f = rng.uniform(1650, 1850)
    for i in range(2 if size == "chat" else 3):
        g = f * [1, 1.12, 0.94][i] * rng.uniform(0.98, 1.02)
        parts += [note(0.24, [g * 0.92, g * 1.06, g * 0.97], (1, 0.07), 0.9 - 0.12 * i), rest(rng.uniform(0.2, 0.28))]
    return parts


def dove(rng, size):
    """A slow, warm coo. The overtones carry it on a phone's small speaker."""
    f = rng.uniform(500, 560)
    voice = (1, 0.32, 0.12, 0.03)
    parts = [
        note(0.32, [f * 0.96, f * 1.02], voice, 0.7, 0.007), rest(0.07),
        note(0.62, [f * 1.04, f * 1.14, f], voice, 1, 0.007),
    ]
    if size != "chat":
        parts += [rest(0.1), note(0.5, [f, f * 0.92], voice, 0.75, 0.007)]
    return parts


def nightingale(rng, size):
    """One long whistle that grows, and a gentle turn at its end."""
    f = rng.uniform(1100, 1300)
    parts = [note(0.55, [f, f * 1.01, f * 1.04], (1, 0.05), 0.75), rest(0.06)]
    if size != "chat":
        parts += [note(0.5, [f * 1.12, f * 1.13], (1, 0.05), 0.8), rest(0.06)]
    top = f * rng.choice([1.25, 1.335])
    parts += [note(0.24, [f * 1.12, top], (1, 0.05), 0.8), rest(0.01), note(0.5, [top, f * 1.12], (1, 0.05), 0.65)]
    return parts


BIRDS = {"bulbul": bulbul, "canary": canary, "sparrow": sparrow, "dove": dove, "nightingale": nightingale}


def finish(parts, loud, tail=0.7):
    wave = np.concatenate([rest(0.03), *parts, rest(tail)])
    # As if from a tree across a quiet garden: a soft, dark echo.
    rng = np.random.default_rng(3)
    n = int(0.6 * RATE)
    room = rng.normal(0, 1, n) * np.exp(-np.linspace(0, 7, n))
    room = np.convolve(room, np.hanning(48) / np.hanning(48).sum(), "same")
    size = len(wave) + n
    echo = np.fft.irfft(np.fft.rfft(wave, size) * np.fft.rfft(room, size), size)[: len(wave)]
    echo *= 0.3 * np.abs(wave).max() / np.abs(echo).max()
    out = wave + echo
    # Nothing sharp is left above.
    spectrum = np.fft.rfft(out)
    hz = np.fft.rfftfreq(len(out), 1 / RATE)
    out = np.fft.irfft(spectrum / (1 + (hz / 3200) ** 4), len(out))
    end = int(0.15 * RATE)
    out[-end:] *= np.linspace(1, 0, end)
    return out * loud / np.abs(out).max()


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
                    parts = [*sing(rng, "place"), rest(0.7), *sing(rng, "place")]
                    save(f"{bird}_ring_{i + 1}", finish(parts, 0.6, 1.6))
                else:
                    save(f"{bird}_{kind}_{i + 1}", finish(sing(rng, kind), 0.4))
    save("silence", rest(0.2))


if __name__ == "__main__":
    main()
