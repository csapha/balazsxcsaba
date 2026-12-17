# Chef (GDD 3.6): the bots that carry the schnitzels. 0.125 stud / voxel.
# The game poses the figure from separate parts (Client/Controllers/ChefController), so every body part is its
# own model; the arm and the leg are symmetric and used on both sides.
#   Chef_Head   14 × 12 × 12 (+ nose / moustache one voxel out at the front, ears one voxel out at the sides)
#   Chef_Hat    the toque: band + puffy top, sits on the head
#   Chef_Torso  16 × 16 × 8: white double-breasted jacket, red neckerchief, apron
#   Chef_Arm     6 × 16 × 6: sleeve, rolled cuff, hand
#   Chef_Leg     7 × 16 × 7 (+ toe one voxel out): checked chef trousers, black shoe
# Front = +z. assembled() puts the parts together for the preview render only.
from vox import Model

UNIT = 0.125

SKIN, SKIN_DARK = "H01", "H02"
WHITE, WHITE_SHADE = "T01", "T02"
HAIR, HAIR_DARK = "F02", "F01"


def draw_head(m, ox=0, oy=0, oz=0):
    m.box(ox, oy, oz, ox + 13, oy + 11, oz + 11, SKIN)
    # rounded: the four vertical edges and the bottom edges at the front / back
    for x in (ox, ox + 13):
        for z in (oz, oz + 11):
            m.clear(x, oy, z, x, oy + 11, z)
    m.clear(ox, oy, oz, ox + 13, oy, oz)
    m.clear(ox, oy, oz + 11, ox + 13, oy, oz + 11)
    m.clear(ox, oy, oz, ox, oy, oz + 11)
    m.clear(ox + 13, oy, oz, ox + 13, oy, oz + 11)
    # hair: the back of the head and the sideburns (the hat covers the top)
    m.recolor(ox, oy + 4, oz, ox + 13, oy + 11, oz + 1, HAIR)
    m.recolor(ox, oy + 6, oz + 2, ox, oy + 11, oz + 6, HAIR)
    m.recolor(ox + 13, oy + 6, oz + 2, ox + 13, oy + 11, oz + 6, HAIR)
    m.recolor(ox + 1, oy + 3, oz, ox + 12, oy + 3, oz, HAIR_DARK)
    # ears
    for x in (ox - 1, ox + 14):
        m.box(x, oy + 4, oz + 5, x, oy + 6, oz + 6, SKIN_DARK)
    # face (front = z + 11)
    f = oz + 11
    for ex in (ox + 3, ox + 9):
        m.box(ex, oy + 6, f, ex + 1, oy + 7, f, "B01")
        m.set(ex, oy + 7, f, "W01")
        m.box(ex - 1, oy + 9, f, ex + 2, oy + 9, f, HAIR_DARK)  # eyebrow
    m.set(ox + 1, oy + 4, f, "H05")  # cheeks
    m.set(ox + 12, oy + 4, f, "H05")
    m.box(ox + 6, oy + 4, f + 1, ox + 7, oy + 5, f + 1, SKIN_DARK)  # nose
    m.box(ox + 3, oy + 3, f + 1, ox + 10, oy + 3, f + 1, HAIR_DARK)  # moustache, curled up at the ends
    m.set(ox + 2, oy + 4, f + 1, HAIR_DARK)
    m.set(ox + 11, oy + 4, f + 1, HAIR_DARK)
    m.box(ox + 5, oy + 2, f + 1, ox + 8, oy + 2, f + 1, HAIR)
    m.box(ox + 6, oy + 1, f, ox + 7, oy + 1, f, "M02")  # mouth


def draw_hat(m, ox=0, oy=0, oz=0):
    """ox / oz = the head's corner (the hat is centred on the 14 × 12 head)."""
    # band
    m.box(ox + 1, oy, oz + 1, ox + 12, oy + 3, oz + 10, WHITE)
    for x in (ox + 1, ox + 12):
        for z in (oz + 1, oz + 10):
            m.clear(x, oy, z, x, oy + 3, z)
    m.recolor(ox + 1, oy, oz + 1, ox + 12, oy, oz + 10, WHITE_SHADE)

    # puffy top with pleats
    def puff(x, y, z):
        return WHITE_SHADE if (x - ox) % 3 == 0 and y - oy < 8 else "W01"

    m.ellipsoid(ox + 7, oy + 8, oz + 6, 8.4, 5.2, 7.6, puff, only=lambda x, y, z: y >= oy + 4)


