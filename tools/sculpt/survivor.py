"""The Mourning Bell. Dimensions below are millimetres in the camera's rest frame."""
import numpy as np

from build import lattice, normals, pigment, surface_net, unit


# Local names for the eight paint slots shared with the bestiary's GLB writer.
SKIN, IRON, BONE, LEATHER, COAL, CLOTH, STONE, NAIL = (
    'hide', 'horn', 'bone', 'wet', 'eye', 'fur', 'void', 'claw')
STEEL, BRASS, GOLD, OXIDE = '485058', 'af673c', 'e9a967', '426e63'
IVORY, ROOT, ROCK = 'dbc199', '8c6345', '28252e'
FLESH, FLUSH, PALE = 'c68b6a', 'b86751', 'dda080'
TAU = np.pi * 2


def frame(axis, across):
    z = unit(np.array(axis, float))
    y = unit(np.cross(z, across))
    return np.column_stack((np.cross(y, z), y, z))


def curve(nodes, steps=3):
    """Cardinal spline, including radii and any other per-section attributes."""
    p = np.array([nodes[0], *nodes, nodes[-1]], float)
    x = np.linspace(0, len(nodes)-1, (len(nodes)-1)*steps+1)
    i = np.minimum(x.astype(int), len(nodes)-2)
    t = (x-i)[:, None]
    a, b, c, d = [p[i+j] for j in range(4)]
    return b + .5*t*(c-a + t*(2*a-5*b+4*c-d + t*(3*(b-c)+d-a)))


class Part:
    """A working plane on the object. Geometry is always emitted in absolute rest space."""
    def __init__(self, model, joint, origin, axes=np.eye(3)):
        self.m, self.joint = model, joint
        self.origin, self.axes = np.array(origin), axes

    def at(self, xyz):
        return self.origin + np.asarray(xyz) @ self.axes.T

    def line(self, path, widths, color, mat=IRON, sides=8, steps=2):
        widths = np.broadcast_to(widths, len(path))
        self.m.tube(self.joint, self.at(path)*.001, widths*.001, color, mat, sides, steps)

    def oval(self, center, radii, color, mat=IRON, axes=np.eye(3)):
        self.m.oval(self.joint, self.at(center)*.001, np.array(radii)*.001,
                    color, mat, self.axes @ axes)

    def mesh(self, grid, color, mat, closed=True):
        rows, sides = grid.shape[:2]
        triangles = lattice(rows, sides)
        if closed:
            k = np.arange(1, sides-1)
            cap = np.column_stack((k*0, k+1, k))
            triangles = np.vstack((triangles, cap, cap[:, ::-1] + (rows-1)*sides))
        else:
            triangles = triangles.reshape(-1, sides, 2, 3)[:, :-1].reshape(-1, 3)
        self.m._emit(self.joint, self.at(grid)*.001, triangles, color, mat)

    def turning(self, profile, color, mat=IRON, flutes=0, depth=.08, sides=32):
        """Turn a bevelled profile about local Z; optional deeply chased flutes."""
        z, r = np.array(profile).T[:, :, None]
        t = np.arange(sides)*TAU/sides
        if flutes:
            r = r*(1 + depth*np.cos(t*flutes))
        self.mesh(np.stack(np.broadcast_arrays(r*np.cos(t), r*np.sin(t), z), -1), color, mat)


