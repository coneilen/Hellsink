# Creature sculpting

From the repository root, regenerate all models with Python 3 and NumPy:

```sh
~/Applications/Blender.app/Contents/Resources/5.3/python/bin/python3.13 tools/sculpt/build.py
```

Append `hollow`, `skitter`, `cantor`, `lancer`, `brood`, `wraith`, `regent` or `survivor` to rebuild an individual model. Reimport in Godot after baking. The checked-in GLB files include joint weights and surface attributes; the game never runs Python. `glb.py` packs the material ID, tip falloff and rest positions into the two UV sets for `creatures/flesh.gdshader` and `player/relic.gdshader`. The survivor is the gloved, armored camera-space rig; `player/gear.gd` attaches the ten separate modules.

Author a Python `def sculpt(m):` function per species. All coordinates in absolute Godot metres at rest, feet y=0, facing **negative Z**, positive Y up. Mirror X for left/right. Pigments are six hex digits in sRGB without `#`. The generator bakes smooth volumetric meshes, vertex paint, hair and rigging to GLB. Mesh functions:

```python
m.bone(name, parent, pivot) # parent is another bone name, or None for the single root. Pivots absolute at rest.
m.flesh(bone, center, radii, color, rotation=(0,0,0), blend=0.018) # smooth union ellipsoid within this bone
m.muscle(bone, a, b, rx, rz, color, blend=0.018) # stretched ellipsoid, endpoints a,b are poles. local Y along a->b
m.cut(bone, center, radii, rotation=(0,0,0)) # subtracts from this bone's flesh only
m.oval(bone, center, radii, color, material='hide', rotation=(0,0,0)) # separate smooth ellipsoid
m.tube(bone, points, radii, color, material='hide', sides=10, steps=3, ridges=0) # curved sweep, at least 2 points, matching scalar radii; ridges = number of rings to corrugate along length
m.fur(bone, center, radii, direction, length, count, color, axis=(0,1,0), spread=0.7) # groom over an ellipsoid, aim axis points OUT from surface. spread is sampling cone half-angle in radians (pi for full sphere). length in metres, count is individual tapered locks.
```

Rotation = Euler XYZ radians. Materials: `hide`, `horn`, `bone` (incl. teeth), `wet` (blood, muscle, tongue), `eye` (emissive), `fur`, `void` (black mouth), `claw`. All `flesh`/`muscle` are hide, one smooth blended volume per bone. Sculpt sampling is 6.5–12.5 mm with finer head resolution; build thin details with `tube`/`oval`. Bones must be lower_snake_case, parent first. Overlap joins. No textures required; surface grain, blood, pores, strand roughness etc handled by shared shader.

Motion script `extends RefCounted` with `func animate(rig, t: float, moving: float, windup: float, hurt: float) -> void:`. Set local rotation via `rig.bend("bone_name", Vector3(x,y,z))` radians relative to neutral rest, and `rig.slide("bone_name", Vector3(dx,dy,dz))` offset from local rest. Identity rest rotations, hierarchical, t in seconds, other parameters 0..1. Always set full pose each frame. No class_name. Godot +X rotation tilts forward-facing nose up, lower jaw opens via negative X. Keep movement legible at gameplay distances.
