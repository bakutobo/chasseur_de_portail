"""Foule : boucles à trois intensités, réactions, chants originaux, pluie."""
import numpy as np

import dsp
from dsp import TAU, add, bp, env, lin, noise, place, rng, seconds, slow, stadium_ir
from voices import clap, drum, fan_whistle, person, voice

SR = 32000


def bed(r, n, level, lo=180.0, hi=2600.0, depth=0.25, rate=0.35):
    """Masse lointaine indistincte : bruit coloré « voisé » aux fluctuations lentes."""
    out = np.zeros((2, n))
    common = slow(r, n, SR, rate)
    for c in range(2):
        for (fc, width, g) in ((420, 0.8, 1.0), (850, 0.7, 0.75), (1700, 0.7, 0.35), (2600, 0.6, 0.14)):
            x = noise(r, n, SR)
            x = dsp.shape(x, SR, lambda f: np.exp(-0.5 * (np.log2(np.maximum(f, 1) / fc) / width) ** 2))
            x /= np.std(x)
            mod = 1.0 + depth * (0.6 * common + 0.8 * slow(r, n, SR, rate * 2.0))
            out[c] += x * g * np.clip(mod, 0.35, 2.0)
    out = dsp.shape(out, SR, dsp.band(lo, hi, 2))
    return out * (level / np.sqrt(np.mean(out ** 2)))


def normalize(x, level):
    return x * (level / (np.sqrt(np.mean(x * x)) + 1e-12))


def loop(name, dur, speakers, syl_rate, effort, sustain, claps, whistles, bed_level, rms, hi):
    r = rng("crowd_" + name)
    n = seconds(SR, dur)
    near = np.zeros((2, n))
    far = np.zeros((2, n))
    for _ in range(speakers):
        f0, size = person(r)
        dist = r.random()
        pan = r.uniform(-1, 1)
        buf = near if dist < 0.3 else far
        gain = lin(r.uniform(-7, 0)) * (1.0 if dist < 0.3 else 0.55)
        t = r.uniform(0, dur)
        end = t + dur * r.uniform(0.35, 0.8)
        while t < end:
            long = r.random() < sustain
            d = r.uniform(0.5, 1.4) if long else r.uniform(0.09, 0.32)
            v = voice(r, SR, d, f0 * r.uniform(0.85, 1.25) * (1.25 if long else 1.0),
                      r.choice(["a", "e", "o", "eu", "ou", "i", "on"]), size,
                      np.clip(effort + r.uniform(-0.15, 0.25) + (0.2 if long else 0), 0, 1),
                      attack=0.09 if long else 0.025, release=d * 0.4, glide=r.uniform(-0.18, 0.14))
            place(buf, seconds(SR, t), v, pan, gain)
            t += d + r.exponential(1.0 / syl_rate) * 0.5
    for _ in range(int(claps * dur)):
        place(far, r.integers(n), clap(r, SR), r.uniform(-1, 1), lin(r.uniform(-12, 2)) * 1.6)
    for _ in range(whistles):
        place(far, r.integers(n), fan_whistle(r, SR), r.uniform(-1, 1), lin(r.uniform(-16, -8)))
    voices_mix = near + dsp.shape(far, SR, dsp.band(0, 3000, 1))
    voices_mix = dsp.reverb(voices_mix, SR, stadium_ir(r, SR, 2.4), 0.45, True)
    mix = normalize(voices_mix, 1.0) + bed(r, n, bed_level)
    # Respiration d'ensemble, lente.
    mix *= 1.0 + 0.11 * np.clip(slow(r, n, SR, 0.18), -2, 2)
    mix = dsp.shape(mix, SR, dsp.band(110, hi, 2))
    dsp.save("crowd/loop_" + name, dsp.master(mix, rms, -2.0), SR, 3.5)


