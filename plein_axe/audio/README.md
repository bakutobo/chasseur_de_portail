# Sons de Plein Axe

Tous les sons sont fabriqués par le jeu lui-même (synthèse en Python, aucune ressource externe).

## Refaire les sons

```
"C:\Program Files\Blender Foundation\Blender 4.5\4.5\python\bin\python.exe" tools/audio/build.py
Godot_v4.8-stable_win64_console.exe --headless --audio-driver Dummy --path . --import
```

Compter environ 8 minutes (la foule surtout). `ffmpeg` doit être dans le PATH. Graines fixes : mêmes sons à chaque fois.

| Fichier | Rôle |
|---|---|
| `tools/audio/dsp.py` | filtres, réverbération, niveaux, écriture .ogg |
| `tools/audio/voices.py` | voix à formants, mains, tambour, sifflets du public |
| `tools/audio/make_crowd.py` | foule, chants, pluie |
| `tools/audio/make_sfx.py` | terrain et interface |
| `tools/audio/make_music.py` | les quatre musiques (notes écrites dans le script) |
| `tools/audio/analyze.py [dossier]` | mesures, et spectrogrammes si un dossier est donné |
| `tools/audio/test_audio.gd` | essai muet de `AudioHub` |

## Contenu (`assets/audio/`, 68 fichiers, environ 9,3 Mo)

- `crowd/` : 3 boucles (calme 23 s, attentive 19 s, excitée 17 s), montée, « oh », acclamation, huées, applaudissements, murmure (2 variantes chacun), but local et but visiteur, 4 chants inventés en version domicile et parcage visiteur, pluie.
- `sfx/` : frappes (3 forces × 3), rebonds, contrôles, chocs, gants, poteau, filet, glissades, pas dans l'herbe, sifflet court, long et triple de fin.
- `ui/` : `move`, `select`, `back`, `error`, `whoosh`, `coin`.
- `music/` : `menu_1` « Coup d'envoi » (2 min 04), `menu_2` « Pleine lucarne » (2 min 02), `prematch` « Le tunnel » (60 s), `celebration` « Tour d'honneur » (31 s).

## Utilisation (autoload `AudioHub`)

API : voir `docs/CONTRATS.md`. Précisions :

- `play_music("menu")` enchaîne les deux morceaux ; `"none"` fait un fondu de sortie.
- En match (`start_match_ambience` … `stop_match_ambience`), la musique est baissée de 11 dB (3 dB pour la célébration).
- `size` : 0 à 1 ; une capacité en places est acceptée (divisée par 60 000).
- La pluie démarre si `Game.pending.weather == MT.Weather.RAIN` au lancement de l'ambiance.
- `set_excitement(level, team)` : la foule monte vite et retombe lentement ; l'équipe 1 (visiteurs) compte pour 65 %.
- `stop_all()` coupe tout (hors contrat, utile aux essais).
- Bus `Musique`, `Foule`, `Effets`, `Voix` créés au démarrage, réglés par `vol_*`, avec un limiteur sur `Master`. Rien n'utilise encore `Voix`.
- Sons placés : 16 lecteurs 3D. Le volume dépend de la distance au `listener` reçu par `on_event` ; la caméra active ne sert qu'au placement gauche / droite.

## Ce que `on_event` suppose

L'équipe 0 est l'équipe locale. `team` vaut : pour `GOAL`, l'équipe qui marque ; pour `SHOT`, `SAVE`, `NEAR_MISS`, l'équipe qui agit (tireur, ou **gardien** pour `SAVE`) ; pour `YELLOW`/`RED`, le joueur sanctionné ; pour `FOUL`, on lit `data.victim`.
