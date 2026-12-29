"""Musiques originales, écrites note par note ici (aucune mélodie empruntée)."""
import numpy as np

import dsp
from dsp import TAU, add, decay, env, lin, noise, pan_gains, rng, seconds

SR = 44100


def hz(midi):
    return 440.0 * 2.0 ** ((midi - 69) / 12.0)


def additive(freq, n, partials, phase=0.0):
    """Somme d'harmoniques limitées en bande (pas de repliement)."""
    t = np.arange(n) / SR
    x = np.zeros(n)
    for k, amp in partials:
        if k * freq < 14000:
            x += amp * np.sin(TAU * k * freq * t + phase * k)
    return x


def saw(freq, n, cutoff, detune=0.0, r=None):
    parts = [(k, 1.0 / k / np.sqrt(1.0 + (k * freq / cutoff) ** 4)) for k in range(1, int(12000 / freq) + 1)]
    x = additive(freq, n, parts)
    if detune > 0:
        x = x + additive(freq * (1 + detune), n, parts, 1.3) + additive(freq * (1 - detune), n, parts, 2.6)
        x /= 2.2
    return x


def bass_note(midi, dur):
    n = seconds(SR, dur + 0.03)
    f = hz(midi)
    bright = saw(f, n, 1400.0) * decay(n, SR, 0.09)
    body = saw(f, n, 320.0) + 0.8 * np.sin(TAU * f * np.arange(n) / SR)
    return (body + bright) * env(n, SR, 0.006, 0.035)


def stab_note(midi, dur, cutoff):
    n = seconds(SR, dur)
    return saw(hz(midi), n, cutoff, 0.006) * env(n, SR, 0.005, min(0.08, dur * 0.5)) * (0.45 + 0.55 * decay(n, SR, 0.12))


def pad_note(midi, dur):
    n = seconds(SR, dur + 0.25)
    return saw(hz(midi), n, 1500.0, 0.004) * env(n, SR, 0.25, 0.4)


def lead_note(midi, dur, kind):
    n = seconds(SR, dur + 0.06)
    t = np.arange(n) / SR
    f = hz(midi) * (1.0 + 0.004 * np.sin(TAU * 5.5 * t) * np.clip((t - 0.15) * 5, 0, 1))
    ph = TAU * np.cumsum(f) / SR
    if kind == "square":
        x = sum(np.sin(k * ph) / k * np.exp(-k * hz(midi) / 6000.0) for k in (1, 3, 5, 7, 9) if k * hz(midi) < 14000)
    else:
        x = np.sin(ph) + 0.5 * np.sin(2 * ph) * np.exp(-t / 0.12) + 0.3 * np.sin(3 * ph) * np.exp(-t / 0.07)
    return x * env(n, SR, 0.008, 0.07) * (0.6 + 0.4 * np.exp(-t / 0.25))


class Kit:
    def __init__(self, seed):
        r = rng(seed)
        n = seconds(SR, 0.45)
        t = np.arange(n) / SR
        self.kick = np.sin(TAU * np.cumsum(48 + 110 * np.exp(-t / 0.028)) / SR) * decay(n, SR, 0.13)
        self.kick[:400] += noise(r, 400, SR, 1000, 6000) * decay(400, SR, 0.002) * 0.25
        m = seconds(SR, 0.3)
        self.snare = noise(r, m, SR, 900, 8000) * decay(m, SR, 0.07) * 0.45 \
            + np.sin(TAU * 188 * np.arange(m) / SR) * decay(m, SR, 0.045) * 0.6
        self.clap = np.zeros(m)
        for off in (0.0, 0.011, 0.022):
            k = seconds(SR, 0.12)
            dsp.add_clip(self.clap, seconds(SR, off), noise(r, k, SR, 900, 3800) * decay(k, SR, 0.025) * 0.4)
        self.hat = noise(r, seconds(SR, 0.06), SR, 7000, 14000) * decay(seconds(SR, 0.06), SR, 0.012) * 0.22
        self.open_hat = noise(r, seconds(SR, 0.3), SR, 6000, 13000) * decay(seconds(SR, 0.3), SR, 0.09) * 0.18
        c = seconds(SR, 1.8)
        self.crash = noise(r, c, SR, 3500, 13000) * decay(c, SR, 0.55, 0.003) * 0.25


