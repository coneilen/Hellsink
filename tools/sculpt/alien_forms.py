"""Bilateral sweeps and hard-edged growths for the creature sculptor."""

import numpy as np


def side(m, sign):
    def point(x, y, z):
        return sign * x, y, z

    def sweep(bone, path, radii, color, material='hide', **kw):
        m.tube(bone, [point(*v) for v in path], radii, color, material, **kw)

    return point, sweep


def prism(m, bone, path, widths, depths, axis, colors, material='horn', luminous=()):
    """Sweep a kite section, keeping a narrow mineral seam on either ridge.

    Duplicate the vertices between facets so that the light breaks at each
    edge. Close the roots as they can rotate away from the parent tissue.
    """
    def unit(v):
        return v / np.linalg.norm(v, axis=1, keepdims=True)

    centers = np.asarray(path)
    tangent = unit(np.gradient(centers, axis=0))
    normal = unit(np.cross(tangent, axis))
    wide = np.cross(normal, tangent) * np.array(widths)[:, None]
    deep = normal * np.array(depths)[:, None]
    profile = [(1, 0), (.17, .95), (.04, 1), (-1, 0), (-.17, -.95), (-.04, -1)]
    strips = [centers + a*wide + b*deep for a, b in profile]
    i = np.arange(len(path)-1)[:, None] * 2
    faces = (i + [0, 1, 2, 2, 1, 3]).reshape(-1, 3)
    for j, a in enumerate(strips):
        vertices = np.stack((a, strips[(j+1) % len(strips)]), axis=1)
        mat = 'eye' if j in luminous else material
        m._emit(bone, vertices, faces, colors[j % len(colors)], mat)
    cap = np.array([[0, 1, 2], [0, 2, 3], [0, 3, 4], [0, 4, 5]])
    m._emit(bone, np.array(strips)[:, 0], cap[:, ::-1], colors[0], material)
    m._emit(bone, np.array(strips)[:, -1], cap, colors[2], material)
