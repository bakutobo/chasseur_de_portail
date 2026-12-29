"""Voix synthétiques (source harmonique + formants), claquements de mains et tambours."""
import numpy as np

from dsp import TAU, bp, decay, env, noise, seconds

# Formants (Hz) d'une voix d'homme ; multipliés par `size` pour les autres gabarits.
VOWELS = {
    "a": (730, 1090, 2440), "o": (500, 850, 2400), "ou": (330, 750, 2250), "e": (530, 1840, 2480),
    "i": (290, 2250, 2890), "eu": (450, 1400, 2300), "on": (420, 750, 2300),
}
BANDWIDTHS = (90.0, 120.0, 180.0)
FORMANT_GAINS = (1.0, 0.65, 0.3)


def formant_response(f, vowel, size):
    f = np.asarray(f, dtype=float)
    g = np.zeros_like(f) + 0.015
    for (fc, bw, a) in zip(VOWELS[vowel], BANDWIDTHS, FORMANT_GAINS):
        g += a / (1.0 + ((f - fc * size) / (bw * 1.2)) ** 2)
    return g


def voice(r, sr, dur, f0, vowel="a", size=1.0, effort=0.5, attack=0.04, release=0.08,
          glide=0.0, breath=0.12, vib=0.015):
    """Une syllabe. f0 : Hz (ou tableau) ; glide : variation relative du début à la fin ;
    effort 0 = murmure, 1 = cri (plus d'harmoniques aiguës)."""
    n = seconds(sr, dur)
    t = np.arange(n) / sr
    base = np.broadcast_to(np.asarray(f0, dtype=float), (n,))
    contour = base * (1.0 + glide * t / dur) * (1.0 + vib * np.sin(TAU * r.uniform(4.0, 6.5) * t + r.uniform(0, TAU)))
    # Gigue lente : sans elle des centaines de voix sonnent comme un orgue.
    jit = np.interp(t, np.linspace(0, dur, 8), r.standard_normal(8)) * 0.012
    contour = contour * (1.0 + jit)
    phase = TAU * np.cumsum(contour) / sr
    mean = float(np.mean(contour))
    k = np.arange(1, max(2, int(min(5200.0, sr * 0.45) / mean)) + 1)
    amp = formant_response(k * mean, vowel, size) * k ** -(1.5 - 1.0 * effort)
    x = amp @ np.sin(np.outer(k, phase) + r.uniform(0, TAU, k.size)[:, None])
    if breath > 0:
        nz = r.standard_normal(n)
        spec = np.fft.rfft(nz)
        spec *= formant_response(np.fft.rfftfreq(n, 1.0 / sr), vowel, size)
        nz = np.fft.irfft(spec, n)
        x += nz * breath * np.sqrt(np.mean(x * x) / (np.mean(nz * nz) + 1e-12))
    x *= env(n, sr, attack, release)
    return x / (np.sqrt(np.mean(x * x)) + 1e-12)


def person(r):
    """Gabarit tiré au sort : surtout des hommes, des femmes, quelques enfants."""
    u = r.random()
    if u < 0.62:
        return r.uniform(95, 175), r.uniform(0.92, 1.08)
    if u < 0.92:
        return r.uniform(180, 290), r.uniform(1.12, 1.24)
    return r.uniform(260, 360), r.uniform(1.3, 1.45)


def clap(r, sr):
    n = seconds(sr, 0.09)
    fc = r.uniform(900, 2200)
    x = noise(r, n, sr, fc * 0.6, fc * 1.9) * decay(n, sr, r.uniform(0.007, 0.018))
    return x * 0.3


def drum(r, sr, f=75.0, dur=0.5):
    """Grosse caisse de supporters."""
    n = seconds(sr, dur)
    t = np.arange(n) / sr
    freq = f * (1.0 + 0.9 * np.exp(-t / 0.025))
    x = np.sin(TAU * np.cumsum(freq) / sr) * decay(n, sr, dur / 4.5)
    x += 0.35 * np.sin(TAU * np.cumsum(freq * 2.3) / sr) * decay(n, sr, 0.04)
    x += noise(r, n, sr, 200, 2500) * decay(n, sr, 0.012) * 0.25
    return x


def fan_whistle(r, sr):
    n = seconds(sr, r.uniform(0.3, 0.9))
    t = np.arange(n) / sr
    f = r.uniform(2100, 3000) * (1.0 + r.uniform(-0.15, 0.25) * t / t[-1])
    x = np.sin(TAU * np.cumsum(f) / sr) + 0.05 * bp(r.standard_normal(n), sr, 1800, 3800)
    return x * env(n, sr, 0.05, 0.12)
