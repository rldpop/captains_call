#!/usr/bin/env python3
"""Builds the game's sound effects in assets/sounds/ from code: no recordings, no licences.

    python tool/make_sounds.py

Each sound is timed to the animation it plays with:
  six.wav      lib/effects.dart, _SixPainter (1 s): the bat crack at 0 s, the ball flies off until
               0.45 s, the SIX banners are in by 0.5 s, then the crowd roars
  wicket.wav   lib/effects.dart, _StumpsPainter (1.7 s): the ball hits the stumps at 0.29 s
  fifty.wav    lib/milestone_popup.dart (1.5 s): the number counts up for 0.45 s, the ring closes at 0.53 s
  century.wav  the same card for 100, 150, 200…: higher and longer
  win.wav, lose.wav, tie.wav   lib/result_fx.dart: VICTORY pops at 0.42 s, DEFEAT lands at 0.40 s,
               the tied scores land at 0.16 s and 0.42 s and MATCH TIED shows at 0.64 s

Plain Python, no packages. Each sound has a fixed seed, so every run writes the same files.
Any file can be swapped for a recording with the same name.
"""
import math
import os
import random
import struct
import wave

SR = 22050  # Hz: enough for short effects, and it keeps the files small
TAU = 2 * math.pi
OUT_DIR = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'assets', 'sounds'))


# ─────────────────────────────── building blocks ───────────────────────────────

def silence(sec):
    return [0.0] * int(round(sec * SR))


def mix(dst, src, at=0.0, gain=1.0):
    """Adds src into dst, starting `at` seconds in."""
    i0 = int(round(at * SR))
    for i in range(min(len(src), len(dst) - i0)):
        dst[i0 + i] += src[i] * gain
    return dst


def pk(x, peak=1.0):
    """Scales x so its loudest sample is `peak`."""
    m = max(abs(v) for v in x) or 1.0
    return [v * peak / m for v in x]


def interp(pts, t):
    """Value at t of the line through (seconds, value) points."""
    if t <= pts[0][0]:
        return pts[0][1]
    for (t0, v0), (t1, v1) in zip(pts, pts[1:]):
        if t <= t1:
            return v1 if t1 <= t0 else v0 + (v1 - v0) * (t - t0) / (t1 - t0)
    return pts[-1][1]


def curve(pts, n):
    """An envelope n samples long through (seconds, level) points."""
    return [interp(pts, i / SR) for i in range(n)]


def white(n, rng):
    return [rng.uniform(-1.0, 1.0) for _ in range(n)]


def _coefs(kind, f0, q):
    f0 = min(max(f0, 10.0), 0.45 * SR)
    w = TAU * f0 / SR
    cw, al = math.cos(w), math.sin(w) / (2 * q)
    if kind == 'lp':
        b0, b1, b2 = (1 - cw) / 2, 1 - cw, (1 - cw) / 2
    elif kind == 'hp':
        b0, b1, b2 = (1 + cw) / 2, -(1 + cw), (1 + cw) / 2
    else:  # 'bp': 0 dB at the centre frequency
        b0, b1, b2 = al, 0.0, -al
    a0 = 1 + al
    return b0 / a0, b1 / a0, b2 / a0, -2 * cw / a0, (1 - al) / a0


def filt(x, kind, f0, q=0.707):
    """Biquad low-pass ('lp'), high-pass ('hp') or band-pass ('bp').
    f0 is in Hz, or a function of time in seconds (a sweep), updated every 32 samples."""
    sweep = f0 if callable(f0) else None
    b0, b1, b2, a1, a2 = _coefs(kind, sweep(0.0) if sweep else f0, q)
    y = [0.0] * len(x)
    x1 = x2 = y1 = y2 = 0.0
    for i, v in enumerate(x):
        if sweep and i % 32 == 0:
            b0, b1, b2, a1, a2 = _coefs(kind, sweep(i / SR), q)
        o = b0 * v + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2
        x2, x1, y2, y1 = x1, v, y1, o
        y[i] = o
    return y


def wobble(n, rng, hz):
    """A slow random drift between -1 and 1: the swell and sway of a crowd."""
    a = math.exp(-TAU * hz / SR)
    s, out = 0.0, [0.0] * n
    for i in range(n):
        s = a * s + (1 - a) * rng.gauss(0, 1)
        out[i] = s
    m = max(abs(v) for v in out) or 1.0
    return [v / m for v in out]


# ─────────────────────────────── instruments ───────────────────────────────

