"""Orbital marine pressure suit. Millimetres in the camera's rest frame."""
import numpy as np

from build import MATERIALS, lattice, normals, pigment, surface_net, unit


# In UV slot order, shared with player/relic.gdshader.
GRIP, ALLOY, CERAMIC, RUBBER, LED, FABRIC, COMPOSITE, INK = MATERIALS
PALM, FLEX, SEAM = '191e26', '313c4a', '46515f'
SEAL, GRAPHITE, STEEL = '161b22', '354152', '788691'
WHITE, ORANGE, BLACK = 'd9d8ce', 'fa641b', '151c23'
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

    def line(self, path, widths, color, mat=ALLOY, sides=8, steps=2):
        widths = np.broadcast_to(widths, len(path))
        self.m.tube(self.joint, self.at(path)*.001, widths*.001, color, mat, sides, steps)

    def mesh(self, grid, color, mat, closed=True, detail=0.):
        rows, sides = grid.shape[:2]
        triangles = lattice(rows, sides)
        if closed:
            k = np.arange(1, sides-1)
            cap = np.column_stack((k*0, k+1, k))
            triangles = np.vstack((triangles, cap, cap[:, ::-1] + (rows-1)*sides))
        else:
            triangles = triangles.reshape(-1, sides, 2, 3)[:, :-1].reshape(-1, 3)
        self.m._emit(self.joint, self.at(grid)*.001, triangles, color, mat, detail)

    def turning(self, profile, color, mat=ALLOY, sides=40):
        z, r = np.array(profile).T[:, :, None]
        t = np.arange(sides)*TAU/sides
        self.mesh(np.stack(np.broadcast_arrays(r*np.cos(t), r*np.sin(t), z), -1), color, mat)

    def block(self, center, size, color, mat, bevel=1.):
        """Clipped corners and a narrow highlight around the front (+Z) face."""
        w, h, d = np.asarray(size)*.5
        b = min(bevel, w*.45, h*.45, d*.85)
        rows = []
        for z, inset in [(-d,b), (-d+b,0), (d-b,0), (d-.2*b,.6*b), (d,b)]:
            x, y = w-inset, h-inset
            c = min(2*b-inset, x*.65, y*.65)
            rows.append([(x,y-c,z), (x-c,y,z), (c-x,y,z), (-x,y-c,z),
                         (-x,c-y,z), (c-x,-y,z), (x-c,-y,z), (x,c-y,z)])
        self.mesh(np.array(rows)+center, color, mat)


def palm(hand, masses, seams):
    """Merge the heel, metacarpals, thenar pad and thumb web on a fine local grid."""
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
    hand.m._emit(hand.joint, p, f, tint, GRIP, normal=n)

    # Project the welded welts and short contrasting stitches onto the glove.
    for path in seams:
        track = []
        for pt in hand.at(curve(path, 5))*.001:
            idx = np.argpartition(((pt-p)**2).sum(1), 9)[:9]
            normal = unit(n[idx].mean(0))
            track.append(pt + normal*np.dot(p[idx].mean(0)-pt, normal))
        hand.m.tube(hand.joint, track, np.full(len(track), .00125), FLEX, RUBBER, 7, 1)
        for i in range(1, len(track)-1, 2):
            hand.m.tube(hand.joint, track[i:i+2], [.00134, .00134], SEAM, FABRIC, 6, 1)


def digit(part, path, across, size=1., thumb=False):
    """Keep the original contact pad. All protective layers face away from the grip."""
    sections = curve(path)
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
    fabric = np.clip(.42+np.sin(theta), 0, 1)[:, None]
    colors = pigment(PALM) + fabric*(pigment(FLEX)-pigment(PALM))
    part.mesh(grid, np.tile(colors, (len(spine), 1)), FABRIC)

    # Ribbed stretch zones at the interphalangeal joints. Leave open gutters
    # between the scales so the silhouette follows the curled finger beneath.
    for joint in ([9] if thumb else [9, 18]):
        for i in range(joint-1, joint+2):
            rib = surface(i, np.linspace(.36, np.pi-.36, 10), .15)
            part.line(rib, [.24,.56,.75,.81,.81,.81,.81,.75,.56,.24], SEAM, FABRIC, 6, 1)

    for first, last in ([(2,7), (11,21)] if thumb else [(0,7), (11,16), (20,27)]):
        plate, paint = [], []
        for i in range(first, last+1):
            end = min(i-first, last-i)
            span = .73 if end == 0 else (.94 if end == 1 else 1.03)
            t = np.linspace(-1, 1, 11)
            lift = np.minimum(1., np.minimum(end, (1-abs(t))*5))
            height = -.45 + lift*(2.5 if first else 3.35)*size
            plate.append(surface(i, np.pi/2+t*span, height))
            paint.append(pigment(SEAL) + lift[:, None]*(pigment(GRAPHITE)-pigment(SEAL)))
        part.mesh(np.array(plate), np.vstack(paint), COMPOSITE, False)
        part.line(plate[1][2:-2], [.25,.52,.57,.57,.57,.52,.25], SEAM, RUBBER, 6, 1)


