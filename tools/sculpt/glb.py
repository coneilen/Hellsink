"""Single-surface skinned glTF. Bone rest transforms are translations only."""
import json
import struct

import numpy as np


def occlusion(vertices, normals, materials):
    """Bake crevice shadow on the rest pose without a runtime AO dependency.

    Orthographic depth splats from an equal-area set of directions. Fine fur
    catches occlusion but doesn't shadow the whole surface like a solid mass.
    """
    side = 384
    samples = 38
    position = vertices.astype('f4')
    position -= position.mean(axis=0)
    scale = (side/2 - 4) / np.linalg.norm(position, axis=1).max()
    normal = normals.astype('f4')
    opaque = materials != 5
    light = np.zeros(len(position))
    total = np.zeros_like(light)
    for i in range(samples):
        a = i * 2.39996323
        z = 1 - (2*i+1)/samples
        r = np.sqrt(1-z*z)
        ray = np.array([r*np.cos(a), r*np.sin(a), z], 'f4')
        right = np.array([-np.sin(a), np.cos(a), 0], 'f4')
        up = np.cross(ray, right)
        u, v, d = (position @ np.stack([right, up, ray]).T).T
        ix = (side/2 + u*scale).astype(int) + side * (side/2 + v*scale).astype(int)
        depths = np.full(side*side, -100., 'f4')
        np.maximum.at(depths, ix[opaque], d[opaque])
        depth = np.maximum.reduce([depths[ix+k] for k in (0, 1, -1, side, -side)])
        angle = np.maximum(0, normal @ ray)
        diff = depth - d
        blocked = np.clip((diff - .013) * 100, 0, 1) / (1 + diff**2*8)
        total += angle
        light += angle * blocked
    shadow = np.clip(light / np.maximum(total, .01), 0, 1)
    return np.where(materials == 4, 1, np.maximum(.09, (1 - shadow)**2.35))


def write(path, bones, surfaces):
    views, accessors, nodes = [], [], []
    blob = bytearray()

    def store(data, kind, dtype='f4', bounds=False):
        buf = np.ascontiguousarray(data, dtype=dtype)
        if not np.isfinite(buf).all():
            raise ValueError('Non-finite vertex data')
        views.append(dict(buffer=0, byteOffset=len(blob), byteLength=buf.nbytes))
        blob.extend(buf.tobytes())
        blob.extend(bytes(-len(blob) % 4))
        item = dict(bufferView=len(views)-1, type=kind, count=len(buf),
                    componentType={'u4': 5125, 'u2': 5123, 'f4': 5126}[dtype])
        if bounds:
            item.update(min=buf.min(0).tolist(), max=buf.max(0).tolist())
        accessors.append(item)
        return len(accessors)-1

    names = list(bones)
    inverse = []
    for i, (name, (parent, pivot)) in enumerate(bones.items()):
        offset = pivot if parent is None else pivot - bones[parent][1]
        nodes.append(dict(name=name, translation=offset.tolist()))
        if parent is not None:
            nodes[names.index(parent)].setdefault('children', []).append(i)
        else:
            assert i == 0
        matrix = np.eye(4)
        matrix[3, :3] = -pivot  # glTF stores matrices column-major.
        inverse.append(matrix)

    indices, joints, weights = [], [], []
    start = 0
    for name, vertices, triangles, *_ in surfaces:
        idx = names.index(name)
        parent, pivot = bones[name]
        joint = np.zeros((len(vertices), 4), dtype=np.uint16)
        weight = np.zeros((len(vertices), 4), dtype=np.float32)
        joint[:, 0] = idx
        weight[:, 0] = 1
        # Soften the skin at flexion points without bending the teeth and eyes.
        if parent and not any(word in name for word in ('jaw', 'mouth', 'mandible', 'eye')):
            joint[:, 1] = names.index(parent)
            radius = min(0.12, np.linalg.norm(pivot - bones[parent][1]) * 0.35)
            distance = np.linalg.norm(vertices - pivot, axis=1)
            blend = np.clip(1 - distance / max(radius, 0.001), 0, 1)
            weight[:, 1] = 0.48 * blend**2 * (3 - 2*blend)
            weight[:, 0] -= weight[:, 1]
        weights.append(weight)
        joints.append(joint)
        indices.append(triangles + start)
        start += len(vertices)
    _, positions, _, normals, colors, uv = zip(*surfaces)
    pos = np.vstack(positions)
    # Preserve the bind-space position in UV channels. Otherwise pores and
    # capillaries would slide over the skin as the skeleton deforms it.
    coords = np.vstack(uv)
    ao = occlusion(pos, np.vstack(normals), np.floor(coords[:, 0]*8))
    paint = np.vstack(colors) * ao[:, None]
    coords[:, 0] += (coords[:, 1]-.5) * .075
    coords[:, 1] = pos[:, 2]*.25+.5
    fields = dict(POSITION=store(pos, 'VEC3', bounds=True),
                  NORMAL=store(np.vstack(normals), 'VEC3'),
                  COLOR_0=store(paint, 'VEC3'),
                  TEXCOORD_0=store(coords, 'VEC2'),
                  TEXCOORD_1=store(pos[:, :2]*.25+[.5,.1], 'VEC2'),
                  JOINTS_0=store(np.vstack(joints), 'VEC4', 'u2'),
                  WEIGHTS_0=store(np.vstack(weights), 'VEC4'))
    faces = np.vstack(indices).ravel()
    assert faces.max() < start and faces.min() >= 0
    prim = dict(attributes=fields, indices=store(faces, 'SCALAR', 'u4'))
    skin = dict(joints=list(range(len(names))), skeleton=0,
                inverseBindMatrices=store(inverse, 'MAT4'))
    nodes.append(dict(name='Anatomy', mesh=0, skin=0))
    doc = dict(asset=dict(version='2.0', generator='HELLSINK sculpt'), scene=0,
               scenes=[dict(nodes=[0, len(names)])], nodes=nodes, skins=[skin],
               meshes=[dict(primitives=[prim])], buffers=[dict(byteLength=len(blob))],
               bufferViews=views, accessors=accessors)
    header = json.dumps(doc, separators=(',', ':')).encode()
    header += b' ' * (-len(header) % 4)
    with path.open('wb') as out:
        out.write(struct.pack('<4sIII4s', b'glTF', 2, 28+len(header)+len(blob), len(header), b'JSON'))
        out.write(header)
        out.write(struct.pack('<I4s', len(blob), b'BIN\x00'))
        out.write(blob)
    print(f'{path.name}: {len(names)} joints, {start:,} vertices, {len(faces)//3:,} triangles, {len(blob)/1e6:.1f} MB')
