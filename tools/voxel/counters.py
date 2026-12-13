# Pultok (Voxel biblia 8. fejezet): az eladóhely 5 vizuális fokozata, a pult szintjével váltanak
# (Config.Sell.Counter.Stages). 0.2 stud / voxel, az alap 80 × 15 voxel = 16 × 3 stud (Config.Plot.Counter.Size).
# Tengelyek: x a pult hossza, z = 0 a hátulja (a telek belseje, itt áll a játékos a leadó asztalnál),
# z = 14 az eleje (+z, az utca: itt állnak sorba a vendégek). A pultlap teteje 17 voxel = 3.4 stud.
# Mindkét oldal látszik, ezért a tetők, ponyvák és táblák z-ben szimmetrikusak, a feliratok mindkét oldalon
# olvashatók (hátul tükrözve írjuk). A modell befoglaló dobozának közepe kerül a tartó közepére.
from ovens import bricks, finish, mini_schnitzel
from vox import Model, mix, noise  # noqa: F401

W, D = 80, 15
TOP = 16  # a pultlap voxel sora
XC = W / 2  # a pult közepe (x)

# 5 soros pixel betűk (a feliratok angolul: a játékos látja)
FONT = {
    "A": [".XX.", "X..X", "XXXX", "X..X", "X..X"],
    "B": ["XX.", "X.X", "XX.", "X.X", "XX."],
    "C": [".XX", "X..", "X..", "X..", ".XX"],
    "D": ["XX.", "X.X", "X.X", "X.X", "XX."],
    "E": ["XXX", "X..", "XX.", "X..", "XXX"],
    "F": ["XXX", "X..", "XX.", "X..", "X.."],
    "H": ["X.X", "X.X", "XXX", "X.X", "X.X"],
    "I": ["XXX", ".X.", ".X.", ".X.", "XXX"],
    "L": ["X..", "X..", "X..", "X..", "XXX"],
    "N": ["X..X", "XX.X", "X.XX", "X..X", "X..X"],
    "O": [".X.", "X.X", "X.X", "X.X", ".X."],
    "R": ["XX.", "X.X", "XX.", "X.X", "X.X"],
    "S": [".XX", "X..", ".X.", "..X", "XX."],
    "T": ["XXX", ".X.", ".X.", ".X.", ".X."],
    "V": ["X.X", "X.X", "X.X", "X.X", ".X."],
    "Z": ["XXX", "..X", ".X.", "X..", "XXX"],
    " ": ["..", "..", "..", "..", ".."],
}


def text_rows(word):
    rows = [""] * 5
    for i, ch in enumerate(word):
        glyph = FONT[ch]
        for r in range(5):
            rows[r] += glyph[r] + ("." if i < len(word) - 1 else "")
    return rows


def text_width(word):
    return len(text_rows(word)[0])


def text(m, word, cx, y_top, z, code, back=False, shadow=None):
    """Felirat a z síkban, középre igazítva (cx). back = True: hátulról (-z felől) olvasható, ezért tükrözve.
    shadow: a betűk alatt eggyel lejjebb és a felület felé egy sötét árnyék voxel."""
    rows = text_rows(word)
    width = len(rows[0])
    x0 = int(round(cx - width / 2))
    for r, row in enumerate(rows):
        for c, ch in enumerate(row):
            if ch != "X":
                continue
            x = x0 + (width - 1 - c if back else c)
            if shadow:
                sx = x + (-1 if back else 1)
                if not m.has(sx, y_top - r - 1, z):
                    m.set(sx, y_top - r - 1, z, shadow)
            m.set(x, y_top - r, z, code)


