"""Makes the alert sounds in assets/sounds/soft.

    python3 tool/make_sounds.py <folder with the samples>

Real instruments, played softly: one or two notes for a message or an arrival,
a few slow ones for a call. The samples are from VSCO 2 Community Edition by
Versilian Studios (github.com/sgossner/VSCO-2-CE), which is CC0: harp_*.wav
are Strings/Harp/KSHarp_*_mf.wav, the rest keep their names.
"""
import subprocess
import sys
from pathlib import Path

import numpy as np
from scipy.signal import butter, sosfiltfilt

RATE = 44100
OUT = Path(__file__).parent.parent / 'assets/sounds/soft'

# Samples with the pitch measured in each; how long a note rings, in seconds;
# the highest frequency kept; loudness in dB; how far up to play.
SETS = {
    'harp': ({'harp_A4': 437.9, 'harp_C5': 520.0, 'harp_E5': 654.9, 'harp_G5': 781.6}, 0.42, 2600, -21, 1),
    'marimba': ({'Marimba_hit_Outrigger_C4_loud_01': 524.5, 'Marimba_hit_Outrigger_G4_loud_01': 782.9,
                 'Marimba_hit_Outrigger_B4_loud_01': 987.8}, 0.35, 2600, -21, 1),
    'piano': ({'Player_dyn1_rr1_022': 349.6, 'Player_dyn1_rr1_024': 440.6, 'Player_dyn1_rr1_026': 556.0,
               'Player_dyn1_rr1_028': 700.2}, 0.45, 2600, -21, 1),
    'bell': ({'glock_medium_G4': 787.6, 'glock_medium_C5': 1053.6}, 0.40, 2400, -25, 1.5),
}

NOTES = {'G4': 392.0, 'A4': 440.0, 'C5': 523.3, 'D5': 587.3, 'E5': 659.3, 'G5': 784.0, 'A5': 880.0}
STEP = 0.15
TUNES = {
    'chat': ['E5 A5', 'G5', 'D5 G5', 'G5 A5'],
    'place': ['C5 E5', 'E5 C5', 'A4 E5', 'G5 D5'],
}
RINGS = ['C5 E5 G5 E5', 'A4 E5 D5 G5']
RING_STEP = 0.34


def load(name):
    raw = subprocess.run(
        ['ffmpeg', '-loglevel', 'error', '-i', Path(sys.argv[1]) / f'{name}.wav',
         '-ac', '1', '-ar', str(RATE), '-f', 'f32le', '-'], check=True, capture_output=True).stdout
    return np.frombuffer(raw, np.float32).astype(float)


def note(instrument, pitch, ring):
    samples, length, top, loud, up = SETS[instrument]
    want = NOTES[pitch] * up
    name = min(samples, key=lambda n: abs(np.log2(want / samples[n])))
    x = load(name)
    start = max(0, np.argmax(np.abs(x) > 0.1 * np.abs(x).max()) - int(0.004 * RATE))
    speed = want / samples[name]
    n = int(ring * RATE)
    x = np.interp(start + np.arange(n) * speed, np.arange(len(x)), x, right=0)
    x = sosfiltfilt(butter(2, [min(220, want * 0.6), top], 'band', fs=RATE, output='sos'), x)
    t = np.arange(n) / RATE
    # A soft start, and an end that fades instead of stopping.
    x *= np.sin(np.clip(t / 0.012, 0, 1) * np.pi / 2) ** 2
    x *= np.exp(-t / length) * np.cos(np.clip((t - ring * 0.6) / (ring * 0.4), 0, 1) * np.pi / 2) ** 2
    w = int(0.08 * RATE)
    power = np.convolve(x * x, np.ones(w) / w, 'same').max()
    x *= 10 ** (loud / 20) / np.sqrt(power)
    return x * min(1, 0.35 / np.abs(x).max())


def tune(instrument, line, step, ring):
    pitches = line.split()
    out = np.zeros(int((step * (len(pitches) - 1) + ring) * RATE) + 10)
    for i, pitch in enumerate(pitches):
        x = note(instrument, pitch, ring)
        at = int(i * step * RATE)
        out[at:at + len(x)] += x * (0.8 if i == 0 and len(pitches) > 1 else 1)
    return out


def save(name, x):
    x = np.concatenate([np.zeros(int(0.02 * RATE)), x])
    subprocess.run(
        ['ffmpeg', '-loglevel', 'error', '-y', '-f', 'f32le', '-ar', str(RATE), '-ac', '1', '-i', '-',
         '-b:a', '96k', '-map_metadata', '-1', str(OUT / f'{name}.mp3')],
        check=True, input=x.astype(np.float32).tobytes())


def main():
    OUT.mkdir(exist_ok=True)
    for instrument in SETS:
        for kind, lines in TUNES.items():
            for i, line in enumerate(lines, 1):
                save(f'{instrument}_{kind}_{i}', tune(instrument, line, STEP, 0.8))
        for i, line in enumerate(RINGS, 1):
            once = np.concatenate([tune(instrument, line, RING_STEP, 1.1), np.zeros(int(1.0 * RATE))])
            save(f'{instrument}_ring_{i}', np.concatenate([once, once]))
    save('silence', np.zeros(int(0.2 * RATE)))


main()
