"""Synthesize the mine's ambient loop and action sounds as bundled PCM WAVs."""

from array import array
from math import cos, exp, pi, sin, tanh
from pathlib import Path
from random import Random
import wave


OUTPUT = Path(__file__).resolve().parents[1] / 'assets' / 'descent' / 'audio'
RATE = 24000
TAU = 2 * pi
random = Random(818)


def export(name, seconds, signal, channels=1):
    samples = array('h')
    for index in range(round(seconds * RATE)):
        t = index / RATE
        for channel in range(channels):
            samples.append(round(tanh(signal(t, channel)) * 32760))
    with wave.open(str(OUTPUT / f'{name}.wav'), 'wb') as stream:
        stream.setparams((channels, 2, RATE, 0, 'NONE', 'not compressed'))
        stream.writeframes(samples.tobytes())


def bow(t, pitch, phase):
    f = TAU * pitch * t + phase + .52 * sin(TAU * .243 * t)
    return sin(f) + .26 * sin(2 * f + .8) + .15 * sin(3 * f + .2)


def ambience(t, channel):
    chord_length = 7.2
    chords = ((41.20, 61.74, 82.41), (38.89, 58.27, 92.50),
              (36.71, 55.00, 73.42), (38.89, 58.27, 77.78))
    elapsed = t % chord_length
    bar = int(t / chord_length) % 4
    blend = (1 - cos(pi * min(1, elapsed / 2))) / 2
    side = -1 if channel == 0 else 1
    drone = 0
    for note in range(3):
        phase = side * (.08 + note * .21)
        drone += (.067 - note * .016) * (
            bow(t, chords[bar - 1][note], phase) * (1 - blend)
            + bow(t, chords[bar][note], phase) * blend
        )
    knocks = 0
    for beat, pitch, pan in ((1.15, 191, -.4), (4.28, 138, .2), (10.88, 173, .7),
                             (15.05, 162, -.7), (20.17, 212, .4), (25.30, 129, -.2)):
        d = t - beat
        if 0 < d < 3:
            envelope = min(1, 45*d) * exp(-2.0*d)
            knocks += .093 * (1+side*pan/2) * envelope * (sin(TAU*pitch*d) + .35*sin(TAU*pitch*2.73*d))
    fan = .056 * sin(TAU * 26.4 * t + .48 * cos(t * 1.3)) * (.57 + .42*cos(TAU*.27*t))
    fade = min(1, t / .45, (28.8 - t) / .80)
    return (drone + knocks + fan) * fade


def portal(t, _):
    envelope = min(1, t * 55) * exp(-6.7 * t)
    ripple = 101*t + 88*t*t + 3.1*sin(t * 11)
    return .49 * envelope * (sin(TAU * ripple) + .27 * sin(TAU * ripple * 1.5))


def contact(t, _):
    noise = random.uniform(-1, 1)
    return .39 * (exp(-52*t) * noise + exp(-17*t) * sin(TAU*(64*t + 2*(1-exp(-30*t)))))


def foldback(t, channel):
    side = -1 if channel == 0 else 1
    reveal = min(1, 55 * t) * exp(-8 * t)
    signal = sin(TAU * (230 * t - 156 * t * t) + side * .28)
    release = max(0, t - .13)
    strike = min(1, 100 * release) * exp(-9 * release)
    ring = sin(TAU * 347 * release) + .38 * sin(TAU * 552 * release + side * .33)
    return .25 * reveal * signal + .28 * strike * ring


def end_turn(t, _):
    return .27 * min(1, 75*t) * exp(-10.2*t) * (sin(TAU*(118*t-49*t*t)) + .31 * sin(TAU*213*t))


def reward(t, _):
    return sum(.21 * min(1, 45*d) * exp(-4.8*d) * sin(TAU*pitch*d)
               for delay, pitch in ((0, 164.81), (.11, 246.94), (.24, 329.63)) if (d := t-delay) > 0)


OUTPUT.mkdir(parents=True, exist_ok=True)
export('shaft-loop', 28.8, ambience, channels=2)
export('gate', .53, portal)
export('echo', .64, foldback, channels=2)
export('impact', .30, contact)
export('turn', .41, end_turn)
export('reward', .95, reward)