def hands(left, right, lf, rf):
    # Support palm up, fingers curling around the local Z axis.
    palm(left, [
        (FLEX, [(-96,-25,19,23), (-74,-25,13,24), (-51,-27,6,19)]),
        (PALM, [(-82,-24,0,16), (-52,-24,-21,18), (-22,-32,-29,14), (-3,-33,-31,11)]),
        (PALM, [(-60,-27,-7,16), (-34,-31,-10,15), (0,-34,-10,12)]),
        (PALM, [(-71,-26,21,19), (-39,-30,12,15), (-4,-34,11,11)]),
        (FLEX, [(-69,-24,32,14), (-35,-28,30,15), (-8,-33,30,10)]),
        (FLEX, [(-69,-17,-3,18), (-51,-9,-16,19), (-37,3,-30,14)]),
        (PALM, [(-46,-13,-32,13), (-32,-9,-36,10), (-26,-21,-35,9)])],
        [[(-77,-4,20), (-64,-3,16), (-52,0,4), (-43,9,-16), (-33,14,-29)],
         [(-70,-9,33), (-55,-13,35), (-36,-16,39), (-18,-24,37), (-8,-30,39)]])
    digit(left, [(-55,-11,-16,13,12), (-46,0,-25,15,14),
                 (-36,11,-33,13,13), (-28,19,-40,12.4,12),
                 (-22,24,-45,11,11), (-16,27,-49,11,10.6),
                 (-10,29,-52,10,9.6), (-6,29,-54,7.4,7),
                 (-3,29,-55,2.3,2.1)], (-.62,0,-.78), thumb=True)
    for z, s, reach, rise in [(-31,1.,0,0), (-10,1.04,2,3), (11,.97,0,1), (30,.85,-5,-6)]:
        digit(lf, [(-18,-32,z,9,8), (-3,-34,z,11,11),
                   (14,-32,z,10,10), (26,-23,z,10.5,10.4),
                   (30,-15,z,9.6,9.4), (31,-4+rise,z,9,9),
                   (29,8+rise,z,9.5,9.2), (24,16+rise,z,8.8,8.6),
                   (18-reach,21+rise,z,8.7,8.5), (12-reach,24+rise,z,7,6.7),
                   (8-reach,25+rise,z,2,2)], (0,0,1), s)

    # The rear hand is rolled about its local Y axis.
    palm(right, [
        (FLEX, [(48,-39,78,24), (41,-30,59,24), (32,-20,42,21)]),
        (FLEX, [(33,-37,56,16), (25,-31,27,18), (30,-31,-7,12)]),
        (PALM, [(46,-31,51,17), (37,-12,18,16), (35,-12,-11,12)]),
        (PALM, [(46,-20,53,17), (35,8,20,16), (35,9,-12,13)]),
        (FLEX, [(40,-9,49,16), (34,22,22,15), (33,30,-11,12)]),
        (PALM, [(31,-21,48,21), (20,-6,39,20), (13,13,36,17)]),
        (FLEX, [(28,12,28,15), (20,26,22,13), (6,29,25,11)])],
        [[(43,-22,78), (43,-9,62), (39,3,54), (35,14,44), (37,25,36)],
         [(54,-15,63), (53,0,50), (49,13,35), (47,26,25), (46,30,15)],
         [(34,-31,73), (29,-25,71), (21,-20,65), (13,-14,55)]])
    digit(right, [(29,-8,39,15,14), (19,7,40,16,15),
                  (8,17,39,13.5,13.2), (-5,25,35,13,12.8),
                  (-14,27,32,11.8,11.2), (-21,27,27,11.4,11),
                  (-27,25,21,10.6,10.5), (-30,23,16,8,7.7),
                  (-31,22,13,2.7,2.5)], (0,-1,0), thumb=True)
    for y, s, reach in [(30,1.,0), (9,1.03,3), (-12,.97,1), (-31,.85,-6)]:
        digit(rf, [(34,y,6,10,10), (34,y,-10,11.5,11.4),
                   (27,y,-24,10,10), (11,y,-32,10.6,10.5),
                   (1,y,-33,9.5,9.5), (-12,y,-30,9.3,9.5),
                   (-24,y,-21,9.5,9.6), (-29,y,-11,8.7,8.8),
                   (-30,y,-4+reach,8.6,8.7), (-29,y,3+reach,7.4,7.2),
                   (-27,y,7+reach,2,2)], (0,1,0), s)