def draw_torso(m, ox=0, oy=0, oz=0):
    m.box(ox, oy, oz, ox + 15, oy + 15, oz + 7, WHITE)
    f, b = oz + 7, oz
    # apron: waistband and the lower front, strings tied at the back
    m.recolor(ox + 2, oy, f, ox + 13, oy + 5, f, WHITE_SHADE)
    m.recolor(ox, oy + 6, oz, ox + 15, oy + 6, oz + 7, "A03")
    m.box(ox + 5, oy + 1, f, ox + 10, oy + 3, f, "A04")  # pocket
    m.recolor(ox + 5, oy + 3, f, ox + 10, oy + 3, f, "A03")
    m.box(ox + 6, oy + 4, b - 1, ox + 9, oy + 6, b - 1, "A03")  # bow
    m.set(ox + 7, oy + 5, b - 1, "A02")
    m.set(ox + 8, oy + 5, b - 1, "A02")
    # double-breasted jacket: the overlap seam and two rows of buttons
    m.recolor(ox + 11, oy + 7, f, ox + 11, oy + 12, f, WHITE_SHADE)
    for y in (oy + 8, oy + 10, oy + 12):
        m.set(ox + 5, y, f, "A01")
        m.set(ox + 9, y, f, "A01")
    # red neckerchief with a knot
    m.recolor(ox + 3, oy + 14, oz, ox + 12, oy + 15, oz + 7, "M01")
    m.recolor(ox + 3, oy + 14, oz, ox + 12, oy + 14, oz + 7, "M02")
    m.box(ox + 7, oy + 12, f + 1, ox + 8, oy + 14, f + 1, "M01")
    m.set(ox + 6, oy + 12, f + 1, "M02")
    m.set(ox + 9, oy + 12, f + 1, "M02")


def draw_arm(m, ox=0, oy=0, oz=0):
    m.box(ox, oy + 4, oz, ox + 5, oy + 15, oz + 5, WHITE)
    for x in (ox, ox + 5):  # rounded shoulder
        m.clear(x, oy + 15, oz, x, oy + 15, oz + 5)
    m.clear(ox, oy + 15, oz, ox + 5, oy + 15, oz)
    m.clear(ox, oy + 15, oz + 5, ox + 5, oy + 15, oz + 5)
    m.recolor(ox, oy + 4, oz, ox + 5, oy + 5, oz + 5, WHITE_SHADE)  # rolled cuff
    m.box(ox + 1, oy, oz + 1, ox + 4, oy + 3, oz + 4, SKIN)  # hand
    m.recolor(ox + 1, oy, oz + 1, ox + 4, oy, oz + 4, SKIN_DARK)


def draw_leg(m, ox=0, oy=0, oz=0):
    def checks(x, y, z):
        return "A01" if ((x - ox) // 2 + (y - oy) // 2 + (z - oz) // 2) % 2 else "U02"

    m.box(ox, oy + 3, oz, ox + 6, oy + 15, oz + 6, checks)
    m.box(ox, oy, oz, ox + 6, oy + 2, oz + 7, "B01")  # shoe, the toe one voxel out
    m.recolor(ox, oy, oz, ox + 6, oy, oz + 7, "U02")  # sole
    m.clear(ox, oy + 2, oz + 7, ox + 6, oy + 2, oz + 7)


def _single(name, draw, seed, top_chance=0.2, skip=()):
    def build():
        m = Model(name, seed=seed)
        draw(m)
        m.shade(bottom=True, top=True, top_chance=top_chance, skip=skip)
        return m

    return build


def assembled():
    m = Model("Chef_Preview", seed=410)
    draw_leg(m, 1, 0, 0)
    draw_leg(m, 8, 0, 0)
    draw_torso(m, 0, 16, 0)
    draw_arm(m, -6, 16, 1)
    draw_arm(m, 16, 16, 1)
    draw_head(m, 1, 32, -2)
    draw_hat(m, 1, 44, -2)
    m.shade(bottom=True, top=True, top_chance=0.2, skip=("B01", "W01"))
    return m


MODELS = [
    {"name": "Chef_Head", "build": _single("Chef_Head", draw_head, 411, skip=("B01", "W01")), "unit": UNIT},
    {"name": "Chef_Hat", "build": _single("Chef_Hat", draw_hat, 412, top_chance=0.1), "unit": UNIT},
    {"name": "Chef_Torso", "build": _single("Chef_Torso", draw_torso, 413), "unit": UNIT},
    {"name": "Chef_Arm", "build": _single("Chef_Arm", draw_arm, 414), "unit": UNIT},
    {"name": "Chef_Leg", "build": _single("Chef_Leg", draw_leg, 415, skip=("B01",)), "unit": UNIT},
]
