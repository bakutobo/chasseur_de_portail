"""Bruitages du terrain et de l'interface (mono, pour être placés en 3D)."""
import numpy as np

import dsp
from dsp import TAU, add_clip, bp, decay, env, lin, noise, rng, seconds

SR = 44100


def tone(f, n, phase=0.0):
    f = np.broadcast_to(np.asarray(f, dtype=float), (n,))
    return np.sin(TAU * np.cumsum(f) / SR + phase)


def thump(n, f_end, f_start, tau, fall=0.018):
    t = np.arange(n) / SR
    return tone(f_end + (f_start - f_end) * np.exp(-t / fall), n) * decay(n, SR, tau)


def out(rel, x, peak=-2.0):
    f = seconds(SR, 0.002)
    x = x - np.mean(x)
    x[:f] *= np.linspace(0, 1, f)
    x = dsp.trim_tail(dsp.master(x, peak_db=peak), SR)
    dsp.save(rel, x, SR, 5.0)


def grains(r, x, count, t0, spread, lo, hi, length, level):
    for _ in range(count):
        m = seconds(SR, length * r.uniform(0.5, 1.5))
        g = noise(r, m, SR, lo, hi) * decay(m, SR, length / 3)
        add_clip(x, seconds(SR, t0 + r.uniform(0, spread)), g, level * r.uniform(0.3, 1.0))


def kicks():
    # (nom, grave, départ, durée de la basse, claquement, bas et haut du claquement, crête)
    for name, f0, f1, tau, slap, lo, hi, peak in (
            ("light", 120, 260, 0.035, 0.20, 500, 2800, -8.0),
            ("medium", 90, 300, 0.05, 0.35, 600, 4500, -5.0),
            ("strong", 70, 360, 0.075, 0.55, 700, 7500, -2.0)):
        for i in (1, 2, 3):
            r = rng("kick_%s%d" % (name, i))
            n = seconds(SR, 0.45)
            k = r.uniform(0.9, 1.1)
            x = thump(n, f0 * k, f1 * k, tau)
            x += noise(r, n, SR, lo, hi) * decay(n, SR, 0.008) * slap * 0.7
            x += tone(r.uniform(330, 420), n) * decay(n, SR, 0.028) * 0.18
            out("sfx/kick_%s_%d" % (name, i), x, peak)


def ball_and_body():
    for i in (1, 2, 3):
        r = rng("bounce%d" % i)
        n = seconds(SR, 0.3)
        k = r.uniform(0.9, 1.12)
        x = thump(n, 95 * k, 190 * k, 0.04) + noise(r, n, SR, 200, 1600) * decay(n, SR, 0.014) * 0.25
        out("sfx/bounce_%d" % i, x, -7.0)

        r = rng("impact%d" % i)
        n = seconds(SR, 0.4)
        x = thump(n, 60 + 8 * i, 150, 0.05, 0.025) + noise(r, n, SR, 150, 1200) * decay(n, SR, 0.035) * 0.45
        grains(r, x, 12, 0.02, 0.12, 900, 4000, 0.02, 0.12)
        out("sfx/impact_%d" % i, x, -4.0)

    for i in (1, 2):
        r = rng("control%d" % i)
        n = seconds(SR, 0.2)
        x = thump(n, 130 + 20 * i, 240, 0.022) + noise(r, n, SR, 800, 3000) * decay(n, SR, 0.006) * 0.3
        out("sfx/control_%d" % i, x, -11.0)

        r = rng("gloves%d" % i)
        n = seconds(SR, 0.35)
        x = noise(r, n, SR, 350, 3200) * decay(n, SR, 0.022) * 0.55 + thump(n, 105 + 15 * i, 230, 0.04)
        add_clip(x, seconds(SR, 0.018), noise(r, seconds(SR, 0.08), SR, 1200, 5000) * decay(seconds(SR, 0.08), SR, 0.012), 0.25)
        out("sfx/gloves_%d" % i, x, -4.0)


def post_and_net():
    # Barre creuse : partiels non harmoniques qui sonnent, précédés du choc du cuir.
    for i, base in ((1, 512.0), (2, 587.0)):
        r = rng("post%d" % i)
        n = seconds(SR, 1.3)
        x = np.zeros(n)
        for ratio, g, tau in ((1.0, 1.0, 0.30), (2.76, 0.7, 0.19), (5.40, 0.4, 0.11), (8.93, 0.2, 0.06)):
            x += g * (tone(base * ratio, n) + 0.6 * tone(base * ratio * 1.006, n, 1.0)) * decay(n, SR, tau, 0.0005)
        x += noise(r, n, SR, 800, 6000) * decay(n, SR, 0.006) * 1.2 + thump(n, 80, 250, 0.04) * 1.2
        out("sfx/post_%d" % i, x, -3.0)
    for i in (1, 2):
        r = rng("net%d" % i)
        n = seconds(SR, 0.9)
        t = np.arange(n) / SR
        x = noise(r, n, SR, 900, 5500) * np.exp(-t / 0.2) * env(n, SR, 0.02, 0.2) * 0.5
        x *= 1.0 + 0.6 * np.sin(TAU * r.uniform(14, 22) * t)
        grains(r, x, 90, 0.0, 0.45, 1500, 7000, 0.012, 0.35)
        x += thump(n, 75, 160, 0.06) * 0.5
        out("sfx/net_%d" % i, x, -5.0)


