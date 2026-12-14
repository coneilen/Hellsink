"""Brood — a heavy six-footed carrion beetle with a ruptured spore case."""

from math import cos, pi, sin, sqrt

import numpy as np

from alien_forms import side


SHELL, CHALK, STAIN = 'd7c8a0', 'fff2c8', 'a58972'
HUSK, JOINT, GUM = '78534c', '3d2931', 'a34842'
ACID, LEMON, VEIN = 'b5ea31', 'f3ff87', '56752d'


def _blister(m, b, center, radii, large=False):
    # A thin, waxy dome over a luminous pool. Paint a dark meniscus, a
    # suspended yellow cloud and a cool reflected rim into the oval's rings.
    levels = [(.05, .08, .01), (.09, .13, .01), (.18, .31, .01), (.39, .61, .02),
              (.62, .84, .05), (.49, .77, .04), (.32, .56, .015), (.21, .43, .025),
              (.48, .73, .11), (.76, .93, .33), (.91, 1., .65)]
    tint = np.repeat(levels, 18, axis=0)
    m.oval(b, center, radii, tint, 'wet' if large else 'eye')
    if not large:
        return
    x, y, z = center
    a, h, d = radii
    s = 1 if x >= 0 else -1

    def surface(t, angle):
        return x+s*a*cos(t)*cos(angle), y+h*sin(t), z+d*cos(t)*sin(angle)

    for i, angle in enumerate((-2.19, -1.12, -.27, .72, 1.68, 2.57)):
        path = [surface(t, angle+.16*sin(4*t+i)) for t in (-.67, -.25, .09, .39, .71+.23*sin(i))]
        m.tube(b, path, [.008, .007, .005, .003, .0005], VEIN, 'wet', sides=6)
        m.tube(b, [path[1], surface(.02, angle-.29), surface(.16, angle-.46)],
               [.004, .002, .0005], '87a536', 'wet', sides=5)
    for t, angle, r in ((.46, -1.55, .158), (.71, -1.32, .071), (.18, .28, .114),
                        (.9, .86, .098), (-.13, -.7, .087), (.21, 1.71, .143)):
        m.oval(b, surface(t, angle), (a*r, h*r, d*r), LEMON if t > .4 else ACID, 'eye')


def _vent(m, center, axis, size):
    # Upturned fruiting tubes. Fold the profile inwards around the ragged
    # lip to expose a dark funnel with a glowing pore at the bottom.
    v = np.array(axis) / np.linalg.norm(axis)
    u = np.cross(v, (0, 0, 1))
    u /= np.linalg.norm(u)
    w = np.cross(v, u)
    n = 20
    phi = np.arange(n)[:, None] * (2*pi/n)
    radial = np.cos(phi)*u + np.sin(phi)*w
    rings = []
    for t, r in ((0, .073), (.082, .049), (.138, .061), (.168, .085),
                 (.177, .074), (.165, .06), (.131, .04), (.091, .029)):
        height = t + (t/.177)**3 * (.009*np.sin(phi*5) + .005*np.cos(phi*3))
        rings.append(center + size*(height*v + r*radial*(1+.06*np.cos(phi*5))))
    i = np.arange(n)
    j = (i+1) % n
    faces = np.column_stack((i, j, i+n, i+n, j, j+n)).reshape(-1, 3)
    for k, color in enumerate((HUSK, STAIN, SHELL, CHALK, GUM, '702331', '331722')):
        m._emit('body', np.vstack(rings[k:k+2]), faces, color, 'horn' if k < 4 else 'wet')
    m.oval('body', center+v*.09*size, (.032*size,)*3, ACID, 'eye')
    for k in range(0, n, 4):
        m.tube('body', [rings[i][k] for i in range(4)], [.01, .008, .007, .001], STAIN, 'horn', sides=6)