class Song:
    """Pistes séparées, écrites en temps (noires) ; tout rebondit au début : la boucle est parfaite."""

    def __init__(self, name, bpm, bars):
        self.name = name
        self.beat = 60.0 / bpm
        self.n = seconds(SR, bars * 4 * self.beat)
        self.tracks = {k: np.zeros((2, self.n)) for k in ("drums", "bass", "chords", "lead")}
        self.kicks = []

    def hit(self, track, beat, x, gain=1.0, pan=0.0):
        add(self.tracks[track], seconds(SR, beat * self.beat), x[None, :] * pan_gains(pan)[:, None], gain)

    def render(self, levels, pump, rms, wet=0.12, quality=5.0):
        t = self.tracks
        # La basse et les accords s'effacent sous la grosse caisse (effet « pompe »).
        duck = np.ones(self.n)
        k = seconds(SR, self.beat * 0.8)
        dip = 1.0 - pump * np.exp(-np.arange(k) / (SR * 0.09))
        dip[:200] = np.linspace(1.0, dip[200], 200)
        for b in self.kicks:
            s = seconds(SR, b * self.beat) % self.n
            idx = (s + np.arange(k)) % self.n
            duck[idx] = np.minimum(duck[idx], dip)
        for name in ("bass", "chords"):
            t[name] *= duck
        lead = t["lead"]
        delay = seconds(SR, self.beat * 0.75)
        echo = np.roll(lead, delay, axis=1)[::-1] * 0.28 + np.roll(lead, delay * 2, axis=1) * 0.13
        t["lead"] = lead + dsp.shape(echo, SR, dsp.band(400, 4500, 1))
        # Rééquilibrage mesuré : sans lui le grave prenait 80 % de l'énergie.
        trim = {"drums": 0.82, "bass": 0.62, "chords": 1.5, "lead": 1.6}
        levels = {name: levels[name] * trim[name] for name in levels}
        mix = sum(t[name] * levels[name] for name in t)
        send = (t["chords"] * levels["chords"] + t["lead"] * levels["lead"] + 0.25 * t["drums"])
        send = dsp.shape(send, SR, dsp.band(250, 7000, 1))
        room = dsp.reverb(send, SR, dsp.stadium_ir(rng(self.name + "ir"), SR, 1.4, 0.015, 6000), 1.0, True)
        mix = mix + wet * room
        mix = dsp.shape(mix, SR, dsp.band(32, 17000, 2))
        dsp.save("music/" + self.name, dsp.master(mix, rms, -2.0), SR, quality)


def drum_bar(song, kit, r, bar, style, fill=False):
    b = bar * 4
    if style == "none":
        return
    kicks = {"four": (0, 1, 2, 3), "funk": (0, 0.75, 2, 2.5), "half": (0, 2.5), "intro": (0, 1, 2, 3)}[style]
    for at in kicks:
        song.hit("drums", b + at, kit.kick, 1.0)
        song.kicks.append(b + at)
    if style != "intro":
        for at in ((1, 3) if style != "half" else (2,)):
            song.hit("drums", b + at, kit.snare, 0.8)
            song.hit("drums", b + at, kit.clap, 0.55, 0.15)
    step = 0.25 if style == "funk" else 0.5
    for i in range(int(4 / step)):
        at = i * step
        accent = 1.0 if (at % 1.0) == 0.5 else (0.55 if at % 0.5 == 0 else 0.35)
        song.hit("drums", b + at, kit.hat, accent * r.uniform(0.85, 1.1), 0.35)
    if style == "four":
        for at in (0.5, 1.5, 2.5, 3.5):
            song.hit("drums", b + at, kit.open_hat, 0.6, -0.3)
    if fill:
        for i, at in enumerate((3.0, 3.25, 3.5, 3.625, 3.75, 3.875)):
            song.hit("drums", b + at, kit.snare, 0.35 + 0.09 * i, -0.2 + 0.08 * i)


def compose(name, bpm, form, progs, melodies, bass_lines, style):
    """form : liste de (section, mesures, batterie, parties jouées)."""
    bars = sum(f[1] for f in form)
    song = Song(name, bpm, bars)
    kit = Kit(name + "kit")
    r = rng(name)
    bar = 0
    for section, length, drums, parts in form:
        prog = progs[section]
        if drums in ("four", "funk"):
            song.hit("drums", bar * 4, kit.crash, 0.8, -0.2)
        for i in range(length):
            b = (bar + i) * 4
            root, chord = prog[i % len(prog)]
            drum_bar(song, kit, r, bar + i, drums, fill=(i == length - 1 or i % 8 == 7))
            if "bass" in parts:
                for at, dur, offset in bass_lines[style["bass"].get(section, "a")]:
                    song.hit("bass", b + at, bass_note(root + offset, dur * song.beat * 0.9))
            if "stab" in parts:
                for at, dur in style["stab"]:
                    for j, note in enumerate(chord):
                        song.hit("chords", b + at, stab_note(note, dur * song.beat, style["cutoff"]), 0.45, -0.5 + j * 0.34)
            if "pad" in parts:
                for j, note in enumerate(chord):
                    song.hit("chords", b, pad_note(note, 4 * song.beat), 0.3, -0.75 + j * 0.5)
            if "arp" in parts:
                for s in range(16):
                    note = chord[(0, 1, 2, 3, 2, 1)[s % 6] % len(chord)] + 12
                    song.hit("chords", b + s * 0.25, lead_note(note, 0.22 * song.beat, "pluck"), 0.16, 0.6 if s % 2 else -0.6)
            if "lead" in parts:
                mel = melodies[section]
                for at, dur, note in mel[i % len(mel)]:
                    song.hit("lead", b + at, lead_note(note, dur * song.beat * 0.92, style["lead"].get(section, "square")))
        bar += length
    return song