def modes(spec, dur, attack=0.0006):
    """Something struck: damped sine modes, each (Hz, decay seconds, level)."""
    n = int(dur * SR)
    out = [0.0] * n
    for f, d, a in spec:
        if f >= 0.45 * SR:
            continue
        w, k, g = TAU * f / SR, math.exp(-1.0 / (d * SR)), a
        for i in range(n):
            out[i] += g * math.sin(w * i)
            g *= k
            if g < 1e-4 * a:
                break
    na = max(1, int(attack * SR))
    for i in range(min(na, n)):
        out[i] *= i / na
    return out


def burst(dur, tau, rng, f0, q, kind='bp'):
    """A short filtered noise hit."""
    x = [rng.uniform(-1, 1) * math.exp(-i / (tau * SR)) for i in range(int(dur * SR))]
    return filt(x, kind, f0, q)


def drum(f0, dur, tau, rng, drop=1.25, overtones=1.0, click=0.35, click_hz=900):
    """A drum, or something heavy landing: membrane modes that start `drop` times sharp and settle, plus a
    skin slap. The overtones and a little grit let it carry on phone speakers, which can't play deep bass."""
    n = int(dur * SR)
    out = [0.0] * n
    for ratio, amp, dec in ((1.0, 1.0, 1.0), (1.59, 0.55, 0.55), (2.14, 0.4, 0.4), (2.65, 0.28, 0.3), (3.16, 0.2, 0.22)):
        amp = amp if ratio == 1.0 else amp * overtones
        ph = 0.0
        for i in range(n):
            t = i / SR
            g = amp * math.exp(-t / (tau * dec))
            if g < 1e-4:
                break
            ph += TAU * f0 * ratio * (1 + (drop - 1) * math.exp(-t / 0.04)) / SR
            out[i] += g * math.sin(ph)
    for i in range(min(n, int(0.002 * SR))):
        out[i] *= i / (0.002 * SR)
    if click:
        mix(out, pk(burst(0.05, 0.008, rng, click_hz, 0.8)), 0, click)
    return [math.tanh(1.5 * v) for v in out]


def bell(f, dur, tau=0.5, bright=1.0):
    """A glockenspiel bar: partials 1, 2.76, 5.40 and 8.93, the higher ones dying faster."""
    return modes([
        (f, tau, 1.0),
        (f * 2.0, tau * 0.45, 0.18),
        (f * 2.76, tau * 0.3, 0.32 * bright),
        (f * 5.40, tau * 0.16, 0.16 * bright),
        (f * 8.93, tau * 0.09, 0.07 * bright),
    ], dur, attack=0.0015)


def mallet(f, dur, tau=0.35):
    """A marimba bar (fundamental and its tuned 4x partial): warmth under the bells."""
    return modes([(f, tau, 1.0), (f * 4.0, tau * 0.2, 0.25), (f * 10.0, tau * 0.06, 0.05)], dur, attack=0.004)


def tone(f, dur, harm, rng, attack=0.02, release=0.15, vib=(0.0, 0.0, 0.25), scoop=0.0,
         bright=None, swell=None, detune=0.0):
    """A held note built from harmonics (levels of harmonics 1, 2, 3…), `dur` seconds plus the release.
    vib: (Hz, cents, start seconds). scoop: starts this many cents flat and slides up, as brass does.
    bright: loud notes get brighter, as brass does. swell: (seconds, level) points over the note."""
    n = int((dur + release) * SR)
    na, nd, nr = max(1, int(attack * SR)), int(dur * SR), max(1, int(release * SR))
    base = f * 2 ** (detune / 1200)
    hz, depth, vstart = vib
    nh = len(harm)
    w = list(harm)
    ph = rng.random() * TAU
    out = [0.0] * n
    for i in range(n):
        t = i / SR
        lv = i / na if i < na else (1.0 if i < nd else max(0.0, 1.0 - (i - nd) / nr))
        if swell:
            lv *= interp(swell, t)
        cents = -scoop * math.exp(-t / 0.03) if scoop else 0.0
        if depth and t > vstart:
            cents += depth * min(1.0, (t - vstart) / 0.25) * math.sin(TAU * hz * (t - vstart))
        fr = base * 2 ** (cents / 1200)
        ph += TAU * fr / SR
        if bright is not None and i % 64 == 0:
            w = [harm[k] * math.exp(-k / (1 + bright * lv)) for k in range(nh)]
        s = 0.0
        for k in range(nh):
            if fr * (k + 1) >= 0.45 * SR:
                break
            s += w[k] * math.sin(ph * (k + 1))
        out[i] = s * lv
    return out


