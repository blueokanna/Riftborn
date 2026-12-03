"""Render Riftborn's loop and action voices as lossless stereo PCM."""

from math import cos, exp, pi, sin, tanh
from pathlib import Path
from random import Random
import wave


OUTPUT = Path(__file__).resolve().parents[1] / 'assets/descent/audio'
RATE = 48_000
LOOP = 32
TAU = 2 * pi
RNG = Random(818)
DUST = [(RNG.uniform(350, 6200), RNG.random() * TAU) for _ in range(11)]
CHORDS = ((36.71, 55.00, 73.42), (41.20, 61.74, 82.41),
          (38.89, 58.27, 77.78), (32.70, 49.00, 73.42))
SIGNALS = ((1.25, 220, -.7), (5.5, 329, .4), (11.2, 191, .7),
           (16.7, 165, -.8), (21.7, 273, -.3), (27.3, 247, .7))


def tone(pitch, t, phase=0):
    return sin(TAU * pitch * t + phase)


def envelope(t, attack, decay):
    return min(1, max(0, t) / attack) * exp(-max(0, t) * decay)


def metal(t, root, side):
    return (tone(root, t, side * .12) + .36 * tone(root * 2.71, t, side * .38)
            + .15 * tone(root * 4.13, t, -side * .5))


def dust(t, side):
    return sum(tone(f, t, phase + side * .13) for f, phase in DUST) / 4


def ambience(t, side):
    elapsed = t % 8
    bar = int(t / 8)
    blend = (1 - cos(pi * min(1, elapsed / 3.2))) / 2
    drone = 0
    for index, (older, next_) in enumerate(zip(CHORDS[bar - 1], CHORDS[bar])):
        phase = side * (.18 + index * .32) + .25 * tone(7 / LOOP, t)
        before = round(older * LOOP) / LOOP
        after = round(next_ * LOOP) / LOOP
        weight = .084 / (1 + index * .35)
        for f, level in ((before, 1 - blend), (after, blend)):
            drone += weight * level * (tone(f, t, phase) + .20 * tone(f * 3, t, -phase))
    stone = 0
    for beat, pitch, pan in SIGNALS:
        d = (t - beat) % LOOP
        if d < 4:
            tail = (1 - cos(pi * min(1, (4 - d) * 2))) / 2
            stone += .105 * (1 + side * pan * .55) * envelope(d, .065, 1.7) * tail * metal(d, pitch, side)
    vent = (tone(26.25, t, .46 * tone(9 / LOOP, t, side))
            * (.65 + .35 * tone(5 / LOOP, t)))
    return drone + stone + .045 * vent


def gate(t, side):
    strike = .42 * envelope(t, .006, 12) * metal(t, 268, side)
    sweep = tone(1, 89 * t + 330 * t * t, side * .18)
    return strike + .28 * envelope(t, .019, 6) * sweep + .09 * envelope(t, .009, 23) * dust(t, side)


def warp(t, side):
    pull = .43 * envelope(t, .015, 6) * tone(1, 318 * t - 166 * t * t, side * .55)
    d = t - .10 + side * .016
    snap = .34 * envelope(d, .008, 8.5) * metal(d, 165, side)
    return pull + snap + .19 * envelope(t, .025, 9) * dust(t, side)


def contact(t, side):
    shove = tone(1, 38 * t + 2.0 * (1 - exp(-35 * t)))
    return (.56 * envelope(t, .003, 21) * shove + .32 * envelope(t, .004, 28) * dust(t, side)
            + .22 * envelope(t, .006, 16) * metal(t, 211, side))


def foldback(t, side):
    pull = .44 * envelope(t, .026, 8) * tone(1, 227 * t - 119 * t * t, side * .47)
    d = t - .13
    return pull + .37 * envelope(d, .022, 7) * metal(d, 347, -side)


def overload(t, side):
    first = .48 * envelope(t, .008, 7.5) * tone(1, 52 * t + 1.5 * (1 - exp(-38 * t)))
    second = t - .093
    blast = .54 * envelope(second, .009, 7) * tone(1, 38 * second + 1.9 * (1 - exp(-18 * max(0, second))))
    fracture = .28 * envelope(second, .012, 9) * dust(second, -side)
    tail = .28 * envelope(t, .07, 4.1) * metal(t, 113, side)
    return first + blast + fracture + tail


def end_turn(t, side):
    return .40 * envelope(t, .016, 12) * metal(t, 142, side)


def reward(t, side):
    return sum(.28 * (1 + pan * side) * envelope(t - delay, .03, 4) * metal(t - delay, pitch, side)
               for delay, pitch, pan in ((0, 164.81, -.4), (.13, 246.94, .35), (.25, 329.63, -.1)))


def export(name, seconds, signal, looping=False):
    samples = bytearray()
    for index in range(round(seconds * RATE)):
        t = index / RATE
        tail = 1 if looping else min(1, (seconds - t) / .07)
        for side in (-1, 1):
            sample = round(tanh(signal(t, side)) * tail * 8_388_607)
            samples.extend(sample.to_bytes(3, 'little', signed=True))
    with wave.open(str(OUTPUT / f'{name}.wav'), 'wb') as stream:
        stream.setparams((2, 3, RATE, 0, 'NONE', 'not compressed'))
        stream.writeframes(samples)


if __name__ == '__main__':
    OUTPUT.mkdir(parents=True, exist_ok=True)
    export('shaft-loop', LOOP, ambience, looping=True)
    for name, seconds, signal in (
        ('gate', .66, gate), ('warp', .68, warp), ('impact', .37, contact),
        ('echo', .8, foldback), ('overload', 1.35, overload),
        ('turn', .43, end_turn), ('reward', 1.34, reward),
    ):
        export(name, seconds, signal)