def palm(hand, masses, veins, scar):
    """Merge the heel, metacarpals, thenar pad and thumb web on a fine local grid.

    Each stroke is a chain of tapered capsules. The same field lets the narrow
    surface details follow the actual contours rather than floating on top.
    """
    pitch = 1.45
    points = np.vstack([path for _, path in masses])
    low = (points[:, :3] - points[:, 3:]).min(0) - 9
    high = (points[:, :3] + points[:, 3:]).max(0) + 9
    shape = np.ceil((high-low)/pitch).astype(int) + 1
    field = np.full(shape, 200., 'f4')
    paint = np.zeros((*shape, 3), 'f4')
    for color, path in masses:
        for a, b in zip(np.array(path[:-1]), np.array(path[1:])):
            pad = max(a[3], b[3])+11
            lo = np.maximum(0, np.floor((np.minimum(a[:3], b[:3])-pad-low)/pitch).astype(int))
            hi = np.minimum(shape, np.ceil((np.maximum(a[:3], b[:3])+pad-low)/pitch).astype(int))
            box = tuple(map(slice, lo, hi))
            xyz = np.ogrid[box]
            q = [xyz[i]*pitch+low[i]-a[i] for i in range(3)]
            v = b[:3]-a[:3]
            t = np.clip(sum(c*k for c, k in zip(q, v))/np.dot(v, v), 0, 1)
            dist = np.sqrt(sum((c-t*k)**2 for c, k in zip(q, v))) - a[3] - t*(b[3]-a[3])
            old = field[box]
            h = np.clip(.5 + (old-dist)/12, 0, 1)
            old += (dist-old)*h - 6*h*(1-h)
            paint[box] += h[..., None]*(pigment(color)-paint[box])
    p, f, tint = surface_net(field, paint)
    p = hand.at(low+p*pitch)*.001
    n = normals(p, f)
    hand.m._emit(hand.joint, p, f, tint, SKIN, normal=n)

    def settle(path, inset):
        pts = hand.at(curve(path))*.001
        # Snap to a locally averaged skin plane, retaining sub-voxel relief.
        out = []
        for pt in pts:
            d = ((pt-p)**2).sum(1)
            idx = np.argpartition(d, 9)[:9]
            normal = unit(n[idx].mean(0))
            out.append(pt + normal*(np.dot(p[idx].mean(0)-pt, normal)-inset*.001))
        return np.array(out)

    for i, path in enumerate([*veins, scar]):
        healed = i == len(veins)
        track = settle(path, .2 if healed else .65)
        widths = np.sin(np.linspace(0, np.pi, len(track)))**.45
        hand.m.tube(hand.joint, track, .00014+widths*(.00065 if healed else .001),
                    'e4af94' if healed else '998168', SKIN, 7, 1)
    for point in scar[1:-1]:
        bead = settle([point, np.array(point)+.1], -.35)[0]
        hand.m.oval(hand.joint, bead, (.00072, .00085, .00066), 'edbda2', NAIL)


def digit(part, path, across, size=1., thumb=False):
    """A fleshy, flattened pad opposite a tighter dorsal curve. Each section is
    (position, half breadth, depth, blush). Keep the nail on the distal plane.
    """
    sections = curve(path, 3)
    spine = sections[:, :3]
    bend = unit(np.gradient(spine, axis=0))
    dorsal = unit(np.cross(bend, across))
    lateral = np.cross(dorsal, bend)
    w, h = sections[:, 3:5].T*size
    theta = np.arange(16)*TAU/16

    def surface(i, angle, height=0.):
        c, s = np.cos(angle), np.sin(angle)
        x = np.sign(c)*np.abs(c)**.86
        y = np.sign(s)*np.abs(s)**.86
        return (spine[i] + lateral[i]*((w[i]+height)*x)[..., None]
                + dorsal[i]*((h[i]+height)*y)[..., None])

    grid = np.array([surface(i, theta) for i in range(len(spine))])
    blush = np.clip(sections[:, 5:6] + .15*np.sin(theta), 0, 1)
    tint = pigment(PALE) + blush[..., None]*(pigment(FLUSH)-pigment(PALE))
    part.mesh(grid, tint.reshape(-1, 3), SKIN)

    # Broken, slightly skewed transverse knuckle folds.
    for k in (3, 6) if not thumb else (3,):
        for j in (-1, 1):
            i = 3*k+j
            angles = np.linspace(.78+.18*j, 2.3+.09*j, 6)
            crease = surface(i, angles, -.17)
            crease += np.linspace(-.55, .55, 6)[:, None]*bend[i]
            part.line(crease, [.1, .37, .41, .4, .29, .1], '854931', SKIN, 5, 1)

    # Domed, squared nail with a dark packed edge and a thin chipped free rim.
    tip = len(spine)-1
    start = tip-11 if thumb else tip-9
    plate = []
    colors = []
    for i in range(start, tip-1):
        span = min(.85, .49+.24*(i-start), .58+.26*(tip-2-i))
        arc = np.linspace(np.pi/2-span, np.pi/2+span, 9)
        row = surface(i, arc, .38)
        row += np.sin(np.linspace(0, np.pi, 9))[:, None]*dorsal[i]*.42
        plate.append(row)
        col = 'cb9580' if i < tip-3 else ('604535' if i == tip-3 else 'dec29b')
        colors.extend([pigment('855344'), *[pigment(col)]*7, pigment('774435')])
    part.mesh(np.array(plate), np.array(colors), NAIL, False)
    part.line(plate[0], [.22, .4, .49, .53, .54, .51, .47, .35, .18], 'db9277', SKIN, 5, 1)
    part.line(plate[-1], [.12, .31, .32, .23, .36, .41, .39, .32, .12], 'dcc7a4', NAIL, 5, 1)


