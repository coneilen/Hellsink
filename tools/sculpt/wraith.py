"""Wraith — a seven-eyed, storm-fed ray suspended on ragged wings."""

from math import cos, pi, sin

import numpy as np

from alien_forms import prism, side


INK, INDIGO, TEAL = '152333', '283852', '225c62'
PALE, RIDGE, PEARL = '79afa9', '417e83', 'c3e2ce'
MOUTH, GILL = '421f47', '9f4c79'
ARC, WHITE = '26fada', 'cafff4'


def _wing(m, s):
    p, sweep = side(m, s)
    b = 'chest'
    # Opposing hook over the carpal knot; a second, shorter barb under it.
    sweep(b, [(.112, 1.468, .128), (.312, 1.573, .19), (.528, 1.831, .212),
              (.677, 2.075, .153), (.805, 2.165, .132), (.884, 2.257, .069),
              (.866, 2.302, -.016)], [.088, .079, .062, .057, .052, .027, .001],
          TEAL, 'horn', sides=14, steps=5)
    sweep(b, [(.306, 1.582, .148), (.514, 1.841, .161), (.661, 2.098, .115),
              (.802, 2.181, .093), (.885, 2.245, .053), (.866, 2.302, -.016)],
          [.009, .022, .023, .017, .011, .001], PALE, 'bone')
    sweep(b, [(.61, 1.945, .189), (.568, 2.074, .159), (.581, 2.163, .079)],
          [.033, .022, .001], RIDGE, 'horn')
    wrist = np.array(p(.797, 2.157, .144))
    # Each digit is a quadratic arc. Use the same arcs for the web and its
    # supporting bones so the tears never detach from the fingers.
    fingers = [(p(.308, 1.785, .205), p(.151, 1.212, .121)),
               (p(.507, 1.669, .334), p(.439, .784, .413)),
               (p(.918, 1.638, .416), p(.837, .966, .522)),
               (p(1.212, 1.82, .318), p(1.247, 1.179, .453)),
               (p(1.406, 2.083, .198), p(1.539, 1.545, .34))]

    def ray(j, t):
        mid, tip = fingers[j]
        return (1-t)**2*wrist + 2*t*(1-t)*np.array(mid) + t*t*np.array(tip)

    for j in range(len(fingers)):
        points = [ray(j, t) for t in (0, .19, .43, .65, .86, 1)]
        m.tube(b, points, [.04, .036 if j == 4 else .024, .021, .015, .011, .001],
               TEAL if j in (0, 4) else RIDGE, 'horn', sides=9)
        m.tube(b, [v-[0, 0, r] for v, r in zip(points, (.034, .024, .021, .015, .01, .001))],
               [.007, .008, .006, .004, .003, .0005], PALE, 'bone', sides=6)

    # Tension scallops, long splits and irregular through-holes. Separate
    # front and back skins give the membrane a thin, lit edge in profile.
    rows, cols = 26, 25
    for j in range(4):
        u = np.linspace(0, 1, cols)[None, :, None]
        v = np.linspace(.035, 1, rows)[:, None, None]
        phase = 3.71*j + s
        notch = .31+.12*sin(phase)
        hem = 1-np.sin(pi*u)*(.22+.037*np.sin(29*u+phase))
        hem -= .24*np.maximum(0, 1-abs(u-notch)*14)
        hem -= .16*np.maximum(0, 1-abs(u-.76-.06*cos(phase))*16)
        t = v*hem
        web = (1-u)*ray(j, t) + u*ray(j+1, t)
        web[:, :, 2:3] += t*np.sin(pi*u)*(.082+.012*np.sin(7*pi*u+phase))
        faces = []
        for r in range(rows-1):
            for k in range(cols-1):
                dx = k-14-3*sin(phase)+.23*(r-16)
                dy = r-16-2*cos(phase)
                if dx*dx+.32*dy*dy < 3.7+1.6*sin(5*r+k) or (k == 5 and 11+j <= r <= 13+j):
                    continue
                a = r*cols+k
                faces.extend(((a, a+1, a+cols), (a+cols, a+1, a+cols+1)))
        # Drop unreferenced vertices in the perforations before computing normals.
        ids, remap = np.unique(np.array(faces).ravel(), return_inverse=True)
        tris = remap.reshape(-1, 3)
        shade = .32+.61*t+.17*np.cos(u*8*pi+phase)*t
        tint = (shade*np.array([.042, .145, .163])).reshape(-1, 3)[ids]
        for face in (-1, 1):
            points = web.reshape(-1, 3)[ids]+[0, 0, face*.002]
            m._emit(b, points, tris if face == -s else tris[:, ::-1], tint, 'hide')
        for k in (4, 12, 21):
            m.tube(b, web[[3, 7, 11, 14], k]-[0, 0, .003], [.006, .005, .003, .0005],
                   RIDGE, 'wet', sides=6)


