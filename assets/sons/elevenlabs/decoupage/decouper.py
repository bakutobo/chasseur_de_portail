# Découpe les deux packs ElevenLabs en sons séparés (.ogg) pour le jeu.
import json, subprocess, sys, os, array
ICI = os.path.dirname(os.path.abspath(__file__))
SORTIE = sys.argv[1]
os.makedirs(SORTIE, exist_ok=True)

def decoder(chemin):
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", chemin, "-f", "s16le", "-ac", "1", "-ar", "44100", "-"],
                         capture_output=True, check=True).stdout
    pcm = array.array("h"); pcm.frombytes(raw); return pcm

def ecrire(nom, morceaux):
    # morceaux : un (mono) ou deux (gauche, droite) tableaux de même longueur
    if len(morceaux) == 1:
        data = morceaux[0].tobytes(); ac = "1"
    else:
        g, d = morceaux; n = min(len(g), len(d)); s = array.array("h", [0]) * (2 * n)
        s[0::2] = g[:n]; s[1::2] = d[:n]; data = s.tobytes(); ac = "2"
    subprocess.run(["ffmpeg", "-y", "-v", "error", "-f", "s16le", "-ac", ac, "-ar", "44100", "-i", "-",
                    "-c:a", "libvorbis", "-q:a", "6", os.path.join(SORTIE, nom + ".ogg")], input=data, check=True)

# 1. Les sons ponctuels (mono), sans les boucles.
# Un autre pack se découpe en donnant son nom : `decouper.py SORTIE pack_arc`.
PACK = sys.argv[2] if len(sys.argv) > 2 else "pack"
pcm = decoder(os.path.join(ICI, PACK + ".mp3")); n = len(pcm)
tab = json.load(open(os.path.join(ICI, "decoupe_" + PACK + ".json")))
compte = 0
for nom, debut, longueur in tab:
    if nom.endswith("_boucle"):
        continue
    d = max(0, debut - 13230); fin_recherche = min(n, debut + 13230)
    pic = max(abs(x) for x in pcm[debut:min(n, debut + longueur)]) or 1
    # Le début : le premier instant où le son dépasse 4 % de son pic
    # (le petit souffle d'avant, presque muet, est coupé : le son part pile).
    while d < fin_recherche and abs(pcm[d]) < max(33, pic * 0.04): d += 1
    if d >= fin_recherche: d = debut
    d = max(0, d - 132); f = min(n, d + longueur + 220)
    ecrire(nom, [pcm[d:f]]); compte += 1
print(compte, "sons ponctuels")
if PACK != "pack":
    sys.exit()   # Seul le premier pack a des boucles.

# 2. Les boucles (stéréo, canal gauche puis canal droit dans le pack).
boucles = [["crypte_boucle","G",44100,1102511],["eau_fontaine_boucle","G",1190711,661500],["forge_feu_boucle","G",1896311,661500],["foule_boucle","G",2601911,1102511],["oiseaux_boucle","G",3748522,1102511],["portail_boucle","G",4895133,529200],["torche_boucle","G",5468433,661500],["vent_ruines_boucle","G",6174033,1102511],["crypte_boucle","D",7320644,1102511],["eau_fontaine_boucle","D",8467255,661500],["forge_feu_boucle","D",9172855,661500],["foule_boucle","D",9878455,1102511],["oiseaux_boucle","D",11025066,1102511],["portail_boucle","D",12171677,529200],["torche_boucle","D",12744977,661500],["vent_ruines_boucle","D",13450577,1102511]]
pcm = decoder(os.path.join(ICI, "pack_boucles.mp3"))
seuil = int(32767 * 10 ** (-60 / 20))
i = int(0.7 * 44100)
while abs(pcm[i]) <= seuil: i += 1
decalage = i - 44100
print("decalage mp3 :", decalage, "echantillons")
canaux = {}
for nom, canal, debut, longueur in boucles:
    d = debut + decalage
    canaux.setdefault(nom, {})[canal] = pcm[d:d + longueur]
for nom, c in canaux.items():
    ecrire(nom, [c["G"], c["D"]])
print(len(canaux), "boucles")
