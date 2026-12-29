"""Outils de synthèse communs (numpy seul). Tout ce qui est aléatoire part d'une graine fixe."""
import os
import subprocess
import zlib

import numpy as np

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "assets", "audio")
TAU = 2.0 * np.pi


def rng(name):
    # Graine tirée du nom : relancer un seul son redonne exactement le même.
    return np.random.default_rng(zlib.crc32(name.encode()))


def db(x):
    return 20.0 * np.log10(max(float(x), 1e-9))


def lin(d):
    return 10.0 ** (d / 20.0)


def seconds(sr, s):
    return int(round(sr * s))


def shape(x, sr, curve):
    """Filtre par FFT (circulaire) : curve(fréquences) -> gains. Parfait pour les boucles."""
    n = x.shape[-1]
    f = np.fft.rfftfreq(n, 1.0 / sr)
    return np.fft.irfft(np.fft.rfft(x, axis=-1) * curve(f), n, axis=-1)


def band(lo, hi, order=2):
    def curve(f):
        f = np.maximum(f, 1e-3)
        g = np.ones_like(f)
        if lo > 0:
            g *= 1.0 / np.sqrt(1.0 + (lo / f) ** (2 * order))
        if hi > 0:
            g *= 1.0 / np.sqrt(1.0 + (f / hi) ** (2 * order))
        return g
    return curve