def _head(m):
    b = 'head'
    m.flesh(b, (0, 1.952, -.162), (.195, .213, .166), INDIGO)
    m.flesh(b, (0, 2.028, -.208), (.184, .14, .15), TEAL)
    m.flesh(b, (0, 1.867, -.171), (.151, .147, .124), INK)
    m.cut(b, (0, 1.777, -.334), (.136, .194, .161))
    m.oval(b, (0, 1.791, -.251), (.147, .186, .079), '170e24', 'void')
    m.oval(b, (0, 1.791, -.317), (.098, .132, .038), '090818', 'void')
    # One large vertical eye, ringed by three smaller pairs set into a hood.
    m.cut(b, (0, 2.046, -.349), (.063, .082, .055))
    m.oval(b, (0, 2.046, -.332), (.061, .078, .046), '0c0d19', 'void')
    m.oval(b, (0, 2.046, -.366), (.042, .058, .026), ARC, 'eye')
    m.oval(b, (0, 2.046, -.391), (.009, .046, .006), INK, 'void')
    m.oval(b, (.013, 2.069, -.39), (.008, .009, .005), WHITE, 'eye')
    for s, suffix in ((-1, 'l'), (1, 'r')):
        p, sweep = side(m, s)
        m.muscle(b, p(.083, 1.923, -.248), p(.236, 2.104, -.142), .075, .082, TEAL)
        sweep(b, [(.008, 2.113, -.324), (.084, 2.166, -.241), (.159, 2.202, -.093),
                  (.161, 2.236, .055), (.095, 2.246, .148)],
              [.022, .052, .043, .022, .001], PALE, 'horn', ridges=6)
        for j in range(3):
            y = 2.054-j*.063
            sweep(b, [(.124, y, -.208), (.211, y+.029, -.192), (.284, y+.046, -.124),
                      (.405-j*.027, y+.126-.038*j, -.006+.053*j)],
                  [.05, .061, .038, .001], RIDGE if j != 1 else INDIGO, 'horn')
            sweep(b, [(.169, y, -.257), (.233, y+.021, -.246), (.305, y+.047, -.147),
                      (.405-j*.027, y+.126-.038*j, -.006+.053*j)],
                  [.013, .016, .009, .001], PALE, 'bone')
        for j, (x, y, z, r) in enumerate(((.089, 2.061, -.336, .027), (.149, 2.012, -.29, .024),
                                         (.121, 1.953, -.319, .021))):
            tilt = (0, -.43*s, (.68-.31*j)*s)
            m.cut(b, p(x, y, z), (r*1.62, r*1.47, r*1.5), tilt)
            m.oval(b, p(x, y, z+.008), (r*1.62, r*1.42, r*1.23), INK, 'void', tilt)
            m.oval(b, p(x, y, z-.016), (r*1.06, r*.78, r*.73), ARC, 'eye', tilt)
            m.oval(b, p(x-.005, y+.003, z-.016-r*.69), (r*.21, r*.38, r*.14), WHITE, 'eye')
        sweep(b, [(.003, 1.964, -.348), (.054, 1.938, -.359), (.11, 1.904, -.327),
                  (.147, 1.84, -.27)], [.018, .026, .022, .017], GILL, 'wet')
        jaw = 'jaw_'+suffix
        m.bone(jaw, b, p(.131, 1.858, -.21))
        sweep(jaw, [(.128, 1.888, -.217), (.167, 1.811, -.27), (.159, 1.711, -.303),
                    (.102, 1.614, -.336), (.034, 1.552, -.396)],
              [.051, .044, .039, .031, .001], TEAL, 'horn', sides=13)
        sweep(jaw, [(.141, 1.857, -.28), (.139, 1.792, -.326), (.114, 1.704, -.349),
                    (.07, 1.631, -.373), (.032, 1.591, -.383)],
              [.029, .029, .024, .019, .007], MOUTH, 'wet')
        sweep(jaw, [(.169, 1.844, -.26), (.208, 1.745, -.253), (.22, 1.664, -.242),
                    (.287, 1.588, -.232)], [.021, .017, .009, .001], PALE, 'horn')
        # Anglerfish dentition, pointing into the hollow rather than down.
        for j in range(7):
            q = (j+.5)/7
            x, y, z = .137*q, 1.961-.113*q**1.55, -.361+.061*q**3
            length = .048+.036*(j % 2)+.012*cos(j+s)
            sweep(b, [(x, y, z), (x*.82, y-.033, z-.02), (x*.53, y-length, z-.021)],
                  [.011, .008, .0005], PEARL, 'bone', sides=7)
        for j in range(10):
            q = j/9
            x, y, z = .14-.104*q*q, 1.845-.247*q, -.307-.081*q
            dx, dy = .064*(1-q*q), .086*q-.021
            length = 1+.23*sin(j*3.44+s)
            sweep(jaw, [(x, y, z), (x-.41*dx, y+.45*dy, z-.023),
                        (x-length*dx, y+length*dy, z-.026)], [.012, .008, .0005], PEARL, 'bone', sides=7)
    m.bone('tongue', b, (0, 1.695, -.295))
    m.tube('tongue', [(0, 1.698, -.298), (.017, 1.723, -.364), (.014, 1.712, -.446),
                      (-.023, 1.647, -.489), (-.031, 1.562, -.468)],
           [.029, .027, .021, .012, .003], GILL, 'wet')
    for s in (-1, 1):
        m.tube('tongue', [(-.026, 1.601, -.483), (-.032+.011*s, 1.563, -.467),
                          (-.018+.035*s, 1.531, -.441)], [.009, .006, .001], ARC, 'eye')