BRASS = (1.0, 0.9, 0.75, 0.62, 0.5, 0.4, 0.32, 0.25, 0.2, 0.15, 0.11, 0.08)
HORN = (1.0, 0.5, 0.28, 0.15, 0.08, 0.05)  # mellow: a muted horn or a cello


def brass(f, dur, rng, release=0.12, swell=None, vib=(5.5, 10, 0.25)):
    """Two trumpets a few cents apart: scoop up into the note, brighter as it gets louder."""
    a = tone(f, dur, BRASS, rng, attack=0.025, release=release, scoop=40, bright=6.0, swell=swell, detune=-5, vib=vib)
    b = tone(f, dur, BRASS, rng, attack=0.025, release=release, scoop=40, bright=6.0, swell=swell, detune=5, vib=vib)
    return pk([x + y for x, y in zip(a, b)])


def whoosh(dur, f_from, f_to, shape, rng, q=1.3):
    """Air rushing past: noise through a band-pass that sweeps from f_from to f_to."""
    n = int(dur * SR)
    y = filt(white(n, rng), 'bp', lambda t: f_from * (f_to / f_from) ** min(1.0, t / dur), q)
    e = curve(shape, n)
    return [y[i] * e[i] for i in range(n)]


def crash(dur, tau, rng):
    """A cymbal: bright noise with a long decay."""
    n = int(dur * SR)
    x = [rng.uniform(-1, 1) * math.exp(-i / (tau * SR)) * min(1.0, i / (0.002 * SR)) for i in range(n)]
    a, b = filt(x, 'hp', 4200, 0.7), filt(x, 'bp', 6800, 1.2)
    return [a[i] * 0.7 + b[i] * 0.6 for i in range(n)]


VOWELS = {
    'a': ((760, 7, 1.0), (1250, 9, 0.55), (2600, 12, 0.25)),  # "yeah!" / "aah"
    'o': ((480, 6, 1.0), (850, 8, 0.6), (2500, 12, 0.15)),  # "ohh!"
}


def crowd(dur, shape, rng, vowel='a', voices=26, pitch=(150, 340), glide=(0.05, 0.25), spread=0.12):
    """A stadium crowd: a noise roar plus many voices through vowel formants.
    shape: (seconds, level) points. glide: each voice rises in pitch as it comes in, like a shout.
    spread: the voices come in over this many seconds."""
    n = int(dur * SR)
    lvl, sway = curve(shape, n), wobble(n, rng, 3.0)
    w = white(n, rng)
    lo, hi = filt(w, 'bp', 550, 0.6), filt(w, 'bp', 1400, 0.8)
    roar = filt([lo[i] + 0.55 * hi[i] for i in range(n)], 'lp', 3400)
    v = [0.0] * n
    for _ in range(voices):
        f0, g0 = rng.uniform(*pitch), rng.uniform(*glide)
        start = int(rng.uniform(0, spread) * SR)
        vr, vd, amp, ph = rng.uniform(4.5, 7.0), rng.uniform(0.006, 0.02), rng.uniform(0.35, 1.0), rng.random()
        life = rng.uniform(0.6, 1.0) * (n - start)  # some voices tail off early
        for i in range(start, n):
            k = i - start
            t = k / SR
            ph += f0 * (1 + g0 * (1 - math.exp(-t / 0.09))) * (1 + vd * math.sin(TAU * vr * t)) / SR
            ph -= int(ph)
            e = min(1.0, t / 0.04)
            if k > life:
                e *= 1 - (k - life) / (0.15 * SR)
                if e <= 0:
                    break
            v[i] += (2 * ph - 1) * amp * e  # a sawtooth: a voice before the mouth shapes it
    said = [0.0] * n
    for fc, q, g in VOWELS[vowel]:
        y = filt(v, 'bp', fc, q)
        for i in range(n):
            said[i] += g * y[i]
    rr = math.sqrt(sum(s * s for s in roar) / n) or 1.0
    rv = math.sqrt(sum(s * s for s in said) / n) or 1.0
    return [(roar[i] / rr + 0.6 * said[i] / rv) * lvl[i] * (1 + 0.18 * sway[i]) for i in range(n)]