def _head(m):
    m.flesh('neck', (0, .647, -.287), (.274, .177, .221), HUSK)
    m.flesh('neck', (0, .733, -.275), (.304, .155, .212), SHELL)
    m.flesh('head', (0, .555, -.53), (.259, .188, .195), JOINT)
    m.flesh('head', (0, .646, -.551), (.196, .152, .174), SHELL)
    m.muscle('head', (0, .762, -.493), (0, .507, -.79), .117, .074, SHELL)
    m.tube('head', [(0, .763, -.481), (0, .742, -.659), (0, .644, -.765),
                    (0, .507, -.797)], [.042, .038, .029, .002], CHALK, 'horn')
    m.oval('head', (0, .458, -.663), (.14, .1, .078), '210f16', 'void')
    m.flesh('jaw', (0, .395, -.558), (.175, .084, .158), JOINT)
    m.oval('jaw', (0, .386, -.679), (.116, .052, .084), GUM, 'wet')
    for s in (-1, 1):
        p, sweep = side(m, s)
        m.flesh('head', p(.195, .555, -.543), (.088, .132, .129), HUSK)
        tilt = (0, -.48*s, .43*s)
        m.cut('head', p(.151, .602, -.688), (.099, .073, .082), tilt)
        m.oval('head', p(.151, .6, -.666), (.089, .064, .068), '27141e', 'void', tilt)
        m.oval('head', p(.151, .598, -.716), (.055, .026, .024), 'ff8b17', 'eye', tilt)
        m.oval('head', p(.143, .595, -.737), (.013, .019, .008), 'fff595', 'eye', tilt)
        for j in range(3):
            m.oval('head', p(.199+.017*j, .573+.016*j, -.696+.019*j),
                   (.012, .012, .012), 'ffb024', 'eye')
        sweep('head', [(.037, .598, -.74), (.112, .644, -.719), (.209, .686, -.645),
                       (.276, .697, -.563), (.316, .736, -.471)],
              [.019, .037, .04, .029, .001], CHALK, 'horn')
        sweep('head', [(.077, .543, -.724), (.158, .539, -.696), (.244, .582, -.621),
                       (.28, .606, -.526)], [.01, .024, .032, .009], SHELL, 'horn')
        # Upper cutters descend on either side of the crop; the hinged lower
        # pair scoops out, then turns sharply back up in front of the eyes.
        sweep('head', [(.176, .55, -.603), (.164, .505, -.727), (.129, .439, -.806),
                       (.072, .379, -.832)], [.059, .051, .034, .001], STAIN, 'claw')
        sweep('jaw', [(.124, .448, -.489), (.213, .402, -.61), (.274, .354, -.744),
                      (.252, .377, -.886), (.163, .456, -.987), (.061, .561, -.996)],
              [.071, .085, .078, .058, .032, .001], SHELL, 'horn', sides=16, steps=5)
        sweep('jaw', [(.211, .401, -.587), (.312, .365, -.727), (.289, .386, -.899),
                      (.177, .454, -1.008), (.062, .562, -.997)],
              [.031, .049, .036, .021, .001], JOINT, 'claw')
        for x, y, z in ((.236, .372, -.762), (.218, .403, -.848), (.175, .441, -.915)):
            sweep('jaw', [(x, y, z), (x-.054, y+.037, z), (x-.1, y+.083, z+.033)],
                  [.035, .023, .001], CHALK, 'bone')
        sweep('head', [(0, .512, -.742), (.063, .513, -.744), (.12, .463, -.697)],
              [.017, .023, .022], GUM, 'wet')
        for j in range(5):
            x = .011+j*.021
            z = -.746+.002*j*j
            sweep('head', [(x, .518, z), (x, .481, z-.017), (x*.71, .448+.012*sin(j*4), z)],
                  [.013, .009, .001], CHALK, 'bone', sides=7)
            sweep('jaw', [(x, .397, z), (x, .424, z-.011), (x*.83, .451-.009*sin(j*3), z)],
                  [.012, .008, .001], SHELL, 'bone', sides=7)
        sweep('jaw', [(.193, .366, -.661), (.167, .32, -.75), (.124, .294, -.868),
                      (.074, .337, -.927)], [.036, .03, .019, .002], GUM, 'wet', ridges=6)
        sweep('neck', [(.013, .871, -.339), (.162, .835, -.359), (.259, .766, -.396),
                       (.337, .701, -.443)], [.014, .029, .036, .001], CHALK, 'bone')


