"""Bake the creature library offline with Python + NumPy. All distances are metres."""
import importlib
import sys
from collections import defaultdict
from pathlib import Path

import numpy as np

import glb


MATERIALS = ('hide', 'horn', 'bone', 'wet', 'eye', 'fur', 'void', 'claw')
OUTPUT = Path(__file__).resolve().parents[2] / 'creatures' / 'models'


def unit(v):
    return v / np.maximum(np.linalg.norm(v, axis=-1, keepdims=True), 1e-9)


def pigment(color):
    # glTF vertex colors are linear.
    if not isinstance(color, str):
        return np.asarray(color)
    return (np.array(list(bytes.fromhex(color.lstrip('#')))) / 255.) ** 2.2


def rotate(angles):
    if np.shape(angles) == (3, 3):
        return angles
    x, y, z = np.cos(angles)
    a, b, c = np.sin(angles)
    return (np.array([[z, -c, 0], [c, z, 0], [0, 0, 1]]) @
            np.array([[y, 0, b], [0, 1, 0], [-b, 0, y]]) @
            np.array([[1, 0, 0], [0, x, -a], [0, a, x]]))


def transverse(axis):
    guide = np.where(abs(axis[..., 2:3]) < .92, [0., 0., 1.], [0., 1., 0.])
    return unit(np.cross(axis, guide))


def normals(p, f):
    tri = p[f]
    face = np.cross(tri[:, 1]-tri[:, 0], tri[:, 2]-tri[:, 0])
    result = np.zeros_like(p)
    for column in f.T:
        np.add.at(result, column, face)
    return unit(result)