def applause(dur, rate, level, rng):
    """Hand claps at random: rate is (seconds, claps per second) points, level (seconds, level) points."""
    n = int(dur * SR)
    out, t, clap = [0.0] * n, 0.0, int(0.03 * SR)
    while t < dur:
        r = interp(rate, t)
        if r < 1:
            t += 0.02
            continue
        t += rng.expovariate(r)
        if t >= dur:
            break
        tau = rng.uniform(0.003, 0.008)
        x = [rng.uniform(-1, 1) * math.exp(-i / (tau * SR)) for i in range(clap)]
        mix(out, filt(x, 'bp', rng.uniform(900, 2300), rng.uniform(0.9, 2.2)), t, rng.uniform(0.35, 1.0) * interp(level, t))
    return filt(out, 'lp', 6500)


def sparkle(out, count, start, end, rng, gain=(0.07, 0.13)):
    """Tiny high bells at random, from a major pentatonic: glitter."""
    for _ in range(count):
        f = rng.choice((3136.0, 3520.0, 3951.1, 4698.6, 5274.0))
        mix(out, bell(f, 0.3, tau=rng.uniform(0.05, 0.11), bright=0.6), rng.uniform(start, end), rng.uniform(*gain))


def reverb(x, wet=0.2, room=0.78, damp=0.35):
    """A small Freeverb-style room: damped combs in parallel, then allpasses in series."""
    n = len(x)
    acc = [0.0] * n
    for d in (1116, 1188, 1277, 1356, 1422, 1491):
        d = int(d * SR / 44100)
        buf, idx, store = [0.0] * d, 0, 0.0
        for i in range(n):
            o = buf[idx]
            store = o * (1 - damp) + store * damp
            buf[idx] = x[i] + store * room
            idx = idx + 1 if idx + 1 < d else 0
            acc[i] += o
    for d in (556, 441, 341, 225):
        d = int(d * SR / 44100)
        buf, idx = [0.0] * d, 0
        for i in range(n):
            bo = buf[idx]
            buf[idx] = acc[i] + bo * 0.5
            acc[i] = bo - acc[i]
            idx = idx + 1 if idx + 1 < d else 0
    k = wet * 0.2
    return [x[i] + k * acc[i] for i in range(n)]


def master(x, loud):
    """Removes rumble, sets the loudness (RMS of the loudest 0.4 s) without letting peaks run past a soft
    limit, and fades the ends so nothing clicks."""
    x = filt(x, 'hp', 40)
    n = len(x)
    ps = [0.0] * (n + 1)
    for i, v in enumerate(x):
        ps[i + 1] = ps[i] + v * v
    win, step = int(0.4 * SR), int(0.05 * SR)
    best = max((ps[min(n, s + win)] - ps[s]) / (min(n, s + win) - s) for s in range(0, max(1, n - win + 1), step))
    g = min(loud / math.sqrt(best), 1.25 / max(abs(v) for v in x))
    knee, out = 0.6, [0.0] * n
    for i, v in enumerate(x):
        v *= g
        a = abs(v)
        if a > knee:
            a = knee + (1 - knee) * math.tanh((a - knee) / (1 - knee))
            v = a if v > 0 else -a
        out[i] = v * 0.97
    fi, fo = int(0.002 * SR), int(0.04 * SR)
    for i in range(fi):
        out[i] *= i / fi
    for i in range(fo):
        out[n - 1 - i] *= i / fo
    return out


# ─────────────────────────────── the sounds ───────────────────────────────

def bat_crack(rng):
    """Willow on leather: a sharp crack, a woody knock and a little body."""
    out = silence(0.25)
    mix(out, pk(burst(0.03, 0.0025, rng, 2300, 0.8)), 0, 1.0)
    mix(out, pk(modes([(650, 0.05, 0.35), (1150, 0.035, 0.6), (1840, 0.025, 0.45), (2630, 0.018, 0.35),
                       (3550, 0.012, 0.25)], 0.25)), 0, 0.9)
    mix(out, pk(drum(180, 0.12, 0.03, rng, drop=1.3, overtones=0.6, click=0)), 0, 0.35)
    return [math.tanh(1.6 * v) for v in out]


def six():
    rng = random.Random(6)
    out = silence(1.45)
    mix(out, pk(bat_crack(rng)), 0.004, 1.0)
    # the ball zips up and away, then the crowd rises as the banners sweep in (0.3 s to 0.5 s)
    mix(out, pk(whoosh(0.42, 800, 3000, [(0, 0), (0.02, 1.0), (0.12, 0.6), (0.42, 0)], rng, q=3.0)), 0.015, 0.22)
    mix(out, pk(crowd(1.15, [(0, 0), (0.15, 0.35), (0.4, 1.0), (0.6, 0.85), (1.15, 0)], rng)), 0.3, 0.33)
    return master(reverb(out, 0.22), 0.16)


