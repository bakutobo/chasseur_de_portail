# Tourne un personnage Tripo pour qu'il regarde vers l'avant, puis l'exporte en glb.
import bpy, sys, math
entree, sortie = sys.argv[sys.argv.index("--") + 1:]
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.fbx(filepath=entree, automatic_bone_orientation=False)
arm = [o for o in bpy.data.objects if o.type == 'ARMATURE'][0]
for o in bpy.data.objects:
    print("OBJ", o.name, o.type, o.parent.name if o.parent else None, tuple(round(v,3) for v in o.rotation_euler), tuple(round(v,3) for v in o.scale))
racines = [o for o in bpy.data.objects if o.parent is None]
for o in racines:
    o.matrix_world = __import__('mathutils').Matrix.Rotation(math.radians(-90), 4, 'Z') @ o.matrix_world
bpy.ops.object.select_all(action='SELECT')
bpy.context.view_layer.objects.active = arm
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
b = arm.data.bones
for n in ["mixamorig:LeftUpLeg", "mixamorig:LeftToeBase", "mixamorig:LeftFoot", "mixamorig:LeftHand", "mixamorig:Head"]:
    print("OS", n, tuple(round(v, 2) for v in (arm.matrix_world @ b[n].head_local)))
bpy.ops.export_scene.gltf(filepath=sortie, export_format='GLB', export_animations=False, export_image_format='JPEG', export_yup=True)
