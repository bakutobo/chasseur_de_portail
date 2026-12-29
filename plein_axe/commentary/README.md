# Commentaires écrits

```gdscript
const Commentator := preload("res://commentary/commentator.gd")
var com := Commentator.new()
com.setup(config)                      # à chaque match
var line := com.on_event(ev, state)    # pour chaque événement, après sim.step()
# {} ou { text, priority, duration, key }
```

- L'affichage remplace la phrase à l'écran par toute nouvelle phrase reçue : le choix de couper ou non est déjà fait ici.
- `duration` est en secondes réelles. `priority` va de 1 (jeu courant) à 5 (but, expulsion, fin).
- `key` vaut `catégorie.rang` (`goal.3`). Quand un but est suivi d'une phrase sur le passeur : `goal.3+goal_assist.1`.
- L'option `Settings` « commentary » est à lire par l'affichage : ce module ne touche à aucun nœud.
- Le module ne consomme pas `state.rng` : il ne change pas le match.
- Une phrase récemment dite n'est pas reprise, y compris d'un match à l'autre (tant que le jeu reste ouvert).

Les phrases sont dans `lines.gd`. Ajouter les nouvelles à la fin de leur liste.

Test :

```
Godot_v4.8-stable_win64_console.exe --headless --audio-driver Dummy --path . -s res://tests/commentary_test.gd
```
