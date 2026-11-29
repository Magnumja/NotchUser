#!/usr/bin/env python3
"""Nusy's original tactile vocabulary: muted hollow taps, never speech or melody.

Standard-library-only synthesis, PCM 48 kHz / 24-bit mono. Shared timing metadata
also drives native visual reactions. No recordings or third-party samples.
"""
from pathlib import Path
import json
import math
import random
import wave

RATE = 48000
ROOT = Path(__file__).resolve().parents[1] / 'Assets/NusySounds'
IDENTITY = {
    'call': {'file': 'nusy_call.wav', 'duration': .57, 'taps': [.006, .211]},
    'complete': {'file': 'nusy_success.wav', 'duration': .75, 'taps': [.006, .159, .356]},
    'clarify': {'file': 'nusy_clarification.wav', 'duration': .70, 'taps': [.006, .332]},
}
# The same small hollow object, touched a little differently each time.
TOUCHES = {
    'call': [(278, .80, .064, .30), (306, .67, .069, .40)],
    'complete': [(278, .72, .061, .27), (290, .66, .061, .29), (328, .70, .075, .42)],
    'clarify': [(278, .72, .063, .29), (288, .67, .072, .38)],
}
MODES = [(1.0, 1.0, 1.0), (1.463, .24, .58), (2.117, .075, .35), (3.071, .012, .22)]
ROOM = [(.007, .025), (.011, .016), (.016, .009), (.023, .005)]


def render(cue):
    definition = IDENTITY[cue]
    count = round(definition['duration'] * RATE)
    signal = [0.0] * count
    for index, (onset, touch) in enumerate(zip(definition['taps'], TOUCHES[cue])):
        frequency, strength, decay, length = touch
        rng = random.Random(23171 + index * 37)
        low = slow = 0.0
        for i in range(round(length * RATE)):
            age = i / RATE
            out = round(onset * RATE) + i
            if out >= count:
                break
            attack = math.sin(min(1, age / .0045) * math.pi / 2) ** 2
            release = min(1, (length - age) / .075) ** 2
            value = 0.0
            for ratio, gain, damping in MODES:
                # A tiny questioning contour on the hesitant second touch, not a synth glide.
                contour = .35 * (1 - math.exp(-age / .025)) if cue == 'clarify' and index == 1 else 0
                phase = 2 * math.pi * frequency * ratio * age + contour * age
                value += gain * math.sin(phase) * math.exp(-age / (decay * damping))
            # A short, filtered contact excitation adds tactile definition, not background hiss.
            noise = rng.uniform(-1, 1)
            low += .17 * (noise - low)
            slow += .025 * (noise - slow)
            contact = (low - slow) * .12 * math.exp(-age / .008)
            signal[out] += (value + contact) * attack * release * strength
    reflected = signal.copy()
    for delay, gain in ROOM:
        offset = round(delay * RATE)
        for i in range(offset, count):
            reflected[i] += signal[i - offset] * gain
    # Remove sub-bass and soften the contact; the rounded impact remains immediate.
    previous = high = filtered = 0.0
    result = []
    hp = math.exp(-2 * math.pi * 110 / RATE)
    lp = 1 - math.exp(-2 * math.pi * 1800 / RATE)
    for i, value in enumerate(reflected):
        high = hp * (high + value - previous)
        previous = value
        filtered += lp * (high - filtered)
        edge = min(1, (count - 1 - i) / (RATE * .045))
        result.append(filtered * max(0, edge) ** 2)
    # Clear over music, still well below the -3 dBTP ceiling. The app keeps the user's own volume.
    peak = max(abs(value) for value in result)
    return [value / peak * .5 for value in result]


def true_peak(signal):
    """Four-times, 64-tap windowed-sinc reconstruction; no external DSP dependency."""
    peak = max(abs(value) for value in signal)
    radius = 32
    padded = [0.0] * radius + list(signal) + [0.0] * radius
    for fraction in (.25, .5, .75):
        coefficients = []
        for tap in range(-radius + 1, radius + 1):
            x = fraction - tap
            sinc = math.sin(math.pi * x) / (math.pi * x)
            window = .42 + .5 * math.cos(math.pi * x / radius) + .08 * math.cos(2 * math.pi * x / radius)
            coefficients.append(sinc * window)
        total = sum(coefficients)
        coefficients = [value / total for value in coefficients]
        bound = sum(abs(c) for c in coefficients)
        # Restrict reconstruction to places where the conservative local bound can exceed the peak.
        for i in range(len(signal)):
            start = i + 1
            segment = padded[start:start + 64]
            if max(abs(value) for value in segment) * bound <= peak:
                continue
            interpolated = sum(value * coefficient for value, coefficient in zip(segment, coefficients))
            peak = max(peak, abs(interpolated))
    return peak


def pcm24(signal):
    return b''.join(round(value * 8388607).to_bytes(3, 'little', signed=True) for value in signal)


if __name__ == '__main__':
    ROOT.mkdir(parents=True, exist_ok=True)
    for cue, definition in IDENTITY.items():
        signal = render(cue)
        with wave.open(str(ROOT / definition['file']), 'wb') as output:
            output.setnchannels(1)
            output.setsampwidth(3)
            output.setframerate(RATE)
            output.writeframes(pcm24(signal))
    (ROOT / 'nusy_sound_identity.json').write_text(json.dumps(IDENTITY, indent=2) + '\n')
    for old in ('call.wav', 'complete.wav', 'clarify.wav'):
        (ROOT / old).unlink(missing_ok=True)
    print('Generated three original Nusy tap assets: 48 kHz / 24-bit mono')