def hands(left, right, lf, rf):
    # The supporting palm faces up. Its thumb rests along the near shoulder of
    # the wrap; the index through little finger curl up the opposite flank.
    palm(left, [
        (FLESH, [(-96,-25,19,23), (-74,-25,13,24), (-51,-27,6,19)]),
        (FLESH, [(-82,-24,0,16), (-52,-24,-21,18), (-22,-32,-29,14), (-3,-33,-31,11)]),
        (PALE, [(-60,-27,-7,16), (-34,-31,-10,15), (0,-34,-10,12)]),
        (FLESH, [(-71,-26,21,19), (-39,-30,12,15), (-4,-34,11,11)]),
        (FLUSH, [(-69,-24,32,14), (-35,-28,30,15), (-8,-33,30,10)]),
        (FLESH, [(-69,-17,-3,18), (-51,-9,-16,19), (-37,3,-30,14)]),
        (PALE, [(-46,-13,-32,13), (-32,-9,-36,10), (-26,-21,-35,9)])],
        [[(-87,-3,15), (-72,-1,10), (-66,-1,4), (-56,6,-7), (-46,9,-14)],
         [(-70,-1,9), (-60,-3,14), (-49,-10,19), (-40,-12,19)]],
        [(-64,0,-12), (-57,5,-7), (-54,6,-3), (-51,6,2), (-46,4,7)])
    digit(left, [(-55,-11,-16,13,12,.2), (-46,0,-25,15,14,.32),
                 (-36,11,-33,13,13,.5), (-28,19,-40,12.4,12,.73),
                 (-22,24,-45,11,11,.42), (-16,27,-49,11,10.6,.37),
                 (-10,29,-52,10,9.6,.58), (-6,29,-54,7.4,7,.64),
                 (-3,29,-55,2.3,2.1,.58)], (-.62,0,-.78), thumb=True)
    for z, s, reach, rise in [(-31,1.,0,0), (-10,1.04,2,3), (11,.97,0,1), (30,.85,-5,-6)]:
        digit(lf, [(-18,-32,z,9,8,.25), (-3,-34,z,11,11,.46),
                   (14,-32,z,10,10,.24), (26,-23,z,10.5,10.4,.68),
                   (30,-15,z,9.6,9.4,.41), (31,-4+rise,z,9,9,.26),
                   (29,8+rise,z,9.5,9.2,.72), (24,16+rise,z,8.8,8.6,.37),
                   (18-reach,21+rise,z,8.7,8.5,.33), (12-reach,24+rise,z,7,6.7,.47),
                   (8-reach,25+rise,z,2,2,.68)], (0,0,1), s)

    # The rear hand is rolled into the vertical crook. Fan the metacarpals
    # from the wrist; leave a soft hollow between the heel and thenar pad.
    palm(right, [
        (FLESH, [(48,-39,78,24), (41,-30,59,24), (32,-20,42,21)]),
        (FLUSH, [(33,-37,56,16), (25,-31,27,18), (30,-31,-7,12)]),
        (FLESH, [(46,-31,51,17), (37,-12,18,16), (35,-12,-11,12)]),
        (FLESH, [(46,-20,53,17), (35,8,20,16), (35,9,-12,13)]),
        (PALE, [(40,-9,49,16), (34,22,22,15), (33,30,-11,12)]),
        (FLESH, [(31,-21,48,21), (20,-6,39,20), (13,13,36,17)]),
        (FLESH, [(28,12,28,15), (20,26,22,13), (6,29,25,11)])],
        [[(46,-25,79), (40,-16,70), (42,-9,62), (39,3,54), (35,14,44), (37,25,36)],
         [(40,2,55), (46,8,46), (49,13,35), (47,26,25), (46,30,15)],
         [(34,-31,73), (29,-25,71), (21,-20,65), (13,-14,55)]],
        [(31,-13,64), (26,-9,61), (24,-4,60), (19,2,57), (15,4,55)])
    digit(right, [(29,-8,39,15,14,.24), (19,7,40,16,15,.26),
                  (8,17,39,13.5,13.2,.44), (-5,25,35,13,12.8,.7),
                  (-14,27,32,11.8,11.2,.42), (-21,27,27,11.4,11,.37),
                  (-27,25,21,10.6,10.5,.45), (-30,23,16,8,7.7,.58),
                  (-31,22,13,2.7,2.5,.6)], (0,-1,0), thumb=True)
    for y, s, reach in [(30,1.,0), (9,1.03,3), (-12,.97,1), (-31,.85,-6)]:
        digit(rf, [(34,y,6,10,10,.25), (34,y,-10,11.5,11.4,.68),
                   (27,y,-24,10,10,.23), (11,y,-32,10.6,10.5,.64),
                   (1,y,-33,9.5,9.5,.33), (-12,y,-30,9.3,9.5,.28),
                   (-24,y,-21,9.5,9.6,.73), (-29,y,-11,8.7,8.8,.35),
                   (-30,y,-4+reach,8.6,8.7,.37), (-29,y,3+reach,7.4,7.2,.42),
                   (-27,y,7+reach,2,2,.6)], (0,1,0), s)


