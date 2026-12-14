"""Hollow — a knuckle-heavy, ram-horned pursuit predator."""


def sculpt(m):
    hide, flank, belly = '6e3832', '482423', '633932'
    meat, ridge, gristle = '842d2b', '99463c', 'b36753'
    clot, raw, gum = '43161a', '812128', 'ac3740'
    hoof, nail, enamel = '382528', '47302c', 'e2c79c'
    mane, guard = '281b1c', '382321'

    m.bone('pelvis', None, (0, .925, .068))
    m.bone('spine', 'pelvis', (0, 1.066, .06))
    m.bone('head', 'spine', (0, 1.644, -.184))
    m.bone('jaw', 'head', (0, 1.544, -.345))

    # The high withers run right down into the back of the skull. Leave the
    # ventral neck short; the chin hangs clear of the breast even in a crouch.
    m.flesh('pelvis', (0, .931, .073), (.212, .178, .164), flank)
    m.flesh('pelvis', (0, 1.025, .064), (.185, .158, .148), belly)
    m.flesh('pelvis', (0, .892, -.011), (.119, .133, .101), belly)
    m.flesh('spine', (0, 1.175, .064), (.213, .257, .167), belly)
    m.flesh('spine', (0, 1.405, .052), (.323, .312, .241), hide, (-.18, 0, 0), .04)
    m.flesh('spine', (0, 1.566, .089), (.294, .253, .216), flank, (-.4, 0, 0), .045)
    m.flesh('spine', (0, 1.692, -.038), (.221, .165, .279), flank, (.22, 0, 0), .043)
    m.muscle('spine', (0, 1.375, -.057), (0, 1.719, -.282), .154, .135, belly, .035)
    m.fur('spine', (0, 1.68, -.015), (.219, .172, .253), (0, .39, 1),
          .147, 280, mane, axis=(0, 1, .14), spread=1.17)
    m.fur('spine', (0, 1.561, .098), (.28, .242, .211), (0, -.86, .63),
          .172, 140, guard, axis=(0, .46, 1), spread=1.18)

    # Skull, sloping nasal bridge and a split, fleshy muzzle.
    m.flesh('head', (0, 1.674, -.3), (.17, .18, .166), flank)
    m.flesh('head', (0, 1.606, -.337), (.147, .119, .113), hide)
    m.muscle('head', (0, 1.81, -.361), (0, 1.569, -.527), .064, .049, hide)
    m.flesh('head', (0, 1.619, -.472), (.062, .062, .071), hide, (.46, 0, 0))
    m.flesh('head', (0, 1.574, -.452), (.106, .049, .085), belly)
    m.flesh('head', (0, 1.59, -.528), (.065, .034, .034), '422324', blend=.009)
    m.tube('head', [(0, 1.603, -.559), (0, 1.578, -.56), (0, 1.549, -.546)],
           [.004, .003, .001], '231315', 'wet')

    # Deep mouth behind both dental arches. The floor follows the mandible.
    m.oval('head', (0, 1.505, -.423), (.109, .065, .091), '190d11', 'void', (-.32, 0, 0))
    m.oval('jaw', (0, 1.476, -.417), (.097, .062, .081), '260e13', 'void', (-.48, 0, 0))
    m.flesh('jaw', (0, 1.408, -.454), (.093, .043, .066), belly)
    m.flesh('jaw', (0, 1.399, -.424), (.078, .049, .067), flank)
    m.oval('jaw', (0, 1.457, -.464), (.054, .029, .053), 'a83742', 'wet', (.13, 0, 0))
    m.tube('jaw', [(0, 1.484, -.456), (.002, 1.485, -.485), (.001, 1.48, -.503),
                   (-.003, 1.47, -.515)], [.002, .0022, .0016, .0004], '611722', 'wet')
    m.fur('jaw', (0, 1.399, -.424), (.077, .047, .066), (0, -1, .38),
          .065, 52, mane, axis=(0, -1, -.5), spread=1.05)

    for s, side in ((-1, 'r'), (1, 'l')):
        # Coordinates below are measured out from the midline on either side.
        def p(x, y, z):
            return (s * x, y, z)

        def sweep(bone, path, radii, pigment, material='hide', **kwargs):
            m.tube(bone, [p(*v) for v in path], radii, pigment, material, **kwargs)

        arm, fore, hand = 'arm_' + side, 'forearm_' + side, 'hand_' + side
        thigh, shin, foot = 'thigh_' + side, 'shin_' + side, 'foot_' + side
        m.bone(arm, 'spine', p(.387, 1.49, .011))
        m.bone(fore, arm, p(.529, 1.127, .029))
        m.bone(hand, fore, p(.556, .798, -.198))
        m.bone(thigh, 'pelvis', p(.14, .925, .068))
        m.bone(shin, thigh, p(.239, .559, -.112))
        m.bone(foot, shin, p(.226, .263, .128))

        # Trapezius, lat, scapular ridge, and the two heads of the pectoral.
        m.flesh('pelvis', p(.123, .938, .159), (.123, .149, .122), hide)
        m.muscle('spine', p(.09, 1.048, .135), p(.336, 1.521, .121), .104, .132, flank, .03)
        m.muscle('spine', p(.055, 1.158, .185), p(.076, 1.722, .196), .067, .073, hide)
        m.muscle('spine', p(.117, 1.344, .226), p(.344, 1.581, .123), .12, .069, hide)
        m.muscle('spine', p(.045, 1.763, -.052), p(.451, 1.486, .02), .137, .155, flank, .03)
        m.muscle('spine', p(.115, 1.672, -.239), p(.324, 1.477, -.059), .071, .067, meat)
        m.flesh('spine', p(.167, 1.406, -.137), (.173, .114, .098), meat,
                (-.15, s * -.24, s * .14), .014)
        m.muscle('spine', p(.021, 1.451, -.19), p(.395, 1.524, -.078), .076, .078, ridge, .015)
        m.muscle('spine', p(.024, 1.344, -.19), p(.32, 1.408, -.153), .06, .066, meat, .012)
        # Fan the exposed bundles into the insertion beneath the deltoid.
        m.muscle('spine', p(.059, 1.399, -.214), p(.304, 1.473, -.166), .029, .053, meat, .01)
        m.muscle('spine', p(.065, 1.362, -.21), p(.282, 1.435, -.189), .023, .047, ridge, .009)
        m.muscle('spine', p(.094, 1.324, -.196), p(.26, 1.39, -.192), .022, .042, meat, .009)
        for j in range(3):
            y = 1.262 - j * .083 + s * .004
            m.flesh('spine', p(.072 - j * .006, y, -.145 + j * .019),
                    (.078 - j * .005, .061, .051), (meat, hide, belly)[j],
                    (-.27, 0, s * (.14 - j * .12)), .011)
            m.muscle('spine', p(.141, 1.229 - j * .059, -.12 + j * .016),
                     p(.291 - j * .028, 1.362 - j * .055, -.038), .04, .04, hide, .012)
        m.muscle('spine', p(.128, .995, -.048), p(.231, 1.255, -.025), .051, .065, flank)
        m.fur('spine', p(.176, 1.623, .014), (.164, .152, .213), p(.65, -.56, .66),
              .149, 178, mane, axis=p(.88, .65, -.16), spread=1.25)
        m.fur('spine', p(.186, 1.603, -.074), (.13, .13, .14), p(.44, -1, .18),
              .117, 87, guard, axis=p(.53, .08, -.87), spread=1.13)

        # Temporal roots and an uneven, forward-turning horn spiral. One has
        # lost its fine terminal hook. Sweep the ears back under the bosses.
        m.flesh('head', p(.128, 1.749, -.282), (.095, .097, .101), flank)
        tall = s > 0
        rise = .065 if tall else 0
        horn = [(.122, 1.757, -.283), (.205, 1.831, -.221), (.311, 1.932 + rise, -.183),
                (.425, 1.968 + rise, -.222), (.507, 1.909 + rise, -.314),
                (.514, 1.813 + rise * .7, -.409), (.461, 1.738 + rise * .42, -.479),
                (.393, 1.723 + rise * .3, -.504), (.344, 1.755, -.505)]
        girth = [.087, .095, .084, .075, .066, .056, .044, .034, .024]
        if tall:
            horn.extend([(.318, 1.811, -.497), (.324, 1.881, -.474)])
            girth.extend([.015, .001])
        else:
            horn.append((.331, 1.779, -.498))
            girth.append(.016)
        sweep('head', horn, girth, '46342c', 'horn', sides=24, steps=17, ridges=32 if tall else 27)
        # Secondary horns claw through the hide above the eyes; one is splintered.
        sweep('head', [(.069, 1.732, -.398), (.079, 1.8, -.407), (.089, 1.862, -.392),
                       (.066, 1.928 if tall else 1.881, -.345)], [.042, .039, .025, .002 if tall else .016],
              '846447', 'horn', sides=14, ridges=9)
        for n in range(3):
            x = .012 + n*.031
            sweep('head', [(x, 1.694, -.475+n*.009), (x+.024, 1.727, -.462+n*.012),
                           (x+.016, 1.751, -.443+n*.011), (x+.047, 1.797, -.396+n*.01)],
                  [.009, .016, .02, .005], ridge if n == 1 else flank)
        sweep('head', [(.13, 1.67, -.292), (.205, 1.679, -.25), (.269, 1.711, -.194),
                       (.312, 1.749, -.143)], [.036, .043, .028, .002], flank)
        sweep('head', [(.164, 1.674, -.316), (.211, 1.681, -.291), (.264, 1.709, -.221),
                       (.294, 1.732, -.171)], [.006, .014, .009, .001], clot)
        m.fur('head', p(.123, 1.676, -.287), (.071, .113, .109), p(.69, -.83, .57),
              .096, 105, mane, axis=p(.93, -.23, -.14), spread=1.23)

        # Cheek arch, recessed orbit, and a low brow pinching down at the nose.
        m.muscle('head', p(.148, 1.654, -.323), p(.09, 1.564, -.473), .046, .043, ridge, .01)
        m.flesh('head', p(.119, 1.579, -.344), (.052, .079, .063), belly)
        m.muscle('head', p(.006, 1.673, -.474), p(.158, 1.731, -.377), .043, .042, hide, .01)
        m.muscle('head', p(.024, 1.677, -.465), p(.101, 1.817, -.359), .033, .027, hide, .008)
        m.flesh('head', p(.066, 1.575, -.471), (.052, .042, .065), meat,
                (0, s * -.2, s * .22), .01)
        squint = (0, s * -.21, s * .29)
        m.cut('head', p(.076, 1.653, -.454), (.051, .029, .046), squint)
        m.oval('head', p(.076, 1.653, -.435), (.047, .024, .026), '230f12', 'void', squint)
        m.oval('head', p(.073, 1.65, -.459), (.017, .007, .007), 'ff5317', 'eye', squint)
        m.oval('head', p(.071, 1.65, -.465), (.004, .005, .002), 'ffbf5e', 'eye')
        sweep('head', [(.029, 1.648, -.477), (.057, 1.654, -.469), (.09, 1.663, -.456),
                       (.133, 1.688, -.42)], [.003, .008, .009, .004], '552021')
        sweep('head', [(.047, 1.638, -.465), (.071, 1.636, -.458), (.096, 1.643, -.444),
                       (.124, 1.657, -.417)], [.002, .005, .006, .002], '742826', 'wet')
        # Flared nose leather, recessed nares and the raised folds of the snarl.
        m.flesh('head', p(.044, 1.588, -.528), (.031, .025, .028), '4b2625', blend=.006)
        nostril = (-.12, -s * .38, -s * .52)
        m.cut('head', p(.04, 1.589, -.554), (.021, .011, .016), nostril)
        m.oval('head', p(.04, 1.589, -.548), (.019, .01, .01), '160d0d', 'void', nostril)
        sweep('head', [(.018, 1.594, -.559), (.03, 1.603, -.557), (.049, 1.598, -.551),
                       (.064, 1.58, -.543)], [.002, .005, .006, .002], '51292a', 'wet')
        sweep('head', [(.051, 1.615, -.517), (.068, 1.604, -.514), (.091, 1.595, -.491),
                       (.119, 1.608, -.436)], [.002, .008, .009, .002], ridge)

        # Retracted lips run up behind the canines, exposing the gum line.
        sweep('head', [(0, 1.551, -.536), (.042, 1.549, -.535), (.078, 1.559, -.516),
                       (.103, 1.56, -.483), (.12, 1.552, -.434), (.122, 1.534, -.384)],
              [.01, .013, .016, .012, .011, .017], '592024', 'wet')
        sweep('head', [(0, 1.537, -.53), (.044, 1.536, -.529), (.075, 1.539, -.514),
                       (.099, 1.539, -.476), (.112, 1.535, -.43), (.112, 1.523, -.39)],
              [.011, .013, .018, .014, .013, .009], gum, 'wet')
        m.muscle('jaw', p(.117, 1.564, -.325), p(.082, 1.409, -.4), .045, .052, flank)
        m.muscle('jaw', p(.115, 1.482, -.346), p(.032, 1.395, -.497), .042, .045, hide)
        sweep('jaw', [(0, 1.425, -.51), (.053, 1.426, -.503), (.083, 1.434, -.475),
                      (.103, 1.46, -.417), (.119, 1.52, -.371)],
              [.01, .014, .014, .015, .011], '522024', 'wet')
        sweep('jaw', [(0, 1.439, -.505), (.043, 1.439, -.5), (.072, 1.446, -.48),
                      (.093, 1.466, -.433), (.105, 1.5, -.386)],
              [.01, .013, .012, .012, .008], gum, 'wet')
        # Incisors are individually raked; big upper fangs hook back over the
        # outside of the lower arcade. Keep a ragged gap above the tongue.
        for j, (x, z, length) in enumerate(((.009, -.535, .032), (.026, -.534, .026),
                                            (.043, -.53, .036), (.056, -.525, .029))):
            tip = 1.537 - length - s * (.003 if j % 2 else -.002)
            sweep('head', [(x, 1.54, z), (x + .001, 1.525, z - .003), (x - .004, tip, z + .003)],
                  [.009, .007, .0009], enamel, 'bone')
        sweep('head', [(.075, 1.548, -.515), (.078, 1.523, -.528), (.08, 1.487, -.534),
                       (.076, 1.462, -.529), (.068, 1.449 + s * .005, -.519)],
              [.015, .016, .011, .005, .0007], 'e8cca0', 'bone', sides=14)
        for j, length in enumerate((.045, .031, .039, .024)):
            x, z = .097 + .005 * j, -.494 + .022 * j
            sweep('head', [(x, 1.54, z), (x + .003, 1.521, z - .002), (x, 1.537 - length, z + .006)],
                  [.011, .008, .001], 'c8a479', 'bone')
        for x, y, z, length in ((.007, 1.44, -.51, .022), (.021, 1.44, -.507, .029),
                                (.035, 1.44, -.504, .022), (.072, 1.446, -.482, .032),
                                (.084, 1.455, -.46, .026), (.092, 1.464, -.438, .029)):
            sweep('jaw', [(x, y - .005, z), (x + .001, y + .011, z - .003),
                          (x - .002, y + length + .002 * s, z + .002)], [.008, .007, .001], enamel, 'bone')
        sweep('jaw', [(.05, 1.434, -.501), (.051, 1.455, -.511), (.052, 1.479, -.514),
                      (.048, 1.494 - s * .004, -.51)], [.011, .011, .006, .001], enamel, 'bone')

        # Great deltoids, hanging triceps and heavy pronated forearms.
        m.flesh(arm, p(.387, 1.488, .009), (.161, .169, .162), hide, (0, 0, s * .32))
        m.muscle(arm, p(.349, 1.583, -.075), p(.487, 1.327, -.045), .103, .09, meat)
        m.muscle(arm, p(.384, 1.528, .053), p(.54, 1.098, .055), .112, .119, flank)
        m.muscle(arm, p(.419, 1.453, -.054), p(.535, 1.138, -.014), .091, .089, meat, .014)
        m.flesh(arm, p(.523, 1.159, .032), (.085, .112, .091), hide)
        m.fur(arm, p(.386, 1.49, .016), (.166, .174, .165), p(.47, -.84, .54),
              .154, 315, mane, axis=p(.61, .74, -.24), spread=1.28)
        m.fur(arm, p(.398, 1.494, -.014), (.157, .16, .16), p(.51, -.98, .1),
              .132, 195, guard, axis=p(.63, .29, -.86), spread=.92)
        for n in range(3):
            x = .36 + n*.071
            y = 1.607 - n*.039
            sweep(arm, [(x,y,.019), (x+.046,y+.085,.03), (x+.092,y+.142,.072),
                        (x+.118,y+.208-.028*n+.033*s,.14)], [.038, .031, .014, .001],
                  '75503a', 'horn', sides=12, ridges=8)
        m.flesh(fore, p(.533, 1.107, .023), (.093, .106, .103), flank)
        m.muscle(fore, p(.535, 1.179, .039), p(.557, .769, -.208), .111, .111, hide)
        m.muscle(fore, p(.506, 1.161, -.024), p(.541, .832, -.211), .076, .073, meat, .014)
        m.muscle(fore, p(.592, 1.102, .012), p(.59, .813, -.179), .066, .071, belly, .012)
        m.flesh(fore, p(.555, .832, -.176), (.066, .091, .07), hide, (.51, 0, 0))
        sweep(fore, [(.49, 1.106, -.077), (.505, 1.036, -.144), (.538, .937, -.205),
                     (.55, .865, -.222), (.549, .795, -.24)], [.004, .009, .007, .006, .002], ridge)
        m.fur(fore, p(.538, 1.084, .018), (.099, .127, .098), p(.33, -.84, .72),
              .122, 55, guard, axis=p(.55, .03, .94), spread=1.09)

        # Broad metacarpus, opposed thumb and four staggered, flexed digits.
        m.flesh(hand, p(.555, .778, -.212), (.071, .087, .068), flank)
        m.flesh(hand, p(.552, .717, -.245), (.097, .096, .059), hide, (.37, -.33 * s, 0))
        m.muscle(hand, p(.522, .778, -.205), p(.44, .634, -.263), .041, .039, belly)
        sweep(hand, [(.492, .705, -.234), (.452, .652, -.257), (.416, .607, -.285),
                     (.408, .566, -.313)], [.038, .032, .026, .018], hide)
        sweep(hand, [(.409, .573, -.308), (.409, .544, -.331), (.422, .518, -.344),
                     (.443, .504, -.344)], [.02, .016, .009, .001], nail, 'claw')
        for j, (dx, drop) in enumerate(((-.066, .171), (-.023, .2), (.023, .181), (.065, .143))):
            x, y, z = .555 + dx, .663 - .009 * (j % 3), -.263 + dx * .42
            end = y - drop + s * .004
            m.flesh(hand, p(x, y, z), (.033, .04, .036), belly, blend=.009)
            sweep(hand, [(.559 + dx * .43, .776, -.273 + dx * .16), (x - dx * .23, .719, z - .037),
                         (x, y, z - .033)], [.003, .007, .004], ridge)
            sweep(hand, [(x, y + .015, z), (x + .27 * dx, y - .042, z - .024),
                         (x + .52 * dx, end + .068, z - .042), (x + .58 * dx, end + .022, z - .027),
                         (x + .58 * dx, end, z - .009)], [.028, .024, .025, .018, .017], hide)
            u = x + .58 * dx
            sweep(hand, [(u, end + .013, z - .02), (u, end - .018, z + .001),
                         (u - .004, end - .042, z + .032), (u - .014, end - .053, z + .069)],
                  [.018, .015, .009, .0008], nail, 'claw')

        # Haunches taper sharply into the knees. The calcaneus projects well
        # behind the load-bearing toes, with a taut Achilles between the two.
        m.flesh(thigh, p(.155, .901, .074), (.14, .151, .145), flank)
        m.muscle(thigh, p(.131, 1.007, .122), p(.244, .511, -.119), .142, .144, hide, .029)
        m.muscle(thigh, p(.174, .932, -.003), p(.252, .542, -.141), .105, .106, meat)
        m.muscle(thigh, p(.225, .937, .063), p(.283, .584, -.092), .083, .107, belly, .014)
        m.muscle(thigh, p(.116, .907, .152), p(.214, .557, -.047), .104, .094, flank)
        m.flesh(thigh, p(.239, .569, -.116), (.087, .09, .083), hide)
        m.flesh(thigh, p(.238, .558, -.169), (.061, .072, .042), belly)
        m.fur(thigh, p(.171, .89, .087), (.135, .153, .143), p(.32, -1, .37),
              .092, 56, guard, axis=p(.85, .18, .65), spread=1.21)
        m.flesh(shin, p(.238, .538, -.102), (.078, .091, .077), flank)
        m.muscle(shin, p(.239, .593, -.134), p(.226, .229, .141), .072, .074, hide)
        m.muscle(shin, p(.245, .564, -.052), p(.255, .325, .119), .083, .089, meat)
        m.muscle(shin, p(.221, .531, -.148), p(.211, .273, .078), .047, .044, belly)
        m.flesh(shin, p(.226, .269, .126), (.06, .07, .068), belly)
        sweep(shin, [(.234, .51, .018), (.24, .431, .119), (.235, .348, .161), (.228, .27, .179)],
              [.016, .022, .015, .013], gristle)
        m.flesh(foot, p(.226, .25, .116), (.061, .07, .069), flank)
        m.muscle(foot, p(.226, .293, .153), p(.241, .055, -.064), .067, .072, belly)
        m.flesh(foot, p(.241, .093, -.022), (.104, .078, .105), flank, (.27, 0, 0))
        m.flesh(foot, p(.241, .046, -.046), (.104, .044, .103), hoof)
        for j, dx in enumerate((-.068, 0, .068)):
            x, z = .241 + dx, -.131 if j == 1 else -.107
            m.flesh(foot, p(x, .055, z), (.046, .054, .079), belly, (.16, -.22 * (j - 1) * s, 0), .009)
            sweep(foot, [(.234 + dx * .32, .196, .015), (x - .34 * dx, .151, -.039),
                         (x, .106, z), (x, .081, z - .045)], [.005, .009, .009, .003], hide)
            sweep(foot, [(x, .066, z - .037), (x + .11 * dx, .062, z - .067),
                         (x + .22 * dx, .045, z - .098), (x + .29 * dx, .012, z - .126)],
                  [.032, .029, .018, .001], hoof, 'claw', sides=12)
