"""Skitter — a carrion hound with a second pair of forequarters."""


def sculpt(m):
    hide, tan, ash, dark = '67443a', '97634a', '614143', '342025'
    welt, raw, meat, sinew = 'bd7764', '9e302d', '641f28', 'd6947b'
    lip, gum, enamel = '301a1f', '93232a', 'c7a276'

    def lock(bone, center, radii, axis, flow, length, count, spread, coat='312529'):
        # Broken guard hairs stand above a short, much darker undercoat.
        m.fur(bone, center, radii, flow, length * .71, count * 2 // 3,
              '211b20', axis=axis, spread=spread)
        m.fur(bone, center, radii, flow, length, count - count * 2 // 3,
              coat, axis=axis, spread=spread)

    m.bone('body', None, (0, .59, 0))
    m.bone('neck', 'body', (0, .699, -.219))
    m.bone('head', 'neck', (0, .61, -.422))
    m.bone('jaw', 'head', (0, .458, -.48))

    # Deep brisket, high withers and a hard abdominal tuck. Leave a hollow
    # between the lower ribs and the points of the pelvis.
    m.flesh('body', (0, .61, -.145), (.231, .266, .305), hide)
    m.flesh('body', (0, .646, -.005), (.212, .218, .267), ash)
    m.flesh('body', (0, .735, -.05), (.183, .181, .307), dark)
    m.muscle('body', (0, .803, -.203), (0, .656, .49), .139, .124, ash, blend=.04)
    m.flesh('body', (0, .612, .185), (.138, .138, .188), hide, blend=.034)
    m.flesh('body', (0, .611, .365), (.18, .184, .21), hide)
    m.muscle('body', (0, .53, -.392), (0, .366, -.032), .126, .105, tan)
    m.flesh('neck', (0, .735, -.264), (.2, .202, .237), dark)
    m.muscle('neck', (0, .765, -.1), (0, .524, -.58), .202, .213, ash)
    m.flesh('neck', (0, .545, -.349), (.172, .154, .168), hide)
    lock('neck', (0, .735, -.264), (.2, .202, .237), (0, 1, 0),
         (0, .48, 1), .16, 405, 1.23, '403134')
    lock('body', (0, .735, -.05), (.183, .181, .307), (0, 1, 0),
         (0, .35, 1), .134, 118, .92, '634c3b')
    # The torn stump curls off the midline.
    m.tube('body', [(0, .692, .48), (.034, .661, .56), (.086, .591, .614),
                    (.121, .504, .606)], [.068, .05, .035, .023], ash)
    m.oval('body', (.122, .504, .606), (.022, .012, .024), meat, 'wet')
    lock('body', (.064, .618, .583), (.04, .052, .038), (.3, 0, 1),
         (.2, -1, .24), .091, 32, 1.4)

    # A broad temporal vault narrowing to a ridged, foreshortened snout.
    m.flesh('head', (0, .577, -.514), (.187, .178, .19), ash)
    m.flesh('head', (0, .618, -.589), (.147, .115, .113), hide)
    m.muscle('head', (0, .648, -.567), (0, .516, -.874), .107, .082, tan)
    m.flesh('head', (0, .526, -.709), (.132, .084, .171), hide)
    m.flesh('head', (0, .513, -.816), (.127, .077, .088), tan)
    m.oval('head', (0, .546, -.879), (.085, .048, .043), '30242a')
    m.tube('head', [(0, .543, -.92), (0, .502, -.908), (0, .473, -.897)],
           [.005, .004, .002], lip)
    # Continuous dark palate and throat behind the open bite. The tongue
    # and all of its free end travel with the lower mandible.
    m.oval('head', (0, .461, -.693), (.124, .028, .188), '240e17', 'void')
    m.oval('head', (0, .422, -.529), (.128, .093, .08), '260d14', 'void')
    m.flesh('jaw', (0, .411, -.514), (.137, .072, .093), ash)
    m.flesh('jaw', (0, .294, -.787), (.104, .049, .081), hide)
    m.muscle('jaw', (0, .391, -.473), (0, .271, -.831), .103, .047, dark)
    m.oval('jaw', (0, .358, -.663), (.107, .024, .193), '290f16', 'void',
           rotation=(-.354, 0, 0))
    m.tube('jaw', [(0, .414, -.55), (.01, .389, -.646), (.014, .344, -.756),
                   (.019, .343, -.821), (.025, .319, -.878), (.04, .276, -.89)],
           [.055, .05, .041, .035, .027, .012], 'a43b43', 'wet', sides=14)
    m.tube('jaw', [(.01, .435, -.65), (.014, .383, -.752), (.019, .377, -.825),
                   (.025, .344, -.882)], [.003, .004, .003, .001], meat, 'wet')

    for side, s in (('l', -1), ('r', 1)):
        def p(x, y, z):
            return (s * x, y, z)

        def cord(bone, points, radii, color, mat='hide'):
            m.tube(bone, [p(*pt) for pt in points], radii, color, mat)

        m.muscle('neck', p(.116, .749, -.218), p(.14, .437, -.477), .081, .086, hide)
        m.muscle('body', p(.126, .433, -.2), p(.083, .552, .319), .052, .064, tan)
        m.muscle('body', p(.083, .827, .027), p(.119, .704, .453), .068, .081, tan)
        lock('neck', (0, .735, -.264), (.218, .216, .244), p(1, .22, -.23),
             p(.45, -.55, 1), .153, 218, .94, '4a312c')
        lock('head', (0, .577, -.514), (.196, .185, .198), p(.71, .72, -.34),
             p(.44, -.18, 1), .105, 168, .92, '402b25')
        # Sharpen the forehead silhouette with swept-back, mismatched bone spurs.
        cord('head', [(.127,.628,-.591),(.174,.695,-.542),(.207,.761,-.493),
                      (.232,.81+.035*s,-.417)], [.038,.041,.022,.001], '68473a','horn')
        lock('body', (0, .61, -.145), (.231, .266, .305), p(.34, -.84, -.48),
             p(.12, -1, .48), .096, 30, .76, '705241')

        # Only one flank has been stripped. On the other the ribs show
        # as ripples of stretched skin under the coat.
        m.flesh('body', p(.126, .684, .075), (.087, .142, .149), hide)
        if s == 1:
            m.oval('body', (.16, .687, .059), (.063, .142, .157), meat, 'wet')
            for i in range(6):
                z = -.077 + .049 * i
                cord('body', [(.135, .811, z), (.19, .764, z + .014),
                              (.211 - .002 * i, .679, z + .027),
                              (.186 - .005 * i, .592 + .009 * i, z + .053)],
                     [.013, .024, .021, .008], raw if i % 2 else 'bd4939', 'wet')
            cord('body', [(.134, .831, -.077), (.152, .817, .075),
                          (.133, .772, .193), (.159, .684, .217), (.139, .601, .211)],
                 [.021, .016, .011, .009, .002], welt)
        for i in range(5):
            z = -.065 + i * .049
            rib = [(.12, .848 - i * .009, z), (.178, .786 - i * .005, z + .018),
                   (.221 - i * .002, .713, z + .032),
                   (.213 - i * .005, .64, z + .044), (.158, .521 + i * .023, z + .022)]
            if s == 1:
                cord('body', rib, [.006, .013, .012, .009, .004], 'd5aa83', 'bone')
            else:
                cord('body', rib, [.009, .018, .016, .013, .006], hide)
        lock('body', (0, .611, .365), (.18, .184, .21), p(1, .43, .4),
             p(.18, -.45, 1), .1, 29, .72, '705141')

        # Pinned, torn ears; the shorter ear has lost most of its tip.
        ear = 'ear_' + side
        m.bone(ear, 'head', p(.133, .677, -.458))
        tip = p(.249, .776, -.31) if s == -1 else p(.223, .739, -.366)
        m.muscle(ear, p(.116, .659, -.483), tip, .046, .048, dark)
        m.tube(ear, [p(.142, .68, -.48), p(.184, .728, -.434), tip],
               [.025, .03, .003 if s == -1 else .016], ash)
        m.tube(ear, [p(.161, .677, -.476), p(.202, .717, -.43), tip],
               [.015, .021, .002], meat, 'wet')
        lock(ear, p(.17, .711, -.422), (.036, .036, .04), p(.6, .8, 0),
             p(.7, .46, 1), .065, 15, 1.08)

        # Cheek shield, socket, overhanging brow and nasal folds.
        m.flesh('head', p(.132, .529, -.514), (.074, .115, .11), hide)
        m.muscle('head', p(.164, .541, -.492), p(.1, .493, -.774), .054, .058, ash)
        m.flesh('head', p(.085, .512, -.8), (.059, .062, .08), tan)
        m.cut('head', p(.126, .622, -.663), (.061, .044, .055))
        m.oval('head', p(.124, .621, -.65), (.048, .032, .037), '351c20')
        m.oval('head', p(.135, .619, -.672), (.018, .009, .015), 'ba2909', 'eye')
        m.oval('head', p(.14, .619, -.68), (.006, .008, .009), 'f08a28', 'eye')
        cord('head', [(.043, .619, -.707), (.093, .641, -.694),
                      (.148, .655, -.646), (.177, .658, -.581)],
             [.016, .028, .024, .007], ash)
        cord('head', [(.094, .611, -.683), (.133, .602, -.668), (.171, .61, -.62)],
             [.004, .009, .004], welt)
        cord('head', [(.024, .65, -.68), (.046, .699, -.649), (.079, .726, -.561)],
             [.005, .015, .004], tan)
        for i in range(3):
            z = -.713 - .034 * i
            cord('head', [(.023, .619 - i * .013, z), (.087, .583 - i * .008, z - .004),
                          (.133, .546, z + .012), (.131, .516, z + .031)],
                 [.002, .012, .011, .002], hide)
        m.oval('head', p(.044, .55, -.912), (.024, .014, .009), '150f14', 'void',
               rotation=(0, 0, s * .38))
        lock('head', p(.132, .529, -.514), (.074, .115, .11), p(1, .1, 0),
             p(.44, -.5, 1), .101, 58 if s == -1 else 29, .94, '563b30')

        # Retracted lip and heavy gum shelf. Fangs hook back toward the
        # throat, with the lower canines sitting just inside the upper pair.
        cord('head', [(.129, .446, -.514), (.148, .485, -.619), (.13, .489, -.716),
                      (.12, .463, -.809), (.075, .45, -.868), (0, .449, -.878)],
             [.022, .029, .027, .032, .023, .018], gum, 'wet')
        cord('head', [(.164, .452, -.513), (.171, .508, -.608), (.138, .517, -.71),
                      (.141, .494, -.816), (.079, .475, -.88), (0, .469, -.893)],
             [.01, .018, .012, .014, .01, .006], lip)
        m.muscle('jaw', p(.104, .437, -.472), p(.069, .273, -.848), .052, .06, ash)
        cord('jaw', [(.123, .439, -.501), (.119, .4, -.607), (.099, .346, -.752),
                     (.078, .32, -.822), (0, .314, -.846)],
             [.025, .022, .021, .022, .015], gum, 'wet')
        cord('jaw', [(.148, .447, -.521), (.142, .383, -.625), (.118, .326, -.751),
                     (.091, .301, -.83), (0, .294, -.858)],
             [.013, .015, .011, .01, .009], lip)
        lock('jaw', (0, .294, -.787), (.104, .049, .081), p(.5, -.8, 0),
             p(.15, -1, .46), .068, 20, .91, '684636')
        cord('head', [(.123, .471, -.806), (.135, .423, -.825),
                      (.143, .355, -.816), (.131, .295 if s == -1 else .313, -.783)],
             [.029, .025, .014, .0008], enamel, 'bone')
        cord('jaw', [(.078, .309, -.819), (.085, .347, -.841), (.082, .393, -.843),
                     (.073, .418 if s == 1 else .403, -.831)],
             [.021, .016, .009, .001], enamel, 'bone')
        for i, length in enumerate((.048, .038, .074, .045, .061, .042)):
            z = -.593 - i * .034
            x = .149 - i * .004
            y = .48 - max(0, i - 3) * .009
            cord('head', [(x, y, z), (x + .004, y - .028, z),
                          (x + .007, y - length - .01, z + .014)],
                 [.015, .012, .001], enamel, 'bone')
            y = .39 - i * .012
            x -= .026
            cord('jaw', [(x, y, z - .017), (x + .003, y + .019, z - .021),
                         (x + .01, y + length * .79, z - .008)],
                 [.013, .009, .001], 'd2b58a', 'bone')
        for i, length in enumerate((.054, .039, .058, .069)):
            x = .013 + i * .025
            z = -.877 + .003 * i * i
            cord('head', [(x, .448, z), (x, .421, z - .005), (x + s * .007, .444 - length, z + .008)],
                 [.013, .011, .001], enamel, 'bone')
            if i < 3:
                cord('jaw', [(x, .315, -.843), (x - .004, .344 + .004 * i, -.848)],
                     [.011, .001], enamel, 'bone')

        # Two sets of weight-bearing forelimbs. The outside pair folds
        # farther out at the elbows, clearing the leading pair in flight.
        for pair, a, b, c, size in (
            ('fore', p(.228, .656, -.22), p(.334, .371, -.095), p(.346, .131, -.384), 1.0),
            ('mid', p(.199, .588, .03), p(.407, .314, .171), p(.402, .121, -.024), .82),
            ('hind', p(.16, .603, .347), p(.285, .356, .193), p(.292, .178, .535), .96),
        ):
            limb = pair + '_' + side
            shin, paw = limb + '_shin', limb + '_paw'
            m.bone(limb, 'body', a)
            m.bone(shin, limb, b)
            m.bone(paw, shin, c)
            hind = pair == 'hind'
            u, v, w = a
            bx, by, bz = b
            cx, cy, cz = c
            top = (u, v + (.024 if pair != 'mid' else -.021), w)
            bulk = {'fore': (.12, .187, .135), 'mid': (.093, .124, .103),
                    'hind': (.13, .19, .155)}[pair]
            m.flesh(limb, top, bulk, hide if hind else ash)
            m.muscle(limb, (u, v + .117, w), (bx, by - .042, bz),
                     .112 * size, .119 * size, hide, blend=.035)
            back = 1 if hind else -1
            m.muscle(limb, (u + s * .065, v + .092, w + back * .07),
                     (bx + s * .018, by, bz + back * .028), .069 * size, .075 * size, tan)
            m.flesh(limb, b, (.069 * size, .079 * size, .077 * size), ash)
            lock(limb, top, bulk, p(.46, .84, -.15), p(.34, .28, 1),
                 .112 * size, {'fore': 66, 'mid': 31, 'hind': 51}[pair], .87, '573e32')
            if pair == 'fore':
                lock(limb, top, bulk, p(1, -.14, -.22), p(.22, -.9, .62),
                     .101, 47, .8, '71513b')
            if pair != 'mid':
                lock(limb, b, (.069 * size, .079 * size, .077 * size), p(.62, 0, 1),
                     p(.23, -.7, 1), .092, 26, .98, '53372b')

            # Paired extensor mass and a fine tendon running into the wrist.
            m.flesh(shin, b, (.064 * size, .069 * size, .069 * size), hide)
            m.muscle(shin, (bx, by + .037, bz + back * .048),
                     (cx, cy - .038, cz - back * .041), .06 * size, .069 * size, hide)
            m.flesh(shin, c, (.048 * size, .055 * size, .052 * size), dark)
            m.tube(shin, [(bx + s * .045, by, bz),
                          ((bx + cx) * .5 + s * .05 * size, (by + cy) * .5, (bz + cz) * .5),
                          (cx + s * .031, cy, cz)], [.016, .012, .009], tan)
            if hind:
                m.tube(shin, [(bx, by + .05, bz + .056), (.291 * s, .325, .405),
                              (cx, cy + .024, cz + .026)], [.04, .026, .013], ash)
            if (pair == 'fore' and s == -1) or (pair == 'hind' and s == 1):
                for j in range(4):
                    z = (j - 1.5) * .03
                    m.tube(limb, [(u + s * .109, v + .065, w + z),
                                  (u + s * .144, v - .054, w + z - back * .023),
                                  (bx + s * .069, by + .128, bz + z * .82 + back * .042),
                                  (bx + s * .057, by + .034, bz + z * .32)],
                           [.005, .022, .017, .003], (meat, raw, 'bd4b3c', sinew)[j], 'wet')

            # Low metacarpals, four splayed knuckles, hooked dark nails.
            zpad = cz - (.104 if hind else .033)
            m.flesh(paw, c, (.046 * size, .052 * size, .05 * size), ash)
            m.muscle(paw, (cx, cy + .035, cz + .024), (cx, .042, zpad - .036),
                     .054 * size, .052 * size, ash)
            m.flesh(paw, (cx, .062 * size, zpad), (.083 * size, .062 * size, .087 * size), dark)
            lock(paw, c, (.046 * size, .052 * size, .05 * size), p(.4, .18, 1),
                 p(.12, -.78, .74), .074, 18, 1.2)
            for j in (-1.5, -.5, .5, 1.5):
                x = cx + j * .041 * size
                z = zpad - (.061 if abs(j) > 1 else .084) * size
                m.flesh(paw, (x, .043 * size, z), (.029 * size, .043 * size, .054 * size),
                        ash, blend=.007)
                m.tube(paw, [(x, .052 * size, z - .026 * size),
                             (x + j * .005, .041 * size, z - .059 * size),
                             (x + j * .011, .004, z - .091 * size)],
                       [.016 * size, .012 * size, .001], 'a99176', 'claw')

    # Two long rakes across the left eye and cords of exposed cheek on
    # the opposite side. Saliva hangs separately from tooth, lip and tongue.
    for i in range(2):
        x = .019 * i
        m.tube('head', [(-.044 - x, .747, -.564), (-.079 - x, .704, -.646),
                        (-.104 - x, .656, -.681), (-.124 - x, .628, -.69)],
               [.001, .006, .005, .001], welt)
    for i in range(4):
        y = .019 * i
        m.tube('head', [(.136, .497 + y * .44, -.726), (.171, .51 + y, -.607),
                        (.204, .498 + y, -.517), (.183, .459 + y, -.454)],
               [.003, .011, .014, .002], (meat, raw, 'b64a3c', sinew)[i], 'wet')
    for bone, x, y, z, drop in (('head', -.143, .367, -.817, .105),
                                ('head', .162, .477, -.632, .075),
                                ('jaw', .038, .277, -.89, .064),
                                ('jaw', -.104, .305, -.803, .101)):
        m.tube(bone, [(x, y, z), (x, y - .016, z - .004),
                      (x, y - drop, z - .006)], [.005, .0025, .0013], 'c29d87', 'wet', sides=6)
        m.oval(bone, (x, y - drop, z - .006), (.003, .006, .003), 'd5c6ae', 'wet')
