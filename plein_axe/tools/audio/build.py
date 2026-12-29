"""Refait tous les sons. Lancer avec le Python de Blender (numpy) ; ffmpeg doit être dans le PATH :
"C:\\Program Files\\Blender Foundation\\Blender 4.5\\4.5\\python\\bin\\python.exe" tools/audio/build.py
"""
import os
import runpy
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)

for script in ("make_sfx.py", "make_crowd.py", "make_music.py"):
    print("==", script)
    sys.argv = [script]
    runpy.run_path(os.path.join(HERE, script), run_name="__main__")