def menu_one():
    """« Coup d'envoi » : funk en mi mineur, 116 à la noire, 60 mesures."""
    progs = {
        "A": [(40, (55, 59, 62, 66)), (45, (55, 60, 64, 67)), (40, (55, 59, 62, 66)), (47, (54, 57, 62, 66))],
        "B": [(48, (55, 59, 60, 64)), (50, (57, 60, 62, 66)), (47, (54, 57, 59, 62)), (40, (55, 59, 62, 64))],
        "C": [(45, (52, 55, 60, 64)), (45, (52, 55, 60, 64)), (47, (54, 57, 59, 63)), (47, (54, 57, 59, 63))],
    }
    bass = {"a": [(0, .5, 0), (.75, .25, 12), (1.5, .25, 0), (2, .25, 0), (2.5, .5, 10), (3.25, .25, 7), (3.5, .5, 12)],
            "b": [(0, .75, 0), (1, .25, 0), (1.5, .5, 7), (2, .5, 12), (2.75, .25, 10), (3, .5, 7), (3.5, .5, 5)],
            "c": [(0, 1.5, 0), (2, 1.5, 0)]}
    mel_a = [[(.5, .25, 71), (.75, .25, 74), (1.5, .5, 76), (2.5, .25, 74), (3, .5, 71)],
             [(0, .75, 72), (1, .5, 69), (2.5, .5, 67), (3, .75, 69)],
             [(.5, .25, 71), (.75, .25, 74), (1.5, .5, 76), (2.5, .25, 79), (3, .5, 76)],
             [(0, .5, 74), (.75, .25, 71), (1.5, 1.5, 69)]]
    mel_b = [[(0, 1, 79), (1, .5, 76), (1.5, 1, 79), (3, .5, 81), (3.5, .5, 79)],
             [(0, 1.5, 78), (2, .5, 74), (2.5, 1, 76)],
             [(0, 1, 74), (1, .5, 71), (1.5, 1, 74), (3, .5, 76), (3.5, .5, 74)],
             [(0, 2.5, 76), (3, .25, 71), (3.5, .25, 74)]]
    form = [("A", 4, "intro", ("stab",)), ("A", 8, "funk", ("bass", "stab")), ("A", 8, "funk", ("bass", "stab", "lead")),
            ("B", 8, "four", ("bass", "stab", "lead", "pad")), ("A", 8, "funk", ("bass", "stab", "lead", "arp")),
            ("C", 8, "half", ("bass", "pad", "arp")), ("B", 8, "four", ("bass", "stab", "lead", "pad", "arp")),
            ("B", 8, "four", ("bass", "stab", "lead", "pad"))]
    style = {"bass": {"B": "b", "C": "c"}, "stab": [(.5, .25), (1.75, .25), (2.5, .2), (3.5, .25)],
             "cutoff": 2600.0, "lead": {"A": "square", "B": "pluck"}}
    song = compose("menu_1", 116, form, progs, {"A": mel_a, "B": mel_b}, bass, style)
    song.render({"drums": 0.62, "bass": 0.2, "chords": 0.3, "lead": 0.22}, 0.3, -15.0)