def chorus(r, n, count, start, dur, f0_mul, vowel, effort, glide=0.0, attack=0.15, release=0.4,
           spread=0.15, f0_fixed=None, swell=0.0):
    """Beaucoup de gens poussent le même cri, chacun avec son retard et sa hauteur."""
    out = np.zeros((2, n))
    for _ in range(count):
        f0, size = person(r)
        if f0_fixed is not None:
            f0 = f0_fixed * (2.0 if f0 > 175 else 1.0) * r.uniform(0.975, 1.025)
            d = dur * r.uniform(0.9, 1.05)
        else:
            d = dur * r.uniform(0.65, 1.1)
        v = voice(r, SR, d, f0 * f0_mul, vowel if isinstance(vowel, str) else r.choice(vowel), size,
                  float(np.clip(effort + r.uniform(-0.15, 0.15), 0, 1)),
                  attack=attack * r.uniform(0.6, 1.5), release=min(release, d * 0.6),
                  glide=glide + r.uniform(-0.04, 0.04))
        if swell > 0:
            v *= np.linspace(swell, 1.0, v.size) ** 2
        dsp.add_clip(out, seconds(SR, start + abs(r.normal(0, spread))),
                     v[None, :] * dsp.pan_gains(r.uniform(-0.9, 0.9))[:, None], lin(r.uniform(-9, 0)))
    return out


def applause(r, n, start, dur, people, level=1.0):
    out = np.zeros((2, n))
    for _ in range(people):
        t = start + abs(r.normal(0, 0.25))
        rate = r.uniform(2.8, 5.0)
        stop = start + dur * r.uniform(0.5, 1.0)
        pan, g = r.uniform(-1, 1), lin(r.uniform(-12, 0))
        one = clap(r, SR)
        while t < stop:
            fade = min(1.0, (stop - t) / (dur * 0.35))
            dsp.add_clip(out, seconds(SR, t), one[None, :] * dsp.pan_gains(pan)[:, None], g * fade)
            t += 1.0 / rate * r.uniform(0.9, 1.1)
    return normalize(out, 0.12 * level)


def roar_bed(r, n, points, level):
    """Grondement : bruit de masse dont le volume suit les points (temps, gain)."""
    b = bed(r, n, level, 200, 3200, 0.2, 1.2)
    t = np.arange(n) / SR
    xs, ys = zip(*points)
    return b * np.interp(t, xs, ys)


def one_shot(name, r, mix, rms, wet=0.4, rt60=2.6, hi=8000.0, peak=-1.8):
    mix = dsp.reverb(mix, SR, stadium_ir(r, SR, rt60), wet, False)
    mix = dsp.bp(mix, SR, 120, hi)
    mix = dsp.trim_tail(dsp.master(mix, rms, peak), SR, -48)
    fade = seconds(SR, 0.01)
    mix[:, :fade] *= np.linspace(0, 1, fade)
    dsp.save("crowd/" + name, mix, SR, 3.5)