def _arm(m, s, suffix):
    p, sweep = side(m, s)
    arm, fore, hand = 'arm_'+suffix, 'fore_'+suffix, 'hand_'+suffix
    m.bone(arm, 'chest', p(.325, 1.508, .018))
    m.bone(fore, arm, p(.504, 1.074, .072))
    m.bone(hand, fore, p(.64, .835, -.262))
    m.flesh(arm, p(.339, 1.501, .026), (.103, .122, .11), TEAL)
    m.muscle(arm, p(.322, 1.575, .024), p(.517, 1.024, .073), .071, .069, INK)
    m.muscle(arm, p(.343, 1.493, -.037), p(.51, 1.08, .018), .043, .046, RIDGE)
    m.flesh(arm, p(.504, 1.074, .072), (.064, .062, .061), TEAL)
    sweep(arm, [(.303, 1.524, -.043), (.41, 1.465, -.06), (.456, 1.356, -.011),
                (.464, 1.246, .001)], [.028, .042, .024, .002], PALE, 'horn')
    sweep(fore, [(.493, 1.092, .084), (.569, 1.036, -.042), (.618, .916, -.178),
                 (.64, .835, -.262)], [.056, .093, .074, .043], TEAL, ridges=5)
    # Curved bifurcated electrocytes grow directly out of the outer ulna.
    # The pale edges converge ahead of the wrist with a fork of light between.
    prism(m, fore, [p(.552, 1.04, -.025), p(.696, .986, -.102), p(.839, .862, -.191),
                    p(.94, .686, -.301), p(.999, .474, -.456), p(.971, .29, -.602)],
          [.052, .088, .093, .069, .038, .0005], [.055, .067, .051, .039, .02, .0005],
          (s, .32, 0), ('34969e', WHITE, '77dccc', '24838a', ARC, '4bb7ad'), 'claw', (1, 4))
    sweep(fore, [(.588, .997, -.101), (.734, .88, -.203), (.796, .744, -.309),
                 (.834, .572, -.442), (.819, .467, -.524)],
          [.045, .04, .03, .018, .001], RIDGE, 'horn')
    sweep(fore, [(.584, .986, -.14), (.718, .879, -.233), (.782, .74, -.33),
                 (.823, .572, -.455), (.819, .467, -.524)],
          [.012, .014, .011, .008, .001], ARC, 'eye')
    sweep(fore, [(.819, .467, -.524), (.878, .498, -.49), (.882, .438, -.517),
                 (.929, .458, -.486), (.967, .362, -.555)],
          [.003, .005, .003, .005, .002], WHITE, 'eye', steps=1, sides=6)
    for j in range(3):
        sweep(fore, [(.52+.042*j, 1.071-.049*j, .021-.061*j),
                     (.602+.068*j, 1.115-.046*j, .067-.044*j),
                     (.639+.1*j, 1.227-.063*j, .16-.044*j)],
              [.038, .028, .001], RIDGE, 'horn')
    m.oval(hand, p(.641, .804, -.284), (.062, .081, .046), TEAL, 'wet', (.52, 0, .14*s))
    for j in range(3):
        x = .58+.061*j
        y = .565-.065*sin(j*1.7)
        sweep(hand, [(.635, .817, -.278), (x, .729, -.349), (x-.045, y+.072, -.396),
                     (x-.113, y, -.405), (x-.166, y-.013, -.369)],
              [.027, .025, .017, .011, .001], PALE if j == 1 else RIDGE, 'claw')