def grass():
    for i in (1, 2, 3, 4):
        r = rng("step%d" % i)
        n = seconds(SR, 0.16)
        x = noise(r, n, SR, 300, 2600) * decay(n, SR, 0.022, 0.006) * 0.3
        grains(r, x, 14, 0.005, 0.07, 1500, 6500, 0.008, 0.3)
        x += thump(n, 80, 140, 0.018) * 0.7
        out("sfx/step_%d" % i, x, -12.0)
    for i in (1, 2):
        r = rng("slide%d" % i)
        n = seconds(SR, 1.0)
        t = np.arange(n) / SR
        x = noise(r, n, SR, 500, 4500) * env(n, SR, 0.07, 0.75, 1.5) * (1.0 - 0.3 * t) * 0.45
        x += noise(r, n, SR, 80, 400) * env(n, SR, 0.05, 0.8) * 0.3
        grains(r, x, 70, 0.02, 0.55, 2000, 8000, 0.01, 0.35)
        out("sfx/slide_%d" % i, x, -7.0)


def blow(r, dur, strength=1.0):
    """Un coup de sifflet à bille : deux tubes proches, la bille module hauteur et volume."""
    n = seconds(SR, dur)
    t = np.arange(n) / SR
    rate = r.uniform(36, 44) + 4.0 * dsp.slow(r, n, SR, 4.0)
    pea = np.sin(TAU * np.cumsum(rate) / SR)
    rise = 1.0 - 0.06 * np.exp(-t / 0.025)
    x = np.zeros(n)
    for f, g in ((3180.0, 1.0), (3560.0, 0.75)):
        tube = tone(f * rise * (1.0 + 0.022 * pea), n, r.uniform(0, TAU))
        x += g * tube + g * 0.08 * tone(2 * f * rise * (1.0 + 0.022 * pea), n)
    x *= 1.0 + 0.45 * pea
    x += noise(r, n, SR, 2600, 4600) * 0.22
    return x * env(n, SR, 0.012, 0.045) * strength


def whistles():
    r = rng("whistle_short")
    out("sfx/whistle_short", blow(r, 0.28), -3.0)
    r = rng("whistle_long")
    out("sfx/whistle_long", blow(r, 0.95), -3.0)
    r = rng("whistle_end")
    x = np.zeros(seconds(SR, 2.4))
    for at, d in ((0.0, 0.32), (0.48, 0.32), (0.98, 1.3)):
        add_clip(x, seconds(SR, at), blow(r, d))
    out("sfx/whistle_end", x, -3.0)


def ui():
    def bell(f, n, tau):
        return (tone(f, n) + 0.35 * tone(f * 2.0, n) + 0.12 * tone(f * 3.01, n)) * decay(n, SR, tau, 0.002)

    def notes(seq, total, tau):
        x = np.zeros(seconds(SR, total))
        for at, f in seq:
            add_clip(x, seconds(SR, at), bell(f, seconds(SR, total - at), tau))
        return x

    out("ui/move", notes([(0, 880)], 0.09, 0.018), -14.0)
    out("ui/select", notes([(0, 659.3), (0.06, 987.8)], 0.35, 0.07), -8.0)
    out("ui/back", notes([(0, 659.3), (0.07, 440.0)], 0.3, 0.06), -9.0)
    n = seconds(SR, 0.3)
    buzz = sum(tone(147.0 * k, n) / k for k in range(1, 12, 2)) + sum(tone(139.0 * k, n) / k for k in range(1, 12, 2))
    gate = env(n, SR, 0.005, 0.04)
    gate[seconds(SR, 0.12):seconds(SR, 0.16)] *= 0.05
    out("ui/error", dsp.bp(buzz * gate, SR, 0, 2500), -9.0)
    r = rng("whoosh")
    n = seconds(SR, 0.45)
    u = np.linspace(0, 1, n)
    x = np.zeros(n)
    for k, centre in enumerate((350, 700, 1400, 2800, 5200)):
        x += noise(r, n, SR, centre * 0.7, centre * 1.4) * np.exp(-((u - 0.15 - 0.17 * k) / 0.16) ** 2)
    out("ui/whoosh", x * env(n, SR, 0.05, 0.12), -10.0)
    out("ui/coin", notes([(0, 1318.5), (0.07, 1760.0), (0.07, 2637.0)], 0.6, 0.14), -9.0)


if __name__ == "__main__":
    kicks()
    ball_and_body()
    post_and_net()
    grass()
    whistles()
    ui()
