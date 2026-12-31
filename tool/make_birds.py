"""Cuts the alert sounds in assets/sounds/birds out of recordings of real birds.

    python3 tool/make_birds.py <folder with the recordings>

Every recording is in the public domain (CC0 or not under copyright); they are
listed in tool/BIRDS.md. A message or an arrival is one short call. A ring is
the same call a few times, with a rest after each.
"""
import subprocess
import sys
from pathlib import Path

import numpy as np
from scipy.signal import butter, sosfiltfilt

RATE = 44100
OUT = Path(__file__).parent.parent / 'assets/sounds/birds'

# file, band kept in Hz, loudness in dB. High calls sound louder than low
# ones, so they are kept quieter.
SETS = {
    'sparrow': ('lamar.mp3', (1800, 6500), -25),
    'wren': ('lamar.mp3', (1500, 5600), -25),
    'robin': ('american_robin.mp3', (1300, 4200), -24),
    'blackbird': ('common_blackbird.mp3', (1400, 3500), -23),
    'dove': ('dove_tw.ogg', (250, 1500), -18),
}
WHITE_WINGED = ('lamar.mp3', (350, 1700), -18)

# Each tune is one or two pieces of its recording, as (start, end) in seconds.
# Two pieces are joined with a short rest: a dove leaves a long one.
TUNES = {
    'sparrow': {
        'chat': [[(40.22, 40.54), (40.57, 40.88)], [(38.34, 38.72)],
                 [(41.28, 41.56), (41.60, 41.87)], [(38.90, 39.25)]],
        'place': [[(39.84, 40.14), (40.22, 40.54)], [(40.93, 41.24), (41.28, 41.56)],
                  [(38.34, 38.72), (38.90, 39.25)], [(40.57, 40.88), (40.93, 41.24)]],
    },
    'wren': {
        'chat': [[(28.18, 28.51)], [(26.19, 26.66)], [(24.32, 24.64)], [(28.83, 29.13)]],
        'place': [[(28.18, 28.83)], [(26.50, 27.30)], [(24.32, 24.92)], [(28.83, 29.48)]],
    },
    'robin': {
        'chat': [[(2.95, 3.36)], [(3.60, 3.98)], [(20.05, 20.47)], [(9.12, 9.50)]],
        'place': [[(14.94, 15.48)], [(0.17, 0.58)], [(19.40, 19.78)], [(2.95, 3.98)]],
    },
    'blackbird': {
        'chat': [[(12.62, 13.36)], [(17.14, 17.62)], [(7.42, 7.97)], [(1.02, 1.52)]],
        'place': [[(3.36, 4.14)], [(20.28, 20.98)], [(0.30, 0.98)], [(21.66, 22.38)]],
    },
    'dove': {
        'chat': [[(1.36, 1.80), (2.14, 2.62)], ['ww', (31.60, 32.36)],
                 [(4.59, 5.02), (5.34, 5.82)], ['ww', (32.50, 33.06)]],
        'place': [[(7.82, 8.25), (8.60, 9.08)], [(11.03, 11.46), (11.81, 12.29)],
                  [(14.49, 14.94), (15.27, 15.75)], [(0.14, 0.72)]],
    },
}


def load(path):
    raw = subprocess.run(
        ['ffmpeg', '-loglevel', 'error', '-i', path, '-ac', '1', '-ar', str(RATE), '-f', 'f32le', '-'],
        check=True, capture_output=True).stdout
    return np.frombuffer(raw, np.float32).astype(float)


def quiet_noise(x):
    """Takes the steady hiss out, learned from the quietest tenth."""
    n, hop = 1024, 256
    w = np.hanning(n)
    pad = np.pad(x, (n, n))
    at = range(0, len(pad) - n, hop)
    spec = np.array([np.fft.rfft(pad[i:i + n] * w) for i in at])
    size = np.abs(spec)
    floor = np.percentile(size, 10, axis=0)
    gain = np.clip(1 - 2.5 * floor / (size + 1e-12), 0.08, 1)
    out = np.zeros(len(pad))
    weight = np.zeros(len(pad)) + 1e-9
    for i, s in zip(at, spec * gain):
        out[i:i + n] += np.fft.irfft(s, n) * w
        weight[i:i + n] += w * w
    return (out / weight)[n:n + len(x)]


def cut(source, piece):
    path, (low, high), _ = source
    start, end = piece
    around = 0.6
    first = max(0, start - around)
    x = load_once(path)[int(first * RATE):int((end + around) * RATE)]
    x = quiet_noise(sosfiltfilt(butter(4, [low, high], 'band', fs=RATE, output='sos'), x))
    x = x[int((start - first) * RATE):int((end - first) * RATE)]
    rise, fall = int(0.015 * RATE), int(min(0.09, (end - start) / 4) * RATE)
    x[:rise] *= np.sin(np.linspace(0, np.pi / 2, rise)) ** 2
    x[-fall:] *= np.cos(np.linspace(0, np.pi / 2, fall)) ** 2
    return x


_loaded = {}


def load_once(name):
    if name not in _loaded:
        _loaded[name] = load(Path(sys.argv[1]) / name)
    return _loaded[name]


def level(x, db):
    n = int(0.05 * RATE)
    power = np.convolve(x * x, np.ones(n) / n, 'same')
    x = x * 10 ** (db / 20) / np.sqrt(power.max())
    return x * min(1, 0.5 / np.abs(x).max())


def tune(bird, pieces):
    source = SETS[bird]
    if pieces[0] == 'ww':
        source, pieces = WHITE_WINGED, pieces[1:]
    parts = []
    for piece in pieces:
        if parts:
            parts.append(np.zeros(int(0.05 * RATE)))
        parts.append(level(cut(source, piece), source[2]))
    return np.concatenate(parts)


def rest(seconds):
    return np.zeros(int(seconds * RATE))


def save(name, x):
    x = np.concatenate([rest(0.03), x, rest(0.12)])
    subprocess.run(
        ['ffmpeg', '-loglevel', 'error', '-y', '-f', 'f32le', '-ar', str(RATE), '-ac', '1', '-i', '-',
         '-b:a', '96k', '-map_metadata', '-1', str(OUT / f'{name}.mp3')],
        check=True, input=x.astype(np.float32).tobytes())


def main():
    for bird, kinds in TUNES.items():
        for kind, tunes in kinds.items():
            for i, pieces in enumerate(tunes, 1):
                save(f'{bird}_{kind}_{i}', tune(bird, pieces))
        for i in (1, 2):
            a, b = (tune(bird, kinds['place'][n]) for n in (2 * i - 2, 2 * i - 1))
            save(f'{bird}_ring_{i}', np.concatenate([a, rest(0.7), b, rest(1.4), a, rest(0.7), b, rest(1.2)]))


main()