def reactions():
    for i in (1, 2):
        r = rng("rise%d" % i)
        n = seconds(SR, 2.6)
        mix = chorus(r, n, 220, 0.0, 2.3, 1.25, ["o", "a"], 0.6, glide=0.35, attack=0.9, release=0.45,
                     spread=0.1, swell=0.3)
        mix = normalize(mix, 0.2) + roar_bed(r, n, [(0, 0.15), (1.9, 1.0), (2.6, 0)], 0.12)
        one_shot("rise_%d" % i, r, mix, -19.0)

        r = rng("aww%d" % i)
        n = seconds(SR, 2.4)
        mix = chorus(r, n, 260, 0.02, 1.7, 1.45, "o", 0.6, glide=-0.38, attack=0.12, release=0.9, spread=0.09)
        mix = normalize(mix, 0.22) + roar_bed(r, n, [(0, 0.2), (0.25, 0.8), (2.4, 0)], 0.09)
        one_shot("aww_%d" % i, r, mix, -18.0)

        r = rng("cheer%d" % i)
        n = seconds(SR, 2.8)
        mix = chorus(r, n, 110, 0.0, 1.2, 1.5, ["a", "e"], 0.75, glide=-0.05, attack=0.08, release=0.6)
        mix = normalize(mix, 0.16) + applause(r, n, 0.1, 2.5, 170, 0.9) + roar_bed(r, n, [(0, 0), (0.3, 0.7), (2.8, 0)], 0.07)
        one_shot("cheer_%d" % i, r, mix, -19.0)

    # Explosion de but : cri immédiat, reprises, applaudissements, longue queue.
    for name, voices_n, dur, rms, hi, wet in (("goal_home", 260, 11.0, -13.5, 9000.0, 0.4),
                                             ("goal_away", 80, 7.5, -19.0, 4200.0, 0.55)):
        r = rng(name)
        n = seconds(SR, dur)
        mix = chorus(r, n, voices_n, 0.0, 2.6, 1.8, ["a", "a", "e"], 0.95, glide=-0.1, attack=0.06,
                     release=1.0, spread=0.07)
        mix += 0.8 * chorus(r, n, voices_n, 1.5, 2.6, 1.75, ["a", "e", "o"], 0.85, glide=0.05,
                            attack=0.25, release=1.2, spread=0.4)
        mix += 0.55 * chorus(r, n, voices_n // 2, 3.8, dur - 6.0, 1.55, ["a", "o", "e"], 0.75,
                             attack=0.6, release=1.8, spread=0.8)
        mix = normalize(mix, 0.22)
        mix += applause(r, n, 0.8, dur - 2.0, voices_n, 0.75)
        mix += roar_bed(r, n, [(0, 0), (0.15, 1.0), (2.5, 0.85), (dur * 0.6, 0.45), (dur, 0)], 0.19)
        for _ in range(voices_n // 12):
            place(mix, seconds(SR, r.uniform(0.3, dur * 0.6)), fan_whistle(r, SR), r.uniform(-1, 1), 0.03, False)
        one_shot(name, r, mix, rms, wet, 3.0, hi, peak=-3.0)

    for i in (1, 2):
        r = rng("boo%d" % i)
        n = seconds(SR, 3.4)
        mix = chorus(r, n, 230, 0.0, 2.8, 0.95, "ou", 0.55, glide=-0.08, attack=0.35, release=1.0, spread=0.2)
        mix = normalize(mix, 0.22) + roar_bed(r, n, [(0, 0), (0.5, 0.6), (3.4, 0)], 0.05)
        for _ in range(14):
            place(mix, seconds(SR, r.uniform(0.2, 2.4)), fan_whistle(r, SR), r.uniform(-1, 1), 0.05, False)
        one_shot("boo_%d" % i, r, mix, -18.0, hi=5000.0)

        r = rng("applause%d" % i)
        n = seconds(SR, 4.2)
        mix = applause(r, n, 0.0, 4.0, 330, 1.6) + roar_bed(r, n, [(0, 0), (0.5, 0.5), (4.2, 0)], 0.03)
        one_shot("applause_%d" % i, r, mix, -21.0, 0.35)

        r = rng("murmur%d" % i)
        n = seconds(SR, 2.2)
        mix = chorus(r, n, 120, 0.0, 0.9, 1.1, ["o", "eu", "a"], 0.35, glide=-0.15, attack=0.15,
                     release=0.5, spread=0.35)
        mix = normalize(mix, 0.12) + roar_bed(r, n, [(0, 0), (0.6, 1.0), (2.2, 0)], 0.08)
        one_shot("murmur_%d" % i, r, mix, -23.0)


# Chants inventés pour le jeu. Mélodie : (temps en noires, durée, demi-tons au-dessus de la tonique, voyelle).
CHANTS = [
    # 1 : « oh-oh » montant puis retombant
    (112, 146.8, [(0, 1, 0, "o"), (1, 1, 3, "o"), (2, 2, 5, "o"), (4, 1, 7, "o"), (5, 1, 5, "o"),
                  (6, 2, 3, "o"), (8, 1, 0, "o"), (9, 1, 3, "o"), (10, 1.5, 5, "o"), (11.5, .5, 3, "o"),
                  (12, 1, -2, "o"), (13, 3, 0, "o")]),
    # 2 : scandé, court et sec, avec réponses de mains
    (126, 164.8, [(0, .5, 0, "e"), (.75, .25, 0, "e"), (1, 1, 7, "o"), (4, .5, 0, "e"), (4.75, .25, 0, "e"),
                  (5, 1, 5, "o"), (8, .5, 0, "e"), (8.75, .25, 0, "e"), (9, .5, 7, "a"), (9.5, .5, 8, "a"),
                  (10, 1.5, 7, "o"), (12, 1, 3, "o"), (13, 1, 2, "o"), (14, 2, 0, "a")]),
    # 3 : valse de tribune, longues notes
    (100, 130.8, [(0, 2, 7, "a"), (2, 1, 9, "a"), (3, 2, 7, "o"), (5, 1, 4, "o"), (6, 2, 5, "o"),
                  (8, 1, 2, "o"), (9, 2, 4, "a"), (11, 1, 0, "a"), (12, 1, 2, "o"), (13, 1, 4, "o"),
                  (14, 2, 0, "o")]),
    # 4 : descente en « la-la-la » puis grand « oh »
    (120, 155.6, [(0, .5, 12, "a"), (.5, .5, 10, "a"), (1, 1, 7, "a"), (2, .5, 10, "a"), (2.5, .5, 7, "a"),
                  (3, 1, 5, "a"), (4, .5, 7, "a"), (4.5, .5, 5, "a"), (5, 1, 3, "a"), (6, 2, 5, "o"),
                  (8, .5, 12, "a"), (8.5, .5, 10, "a"), (9, 1, 7, "a"), (10, 1, 8, "a"), (11, 1, 10, "a"),
                  (12, 4, 7, "o")]),
]


def chants():
    for side, count, transpose, tempo, rms, hi, wet in (("home", 70, 1.0, 1.0, -17.0, 8500.0, 0.42),
                                                        ("away", 26, 1.122, 1.06, -22.0, 3800.0, 0.58)):
        for i, (bpm, root, notes) in enumerate(CHANTS):
            name = "chant_%s_%d" % (side, i + 1)
            r = rng(name)
            beat = 60.0 / (bpm * tempo)
            total = 16 * beat * 2 + 0.6
            n = seconds(SR, total)
            voc = np.zeros((2, n))
            perc = np.zeros((2, n))
            for rep in range(2):
                base = rep * 16 * beat
                who = count if rep == 1 else int(count * 0.75)
                for (at, length, semi, vowel) in notes:
                    voc += chorus(r, n, who, base + at * beat, length * beat * 0.92, 1.0, vowel, 0.8,
                                  attack=0.05, release=0.12, spread=0.022,
                                  f0_fixed=root * transpose * 2 ** (semi / 12.0))
                for b in range(16):
                    for off, g in ((0.0, 1.0),) + (((0.5, 0.6),) if (b % 4 == 3 or (i == 1 and b % 2)) else ()):
                        place(perc, seconds(SR, base + (b + off) * beat), drum(r, SR, 68 + 8 * i, 0.45),
                              -0.1, g, False)
                    if b % 2 == 1 or i == 1:
                        for _ in range(count):
                            place(perc, seconds(SR, base + b * beat + abs(r.normal(0, 0.012))), clap(r, SR),
                                  r.uniform(-1, 1), lin(r.uniform(-10, 0)), False)
            mix = normalize(voc, 0.16) + normalize(perc, 0.075)
            mix += roar_bed(r, n, [(0, 0), (0.5, 1), (total - 0.8, 1), (total, 0)], 0.035)
            one_shot(name, r, mix, rms, wet, 2.2, hi)


def rain():
    r = rng("rain")
    n = seconds(SR, 9.0)
    out = np.zeros((2, n))
    for c in range(2):
        hiss = noise(r, n, SR, 900, 9000, 1)
        out[c] = hiss * (1.0 + 0.12 * slow(r, n, SR, 0.5))
    for _ in range(int(9.0 * 450)):
        m = seconds(SR, r.uniform(0.002, 0.008))
        f = r.uniform(1500, 7000)
        d = np.sin(TAU * f * np.arange(m) / SR) * np.exp(-np.arange(m) / (m / 4.0)) * env(m, SR, 0.0003, 0.001)
        place(out, r.integers(n), d, r.uniform(-1, 1), lin(r.uniform(-10, 8)))
    dsp.save("crowd/rain", dsp.master(out, -26.0, -4.0), SR, 3.0)


if __name__ == "__main__":
    import sys
    what = sys.argv[1:] or ["loops", "reactions", "chants", "rain"]
    if "loops" in what:
        #    nom        durée voix débit effort tenues claps sifflets masse RMS   aigu
        loop("calm", 23.0, 260, 3.0, 0.25, 0.03, 1.5, 0, 0.75, -25.0, 3800.0)
        loop("attentive", 19.0, 380, 3.8, 0.45, 0.12, 10.0, 3, 0.85, -21.0, 5200.0)
        loop("excited", 17.0, 480, 4.2, 0.75, 0.35, 45.0, 14, 1.0, -17.0, 7500.0)
    if "reactions" in what:
        reactions()
    if "chants" in what:
        chants()
    if "rain" in what:
        rain()