def menu_two():
    """« Pleine lucarne » : électro en la mineur, 126 à la noire, 64 mesures."""
    am, f, c, g, dm, e = ((45, (57, 60, 64, 69)), (41, (57, 60, 65, 69)), (48, (55, 60, 64, 67)),
                          (43, (55, 59, 62, 67)), (50, (57, 62, 65, 69)), (40, (56, 59, 64, 68)))
    progs = {"I": [am, am, f, g], "A": [am, f, c, g], "B": [f, g, am, c], "C": [dm, f, am, e]}
    bass = {"a": [(.5, .4, 0), (1.5, .4, 0), (2.5, .4, 0), (3.5, .4, 12)],
            "b": [(.5, .25, 0), (.75, .25, 0), (1.5, .4, 12), (2.5, .25, 0), (2.75, .25, 7), (3.5, .4, 12)],
            "c": [(0, 3.5, 0)]}
    mel_a = [[(0, .75, 81), (.75, .75, 76), (1.5, .5, 72), (2, 1, 76), (3.5, .5, 79)],
             [(0, 1.5, 77), (2, .5, 76), (2.5, .5, 72), (3, 1, 69)],
             [(0, .75, 79), (.75, .75, 76), (1.5, .5, 72), (2, 1, 76), (3.5, .5, 72)],
             [(0, 2, 74), (2.5, .5, 71), (3, .5, 74), (3.5, .5, 79)]]
    mel_b = [[(0, .5, 81), (.5, .5, 84), (1, 1, 81), (2.5, .5, 79), (3, 1, 81)],
             [(0, 1, 83), (1, .5, 79), (1.5, 1.5, 74), (3.5, .5, 83)],
             [(0, .5, 84), (.5, .5, 83), (1, 1, 81), (2, .5, 76), (2.5, 1.5, 81)],
             [(0, 1.5, 79), (1.5, .5, 76), (2, 2, 72)]]
    form = [("I", 8, "intro", ("arp", "pad")), ("A", 8, "four", ("bass", "stab")),
            ("A", 8, "four", ("bass", "stab", "lead")), ("B", 8, "four", ("bass", "stab", "lead", "arp", "pad")),
            ("C", 8, "none", ("pad", "arp")), ("A", 8, "half", ("bass", "lead", "pad")),
            ("B", 8, "four", ("bass", "stab", "lead", "arp", "pad")), ("I", 8, "four", ("bass", "stab", "arp"))]
    style = {"bass": {"B": "b", "C": "c"}, "stab": [(0, .3), (.75, .3), (1.5, .4), (3, .3)],
             "cutoff": 3200.0, "lead": {"A": "pluck", "B": "square"}}
    song = compose("menu_2", 126, form, progs, {"A": mel_a, "B": mel_b}, bass, style)
    song.render({"drums": 0.66, "bass": 0.22, "chords": 0.28, "lead": 0.21}, 0.55, -14.5)


def prematch():
    """« Le tunnel » : lent et tendu, ré mineur, 96 à la noire, 24 mesures."""
    progs = {"A": [(38, (57, 62, 65, 69)), (34, (58, 62, 65, 70)), (41, (57, 60, 65, 69)), (36, (55, 60, 64, 67))]}
    bass = {"a": [(0, .4, 0), (.5, .4, 0), (1, .4, 0), (1.5, .4, 0), (2, .4, 0), (2.5, .4, 0), (3, .4, 0), (3.5, .4, 12)]}
    mel = [[(0, 1.5, 74), (1.5, .5, 77), (2, 2, 81)], [(0, 1.5, 82), (1.5, .5, 81), (2, 2, 77)],
           [(0, 1.5, 81), (1.5, .5, 79), (2, 2, 77)], [(0, 3, 76), (3, 1, 79)]]
    form = [("A", 8, "half", ("bass", "pad")), ("A", 8, "half", ("bass", "pad", "lead")),
            ("A", 8, "four", ("bass", "pad", "lead", "arp"))]
    style = {"bass": {}, "stab": [], "cutoff": 2000.0, "lead": {"A": "square"}}
    song = compose("prematch", 96, form, progs, {"A": mel}, bass, style)
    song.render({"drums": 0.55, "bass": 0.18, "chords": 0.36, "lead": 0.2}, 0.35, -16.0, 0.2)


def celebration():
    """« Tour d'honneur » : fanfare en do majeur, 124 à la noire, 16 mesures."""
    progs = {"A": [(48, (60, 64, 67, 72)), (41, (60, 65, 69, 72)), (43, (59, 62, 67, 74)), (48, (60, 64, 67, 72))]}
    bass = {"a": [(0, .5, 0), (.75, .25, 0), (1, .5, 7), (2, .5, 12), (2.75, .25, 7), (3, .5, 4), (3.5, .5, 7)]}
    mel = [[(0, .5, 72), (.5, .25, 72), (.75, .25, 76), (1, 1, 79), (2, .5, 76), (2.5, 1.5, 84)],
           [(0, 1, 81), (1, .5, 77), (1.5, 1, 81), (3, 1, 84)],
           [(0, 1, 83), (1, .5, 79), (1.5, 1, 74), (3, .5, 79), (3.5, .5, 83)],
           [(0, 2.5, 84), (3, .5, 79), (3.5, .5, 76)]]
    form = [("A", 8, "four", ("bass", "stab", "lead")), ("A", 8, "four", ("bass", "stab", "lead", "arp", "pad"))]
    style = {"bass": {}, "stab": [(0, .4), (1.5, .25), (2, .4), (3.5, .25)], "cutoff": 3500.0, "lead": {"A": "square"}}
    song = compose("celebration", 124, form, progs, {"A": mel}, bass, style)
    song.render({"drums": 0.6, "bass": 0.19, "chords": 0.3, "lead": 0.25}, 0.3, -15.0)


if __name__ == "__main__":
    menu_one()
    menu_two()
    prematch()
    celebration()
