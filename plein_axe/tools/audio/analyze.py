"""Mesures sur les .ogg produits (décodés par ffmpeg). Usage : analyze.py [dossier_images]
Crête, RMS, saturation, saut au point de bouclage, répartition du spectre, fluctuations lentes."""
import glob
import os
import subprocess
import sys

import numpy as np

from dsp import OUT, db

LOOPS = ("crowd/loop_", "crowd/rain", "music/")


def load(path, sr=44100):
    probe = subprocess.run(["ffprobe", "-v", "error", "-show_entries", "stream=channels,sample_rate", "-of",
                            "csv=p=0", path], capture_output=True, text=True, check=True).stdout.strip().split(",")
    sr, ch = int(probe[0]), int(probe[1])
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", path, "-f", "f32le", "-"], capture_output=True, check=True).stdout
    return np.frombuffer(raw, "<f4").reshape(-1, ch).T.astype(float), sr


def share(x, sr, lo, hi):
    p = np.abs(np.fft.rfft(x.mean(axis=0))) ** 2
    f = np.fft.rfftfreq(x.shape[1], 1.0 / sr)
    return float(p[(f >= lo) & (f < hi)].sum() / p.sum())


def seam(x):
    """Saut entre dernier et premier échantillon, rapporté au 99,9e centile des sauts internes."""
    d = np.abs(np.diff(x, axis=1))
    return float(np.max(np.abs(x[:, 0] - x[:, -1]) / (np.percentile(d, 99.9, axis=1) + 1e-9)))


def seam_level(x, sr):
    """Écart de niveau (dB) entre les 100 ms avant et après la couture."""
    k = sr // 10
    return db(np.sqrt(np.mean(x[:, :k] ** 2))) - db(np.sqrt(np.mean(x[:, -k:] ** 2)))


def fluctuation(x, sr):
    """Écart-type du niveau (dB) par tranches de 100 ms, et part de la modulation sous 4 Hz."""
    k = sr // 10
    fine = sr // 50
    m = x.mean(axis=0)
    lv = np.array([np.sqrt(np.mean(m[i:i + k] ** 2)) for i in range(0, m.size - k, k)])
    e = np.array([np.sqrt(np.mean(m[i:i + fine] ** 2)) for i in range(0, m.size - fine, fine)])
    s = np.abs(np.fft.rfft(e - e.mean())) ** 2
    f = np.fft.rfftfreq(e.size, 0.02)
    return float(np.std(20 * np.log10(lv + 1e-9))), float(s[f < 4].sum() / s.sum())


def peak_freq(x, sr):
    p = np.abs(np.fft.rfft(x[0]))
    return float(np.fft.rfftfreq(x.shape[1], 1.0 / sr)[np.argmax(p)])


def main():
    pics = sys.argv[1] if len(sys.argv) > 1 else None
    files = sorted(glob.glob(os.path.join(OUT, "*", "*.ogg")))
    total, clipped, worst_peak = 0, 0, -99.0
    print("fichier                    durée  crête    RMS | <300  300-3k  >3k | couture  dB   | fluct(dB) <4Hz")
    for path in files:
        rel = os.path.relpath(path, OUT).replace("\\", "/")[:-4]
        x, sr = load(path)
        total += os.path.getsize(path)
        clipped += int(np.sum(np.abs(x) >= 0.999))
        worst_peak = max(worst_peak, db(np.max(np.abs(x))))
        line = "%-24s %7.2f %6.1f %6.1f | %4.0f%% %5.0f%% %4.0f%% |" % (
            rel, x.shape[1] / sr, db(np.max(np.abs(x))), db(np.sqrt(np.mean(x ** 2))),
            100 * share(x, sr, 0, 300), 100 * share(x, sr, 300, 3000), 100 * share(x, sr, 3000, sr))
        if rel.startswith(LOOPS):
            std, low = fluctuation(x, sr)
            line += " %5.2f %+5.1f | %5.2f %3.0f%%" % (seam(x), seam_level(x, sr), std, 100 * low)
        else:
            line += " début %.3f fin %.3f" % (np.max(np.abs(x[:, 0])), np.max(np.abs(x[:, -1])))
        if "whistle" in rel:
            w = x[0, : int(0.25 * sr)]
            an = np.fft.fft(w)
            an[w.size // 2:] = 0
            env_ = np.abs(np.fft.ifft(an))[sr // 40:-sr // 20]
            spec = np.abs(np.fft.rfft(env_ - env_.mean()))
            fq = np.fft.rfftfreq(env_.size, 1.0 / sr)
            sel = (fq > 15) & (fq < 120)
            line += "  pic %.0f Hz, bille %.0f Hz" % (peak_freq(x, sr), fq[sel][np.argmax(spec[sel])])
        print(line)
        if pics and rel in ("crowd/loop_calm", "crowd/loop_excited", "crowd/goal_home", "crowd/chant_home_1",
                            "sfx/whistle_end", "crowd/aww_1", "music/menu_1", "music/menu_2"):
            os.makedirs(pics, exist_ok=True)
            subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", path, "-lavfi",
                            "aformat=channel_layouts=mono,aresample=16000,showspectrumpic=s=1000x400:legend=1:fscale=lin:drange=80",
                            os.path.join(pics, rel.replace("/", "_") + ".png")], check=True)
    print("\n%d fichiers, %.2f Mo au total, crête max %.1f dBFS, échantillons saturés : %d" % (
        len(files), total / 1048576, worst_peak, clipped))


if __name__ == "__main__":
    main()