def wrist_display(panel):
    # Recessed glass, segmented pressure gauge and a separate telltale.
    panel.block((0,0,0), (37,30,10), SEAL, RUBBER, 3)
    panel.block((0,0,4), (34,27,5), GRAPHITE, ALLOY, 2)
    panel.block((0,0,6.4), (29,22,1.6), '081727', COMPOSITE, .7)
    panel.block((-7,5,7.3), (10,1.5,.6), '4389ff', LED)
    for i in range(6):
        height = 3+i*1.35
        panel.block((-10+i*4,-7+height*.5,7.3), (2.65,height,.6),
                    '59e6ff' if i < 5 else '265073', LED if i < 5 else COMPOSITE)
    panel.block((10,6,7.3), (3,2,.6), 'a4faff', LED)


def stencil(panel, scale, center):
    """Split OM-7 die, stamped in the curved shell's own coordinates."""
    # Horizontal intervals at the bottom and top of each stroke.
    strokes = [(-6,6,0,3,0,3), (-6,6,8,11,8,11),
               (-8,-5,2,5,0,5), (-8,-5,6,9,6,11), (5,8,0,5,2,5), (5,8,6,11,6,9),
               (-8,8,14,17,14,17), (-8,8,24,27,24,27),
               (-2,8,19,22,14,17), (-2,8,19,22,24,27), (-1.5,1.5,30,35,30,35),
               (5,8,38,49,38,49), (-8,4,40,44,45,49)]
    for y0, y1, a, b, c, d in strokes:
        panel(center+(a-24.5)*scale, center+(b-24.5)*scale, y0*scale, y1*scale, BLACK,
              (c-a)*scale, (d-b)*scale)
    panel(center-24.5*scale, center+9*scale, -13*scale, -11*scale, BLACK)
    for x in (13, 17, 21):
        panel(center+x*scale, center+(x+2)*scale, -13*scale, -11*scale, BLACK, scale, scale)