def surface_net(field, color):
    """Place a vertex at the average zero crossing in each occupied voxel.

    Each sign-changing edge is shared by four of these voxels. Connect those
    four vertices with a quad, oriented towards the exterior of the field.
    """
    inside = field < 0
    stride = np.array([field.strides[i] // field.itemsize for i in range(3)])
    crossings = []
    for axis in range(3):
        keys = np.argwhere(np.diff(inside, axis=axis))
        src = keys @ stride
        dst = src + stride[axis]
        a, b = field.flat[src], field.flat[dst]
        t = a / (a - b)
        point = keys + t[:, None] * np.eye(3)[axis]
        left, up = stride[(axis+1) % 3], stride[(axis+2) % 3]
        corners = src[:, None] - [0, left, left+up, up]
        corners[a > 0] = corners[a > 0, ::-1]
        crossings.append((corners, point, np.where(a < 0, src, dst)))
    cells, points, inner = zip(*crossings)
    _, ids = np.unique(np.vstack(cells).reshape(-1), return_inverse=True)
    count = np.bincount(ids)

    def average(values):
        return np.column_stack([np.bincount(ids, weights=np.repeat(v, 4))/count for v in values.T])

    verts = average(np.vstack(points))
    cols = average(color.reshape(-1, 3)[np.concatenate(inner)])
    faces = ids.reshape(-1, 4)[:, [0, 1, 2, 2, 3, 0]].reshape(-1, 3)
    return verts, faces, cols


def lattice(rows, cols):
    idx = np.arange(rows*cols).reshape(rows, cols)
    a, b = idx[:-1].ravel(), np.roll(idx[:-1], -1, axis=1).ravel()
    return np.column_stack((a, b, a+cols, a+cols, b, b+cols)).reshape(-1, 3)


class Creature:
    def __init__(self):
        self.bones = {}
        self.volumes = defaultdict(list)
        self.surfaces = []
        self.rng = np.random.default_rng(3432)

    def bone(self, name, parent, pivot):
        assert name not in self.bones and (parent is None or parent in self.bones), name
        self.bones[name] = parent, np.array(pivot, float)

    def _emit(self, bone, p, f, color, material, detail=0., normal=None):
        assert bone in self.bones, bone
        p = p.reshape(-1, 3)
        if normal is None:
            normal = normals(p, f)
        tint = np.broadcast_to(pigment(color), p.shape)
        uv = np.empty((len(p), 2), dtype='f4')
        uv[:, 0] = (MATERIALS.index(material) + .5) / len(MATERIALS)
        uv[:, 1] = detail
        self.surfaces.append((bone, p, f, normal.reshape(-1, 3), tint, uv))

    def flesh(self, bone, center, radii, color, rotation=(0,0,0), blend=.018):
        self.volumes[bone].append((np.array(center), np.array(radii), pigment(color), rotate(rotation), blend))

    def muscle(self, bone, a, b, rx, rz, color, blend=.018):
        a, b = np.array(a), np.array(b)
        y = unit(b-a)
        x = transverse(y)
        self.flesh(bone, (a+b)*.5, (rx, np.linalg.norm(b-a)*.5, rz), color,
                   np.column_stack((x, y, np.cross(x, y))), blend)

    def cut(self, bone, center, radii, rotation=(0,0,0)):
        self.volumes[bone].append((np.array(center), np.array(radii), None, rotate(rotation), .003))

    def _sculpt(self, bone, volumes):
        bounds = np.array([(c - abs(r)@size, c + abs(r)@size) for c, size, _, r, _ in volumes])
        start = bounds[:, 0].min(0) - .04
        end = bounds[:, 1].max(0) + .04
        # Preserve contours at the lips and eyes. Large, smoother masses have
        # less curvature; spending the same voxel density there triples cost.
        pitch = .0125
        if any(k in bone for k in ('head', 'skull', 'jaw', 'face')):
            pitch = .0065
        elif any(k in bone for k in ('finger', 'hand', 'foot', 'paw', 'ear')):
            pitch = .0085
        shape = np.ceil((end - start)/pitch).astype(int) + 1
        field = np.full(shape, 10., dtype='f4')
        paint = np.zeros((*shape, 3), dtype='f4')
        for (center, radii, color, axes, blend), (lo, hi) in zip(volumes, bounds):
            # Evaluate each ellipsoid in just its own narrow band of the grid.
            pad = blend * 2 + .023
            lower = np.maximum(0, np.floor((lo-start-pad)/pitch).astype(int))
            upper = np.minimum(shape, np.ceil((hi-start+pad)/pitch).astype(int))
            region = tuple(map(slice, lower, upper))
            xyz = np.ogrid[region]
            coord = [(x*pitch + start[i] - center[i]).astype('f4') for i, x in enumerate(xyz)]
            squared = []
            for axis, radius in zip(axes.T, radii):
                d = sum(c * float(k) for c, k in zip(coord, axis)) / float(radius)
                squared.append(d*d)
            # Approximate signed distance, preserving blends across stretched muscles.
            r = np.sqrt(sum(squared))
            gradient = np.sqrt(sum(s / float(l*l) for s, l in zip(squared, radii)))
            dist = (r-1.) * np.where(r < .01, radii.min(), r/np.maximum(gradient, 1e-6))
            old = field[region]
            if color is None:
                np.maximum(old, -dist, out=old)
                continue
            h = np.clip(.5 + .5 * (old-dist) / max(blend, 1e-6), 0, 1)
            old += (dist-old)*h - blend*h*(1-h)
            paint[region] += h[..., None] * (color - paint[region])
        p, f, tint = surface_net(field, paint)
        # One gentle relaxation pass removes the voxel staircase at intersections.
        edges = np.vstack((f[:, [0,1]], f[:, [1,2]], f[:, [2,0]]))
        counts = np.bincount(edges[:, 0])
        neighbors = np.column_stack([np.bincount(edges[:, 0], weights=v[edges[:, 1]])/counts for v in p.T])
        p = start + pitch * (p * .58 + neighbors * .42)
        n = normals(p, f)
        smooth = np.column_stack([np.bincount(edges[:, 0], weights=v[edges[:, 1]])/counts for v in n.T])
        self._emit(bone, p, f, tint, 'hide', normal=unit(n + smooth))

    def oval(self, bone, center, radii, color, material='hide', rotation=(0,0,0)):
        lat = np.linspace(-np.pi/2, np.pi/2, 11)[:, None]
        lon = np.linspace(0, np.pi*2, 18, endpoint=False)[None, :]
        sphere = np.stack(np.broadcast_arrays(np.cos(lat)*np.cos(lon), np.sin(lat),
                                              -np.cos(lat)*np.sin(lon)), axis=-1)
        axes = rotate(rotation)
        p = (sphere*radii) @ axes.T + center
        n = unit((sphere/radii) @ axes.T)
        faces = lattice(11, 18).reshape(-1, 2, 3)
        self._emit(bone, p, np.vstack((faces[18:, 0], faces[:-18, 1])), color, material, normal=n)

    def tube(self, bone, points, radii, color, material='hide', sides=10, steps=3, ridges=0):
        assert len(points) == len(radii) and len(points) >= 2
        rings = max(1+(len(points)-1)*steps, int(ridges*4+1))
        t = np.linspace(0, 1, rings)
        x = t * (len(points)-1)
        k = np.minimum(x.astype(int), len(points)-2)
        f = (x-k)[:, None]
        # Catmull-Rom centerline, with parallel-transported cross sections.
        controls = np.array([points[0], *points, points[-1]], float)
        a, b, c, d = [controls[k+i] for i in range(4)]
        spine = b + .5*f*((c-a) + f*((2*a-5*b+4*c-d) + f*(3*(b-c)+d-a)))
        direction = unit(np.gradient(spine, axis=0))
        axis = transverse(direction[0])
        frames = []
        for v in direction:
            axis = unit(axis - v*np.dot(axis, v))
            frames.append(axis)
        across = np.asarray(frames)
        around = np.cross(direction, across)
        theta = np.arange(sides) * (np.pi*2 / sides)
        radius = np.maximum(.00018, np.interp(x, np.arange(len(radii)), radii))
        radius *= 1 + .067*np.sin(2*np.pi*t*ridges)*(1-t) if ridges else 1
        radial = across[:, None]*np.cos(theta)[:, None] + around[:, None]*np.sin(theta)[:, None]
        p = spine[:, None] + radial * radius[:, None, None]
        ring = np.arange(1, sides-1)
        cap = np.column_stack((ring*0, ring+1, ring))
        faces = np.vstack((lattice(rings, sides), cap, cap[:, ::-1]+(rings-1)*sides))
        self._emit(bone, p, faces, color, material, np.repeat(t, sides))

    def fur(self, bone, center, radii, direction, length, count, color, axis=(0,1,0), spread=.7):
        # Tapered, curved locks, individually groomed and shaded from root to tip.
        rng = self.rng
        axis = unit(np.array(axis, float))
        u = transverse(axis)
        v = np.cross(axis, u)
        count *= 3
        azimuth = rng.uniform(0, 2*np.pi, (count,1))
        height = rng.uniform(np.cos(spread), 1, (count,1))
        radial = axis*height + np.sqrt(1-height**2)*(u*np.cos(azimuth)+v*np.sin(azimuth))
        normal = unit(radial/radii)
        base = center + radial*radii - normal*min(.006, length*.09)
        comb = unit(np.array(direction, float)) + rng.normal(0, .15, (count, 3))
        comb = unit(comb - normal * np.minimum((comb*normal).sum(1, keepdims=True), 0))
        curl = unit(np.cross(comb, normal))
        depth = rng.uniform(.49, 1.23, (count,1)) * length
        half = curl * rng.uniform(.013,.048,(count,1)) * depth
        middle = base + (normal*.35 + comb*.33) * depth
        tip = base + (comb*.95 + normal*.27 + [0,-.11,0]) * depth
        p = np.stack([base-half, base+half, middle-half*.73, middle+half*.73, tip], axis=1)
        pattern = np.array([[0,1,2],[2,1,3],[2,3,4]])
        f = (pattern + np.arange(count)[:,None,None]*5).reshape(-1,3)
        tint = np.repeat(pigment(color)*rng.uniform(.5,1.55,(count,1)), 5, axis=0)
        self._emit(bone, p, f, tint, 'fur', np.tile([0,0,.45,.45,1], count), np.repeat(normal, 5, axis=0))

    def bake(self, path):
        for bone, volumes in self.volumes.items():
            self._sculpt(bone, volumes)
        glb.write(path, self.bones, self.surfaces)


if __name__ == '__main__':
    OUTPUT.mkdir(exist_ok=True)
    for species in sys.argv[1:] or ('hollow', 'skitter', 'cantor', 'survivor', 'lancer', 'brood', 'wraith', 'regent'):
        model = Creature()
        importlib.import_module(species).sculpt(model)
        model.bake(OUTPUT / (species+'.glb'))