def _train(m):
    b = 'belly'
    m.bone(b, 'chest', (0, 1.154, .047))
    m.flesh(b, (0, 1.036, .046), (.169, .223, .146), TEAL)
    for s in (-1, 1):
        p, sweep = side(m, s)
        for j in range(3):
            x = .073+.043*j
            sweep(b, [(x, 1.145, -.024), (x+.052, 1.006, -.013+.045*j),
                      (x+.053, .854, .052+.064*j), (x+.016, .701+.065*j, .198+.056*j)],
                  [.042, .055, .033, .001], RIDGE if j == 0 else INDIGO, 'horn')
    # The three animated chains carry a broad tapering main streamer and a
    # thinner feeler. All three pass through the exact original tip pivots.
    trails = (
        ('left', [(-.082, .938, .025), (-.178, .802, -.011), (-.239, .676, -.054),
                  (-.213, .581, -.057), (-.166, .432, .028), (-.238, .284, .141),
                  (-.366, .227, .175), (-.433, .266, .116)]),
        ('middle', [(.018, .916, .068), (.064, .789, .036), (-.026, .653, -.021),
                    (.005, .502, -.013), (.109, .343, .076), (.087, .179, .16),
                    (-.032, .066, .228), (-.159, .011, .207)]),
        ('right', [(.111, .948, .068), (.19, .843, .128), (.261, .724, .111),
                   (.208, .62, .058), (.19, .488, .003), (.302, .391, .029),
                   (.398, .292, .167), (.376, .162, .23)]))
    for name, path in trails:
        base, tip = 'gut_'+name, 'tip_'+name
        m.bone(base, b, path[0])
        m.bone(tip, base, path[3])
        radii = [.094, .079, .062, .047, .043, .029, .014, .001]
        if name != 'middle':
            radii = [r*.78 for r in radii]
        m.oval(base, path[3], (radii[3],)*3, TEAL)
        strand = [(x+r*.34, y, z-r*.87) for (x, y, z), r in zip(path, radii)]
        curl = [(x+.027*(i-3)*sin(i*1.46), y+.042*max(0, i-3), z+.027*(i-3)*cos(i*1.46))
                for i, (x, y, z) in enumerate(path)]
        for bone, sl in ((base, slice(0, 4)), (tip, slice(3, 8))):
            m.tube(bone, path[sl], radii[sl], TEAL, 'wet', sides=12, steps=5)
            m.tube(bone, strand[sl], [r*.22 for r in radii[sl]], RIDGE, 'horn', sides=7)
            m.tube(bone, curl[sl], [r*.39 for r in radii[sl]], INDIGO, 'wet', sides=8)
        m.tube(tip, strand[4:], [.003, .005, .003, .0005], ARC, 'eye', sides=6)


def sculpt(m):
    m.bone('float_root', None, (0, 1.18, .03))
    m.bone('chest', 'float_root', (0, 1.163, .05))
    m.bone('head', 'chest', (0, 1.763, -.089))
    b = 'chest'
    m.flesh(b, (0, 1.377, .038), (.24, .314, .174), INDIGO)
    m.flesh(b, (0, 1.208, .054), (.147, .231, .128), INK)
    m.muscle(b, (0, 1.456, .081), (0, 1.939, -.143), .124, .115, TEAL)
    m.oval(b, (0, 1.398, -.118), (.112, .188, .057), INK, 'void')
    m.oval(b, (0, 1.427, -.17), (.031, .092, .024), ARC, 'eye')
    for s in (-1, 1):
        p, sweep = side(m, s)
        m.muscle(b, p(.031, 1.602, .064), p(.372, 1.476, .026), .104, .124, TEAL)
        m.muscle(b, p(.104, 1.244, .109), p(.283, 1.574, .134), .094, .071, RIDGE)
        _wing(m, s)
        sweep(b, [(.037, 1.432, -.159), (.102, 1.56, -.103), (.104, 1.732, -.107),
                  (.141, 1.868, -.189)], [.021, .033, .025, .012], PALE, 'horn')
        for j in range(4):
            y = 1.532-j*.078
            w = .327-.042*j
            sweep(b, [(w, y+.028, .048), (w-.035, y+.023, -.032), (.136, y-.009, -.13),
                      (.046, y-.064, -.169), (.008, y-.119, -.183)],
                  [.028, .051, .037, .021, .001], RIDGE if j % 2 == 0 else TEAL, 'horn')
            sweep(b, [(w-.033, y+.029, -.075), (.136, y-.003, -.165),
                      (.046, y-.064, -.187), (.008, y-.119, -.183)],
                  [.003, .009, .006, .001], PALE, 'bone')
    _head(m)
    _arm(m, -1, 'l')
    _arm(m, 1, 'r')
    _train(m)