def sleeve(m, joint, wrist, direction, length, side):
    # Local X is the inner face of the cuff, turned toward the helmet.
    arm = Part(m, joint, wrist, frame(direction, -wrist))

    def mount(z, radius, angle):
        normal = np.array([np.cos(angle), np.sin(angle), 0])
        axes = frame(normal, (0,0,-side))
        return Part(m, joint, arm.at(normal*radius+[0,0,z]), arm.axes @ axes)

    # Soft gauntlet, pressure seal and titanium quick-lock collar.
    arm.turning([(-24,14), (-11,24), (2,27), (16,30), (37,32), (54,33)], FLEX, FABRIC)
    for i in range(4):
        z, r = i*5, 27+i*1.3
        arm.turning([(z-2,r-2), (z,r+2), (z+2,r+2), (z+4,r-1)], SEAL, RUBBER)
    arm.turning([(16,30), (19,35), (22,36), (40,38), (43,34)], GRAPHITE)
    arm.turning([(19,34), (20,36), (22,36.7), (23,36)], STEEL)
    arm.turning([(24,35), (25,37), (29,37.5), (30,36)], ORANGE, CERAMIC)
    arm.turning([(30,36), (32,39), (39,39), (41,36)], SEAL, RUBBER)
    for i in range(10):
        lock = mount(35, 38, i*TAU/10)
        lock.block((0,0,0), (9,15,4), '56616b', ALLOY, 1.5)
        if i in (0, 1):
            lock.block((0,0,2), (3,9,.9), '42caff', LED)

    # Increasing girth along the forearm. The bellows show through the dark
    # channels between the overlapping shells and across the elbow flexure.
    base = [(37,32), (49,36), (111,42), (127,43), (203,49), (228,50), (length,56)]
    arm.turning(base, SEAL, RUBBER)
    for z in [44, 50, 112, 118, 124, *range(207, min(length-4, 295), 9)]:
        r = np.interp(z, *np.array(base).T)
        arm.turning([(z-4,r-1), (z-2,r+3), (z,r+4), (z+1.5,r+4), (z+4,r)], FLEX, RUBBER)
    if length > 295:
        arm.turning([(279,49), (292,58), (305,60), (327,55), (348,62), (length,66)], FLEX, FABRIC)

    for index, (start, end, r0, r1) in enumerate([(51,112,44,50), (125,207,51,59)]):
        mid = (start+end)*.5
        radius = (r0+r1)*.5

        def shell(z, angle, offset=0.):
            r = r0+(z-start)*(r1-r0)/(end-start)+offset
            return np.stack(np.broadcast_arrays(r*np.cos(angle), r*np.sin(angle), z), -1)

        # Four separate ceramic leaves, with bevels rolled down to the liner.
        # UV.x detail carries edge exposure for the chipped enamel shader.
        for a, b in [(-1.07,1.07), (1.14,2.36), (2.43,TAU-2.43), (TAU-2.36,TAU-1.14)]:
            u = np.linspace(a+.05, b-.05, 30)
            t = np.r_[a, a+.024, u, b-.024, b]
            edge = np.minimum(t-a, b-t)*radius
            corners = np.maximum(0, 7-edge)
            rows, exposure, colors = [], [], []
            for z in (start,start+1,start+3,start+7,mid,end-7,end-3,end-1,end):
                dist = min(z-start,end-z)
                cut = np.minimum(edge, dist)
                height = np.interp(cut, [0,1,2.3], [-9,-1.6,0])
                bias = np.sign(mid-z)*corners*max(0,1-dist/9)
                rows.append(shell(z+bias, t, height))
                exposure.extend(np.clip(1-abs(cut-1.6)/4, 0, 1))
                colors.append(pigment(WHITE)*np.interp(cut, [0,1,2.3], [.08,.63,1])[:,None])
            arm.mesh(np.array(rows), np.vstack(colors), CERAMIC, False, np.array(exposure))

        def print_strip(x0, x1, y0, y1, color, dx0=0., dx1=0.):
            # Subdivide around the circumference so the film never clips the arc.
            rows = []
            for t in np.linspace(0, 1, 1+int(np.ceil((y1-y0)/4))):
                z = mid-side*np.array([x0+dx0*t, x1+dx1*t])
                rows.append(shell(z, side*(y0+(y1-y0)*t)/radius, .24))
            arm.mesh(np.array(rows), color, INK, False)

        if side == 1 and index == 0:
            wrist_display(mount(mid+7.5, radius+.75, 0))
        else:
            stencil(print_strip, 1.03 if index else .70, -7)
        # Paired caution bands with a break at each longitudinal panel joint.
        x = (end-start)*.5-10
        print_strip(x-5, x+4, -radius*.90, radius*.90, ORANGE, 2, 2)
        print_strip(x-9, x-7, -radius*.90, radius*.90, ORANGE, 2, 2)
        for sign in (-1, 1):
            for z in (start+11, end-11):
                a = sign*.79
                seat = mount(z, np.linalg.norm(shell(z,a)[:2]), a)
                seat.turning([(-1,4.4), (.45,4.4), (.7,3.7)], SEAL, RUBBER, 12)
                seat.turning([(.5,3.2), (1.2,3.2), (1.5,2.8)], STEEL, ALLOY, 8)
                seat.turning([(1.4,1.5), (1.6,1.5)], BLACK, RUBBER, 6)
            for j in range(3):
                y = sign*radius*(.58+j*.105)
                print_strip(-12, 7, y-1.25, y+1.25, BLACK, -2, -2)


def sculpt(m):
    # Grip centers and frames are also the attachment contract for the carried
    # child. Its unweighted joint stays in the skeleton; it owns no geometry.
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