def sleeve(m, joint, wrist, direction, length, side):
    arm = Part(m, joint, wrist, frame(direction, np.cross((0,1,.55), direction)))
    rng = m.rng
    angles = np.arange(36)*TAU/36

    def ring(z, radius, fold=0., slant=0., t=angles):
        r = radius + fold*(np.sin(5*t+.026*z) + .46*np.sin(9*t-.041*z))
        r += .65*np.cos(3*t+.03*z)
        return np.stack(((1+.09*side)*np.cos(t)*r, (1-.09*side)*np.sin(t)*r,
                         z+slant*np.sin(t+.5*side)+fold*np.cos(3*t-.4)), -1)

    def cloth(rows, mat=CLOTH):
        grid = np.array([ring(*row[:4]) for row in rows])
        colors = np.repeat([pigment(row[4]) for row in rows], len(angles), axis=0)
        arm.mesh(grid, colors, mat)

    cloth([(-17,17,0,0,FLESH), (-6,24,0,0,FLESH), (11,27,0,0,PALE),
           (36,29,0,0,FLESH), (70,34,0,0,'865242')], SKIN)
    # Overlapping strips of stained linen, each cut at its own bias. Loose
    # ends follow the weft for a while before pulling away from the binding.
    for i in range(5):
        z = 3 + i*11
        r = 29.5 + i*1.45
        slant = (4, -6, -2, 7, 3)[i]*side
        cloth([(z-2,r-4,.4,slant,'503c30'), (z,r,.6,slant,'b59a77'),
               (z+2,r+.6,.7,slant,'c4ae87'), (z+8,r,.7,slant*.76,'9d8769'),
               (z+15,r-.4,.8,slant*.6,'715842'), (z+24,r-2,.6,0,'4e392d')])
        for _ in range(9):
            a = rng.uniform(.1, 3.3)
            t = a+np.array([0,.05,.13,.22])*side
            thread = ring(z+1,r+.4,.6,slant,t)
            thread[:, 2] -= np.array([0,1,2,3])*rng.uniform(.6,2.5)
            thread[-2:, 1] += rng.uniform(1,4)
            arm.line(thread, [.5,.42,.29,.12], 'c9b391', CLOTH, 5, 1)

    # Heavy waxed jacket. Pinched cuff, cord piping and zig-zag repair seam.
    rows = [(43,35,1,3,'292521'), (46,42,1,4,'493e33'), (49,44,1,4,'74634b'),
            (52,44,1,4,'393930'), (66,45,1,2,'4b4b3c'), (69,46,1,2,'77715a'),
            (72,43,1,2,'242620'), (76,50,2,-1,'383d33'), (84,54,3,-4,'515143'),
            (96,49,3,-8,'414032'), (101,47,2,-6,'242820'), (110,57,4,-5,'555442'),
            (124,58,3,6,'444636'), (139,54,4,7,'2b3028'), (147,58,3,8,'373c31'),
            (159,61,5,3,'494a3a'), (184,57,4,-6,'34392f'), (205,63,3,-9,'454637'),
            (231,62,5,-4,'363a33'), (length,67,4,0,'424537')]
    cloth(rows)
    for i in range(23):
        a = i*.145
        arm.line(ring(55,44.1,1,3,np.linspace(a,a+.089,3)), [.47,.71,.48], 'bc9d70', CLOTH, 5, 1)
    for a in (1.3,1.42):
        seam = np.array([ring(z,r,f,s,a+.0014*z) for z,r,f,s,_ in rows[7:]])
        arm.line(seam, 1.4, '77705a' if a == 1.3 else '24251f', CLOTH, 7, 1)
    for i, (z,r,f,s,_) in enumerate(rows[8:17]):
        patch = [ring(z+k,r+.8,f,s,1.37+.0014*z+.04*k*(-1)**i) for k in (-3,0,3)]
        arm.line(patch, [.64,.91,.6], 'a08659', CLOTH, 6, 1)