def _leg(m, name, s, a, b, c, size):
    tibia, foot = name+'_shin', name+'_paw'
    m.bone(name, 'body', a)
    m.bone(tibia, name, b)
    m.bone(foot, tibia, c)
    x, y, z = a
    u, v, w = b
    i, j, k = c
    out = 1 if name.startswith('hind') else -1
    # The chitin bows well outside the joints. Keep the first and last
    # pairs separated in profile, with the middle knees set widest.
    elbow = (u+s*.134, y+.042, z+.058*out)
    m.oval(name, a, (.119*size, .123*size, .117*size), JOINT, 'wet')
    m.tube(name, [a, ((x+u)/2+.094*s, y+.069, z), elbow,
                  (u+.091*s, (y+v)/2, (z+w)/2), b],
           [.09*size, .108*size, .095*size, .072*size, .056*size], SHELL, 'horn', sides=14)
    m.tube(name, [(x, y+.06, z), (u+.043*s, y+.156*size, z),
                  (u+.196*s, y+.091, z+.052*out), (u+.176*s, y-.064, z),
                  (u+.041*s, v, w)], [.028, .048, .035, .022, .004], STAIN, 'horn')
    for q in range(3):
        h = y+.067-q*.061
        m.tube(name, [(u+s*(.166-.02*q), h, z+.051*out),
                      (u+s*(.232-.017*q), h+.041, z+.078*out),
                      (u+s*(.275-.013*q), h+.102, z+.103*out)],
               [.032, .024, .001], SHELL, 'horn')
    m.oval(tibia, b, (.068*size, .071*size, .073*size), JOINT, 'wet')
    # Splay each tarsus into its own track, retaining the ankle as the
    # moving fulcrum even on the long, outboard middle pair.
    stance = -.151 if out == 1 else (.107 if name.startswith('mid') else -.015)
    middle = ((u+i)/2+s*(.068+stance*.72), (v+j)/2+.024, (w+k)/2)
    m.tube(tibia, [b, middle, c], [.048, .061*size, .037], HUSK, 'horn', ridges=7)
    m.tube(tibia, [(u+s*.023, v, w), (middle[0]+s*.037, middle[1], middle[2]),
                   (i+.021*s, j, k)], [.036, .043*size, .018], SHELL, 'bone')
    m.oval(foot, c, (.047, .044, .048), JOINT, 'wet')
    toe = i+s*(.095+stance)
    m.tube(foot, [c, ((i+toe)*.5, .087, k-.035), (toe, .046, k-.072)],
           [.038, .052, .044], STAIN, 'horn')
    for q in (-1, 1):
        m.tube(foot, [(toe-.011*s, .061, k-.052), (toe+s*.031*q, .059, k-.115),
                      (toe+s*(.02+.051*q), .025, k-.17), (toe+s*(.016+.053*q), .001, k-.205)],
               [.03, .031, .021, .001], JOINT, 'claw')