def wicket():
    rng = random.Random(11)
    out = silence(1.35)
    hit = 0.272  # the ball reaches the stumps (0.17 of the 1.7 s animation), a touch early for latency
    mix(out, pk(whoosh(0.28, 1000, 2200, [(0, 0), (0.18, 0.45), (0.27, 1.0), (0.28, 0)], rng, q=2.5)), hit - 0.27, 0.25)
    mix(out, pk(burst(0.03, 0.0025, rng, 3000, 0.7)), hit, 0.75)
    mix(out, pk(drum(150, 0.2, 0.05, rng, drop=1.4, overtones=0.7, click=0)), hit, 0.45)
    stump = ((790, 0.07, 1.0), (1330, 0.05, 0.55), (2210, 0.035, 0.45), (3560, 0.02, 0.3), (4900, 0.012, 0.2))
    for dt, s, g in ((0.0, 1.0, 0.6), (0.024, 1.07, 0.42), (0.047, 0.93, 0.36)):  # three stumps knock
        mix(out, pk(modes([(f * s, d, a) for f, d, a in stump], 0.3)), hit + dt, g)
    bail = ((2650, 0.02, 1.0), (4100, 0.012, 0.6), (5800, 0.008, 0.35))
    for dt, g in ((0.10, 0.32), (0.165, 0.25), (0.25, 0.18), (0.31, 0.11)):  # bails clatter away
        s = rng.uniform(0.94, 1.08)
        mix(out, pk(modes([(f * s, d, a) for f, d, a in bail], 0.1)), hit + dt, g)
    mix(out, pk(crowd(0.95, [(0, 0), (0.15, 0.7), (0.35, 1.0), (0.95, 0)], rng, 'o', glide=(0.08, 0.22))), hit + 0.12, 0.3)
    return master(reverb(out, 0.2), 0.16)


def fifty():
    rng = random.Random(50)
    out = silence(1.5)
    for i, f in enumerate((784.0, 987.8, 1174.7, 1568.0)):  # G5 B5 D6 G6, rising as the number counts up
        mix(out, bell(f, 1.2, tau=0.42), i * 0.1, 0.42 + 0.06 * i)
        mix(out, mallet(f / 2, 0.9), i * 0.1, 0.22)
    sparkle(out, 9, 0.47, 0.85, rng)  # the ring closes
    mix(out, pk(applause(1.3, [(0, 0), (0.15, 22), (0.35, 50), (0.9, 45), (1.3, 8)],
                         [(0, 0), (0.2, 1.0), (0.9, 0.9), (1.3, 0)], rng)), 0.2, 0.35)
    return master(reverb(out, 0.22), 0.12)


def century():
    rng = random.Random(100)
    out = silence(2.0)
    chord = (1046.5, 1318.5, 1568.0)
    for i, f in enumerate(chord + (2093.0,)):  # C6 E6 G6 C7: higher than the fifty
        mix(out, bell(f, 1.4, tau=0.45), i * 0.09, 0.4 + 0.06 * i)
        mix(out, mallet(f / 2, 1.0), i * 0.09, 0.2)
    for f in chord:  # then the chord rings on
        mix(out, bell(f, 1.6, tau=0.8), 0.4, 0.22)
    for f in (261.6, 523.3, 659.3, 784.0):  # with a warm pad under it
        mix(out, pk(tone(f, 1.15, (1, 0.3, 0.12, 0.05), rng, attack=0.08, release=0.35, vib=(5.0, 6, 0.2))), 0.4, 0.07)
    sparkle(out, 14, 0.45, 1.15, rng)
    mix(out, pk(applause(1.85, [(0, 0), (0.15, 30), (0.4, 75), (1.2, 65), (1.85, 10)],
                         [(0, 0), (0.25, 1.0), (1.2, 0.9), (1.85, 0)], rng)), 0.15, 0.38)
    mix(out, pk(crowd(1.7, [(0, 0), (0.35, 0.8), (0.7, 1.0), (1.7, 0)], rng, voices=18)), 0.25, 0.22)
    return master(reverb(out, 0.25), 0.13)