def binding(haft, start, end, radius, pitch):
    haft.turning([(start-6,radius-3), (start,radius), (end,radius), (end+6,radius-3)],
                 '46251c', LEATHER)
    # A single continuous hide thong with rolled, abraded edges.
    t = np.linspace(0, (end-start)/pitch*TAU, int((end-start)/pitch*22))[:, None]
    z = start+t*pitch/TAU + np.array([0,.08,.25,.82,.97,1.07])*pitch
    r = radius+np.array([-.8,1.6,1.9,1.3,.8,-.5])+.32*np.sin(3*t+.2*z)
    xyz = np.stack((r*np.cos(t), r*np.sin(t), z), -1)
    colors = [pigment(c) for c in ('321c15','ac7548','784028','63331e','502c1e','321c16')]
    # Cross section runs along z, so reverse it to wind outwards.
    haft.mesh(xyz[:, ::-1], np.tile(colors[::-1], (len(t),1)), LEATHER, False)
    for z, sign in [(start,-1), (end+pitch,1)]:
        profile = [(z+sign*a,radius+b) for a,b in [(-4,1),(-2,4),(1,5),(6,4),(8,1)]]
        haft.turning(sorted(profile), STEEL)
        haft.turning([(z-1,radius+4), (z,radius+5.7), (z+2,radius+5.7), (z+3,radius+4)], GOLD)


def signet(m):
    # An onyx cameo in the saddle. Its split lozenge and two descending
    # strokes repeat in the clapper and the grave goods along the spine.
    seal = Part(m, 'relic', (134,-101,-429), frame((-.44,.63,.76), (1,0,.43)))
    seal.turning([(-23,29),(-16,35),(-10,36),(-5,35),(0,33),(4,30)], STEEL, IRON, 12, .075, 48)
    seal.turning([(-5,35),(-3,36),(0,35),(2,32),(3,31)], BRASS)
    seal.turning([(1,30),(4,31),(6,30),(7,28)], GOLD)
    seal.turning([(4,28),(7,27),(9,23),(10,21)], ROCK, STONE, 16, .04, 64)
    seal.turning([(9,20),(10,21),(11,21),(11.5,20),(12,17)], '211d23', STONE)
    for i in range(12):
        a = i*TAU/12
        x,y = np.cos(a),np.sin(a)
        seal.oval((32*x,32*y,3), (2.2,2.2,2.1), '5f422a' if i%3 else GOLD)
        if i%3:
            mark = [(24*x-2*y,24*y+2*x,9), (27*x,27*y,8), (24*x+2*y,24*y-2*x,9)]
            seal.line(mark, [.45,1,.45], GOLD, steps=1)
    for s in (-1,1):
        for glyph in [[(0,16),(8,5),(0,-7)], [(5,-14),(5,-5),(13,5),(13,9)]]:
            path = [(x*s,y,12.1) for x,y in glyph]
            seal.line(path, 1.6, BRASS, steps=1)
            seal.line(np.array(path)+[0,0,1], .78, 'ff792b', COAL, steps=1)
    seal.line([(0,7,13),(0,1,13),(0,-16,13)], [1.4,2,.65], GOLD, steps=1)