def bp(x, sr, lo, hi, order=2):
    # Marge de zéros : évite que la queue du filtre revienne au début d'un son court.
    n = x.shape[-1]
    pad = [(0, 0)] * (x.ndim - 1) + [(0, sr // 4)]
    return shape(np.pad(x, pad), sr, band(lo, hi, order))[..., :n]


def noise(r, n, sr, lo=0.0, hi=0.0, order=2):
    x = r.standard_normal(n)
    if lo > 0 or hi > 0:
        x = shape(x, sr, band(lo, hi, order))
    return x / (np.sqrt(np.mean(x * x)) + 1e-12)


def slow(r, n, sr, rate):
    """Variation lente périodique (moyenne 0, écart-type 1), sans couture."""
    x = r.standard_normal(n)
    f = np.fft.rfftfreq(n, 1.0 / sr)
    g = np.exp(-((f / rate) ** 2))
    g[0] = 0.0
    y = np.fft.irfft(np.fft.rfft(x) * g, n)
    return y / (np.std(y) + 1e-12)


def env(n, sr, attack, release, curve=1.0):
    """Enveloppe attaque / tenue / relâche ; commence et finit à zéro."""
    e = np.ones(n)
    a = min(n, max(2, seconds(sr, attack)))
    d = min(n, max(2, seconds(sr, release)))
    e[:a] *= np.sin(np.linspace(0, np.pi / 2, a)) ** 2
    e[n - d:] *= np.sin(np.linspace(np.pi / 2, 0, d)) ** (2 * curve)
    return e


def decay(n, sr, tau, attack=0.001):
    t = np.arange(n) / sr
    e = np.exp(-t / tau)
    a = max(2, seconds(sr, attack))
    e[:a] *= np.linspace(0, 1, a)
    tail = max(2, min(n, seconds(sr, 0.008)))
    e[n - tail:] *= np.linspace(1, 0, tail)
    return e


def add(buf, start, x, gain=1.0):
    """Ajoute x dans buf (canaux, n) ; ce qui dépasse revient au début (boucle)."""
    n = buf.shape[-1]
    m = x.shape[-1]
    s = int(start) % n
    done = 0
    while done < m:
        k = min(m - done, n - s)
        buf[..., s:s + k] += x[..., done:done + k] * gain
        done += k
        s = 0


def add_clip(buf, start, x, gain=1.0):
    """Ajoute sans rebouclage (sons à jouer une fois)."""
    n = buf.shape[-1]
    s = max(0, int(start))
    k = min(x.shape[-1], n - s)
    if k > 0:
        buf[..., s:s + k] += x[..., :k] * gain


def pan_gains(p):
    a = (np.clip(p, -1, 1) + 1) * np.pi / 4
    return np.array([np.cos(a), np.sin(a)])


def place(buf, start, mono, pan, gain=1.0, wrap=True):
    st = mono[None, :] * pan_gains(pan)[:, None]
    (add if wrap else add_clip)(buf, start, st, gain)


def stadium_ir(r, sr, rt60=2.2, predelay=0.03, bright=3500.0):
    """Réverbération de stade : échos discrets des tribunes puis queue diffuse, en stéréo."""
    n = seconds(sr, rt60)
    t = np.arange(n) / sr
    ir = np.zeros((2, n))
    for c in range(2):
        tail = noise(r, n, sr, 150.0, bright, 1) * np.exp(-6.9 * t / rt60)
        start = seconds(sr, predelay)
        tail[:start] = 0
        tail[start:start * 3] *= np.linspace(0, 1, start * 2)
        ir[c] = tail / np.sqrt(np.sum(tail ** 2))
        for delay, g in ((0.083, 0.35), (0.131, 0.27), (0.197, 0.22), (0.289, 0.15)):
            ir[c, seconds(sr, delay * r.uniform(0.85, 1.15))] += g
    return ir


def reverb(x, sr, ir, wet, circular):
    """x (2, n). circular=True pour les boucles (la queue revient au début)."""
    n = x.shape[-1]
    size = n if circular else n + ir.shape[-1]
    if circular and ir.shape[-1] > n:
        raise ValueError("boucle trop courte pour la réverbération")
    w = np.fft.irfft(np.fft.rfft(x, size, axis=-1) * np.fft.rfft(ir, size, axis=-1), size, axis=-1)
    dry = np.zeros((2, size))
    dry[:, :n] = x
    return dry * (1.0 - wet) + w * wet


def soft_limit(x, ceiling):
    """Écrête en douceur seulement au-dessus de 70 % du plafond."""
    k = 0.7 * ceiling
    a = np.abs(x)
    over = k + (ceiling - k) * np.tanh((a - k) / (ceiling - k))
    return np.where(a > k, np.sign(x) * over, x)


def master(x, rms_db=None, peak_db=-2.0):
    x = x - np.mean(x, axis=-1, keepdims=True)
    ceil = lin(peak_db)
    if rms_db is None:
        return x * (ceil / (np.max(np.abs(x)) + 1e-12))
    x = x * (lin(rms_db) / (np.sqrt(np.mean(x * x)) + 1e-12))
    return soft_limit(x, ceil)


def trim_tail(x, sr, floor_db=-55.0):
    a = np.max(np.abs(np.atleast_2d(x)), axis=0)
    idx = np.nonzero(a > lin(floor_db))[0]
    end = a.size if idx.size == 0 else min(a.size, idx[-1] + seconds(sr, 0.02))
    y = np.array(x[..., :end])
    f = min(end, seconds(sr, 0.015))
    y[..., end - f:] *= np.linspace(1, 0, f)
    return y


def save(rel, x, sr, quality=4.0):
    """Écrit assets/audio/<rel>.ogg via ffmpeg (-bitexact : même fichier à chaque lancement)."""
    path = os.path.join(OUT, rel + ".ogg")
    os.makedirs(os.path.dirname(path), exist_ok=True)
    x = np.atleast_2d(x)
    pcm = np.clip(x.T, -1, 1).astype("<f4").tobytes()
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-f", "f32le", "-ar", str(sr), "-ac", str(x.shape[0]),
                    "-i", "-", "-c:a", "libvorbis", "-q:a", str(quality), "-map_metadata", "-1",
                    "-fflags", "+bitexact", "-flags:a", "+bitexact", path], input=pcm, check=True)
    print("%-28s %6.2f s  crête %6.1f dB  RMS %6.1f dB  %5.0f ko" % (
        rel, x.shape[1] / sr, db(np.max(np.abs(x))), db(np.sqrt(np.mean(x * x))), os.path.getsize(path) / 1024))