def sign_board(m, word, cx, y0, z0, z1, board, letters, pad=2, frame=None, shadow=None):
    """Kétoldalas tábla: a deszka z0..z1, a betűk elöl (z1 + 1) és hátul (z0 - 1) is."""
    width = text_width(word) + pad * 2
    x0 = int(round(cx - width / 2))
    x1 = x0 + width - 1
    y1 = y0 + 5 + pad * 2 - 1
    m.box(x0, y0, z0, x1, y1, z1, board)
    if frame:
        m.edges(x0, y0, z0, x1, y1, z1, frame)
    text(m, word, cx, y1 - pad, z1 + 1, letters, shadow=shadow)
    text(m, word, cx, y1 - pad, z0 - 1, letters, back=True, shadow=shadow)
    return x0, x1, y1


def stripes_x(a, b, width=2):
    """x irányban váltakozó csíkok (ponyva)."""
    return lambda x, y, z: a if (x // width) % 2 == 0 else b


def scallops(m, x0, x1, y, z, code_a, code_b, width=4):
    """A ponyva fodros alsó széle: lelógó háromszögek."""
    for x in range(x0, x1 + 1):
        k = (x - x0) % width
        code = code_a if ((x - x0) // width) % 2 == 0 else code_b
        depth = 2 if k in (1, 2) else 1
        for d in range(depth):
            m.set(x, y - d, z, code)


def gable_awning(m, x0, x1, ridge_y, ridge_z0, ridge_z1, eave_y, z_lo, z_hi, code, edge=None):
    """Kétoldalt lejtő ponyva / tető a gerinctől (ridge_z0..ridge_z1) a két ereszig (z_lo, z_hi)."""
    span = max(ridge_z0 - z_lo, z_hi - ridge_z1)
    for z in range(z_lo, z_hi + 1):
        if z < ridge_z0:
            t = (ridge_z0 - z) / span
        elif z > ridge_z1:
            t = (z - ridge_z1) / span
        else:
            t = 0
        y = round(ridge_y - t * (ridge_y - eave_y))
        m.box(x0, y, z, x1, y, z, code)
        m.box(x0, y - 1, z, x1, y - 1, z, code)
    if edge:
        for z in (z_lo, z_hi):
            scallops(m, x0, x1, eave_y - 2, z, edge[0], edge[1])


def cash_register(m, x, y, z, body="A02", keys="B01"):
    """Régi pénztárgép (9 × 7 × 6): ferde billentyűzet, kijelző, kassza fiók."""
    m.box(x, y, z, x + 8, y + 2, z + 5, body)  # fiók
    m.box(x + 1, y + 2, z + 1, x + 7, y + 2, z + 1, "A01")  # fiók rés
    for i in range(3):  # lépcsős billentyűzet
        m.box(x, y + 3 + i, z + i * 2, x + 8, y + 3 + i, z + 5, body)
    for kx in range(x + 1, x + 8, 2):
        for kz in range(z + 1, z + 5, 2):
            yy = y + 3 + min(2, (kz - z) // 2)
            m.set(kx, yy + 1, kz, keys)
    m.box(x + 2, y + 6, z + 4, x + 6, y + 8, z + 5, body)  # kijelző doboz
    m.box(x + 3, y + 7, z + 6, x + 5, y + 7, z + 6, "!N04")
    m.box(x + 3, y + 7, z + 3, x + 5, y + 7, z + 3, "!N04")


def tray(m, x0, z0, x1, z1, y):
    m.box(x0, y, z0, x1, y, z1, "A03")
    for x in range(x0, x1 + 1):
        for z in range(z0, z1 + 1):
            if x in (x0, x1) or z in (z0, z1):
                m.set(x, y + 1, z, "A04")


def bottle(m, x, y, z, body, cap="W01", h=6):
    m.box(x, y, z, x + 2, y + h - 2, z + 2, body)
    m.set(x + 1, y + h - 1, z + 1, cap)
    m.set(x + 1, y + h, z + 1, cap)


def bulb_string(m, x0, x1, y, z, bulbs=("!E01", "!S01"), wire="B01", sag=3, every=5):
    """Égősor: lelógó (láncgörbe) drót, rajta világító izzók."""
    span = x1 - x0
    for x in range(x0, x1 + 1):
        t = (x - x0) / span
        yy = round(y - sag * 4 * t * (1 - t))
        m.set(x, yy, z, wire)
        if (x - x0) % every == every // 2:
            m.set(x, yy - 1, z, bulbs[((x - x0) // every) % len(bulbs)])


def plates(m, cx, cz, y, n, r=2.6):
    for i in range(n):
        m.disc(cx, cz, y + i, r, "T01" if i % 2 else "T02")


# ---------------------------------------------------------------------------------------------------------
# 1. Fa stand: piaci bódé deszkákból, piros-fehér csíkos ponyva, kézzel festett SCHNITZEL tábla, pénztárgép


def counter_1():
    m = Model("Counter_1_Stand", seed=301)
    plank = lambda x, y, z: "F01" if x % 4 == 3 else ("F03" if (x // 4) % 2 else "F04")
    # pult test: elöl függőleges deszkák, hátul nyitott polcok
    m.box(2, 0, 10, 77, TOP - 1, 13, plank)
    for x0 in (2, 76):
        m.box(x0, 0, 2, x0 + 1, TOP - 1, 13, "F02")
    m.box(2, 0, 2, 77, 1, 13, "F02")  # alsó deszka
    m.box(4, 8, 3, 75, 8, 9, lambda x, y, z: "F01" if x % 6 == 0 else "F03")  # középső polc
    m.edges(2, 0, 2, 77, TOP - 1, 13)
    # pultlap deszkák (z csíkokban), kis túlnyúlással
    m.box(0, TOP, 1, 79, TOP, 14, lambda x, y, z: "F02" if z % 3 == 0 else ("F04" if noise(x, y, z, 3) < 0.15 else "F03"))
    # oszlopok és csíkos ponyva (kétoldalt lejt), fodros széllel
    for x0 in (0, 78):
        for z0 in (1, 13):
            m.box(x0, 0, z0, x0 + 1, 37, z0 + 1, "F02")
            m.box(x0, 0, z0, x0 + 1, 0, z0 + 1, "F01")
    gable_awning(m, 0, 79, 43, 6, 8, 36, -2, 16, stripes_x("M01", "W01", 4), edge=("M01", "W01"))
    # SCHNITZEL tábla a ponyva gerincén, mindkét oldalról olvasható
    x0, x1, y1 = sign_board(m, "SCHNITZEL", XC, 46, 7, 7, "F01", "W01", pad=2, frame="F02")
    for x in (x0 + 3, x1 - 3):  # tartólécek
        m.box(x, 44, 7, x, 45, 7, "F02")
    # a pulton: tálca, pénztárgép, hátul a polcokon tányérok és morzsás zsákok
    tray(m, 8, 3, 22, 11, TOP + 1)
    cash_register(m, 60, TOP + 1, 4)
    plates(m, 12, 6, 9, 4)
    for (x, z) in ((40, 5), (48, 6)):
        m.box(x, 2, z, x + 5, 6, z + 3, "T01")
        m.box(x + 1, 7, z + 1, x + 4, 7, z + 2, "T02")
        m.box(x + 1, 4, z - 1, x + 4, 5, z - 1, "S03")
    for (x, z) in ((20, 4), (26, 6), (64, 5)):
        m.box(x, 9, z, x + 3, 11, z + 2, "F04")
        m.box(x + 1, 12, z + 1, x + 2, 12, z + 1, "M16")
    return finish(m)


# ---------------------------------------------------------------------------------------------------------
# 2. Büfé kioszk: rózsaszín-fehér doboz, nagy ablakok elöl és hátul, felhajtott fedelek ernyőként,
# az ablakpárkányon ketchup, mustár, szalvétatartó, a sarokban kis menütábla, a tetőn SCHNITZEL felirat


def counter_2():
    m = Model("Counter_2_Kiosk", seed=302)
    wall = lambda x, y, z: "L01" if y < 10 else ("T01" if noise(x, y, z, 5) > 0.08 else "T02")
    m.box(1, 0, 1, 78, 38, 13, wall)
    m.box(1, 0, 1, 78, 0, 13, "A02")  # lábazat
    m.box(1, 9, 1, 78, 9, 13, "L02")  # rózsaszín csík
    # ablakok elöl és hátul (átlátni a kioszkon), alumínium keret
    for z in range(1, 14):
        m.box(6, TOP + 1, z, 73, 33, z, None)
    for z in (1, 13):
        for x in range(5, 75):
            for y in (TOP, 34):
                m.set(x, y, z, "A03")
        for y in range(TOP, 35):
            m.set(5, y, z, "A03")
            m.set(74, y, z, "A03")
        m.box(39, TOP + 1, z, 40, 33, z, "A03")  # középső osztó
    # párkány (pultlap) kívül-belül
    m.box(4, TOP, -1, 75, TOP, 15, "A04")
    # tető + felhajtott fedelek (ernyő) mindkét oldalon
    m.box(0, 39, 0, 79, 40, 14, "A02")
    m.box(0, 41, 1, 79, 41, 13, "A03")
    for side in (0, 1):
        for i in range(6):
            z = 14 + i if side else -i
            y = 37 + i // 2
            m.box(4, y, z, 75, y, z, "L02" if i % 2 else "L01")
        z_hinge = 14 if side else 0
        m.box(4, 37, z_hinge, 75, 38, z_hinge, "A03")
    # párkányon: ketchup, mustár, szalvétatartó (elöl), hátul só-bors
    bottle(m, 10, TOP + 1, 13, "M01")
    bottle(m, 14, TOP + 1, 13, "S01")
    m.box(64, TOP + 1, 13, 68, TOP + 4, 15, "A03")
    m.box(65, TOP + 2, 13, 67, TOP + 5, 15, "W01")
    bottle(m, 12, TOP + 1, -1, "W01", cap="A02", h=4)
    bottle(m, 16, TOP + 1, -1, "B01", cap="A02", h=4)
    # kis menütábla a jobb oldalon (mindkét oldal), színes sorokkal
    for (zz, out) in ((14, 15), (0, -1)):
        m.box(76, 18, zz, 78, 32, zz, "B01")
        for i, code in enumerate(("S01", "M01", "N04", "W01", "N02")):
            m.box(76, 30 - i * 3, out, 77, 30 - i * 3, out, code)
    # bent, az ablakokon át látszik: olajsütő a jobb fülkében
    m.box(50, TOP + 1, 5, 62, TOP + 7, 9, "A03")
    m.box(51, TOP + 8, 6, 61, TOP + 8, 8, "B01")
    m.box(52, TOP + 8, 6, 60, TOP + 8, 8, "S02")
    mini_schnitzel(m, 56, 7, TOP + 9, w=6, h=3, plane="xz")
    # SCHNITZEL felirat a tetőn
    sign_board(m, "SCHNITZEL", XC, 42, 7, 7, "M01", "W01", pad=2, frame="M02")
    return finish(m)


# ---------------------------------------------------------------------------------------------------------
# 3. Bisztró pult: tégla alsó rész, fa pultlap, zöld csíkos vászon napellenző, két égősor, üveg vitrin
# 3 schnitzellel, citromos tál, BISTRO tábla


def counter_3():
    m = Model("Counter_3_Bistro", seed=303)
    m.box(1, 0, 2, 78, TOP - 1, 12, bricks())
    m.box(1, 0, 2, 78, 1, 12, mix(("A02", 70), ("A01", 30), seed=4, cell=2))  # kő lábazat
    m.box(0, TOP, 1, 79, TOP, 13, lambda x, y, z: "F02" if z in (1, 13) else ("F04" if x % 9 == 0 else "F03"))
    m.box(0, TOP - 1, 1, 79, TOP - 1, 13, "F02")
    # sötét fém oszlopok a sarkokban
    for x0 in (0, 78):
        for z0 in (0, 13):
            m.box(x0, 0, z0, x0 + 1, 39, z0 + 1, "A01")
            m.set(x0, 40, z0, "A02")
    gable_awning(m, -1, 80, 45, 6, 8, 38, -3, 17, stripes_x("M18", "M19", 4), edge=("M18", "M19"))
    # égősorok az eresz alatt
    for z in (-2, 16):
        bulb_string(m, 2, 77, 35, z, bulbs=("!E01", "!S01"), wire="B01", sag=3, every=6)
    # üveg vitrin a pult közepén, benne 3 schnitzel egy polcon
    vx0, vx1, vz0, vz1 = 24, 55, 3, 11
    m.box(vx0, TOP + 1, vz0, vx1, TOP + 1, vz1, "A03")
    for x in range(vx0, vx1 + 1):
        for z in range(vz0, vz1 + 1):
            for y in range(TOP + 2, TOP + 10):
                edge_x = x in (vx0, vx1)
                edge_z = z in (vz0, vz1)
                top = y == TOP + 9
                if (edge_x and edge_z) or (top and (edge_x or edge_z)):
                    m.set(x, y, z, "A03")
                elif edge_x or edge_z or top:
                    m.set(x, y, z, "~G02")
    m.box(vx0 + 1, TOP + 2, vz0 + 1, vx1 - 1, TOP + 2, vz1 - 1, "T01")
    for cx in (vx0 + 6, (vx0 + vx1) / 2 + 0.5, vx1 - 5):
        mini_schnitzel(m, cx, 7.5, TOP + 3, w=8, h=5, plane="xz")
    # citromos tál
    m.disc(66, 7, TOP + 1, 4.2, "T01")
    m.disc(66, 7, TOP + 2, 4.2, "T02", hollow=1)
    for (x, z) in ((64, 6), (66, 8), (68, 6), (65, 7), (67, 6)):
        m.set(x, TOP + 2, z, "M16")
        m.set(x, TOP + 3, z, "M12" if (x + z) % 2 else "M16")
    # BISTRO tábla a napellenző gerincén
    x0, x1, y1 = sign_board(m, "BISTRO", XC, 48, 7, 7, "Q02", "W01", pad=2, frame="M18")
    for x in (x0 + 2, x1 - 2):
        m.box(x, 46, 7, x, 47, 7, "A01")
    return finish(m)


# ---------------------------------------------------------------------------------------------------------
# 4. Bécsi kávéház: sötét fa, lépcsőzetes díszlécek, arany szegélyek, márvány pultlap, sárgaréz kávégép,
# kis csillár a gerenda alatt, kovácsoltvas tartón CAFE felirat


def marble(x, y, z):
    v = (x * 3 + z * 5 + int(noise(x // 3, 0, z, 6) * 4)) % 17
    return "T02" if v == 0 or (v == 1 and noise(x, y, z, 2) < 0.5) else ("A04" if noise(x, y, z, 8) < 0.05 else "T01")


def counter_4():
    m = Model("Counter_4_Cafe", seed=304)
    wood = mix(("F01", 65), ("F02", 35), seed=7, cell=2)
    m.box(1, 0, 2, 78, TOP - 1, 12, wood)
    # lépcsőzetes lábazat és párkány
    m.box(0, 0, 1, 79, 1, 13, "F01")
    m.box(0, TOP - 2, 1, 79, TOP - 1, 13, "F02")
    for z in (1, 13):
        m.box(0, 2, z, 79, 2, z, "X02")  # arany szegély alul
        m.box(0, TOP - 3, z, 79, TOP - 3, z, "X02")  # arany szegély felül
    # faragott (keretes) panelek elöl és hátul
    for z in (1, 13):
        for px in range(4, 76, 12):
            m.box(px, 4, z, px + 9, TOP - 5, z, "F02")
            m.box(px + 1, 5, z, px + 8, TOP - 6, z, "F01")
            m.set(px + 4, 8, z, "X02")
            m.set(px + 5, 8, z, "X02")
    # márvány pultlap
    m.box(0, TOP, 0, 79, TOP + 1, 14, marble)
    # oszlopok a két végén, felül gerenda arany díszléccel
    for x0 in (0, 76):
        m.box(x0, TOP + 2, 3, x0 + 3, 40, 11, "F01")
        m.box(x0, TOP + 2, 3, x0 + 3, TOP + 3, 11, "X02")
        m.box(x0, 39, 3, x0 + 3, 40, 11, "X02")
        m.box(x0 + 1, TOP + 4, 3, x0 + 2, 38, 3, "F02")
        m.box(x0 + 1, TOP + 4, 11, x0 + 2, 38, 11, "F02")
    m.box(0, 41, 2, 79, 44, 12, "F01")
    m.box(0, 41, 2, 79, 41, 12, "X02")
    m.box(0, 45, 1, 79, 45, 13, "F02")
    m.box(1, 44, 2, 78, 44, 2, "X02")
    m.box(1, 44, 12, 78, 44, 12, "X02")
    # kovácsoltvas tartó + CAFE tábla a gerenda tetején
    x0, x1, y1 = sign_board(m, "CAFE", XC, 48, 7, 7, "B01", "X02", pad=2, frame="X01")
    for x in (x0 - 2, x1 + 2):
        m.box(x, 46, 7, x, y1, 7, "B01")
        m.set(x, y1 + 1, 7, "X02")
    for x in range(x0 - 4, x1 + 5):  # kunkorodó vas a tábla alatt
        if x % 3 == 0:
            m.set(x, 46, 7, "B01")
    # csillár a gerenda alatt középen
    m.box(39, 36, 7, 40, 40, 7, "X01")
    m.box(33, 35, 7, 46, 35, 7, "X02")
    m.box(36, 34, 5, 43, 34, 9, "X02")
    for (x, z) in ((33, 7), (46, 7), (36, 5), (43, 9), (36, 9), (43, 5)):
        m.set(x, 34 if x not in (33, 46) else 34, z, "!Y01")
    # sárgaréz kávégép a jobb sarokban + csészék
    gx = 62
    m.box(gx, TOP + 2, 4, gx + 10, TOP + 9, 10, "X02")
    m.edges(gx, TOP + 2, 4, gx + 10, TOP + 9, 10, "X01")
    m.box(gx + 1, TOP + 10, 5, gx + 9, TOP + 10, 9, "C02")
    m.disc(gx + 5.5, 7.5, TOP + 11, 3.2, "X03")
    m.disc(gx + 5.5, 7.5, TOP + 12, 2.2, "X02")
    m.set(gx + 5, TOP + 13, 7, "X01")
    for z in (3, 11):  # kifolyók mindkét oldalon
        m.box(gx + 3, TOP + 6, z, gx + 4, TOP + 6, z, "A04")
        m.box(gx + 7, TOP + 6, z, gx + 8, TOP + 6, z, "A04")
        m.box(gx + 3, TOP + 2, z, gx + 4, TOP + 3, z, "W01")
    for (x, z) in ((10, 4), (14, 9), (18, 5)):
        m.box(x, TOP + 2, z, x + 1, TOP + 3, z + 1, "W01")
        m.set(x + 2, TOP + 3, z, "W01")
    # tortaállvány a bal oldalon
    m.disc(24, 7, TOP + 2, 3.6, "T01")
    m.box(23, TOP + 3, 6, 24, TOP + 3, 7, "X02")
    m.disc(24, 7, TOP + 4, 3.0, "P04")
    m.disc(24, 7, TOP + 5, 3.0, "S03")
    return finish(m)


# ---------------------------------------------------------------------------------------------------------
# 5. Drive-in: retró fehér-piros test króm csíkkal, két kiadóablak, neon keretes tető DRIVE IN felirattal,
# reflektorok, a tetőn forgó óriás schnitzel cégér (külön rész: "Sign", a kliens forgatja)


def counter_5():
    m = Model("Counter_5_DriveIn", seed=305)
    m.box(1, 0, 1, 78, 6, 13, "M01")
    m.box(1, 7, 1, 78, TOP - 1, 13, lambda x, y, z: "W01" if noise(x, y, z, 4) > 0.06 else "T01")
    m.box(1, 7, 1, 78, 7, 13, "A04")  # króm csík
    m.box(1, 0, 1, 78, 0, 13, "M02")
    m.box(0, TOP, 0, 79, TOP, 14, "A04")  # pultlap
    # felépítmény: falak két kiadóablakkal (elöl és hátul), piros tetővel
    m.box(1, TOP + 1, 2, 78, 36, 12, lambda x, y, z: "W01" if y < 33 else "M01")
    for z in range(2, 13):
        for (wx0, wx1) in ((6, 35), (44, 73)):
            m.box(wx0, TOP + 2, z, wx1, 31, z, None)
    for z in (2, 12):
        for (wx0, wx1) in ((6, 35), (44, 73)):
            for x in range(wx0 - 1, wx1 + 2):
                m.set(x, TOP + 1, z, "A04")
                m.set(x, 32, z, "A04")
            for y in range(TOP + 1, 33):
                m.set(wx0 - 1, y, z, "A04")
                m.set(wx1 + 1, y, z, "A04")
    # tető: lekerekített perem, neon keret körben
    m.box(-1, 37, 0, 80, 39, 14, "M01")
    m.box(0, 40, 1, 79, 40, 13, "W01")
    for x in range(-1, 81):  # neon csík körben a tetőperemen
        m.set(x, 38, -1, "!N01")
        m.set(x, 38, 15, "!N01")
    for z in range(-1, 16):
        m.set(-2, 38, z, "!N05")
        m.set(81, 38, z, "!N05")
    # DRIVE IN neon felirat a tetőperem felett, mindkét oldalon
    m.box(16, 41, 6, 63, 49, 8, "B01")
    text(m, "DRIVE IN", XC, 47, 9, "!N05")
    text(m, "DRIVE IN", XC, 47, 5, "!N05", back=True)
    m.edges(16, 41, 6, 63, 49, 8, "M02")
    # reflektorok a tető sarkain (felfelé világítanak)
    for (x, z) in ((2, 2), (75, 2), (2, 10), (75, 10)):
        m.box(x, 41, z, x + 2, 42, z + 2, "A02")
        m.set(x + 1, 43, z + 1, "!Y01")
    # cégér oszlop + forgó óriás schnitzel (álló, x-y síkban)
    m.box(39, 50, 6, 40, 54, 8, "A03")
    with m.part("Sign"):
        crumb = mix(("P03", 50), ("P04", 25), ("P02", 15), ("P05", 10), seed=9)
        cx, cy = 39.5, 63
        for x in range(int(cx) - 13, int(cx) + 14):
            for y in range(cy - 9, cy + 10):
                dx = (x + 0.5 - cx) / 12.5
                dy = (y + 0.5 - cy) / 8.5
                wobble = 0.08 * noise(x // 2, y // 2, 0, 11)
                if dx * dx + dy * dy <= 1.0 - wobble:
                    for z in range(6, 9):
                        edge = dx * dx + dy * dy > 0.72
                        m.set(x, y, z, "P02" if edge and z != 7 else crumb(x, y, z))
        # citromkarika elöl és hátul
        for z in (5, 9):
            m.cylinder(cx + 5, 66, z, z, 3.2, "M16", axis="z")
            m.cylinder(cx + 5, 66, z, z, 3.2, "M17", hollow=0.9, axis="z")
            m.set(int(cx + 5), 66, z, "W01")
    m.attributes["SpinPart"] = "Sign"
    return finish(m)


MODELS = [
    {"name": "Counter_1_Stand", "build": counter_1, "unit": 0.2},
    {"name": "Counter_2_Kiosk", "build": counter_2, "unit": 0.2},
    {"name": "Counter_3_Bistro", "build": counter_3, "unit": 0.2},
    {"name": "Counter_4_Cafe", "build": counter_4, "unit": 0.2},
    {"name": "Counter_5_DriveIn", "build": counter_5, "unit": 0.2},
]