def sculpt(m):
    m.bone('body', None, (0, .59, 0))
    m.bone('neck', 'body', (0, .699, -.219))
    m.bone('head', 'neck', (0, .61, -.422))
    m.bone('jaw', 'head', (0, .458, -.48))
    m.flesh('body', (0, .564, -.064), (.32, .242, .36), HUSK)
    m.flesh('body', (0, .634, .293), (.36, .31, .44), HUSK)
    m.flesh('body', (0, .709, .031), (.335, .219, .367), JOINT)
    for j in range(6):
        z = -.174+j*.151
        f = 1-.042*(j-2.3)**2
        m.oval('body', (0, .558+.013*j, z), (.355*f, .255*f, .153),
               SHELL if j % 2 == 0 else 'c0ab8c', 'horn', (.26, 0, 0))
    _head(m)
    for s, suffix in ((-1, 'l'), (1, 'r')):
        p, sweep = side(m, s)
        # The old ear pivots now drive segmented clubbed feelers.
        ear = 'ear_'+suffix
        m.bone(ear, 'head', p(.133, .677, -.458))
        sweep(ear, [(.129, .67, -.48), (.207, .752, -.522), (.295, .818, -.573),
                    (.383, .84, -.633), (.457, .803+.021*s, -.717)],
              [.033, .028, .019, .016, .012], JOINT, 'horn', ridges=11)
        for j in range(3):
            x = .416+.021*j
            sweep(ear, [(x, .826+.019*s-.011*j, -.668-.021*j),
                        (x+.036, .863+.017*s-.019*j, -.679-.025*j),
                        (x+.069, .866+.012*s-.023*j, -.732-.025*j)],
                  [.013, .02, .003], STAIN if j == 1 else SHELL, 'horn')
        _leg(m, 'fore_'+suffix, s, p(.228, .656, -.22), p(.334, .371, -.095), p(.346, .131, -.384), 1.)
        _leg(m, 'mid_'+suffix, s, p(.199, .588, .03), p(.407, .314, .171), p(.402, .121, -.024), .84)
        _leg(m, 'hind_'+suffix, s, p(.16, .603, .347), p(.285, .356, .193), p(.292, .178, .535), 1.08)
        # Elytra split apart along the spine. The interrupted ivory margins
        # frame the exposed organs instead of covering them.
        m.oval('body', p(.232, .702, .269), (.15, .195, .397), SHELL, 'horn', (.21, -.13*s, .24*s))
        sweep('body', [(.216, .816, -.09), (.32, .848, .078), (.359, .803, .279),
                       (.313, .725, .522), (.165, .628, .695)],
              [.017, .043, .037, .027, .002], CHALK, 'horn')
        for j in range(5):
            z = -.045+j*.134
            x = .362-.012*(j-1.6)**2
            sweep('body', [(x-.068, .825-.014*j, z), (x+.011, .729, z+.068),
                           (x+.01, .598, z+.073), (x-.083, .481, z+.039)],
                  [.013, .022, .018, .004], STAIN, 'horn')
        _vent(m, p(.228, .901, -.121), p(.53, .77, -.76), 1.07)
        _vent(m, p(.295, .851, .152), p(.62, .87, -.21), .93)
        _vent(m, p(.238, .784, .444), p(.57, .81, .23), .78)
        for j, (x, y, z, r) in enumerate(((.145, .86, -.064, .142), (.123, .913, .179, .165),
                                          (.165, .843, .405, .131), (.307, .748, .328, .106),
                                          (.317, .775, -.114, .095), (.096, .73, .59, .113))):
            size = r*(1+.053*sin(2*j+s))
            _blister(m, 'body', p(x, y, z+.019*s), (size, size*1.07, size*1.12), True)
        for j in range(17):
            z = -.196+j*.052
            a = (z-.187)/.472
            x = (.33+.046*sin(j*2.4+s))*sqrt(1-a*a)
            y = .74+.076*cos(3*j+s)+.06*(1-a*a)
            r = .026+.022*(.5+.5*sin(j*5.12+s))
            _blister(m, 'body', p(x, y, z), (r, r*1.18, r))
        for x, y, z, r in ((.205, .811, -.305, .065), (.144, .851, -.307, .041),
                           (.253, .765, -.29, .034), (.196, .798, -.364, .028)):
            _blister(m, 'neck', p(x, y, z), (r, r, r))