def win():
    rng = random.Random(1)
    out = silence(2.8)
    for t, f in ((0.0, 392.0), (0.13, 523.3), (0.26, 659.3)):  # G4 C5 E5, short and crisp, up into…
        mix(out, brass(f, 0.085, rng, release=0.035, vib=(0, 0, 0)), t, 0.55)
    swell = [(0, 1.0), (0.12, 0.82), (0.9, 1.0), (1.6, 0.95)]
    for f, g in ((261.6, 0.3), (523.3, 0.35), (659.3, 0.3), (784.0, 0.3), (1046.5, 0.25)):  # …a held C major chord
        mix(out, brass(f, 1.55, rng, release=0.4, swell=swell), 0.42, g)
    mix(out, pk(drum(98, 1.0, 0.45, rng, drop=1.06, overtones=0.8, click=0.3, click_hz=500)), 0.42, 0.45)  # timpani
    mix(out, pk(crash(1.6, 0.6, rng)), 0.42, 0.1)
    mix(out, pk(crowd(2.3, [(0, 0), (0.3, 0.75), (0.8, 1.0), (1.6, 0.8), (2.3, 0)], rng, voices=30)), 0.5, 0.18)
    mix(out, pk(applause(2.1, [(0, 0), (0.3, 40), (1.4, 60), (2.1, 15)],
                         [(0, 0), (0.4, 1.0), (1.5, 0.8), (2.1, 0)], rng)), 0.7, 0.12)
    return master(reverb(out, 0.22), 0.16)


def lose():
    rng = random.Random(0)
    out = silence(2.75)
    # DEFEAT lands: a deep drum for headphones, and a punchier one that a phone speaker can play
    mix(out, pk(drum(70, 1.2, 0.3, rng, drop=1.2, overtones=1.2, click=0)), 0.40, 1.0)
    mix(out, pk(drum(160, 0.5, 0.12, rng, drop=1.3, overtones=0.8, click=0.5, click_hz=700)), 0.40, 0.85)
    for t, f, d in ((0.62, 392.0, 0.42), (1.00, 311.1, 0.42), (1.38, 261.6, 1.0)):  # G4 Eb4 C4: down a minor chord
        mix(out, pk(tone(f, d, HORN, rng, attack=0.07, release=0.18, vib=(4.8, 7, 0.2))), t, 0.5)
    for f, g in ((130.8, 0.24), (196.0, 0.18), (311.1, 0.14)):  # C minor under the last note
        mix(out, pk(tone(f, 0.95, HORN, rng, attack=0.14, release=0.3)), 1.40, g)
    return master(reverb(filt(out, 'lp', 2600, 0.6), 0.34, room=0.82), 0.14)


def tie():
    rng = random.Random(2)
    out = silence(1.95)
    for t in (0.16, 0.42):  # the same chime as each score lands: level
        mix(out, bell(587.3, 1.2, tau=0.6), t, 0.42)
        mix(out, mallet(293.7, 0.9), t, 0.22)
    for f in (587.3, 784.0, 880.0):  # D G A: a suspended chord, neither happy nor sad
        mix(out, bell(f, 1.3, tau=0.9), 0.64, 0.2)
    for f in (293.7, 392.0, 440.0):
        mix(out, pk(tone(f, 0.85, (1, 0.35, 0.15, 0.06), rng, attack=0.1, release=0.3, vib=(5, 5, 0.2))), 0.64, 0.12)
    return master(reverb(out, 0.28), 0.12)


SOUNDS = {'six': six, 'wicket': wicket, 'fifty': fifty, 'century': century, 'win': win, 'lose': lose, 'tie': tie}


def write(name, x):
    os.makedirs(OUT_DIR, exist_ok=True)
    path = os.path.join(OUT_DIR, name + '.wav')
    pcm = struct.pack('<%dh' % len(x), *(max(-32767, min(32767, int(round(v * 32767)))) for v in x))
    with wave.open(path, 'wb') as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(pcm)
    peak = max(abs(v) for v in x)
    win = int(0.4 * SR)
    loud = max(sum(v * v for v in x[s:s + win]) / len(x[s:s + win]) for s in range(0, len(x) - win, win // 8))
    print(f'{name + ".wav":12} {len(x) / SR:.2f} s  {os.path.getsize(path) / 1024:4.0f} KB  '
          f'peak {20 * math.log10(peak):5.1f} dBFS  loudest 0.4 s {10 * math.log10(loud):5.1f} dBFS RMS')


if __name__ == '__main__':
    for key, make in SOUNDS.items():
        write(key, make())