def backbone(m, front, back):
    # The bell's long neck curves up and away from the hands like a hound's
    # spine. Raised vertebrae break the silhouette above the dark stone flutes.
    binding(front,-82,64,19.5,12)
    binding(back,-55,49,20.5,12)
    back.turning([(-83,14),(-79,21),(-72,25),(-67,24),(-62,21),(-54,20)], ROCK, STONE, 9, .12, 36)
    back.turning([(-83,12),(-81,18),(-78,22),(-76,21)], BRASS)
    body = Part(m,'relic',(0,0,0))
    body.line([(42,-206,-695),(40,-206,-745),(45,-203,-790),(45,-201,-847)],
              [20,26,34,31], STEEL, sides=18)
    path = [(86,-215,-544),(98,-207,-522),(115,-176,-505),(130,-147,-485),
            (149,-134,-457),(167,-130,-428),(181,-127,-402)]
    body.line(path,[20,27,32,35,38,29,19], '323337', sides=20, steps=4)
    sp = curve(path,4)
    axis = unit(np.gradient(sp,axis=0))
    wide = unit(np.cross((0,1,0),axis))
    up = np.cross(axis,wide)
    radii = curve(np.array([[20,27,32,35,38,29,19]]).T,4)
    for s in (-1,1):
        for a in (.45, .88, 1.27):
            ridge = sp + radii*(s*wide*np.sin(a)+up*np.cos(a))
            body.line(ridge[::2], 4.5, ROCK, STONE, 9, 2)
            body.line((ridge+(ridge-sp)*.135)[::2], 1.1, BRASS, steps=2)
        for j in (4,8,12,16,20):
            b = sp[j]
            x,y,z = wide[j]*s,up[j],axis[j]
            r = radii[j,0]
            rib = [b+x*r*.9-y*10, b+x*(r+5)+y*7, b+x*r*.8+y*(r*.8)+z*4,
                   b+x*12+y*(r+9)-z*4, b+x*8+y*(r+14)-z*20]
            body.line(rib, [6,8,8,6,.4], STEEL, sides=9)
            body.line(np.array(rib)+[x*3,x*7,x*5+y*5,y*5,y], [1,2,2,1.4,.25], GOLD)
            body.oval(rib[1]+x*7, (3.2,3.2,3.2), OXIDE)
    signet(m)


def belfry(m):
    bell = Part(m, 'relic', (45,-123,-840))
    # Flared skirt and lip. The interior remains open to the scenery between
    # ribs. The clapper hangs in the opening, not painted on a solid backing.
    rim = Part(m, 'relic', bell.at((0,-80,0)), frame((0,1,0),(1,0,0)))
    rim.turning([(-27,55),(-23,83),(-17,95),(-10,98),(-6,96),(-2,87),
                 (3,76),(13,69),(21,67),(24,64)], ROCK, STONE, 16,.047,64)
    rim.turning([(-18,94),(-16,101),(-12,103),(-9,102),(-6,94)], BRASS, sides=48)
    rim.turning([(5,77),(8,78),(12,76),(13,72),(19,72),(21,69)], STEEL, sides=48)
    rim.turning([(16,72),(17,74),(20,74),(21,72)], GOLD, sides=48)
    for i in range(24):
        a = TAU*i/24
        d = np.array([np.cos(a),np.sin(a),0])
        rim.line([d*94-[0,0,6],d*84,d*78+[0,0,6]], [3,2,1], BRASS)
    # A black iron yoke and three nested pairs of bleached ribs. Farther ribs
    # close behind the ember, near ones split and hook away from its face.
    for s in (-1,1):
        def arc(path):
            return np.array(path)*[s,1,1]

        arch = arc([(84,-82,0),(69,-54,0),(63,-24,-5),(62,9,-9),
                    (52,34,-10),(32,53,-6),(0,61,0)])
        bell.line(arch, [12,14,12,12,11,10,8], STEEL, sides=12,steps=4)
        bell.line(arch+[0,0,9],[3,3.5,2.6,2.5,2,2,2], BRASS,steps=3)
        bell.line(arch+[s*7,4,-2],[4,4,3.5,3,3,2,1], OXIDE,steps=3)
        for k in (-1,1):
            rib = arc([(51,-68,46*k),(47,-48,49*k),(44,-24,45*k),
                       (50,3,40*k),(46,26,33*k),(33,45,23*k),(13,57,9*k)])
            bell.line(rib, [10,7,5.6,8,9.5,8,5], IVORY, BONE, 11, 4)
            bell.line(rib+[s*4,1,k*4], [2.5,1.4,1,1.5,3.1,2.5,1], ROOT, BONE)
            for i in (1,4):
                radius = 8 if i == 1 else 11
                along = unit(rib[i+1]-rib[i-1])
                collar = Part(m,'relic',bell.at(rib[i]),frame(along,(1,0,0)))
                collar.turning([(-5,radius-2),(-4,radius+1),(0,radius+2),
                                (4,radius+1),(5,radius-2)], BRASS, sides=12)
                collar.turning([(-1.5,radius+2),(0,radius+3),(1.5,radius+2)], GOLD, sides=12)
        # Paired antler-like hooks sweep up from the skirt, framing the bell.
        tine = arc([(83,-85,8),(92,-60,11),(88,-38,14),(78,-11,14),
                    (78,10,10),(87,32,3),(88,43,-5)])
        bell.line(tine, [11,10,8,8,6.5,3.2,.25], IVORY, BONE, 11, 3)
        bell.line(tine+[s*3,0,5],[5,4,2,2,1,.3,.1], ROOT, BONE)
        bell.line(arc([(82,-27,12),(92,-9,15),(101,3,11),(102,15,5)]),
                  [6.5,5,3,.3],IVORY,BONE)
        bell.line(arc([(68,6,1),(76,-4,8),(80,-12,13)]), [6,5,4], BRASS)
        # Split leaf at the crown, turned forward over the glowing stone.
        bell.line(arc([(0,60,5),(18,58,22),(31,47,38),(35,31,48),(31,19,54)]),
                  [7,6,5,3,.45], GOLD)
        bell.line(arc([(34,-62,60),(23,-57,65),(18,-48,63),(22,-38,58)]),
                  [6,5,3,.4], GOLD)
    bell.oval((0,58,0),(19,12,18),BRASS)
    bell.line([(0,59,0),(0,47,0),(0,39,0),(0,31,0)], [10,6,10,7],STEEL)
    bell.oval((0,49,12), (6,9,5), GOLD)

    # A heart of coal with uneven facets and torn, tapering tongues of heat.
    rng = m.rng
    levels = [(-42,3),(-36,13),(-24,24),(-10,30),(6,29),(19,21),(28,12),(36,5)]
    grid, paint = [], []
    for i,(y,r) in enumerate(levels):
        t = np.arange(15)*TAU/15+.12*i
        radius = r*rng.uniform(.88,1.09,len(t))
        grid.append(np.stack((radius*np.cos(t), y+rng.uniform(-3,3,len(t)), -radius*np.sin(t)), -1))
        paint.extend(pigment('ff7422')*rng.uniform(.73,1.,(len(t),1)))
    bell.mesh(np.array(grid), np.array(paint), COAL)
    for i in range(9):
        a = i*TAU/9
        radial = np.array([np.cos(a),0,np.sin(a)])
        bell.line([radial*13-[0,37,0],radial*24-[0,24,0],radial*28-[0,9,0],
                   radial*26+[0,rng.uniform(6,23),0]], [3,4.6,3,.2], 'f34714', COAL)


def sculpt(m):
    # X across the supporting hand, Z along the binding. On the rear hand Y
    # follows the crook. The two grips deliberately have different attitudes.
    l = Part(m, 'left', (65,-215,-615), frame((.31,0,1),(1,0,0)))
    r = Part(m, 'right', (190,-190,-385), frame((.38,.41,.92),(.92,0,-.38)))
    lw, rw = l.at((-84,-25,17)), r.at((43,-35,67))
    m.bone('carry', None, r.origin*.001)
    m.bone('relic', 'carry', r.origin*.001)
    for name, wrist in [('left',lw), ('right',rw), ('fore_l',lw), ('fore_r',rw)]:
        m.bone(name, 'carry', wrist*.001)
    m.bone('fingers_l', 'left', l.at((-4,-33,0))*.001)
    m.bone('fingers_r', 'right', r.at((34,0,-10))*.001)
    hands(l, r, Part(m,'fingers_l',l.origin,l.axes), Part(m,'fingers_r',r.origin,r.axes))
    sleeve(m, 'fore_l', lw, (-.8,-.34,.71), 487, 1)
    sleeve(m, 'fore_r', rw, (.76,-.24,.62), 263, -1)
    front = Part(m,'relic',l.origin,l.axes)
    back = Part(m,'relic',r.origin,r.axes[:,[0,2,1]]*[-1,1,1])
    backbone(m, front, back)
    belfry(m)
