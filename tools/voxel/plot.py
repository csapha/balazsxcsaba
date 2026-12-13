# A telek elemei (Voxel biblia 9–10. fejezet): futószalag, gyűjtőtálca, sütő slot talapzat, Merge Pad,
# rálépős gomb, pénz raklap. +z = a modell eleje (a Roblox importer a mesh -Z oldalára forgatja).
# A méretek a játék Config.Plot értékeihez igazodnak (nem a biblia 0.125-ös rácsához):
#   szalag 4 stud széles, 1 stud magas (a schnitzelek a tetején 1.2-n gurulnak), szegmens 4 stud hosszú;
#   tálca 10 × 7 (a belső alja 0.6-on, ott áll a halom); slot 5.8 × 5.8; Merge Pad 9 × 9; gomb 6 × 6; raklap 7 × 7.
# A "Tint" nevű rész futásidőben nem kap textúrát: a színét és anyagát a tartó Part adja (a gomb párnája így
# követi a pad színét, pl. a Next Generation gomb szürke → sárga neon).
import math

from vox import Model, mix, noise

# ---------------------------------------------------------------------------------------------------------
# Futószalag (0.125 stud / voxel): a szalag az x tengely mentén fut, a sínek a két z szélen.

CONVEYOR_UNIT = 0.125
BELT_TOP = 7  # a gumiszalag felső voxel sora (a teteje 8 voxel = 1 stud)
RAIL_TOP = 9


def rubber(x, y, z):
    """Gumiszalag keresztbordákkal (minden 2. sáv sötétebb)."""
    return "U02" if (x // 2) % 2 else "U01"


def roller_caps(m, xs, z):
    """Hengertengely végek a sín külső oldalán (2×2 kör A03, közepén B01 pont)."""
    for x in xs:
        m.cylinder(x + 0.5, 4.5, z, z, 2.3, "A03", axis="z")
        m.set(x, 4, z, "B01")


def rails(m, x0, x1, sides=(0, 1)):
    for side in sides:
        z0 = 0 if side == 0 else 30
        m.box(x0, 0, z0, x1, RAIL_TOP, z0 + 1, "A02")
        m.recolor(x0, RAIL_TOP, z0, x1, RAIL_TOP, z0 + 1, lambda x, y, z: "A04" if noise(x, y, z, 3) < 0.7 else "A03")
        m.recolor(x0, 0, z0, x1, 0, z0 + 1, "A01")


def belt(m, x0, x1, code=rubber):
    m.box(x0, 0, 2, x1, BELT_TOP - 1, 29, "A01")
    m.box(x0, BELT_TOP, 2, x1, BELT_TOP, 29, code)


def conveyor_straight():
    m = Model("Conveyor_Straight", seed=201)
    belt(m, 0, 31)
    rails(m, 0, 31)
    roller_caps(m, (7, 23), -1)
    roller_caps(m, (7, 23), 32)
    # csavarok a sín tetején
    for x in (3, 15, 27):
        m.set(x, RAIL_TOP, 0, "A01")
        m.set(x, RAIL_TOP, 31, "A01")
    return m


def conveyor_end():
    """Kezdő/záró elem (3 stud): kerek görgő a végén, rajta piros motorház szellőzőráccsal.
    Az x = 0 oldal a külső vég (a motor), az x = 23 oldal csatlakozik a szalaghoz."""
    m = Model("Conveyor_End", seed=202)
    belt(m, 4, 23)
    # a szalag a görgőn fordul vissza
    m.cylinder(4.5, 4, 2, 29, 4.0, rubber, axis="z")
    m.cylinder(4.5, 4, 1, 30, 1.6, "A03", axis="z")
    rails(m, 0, 23)
    roller_caps(m, (4, 16), -1)
    roller_caps(m, (4, 16), 32)
    # motorház a végén
    m.box(0, 8, 5, 9, 15, 26, "M01")
    m.edges(0, 8, 5, 9, 15, 26, "M02")
    for z in range(8, 24, 2):  # szellőzőrács a tetején
        m.box(2, 15, z, 7, 15, z, "B01")
    m.box(0, 9, 10, 0, 13, 21, "A02")  # kis szerelőlap kifelé
    m.set(0, 11, 15, "!N04")  # zöld jelzőfény: jár a szalag
    m.set(0, 11, 16, "!N04")
    return m


def conveyor_junction():
    """Középső elem: a két szalag itt találkozik és fordul a csúszda felé (+z). Hátul sín és terelőék."""
    m = Model("Conveyor_Junction", seed=203)
    m.box(0, 0, 2, 31, BELT_TOP - 1, 31, "A01")
    m.box(0, BELT_TOP, 2, 31, BELT_TOP, 31, lambda x, y, z: "U02" if (z // 2) % 2 else "U01")
    rails(m, 0, 31, sides=(0,))
    # sarokoszlopok elöl (itt csatlakoznak a csúszda sínjei)
    for x0 in (0, 30):
        m.box(x0, 0, 30, x0 + 1, RAIL_TOP + 1, 31, "A02")
        m.box(x0, RAIL_TOP + 1, 30, x0 + 1, RAIL_TOP + 1, 31, "S01")
    # terelőék hátul középen (a schnitzelek útja a közepén megy, ez mögötte van)
    for i in range(5):
        m.box(16 - 5 + i, BELT_TOP + 1, 2 + i, 15 + 5 - i, BELT_TOP + 2, 2 + i, "S01" if i % 2 == 0 else "B01")
    return m


def conveyor_spout():
    """A csúszda vége a fal szélén: a szalag utolsó része lejt, sárga-fekete perem jelzi, hol esik le a schnitzel."""
    m = Model("Conveyor_Spout", seed=204)
    belt(m, 0, 27)
    rails(m, 0, 27)
    # lejtő ajak
    for i, x in enumerate(range(28, 32)):
        top = BELT_TOP - (i + 1) // 2
        m.box(x, 0, 2, x, top - 1, 29, "A01")
        m.box(x, top, 2, x, top, 29, "A03")
    m.box(28, 0, 0, 31, 3, 1, "A02")
    m.box(28, 0, 30, 31, 3, 31, "A02")
    # figyelmeztető csík a sínek végén
    for side in (0, 30):
        for x in range(22, 28):
            m.box(x, RAIL_TOP, side, x, RAIL_TOP, side + 1, "S01" if (x // 2) % 2 else "B01")
    roller_caps(m, (7, 21), -1)
    roller_caps(m, (7, 21), 32)
    return m


# ---------------------------------------------------------------------------------------------------------
# Gyűjtőtálca (0.2 stud / voxel): 10 × 7 stud nagy acél sütőtepsi, a belső alja 0.6 magasan (ott áll a halom).


def collector_tray():
    m = Model("Collector_Tray", seed=205)
    W, D = 50, 35

    def rounded(x, z, r=2):
        cx = min(x, W - 1 - x)
        cz = min(z, D - 1 - z)
        return not (cx < r and cz < r and (r - cx) + (r - cz) > r + 1)

    # lábak a sarkokban, alap lemez
    for (x, z) in ((2, 2), (W - 5, 2), (2, D - 5), (W - 5, D - 5)):
        m.box(x, 0, z, x + 2, 0, z + 2, "A01")
    for x in range(W):
        for z in range(D):
            if rounded(x, z):
                m.set(x, 1, z, "A02")
                m.set(x, 2, z, "A02")
    # sütőpapír belül (enyhe gyűrődés)
    paper = lambda x, y, z: "T02" if (noise(x // 3, 0, z, 9) < 0.18 or noise(x, 0, z // 3, 10) < 0.12) else "T01"
    m.recolor(3, 2, 3, W - 4, 2, D - 4, paper)
    # perem: 2 voxel magas, 2 széles, a teteje világos
    for x in range(W):
        for z in range(D):
            if not rounded(x, z):
                continue
            edge = min(x, W - 1 - x, z, D - 1 - z)
            if edge < 3:
                m.set(x, 3, z, "A03")
                if edge < 2:
                    m.set(x, 4, z, "A04" if edge == 1 else "A03")
    # fogantyúk a két rövid oldalon
    for x in (0, W - 1):
        m.box(x, 3, 14, x, 4, 20, "A04")
    m.shade(bottom=True, top=False)
    return m


# ---------------------------------------------------------------------------------------------------------
# Sütő slot talapzat (0.2 stud / voxel): 5.8 × 5.8, a teteje a platformmal szinte egy szintben.


def oven_slot():
    m = Model("Oven_Slot", seed=206)
    N = 29
    plate = mix(("A01", 70), ("A02", 22), ("U01", 8), seed=4, cell=2)
    for x in range(N):
        for z in range(N):
            edge = min(x, N - 1 - x, z, N - 1 - z)
            if edge < 2:
                code = "S01" if ((x + z) // 3) % 2 == 0 else "B01"
            else:
                code = plate(x, 1, z)
            m.set(x, 0, z, "A01")
            m.set(x, 1, z, code)
    # középen sötét kör (a szám helye) és a sarkokban csavarok
    m.cylinder(14.5, 14.5, 1, 1, 4.6, "U02")
    m.cylinder(14.5, 14.5, 1, 1, 4.6, "A02", hollow=1.0)
    for (x, z) in ((3, 3), (N - 4, 3), (3, N - 4), (N - 4, N - 4)):
        m.set(x, 1, z, "A04")
    return m


# ---------------------------------------------------------------------------------------------------------
# Merge Pad (0.25 stud / voxel): 9 × 9 mályva párna, neon peremmel, rajta domború "MERGE" és keresztbe tett
# klopfolók. Az eleje (+z) az utca felé néz, onnan olvasható a felirat.

LETTERS = {
    "M": ["X...X", "XX.XX", "X.X.X", "X...X", "X...X"],
    "E": ["XXX", "X..", "XX.", "X..", "XXX"],
    "R": ["XXX.", "X..X", "XXX.", "X.X.", "X..X"],
    "G": [".XXX", "X...", "X.XX", "X..X", ".XXX"],
}


def text_rows(word):
    rows = [""] * 5
    for i, ch in enumerate(word):
        for r in range(5):
            rows[r] += LETTERS[ch][r] + ("." if i < len(word) - 1 else "")
    return rows


def merge_pad():
    m = Model("Merge_Pad", seed=207)
    N = 36
    top = mix(("O02", 70), ("O03", 18), ("O01", 12), seed=5, cell=2)
    for x in range(N):
        for z in range(N):
            edge = min(x, N - 1 - x, z, N - 1 - z)
            corner = min(x, N - 1 - x) + min(z, N - 1 - z)
            if corner < 2:
                continue  # lekerekített sarok
            m.set(x, 0, z, "!N06" if edge == 0 or corner < 3 else top(x, 0, z))
    # felirat: domború fehér betűk, alattuk jobbra-előre eltolt sötét árnyék
    rows = text_rows("MERGE")
    x0 = (N - len(rows[0])) // 2
    z0 = 20
    for r, row in enumerate(rows):
        for c, ch in enumerate(row):
            if ch == "X":
                m.set(x0 + c, 1, z0 + r, "W01")
    for r, row in enumerate(rows):
        for c, ch in enumerate(row):
            if ch == "X":
                sx, sz = x0 + c + 1, z0 + r + 1
                if m.get(sx, 0, sz) and m.get(sx, 0, sz)[0] != "!":
                    m.set(sx, 0, sz, "O01")
    # keresztbe tett klopfolók a felirat fölött
    cx, cz = 18, 11
    for d in (1, -1):
        m.line((cx - 5 * d, 1, cz + 5), (cx + 3 * d, 1, cz - 3), "F03")
        hx, hz = cx + 4 * d, cz - 4
        m.box(hx - 1, 1, hz - 1, hx + 1, 1, hz + 1, "A04")
        m.set(hx - 1 * d, 1, hz - 1, "A03")
        m.set(cx - 5 * d, 1, cz + 5, "F01")
    return m


# ---------------------------------------------------------------------------------------------------------
# Rálépős gomb (0.2 stud / voxel): 6 × 6 szürke foglalat ferde peremmel + párna ("Tint": a pad színe).
# A 7 × 7 és 8 × 8 padoknál a játék arányosan nagyítja.


def pad_button():
    m = Model("Pad_Button", seed=208)
    N = 30

    def corner(x, z):
        return min(x, N - 1 - x) + min(z, N - 1 - z)

    for x in range(N):
        for z in range(N):
            if corner(x, z) < 2:
                continue
            edge = min(x, N - 1 - x, z, N - 1 - z)
            m.set(x, 0, z, "A01" if edge == 0 else "A02")
            if 1 <= edge <= 2 and corner(x, z) >= 3:
                m.set(x, 1, z, "A04" if edge == 2 and noise(x, 1, z, 6) < 0.5 else "A03")
    with m.part("Tint"):
        for x in range(3, N - 3):
            for z in range(3, N - 3):
                c = corner(x, z) - 6
                if c < 1:
                    continue
                m.set(x, 1, z, "M01")
                if min(x, N - 1 - x, z, N - 1 - z) >= 4 and c >= 2:
                    m.set(x, 2, z, "M01")
    return m


# ---------------------------------------------------------------------------------------------------------
# Pénz raklap (0.25 stud / voxel): 7 × 7 fa raklap, a hátsó részén és oldalt pénzköteg kupacok
# (az eleje és a közepe szabad, ott áll a játékos).


def bundle(m, x, y, z, along_x=True):
    """Pénzköteg: 6 × 4 (vagy 4 × 6) voxel, 1 magas; középen fehér papírszalag, rajta egy sárga pötty."""
    w, d = (6, 4) if along_x else (4, 6)
    for i in range(w):
        for k in range(d):
            band = (i in (2, 3)) if along_x else (k in (2, 3))
            code = "W01" if band else ("J02" if (i + k + y) % 5 else "J03")
            m.set(x + i, y, z + k, code)
    if along_x:
        m.set(x + 2, y, z + 1, "S01")
    else:
        m.set(x + 1, y, z + 2, "S01")
    # a köteg alja sötétebb (oldalról látszik a rétegzés)


def cash_pallet():
    m = Model("Cash_Pallet", seed=209)
    N = 28
    # talpgerendák (z irányban) + deszkák (x irányban, közöttük 1 voxel rés)
    for x0 in (0, 12, 24):
        m.box(x0, 0, 0, x0 + 3, 1, N - 1, "F01")
    for z0 in range(0, N, 5):
        z1 = min(z0 + 3, N - 1)
        m.box(0, 2, z0, N - 1, 2, z1, "F03" if (z0 // 5) % 2 else "F02")
    m.recolor(0, 2, 0, N - 1, 2, N - 1, lambda x, y, z: "F04" if noise(x, y, z, 8) < 0.1 else m.get(x, y, z))
    # kötegek: hátul magasabb kupac, oldalt kisebbek, elöl egy-két elszórt
    stacks = [
        # (x, z, magasság, x irányú-e)
        (1, 1, 4, True), (7, 1, 5, True), (13, 1, 3, True), (19, 1, 4, True),
        (1, 5, 3, True), (7, 5, 2, True), (19, 5, 2, True),
        (1, 10, 2, False), (1, 16, 1, False), (23, 10, 2, False), (23, 16, 1, False),
        (9, 21, 1, True),
    ]
    for (x, z, h, along_x) in stacks:
        for level in range(h):
            dx = 1 if level % 2 else 0  # a rétegek kicsit elcsúszva
            bundle(m, x + dx if along_x else x, 3 + level, z if along_x else z + dx, along_x)
    m.recolor(0, 3, 0, N, 3, N, lambda x, y, z: "J01" if m.get(x, y, z) in ("J02", "J03") else m.get(x, y, z))
    return m


# ---------------------------------------------------------------------------------------------------------
# Leadó asztal / Drop Off (0.25 stud / voxel): 10 × 4 stud fa asztal piros-fehér kockás abrosszal (2×2 kockák,
# lelógó szélek és sarkok). A teteje pontosan 3 stud magasan van: ott áll a pultba váró schnitzel kupac.
# Alul polc: tányérkupac és citromos láda. Az eleje (+z) a telek belseje felé néz (onnan jön a játékos).

TABLE_W, TABLE_D, TABLE_TOP = 40, 16, 11  # a terítő felső voxel sora (a teteje 12 voxel = 3 stud)


def cloth(x, y, z):
    return "M01" if (x // 2 + z // 2 + (TABLE_TOP - y) // 2) % 2 == 0 else "W01"


def dropoff_table():
    m = Model("DropOff_Table", seed=210)
    W, D, T = TABLE_W, TABLE_D, TABLE_TOP
    # lábak (2 × 2), alul sötétebb talp
    for x0 in (2, W - 4):
        for z0 in (2, D - 4):
            m.box(x0, 0, z0, x0 + 1, T - 2, z0 + 1, "F02")
            m.box(x0, 0, z0, x0 + 1, 0, z0 + 1, "F01")
            m.recolor(x0, 1, z0, x0, T - 2, z0, "F03")  # világos él
    # alsó polc (deszkák z irányban, köztük sötét rés)
    for x in range(2, W - 2):
        code = "F01" if x % 6 == 0 else ("F03" if (x // 6) % 2 else "F02")
        m.box(x, 2, 2, x, 2, D - 3, code)
    # káva a lap alatt
    for x in range(2, W - 2):
        for z in range(2, D - 2):
            if x in (2, W - 3) or z in (2, D - 3):
                m.set(x, T - 2, z, "F02")
    # asztallap deszkák
    m.box(1, T - 1, 1, W - 2, T - 1, D - 2, lambda x, y, z: "F01" if x % 8 == 0 else "F03")
    # terítő: a tetején + 1 voxel lelógás körben, a sarkokon hosszabb csücsök
    m.box(0, T, 0, W - 1, T, D - 1, cloth)
    for x in range(W):
        for z in range(D):
            edge = min(x, W - 1 - x, z, D - 1 - z)
            if edge != 0:
                continue
            corner = min(x, W - 1 - x) + min(z, D - 1 - z)
            drop = 4 if corner == 0 else (3 if corner == 1 else 2)
            for y in range(T - drop, T):
                m.set(x, y, z, cloth(x, y, z))
    # a polcon: tányérkupac balra elöl, citromos láda jobbra
    for i in range(4):
        m.disc(9.5, 10.5, 3 + i, 2.6, "T01" if i % 2 else "T02")
    m.disc(9.5, 10.5, 6, 1.6, "T01")
    m.box(28, 3, 6, 34, 5, 12, "F03")
    m.box(29, 4, 7, 33, 5, 11, "F01")
    for (x, z) in ((29, 7), (31, 8), (33, 10), (30, 10), (32, 7), (29, 10), (33, 8)):
        m.set(x, 5, z, "M16")
        m.set(x, 6, z, "M12" if (x + z) % 2 else "M16")
    m.recolor(28, 5, 6, 34, 5, 12, lambda x, y, z: "F02" if m.get(x, y, z) == "F03" else m.get(x, y, z))
    return m


# ---------------------------------------------------------------------------------------------------------
# Telek díszletek: tulajdonos tábla oszlopon, keret a generáció táblának és a ritkaság táblának, chef szőnyeg


def sign_post():
    """Tulajdonos tábla (0.25 stud / voxel): fa oszlop, a tetején kétoldalas tábla egy schnitzel képpel
    (a tulajdonos nevét a BillboardGui írja ki felette). 5 × 10 stud."""
    m = Model("Sign_Post", seed=211)
    m.box(9, 0, 1, 10, 27, 2, "F02")
    m.recolor(9, 1, 1, 9, 27, 1, "F03")
    m.box(8, 0, 0, 11, 1, 3, "F01")  # talp
    # tábla: keret + krém alap, mindkét oldalon kép
    m.box(0, 28, 0, 19, 39, 3, "F01")
    m.box(1, 29, 0, 18, 38, 3, "K03")
    m.edges(0, 28, 0, 19, 39, 3, "F01")
    m.box(0, 40, 0, 19, 40, 3, "M01")  # piros tetőléc
    for z in (0, 3):
        # schnitzel + citromkarika pixelkép
        for x in range(3, 15):
            for y in range(30, 37):
                dx = (x + 0.5 - 9) / 6.2
                dy = (y + 0.5 - 33.5) / 3.6
                if dx * dx + dy * dy <= 1.0:
                    edge = dx * dx + dy * dy > 0.6
                    m.set(x, y, z, "P02" if edge else ("P04" if noise(x, y, z, 3) < 0.3 else "P03"))
        for (x, y) in ((14, 35), (15, 35), (14, 36), (15, 36), (15, 34), (16, 35), (16, 34), (14, 34)):
            m.set(x, y, z, "M16" if (x, y) != (15, 35) else "M17")
    return m


def frame_model(name, inner_w, inner_h, border, depth, bottom, seed):
    """Fa keret egy tábla köré (a tábla a belső nyílásban látszik). bottom = False: alul nyitott (a tábla
    a földig ér, két oszlop talppal). Arany sarokdíszek."""
    m = Model(name, seed=seed)
    W = inner_w + border * 2
    y0 = border if bottom else 0
    H = y0 + inner_h + border
    wood = lambda x, y, z: "F01" if (x + y) % 7 == 0 else "F02"
    for x in range(W):
        for y in range(H):
            inside = border <= x < W - border and y0 <= y < y0 + inner_h
            if inside:
                continue
            for z in range(depth):
                m.set(x, y, z, wood(x, y, z))
    m.edges(0, 0, 0, W - 1, H - 1, depth - 1, "F01")
    # tetőléc
    m.box(-1, H, -1, W, H, depth, "F03")
    for (x, y) in ((0, H - 1), (W - 1, H - 1)) + (((0, 0), (W - 1, 0)) if bottom else ()):
        for z in (0, depth - 1):
            m.set(x, y, z, "X02")
    if not bottom:
        for x0 in (0, W - border):
            m.box(x0 - 1, 0, -1, x0 + border, 0, depth, "F01")
    return m


def board_frame_generation():
    # a generáció tábla 14 × 8 stud (Config.Plot.GenerationBoard), 0.25 stud / voxel
    return frame_model("Board_Frame_Generation", 56, 32, 3, 4, False, 212)


def board_frame_rarity():
    # a ritkaság tábla 18 × 3.4 stud a platform falán (Config.Plot.RarityBoard), 0.2 stud / voxel
    return frame_model("Board_Frame_Rarity", 90, 17, 3, 3, True, 213)


def chef_rug():
    """Chef pihenő (0.25 stud / voxel): 12 × 12 szőtt szőnyeg zöld mintával, rojtokkal, párnákkal."""
    m = Model("ChefRest_Rug", seed=214)
    N = 48
    for x in range(N):
        for z in range(N):
            edge = min(x, N - 1 - x, z, N - 1 - z)
            ring = edge // 3
            if edge < 2:
                code = "W01" if (x + z) % 2 else "T02"
            elif ring % 3 == 1:
                code = "Q01"
            elif ring % 3 == 2:
                code = "M19" if (x // 2 + z // 2) % 2 else "S08"
            else:
                code = "M15"
            if abs(x - 23.5) + abs(z - 23.5) < 6:
                code = "S01" if abs(x - 23.5) + abs(z - 23.5) < 3 else "M18"
            m.set(x, 0, z, code)
    # rojtok a két végén
    for x in range(1, N - 1, 2):
        m.set(x, 0, -1, "T02")
        m.set(x, 0, N, "T02")
    # párnák (alvó chefeknek)
    for (x, z, code) in ((5, 5, "M01"), (37, 6, "T03"), (6, 37, "S01"), (36, 36, "N06")):
        m.box(x, 1, z, x + 6, 1, z + 4, code)
        m.box(x + 1, 2, z + 1, x + 5, 2, z + 3, code)
    return m


MODELS = [
    {"name": "Conveyor_Straight", "build": conveyor_straight, "unit": CONVEYOR_UNIT},
    {"name": "Conveyor_End", "build": conveyor_end, "unit": CONVEYOR_UNIT},
    {"name": "Conveyor_Junction", "build": conveyor_junction, "unit": CONVEYOR_UNIT},
    {"name": "Conveyor_Spout", "build": conveyor_spout, "unit": CONVEYOR_UNIT},
    {"name": "Collector_Tray", "build": collector_tray, "unit": 0.2},
    {"name": "Oven_Slot", "build": oven_slot, "unit": 0.2},
    {"name": "Merge_Pad", "build": merge_pad, "unit": 0.25},
    {"name": "Pad_Button", "build": pad_button, "unit": 0.2},
    {"name": "Cash_Pallet", "build": cash_pallet, "unit": 0.25},
    {"name": "DropOff_Table", "build": dropoff_table, "unit": 0.25},
    {"name": "Sign_Post", "build": sign_post, "unit": 0.25},
    {"name": "Board_Frame_Generation", "build": board_frame_generation, "unit": 0.25},
    {"name": "Board_Frame_Rarity", "build": board_frame_rarity, "unit": 0.2},
    {"name": "ChefRest_Rug", "build": chef_rug, "unit": 0.25},
]


# ---------------------------------------------------------------------------------------------------------
# Szalag nyíl textúra (Voxel biblia 9.1 tipp): félátlátszó fehér ">" a gumiszalag tetején, a kliens görgeti.
# A kép jobbra (+x) mutat; egy csempe = 2 stud a haladás irányában × 3.5 stud keresztben (a sínek között).

ARROW_W, ARROW_H = 32, 56


def arrow_pixels():
    rows = []
    for y in range(ARROW_H):
        row = []
        for x in range(ARROW_W):
            # a ">" két szára: (8, 6) → (22, 28) → (8, 50), pixel-art vastagsággal
            t = abs(y + 0.5 - 28) / 22  # 0 a csúcsnál, 1 a száraknál
            edge_x = 22 - t * 14
            on = abs(y + 0.5 - 28) <= 22 and 0 <= edge_x - (x + 0.5) <= 6
            row.append((255, 255, 255, 150) if on else (255, 255, 255, 0))
        rows.append(row)
    return rows



# ---------------------------------------------------------------------------------------------------------
# Nagy felületek textúrái (pixel art, 8 pixel / stud = a voxel rács; 4×-es nagyítással, hogy a Roblox
# szűrése ne mossa el a fugákat): telek padló, sütő platform teteje és oldalfala.

SCALE = 4


def upscale(rows, k=SCALE):
    out = []
    for row in rows:
        wide = [px for px in row for _ in range(k)]
        for _ in range(k):
            out.append(list(wide))
    return out


def shade_rgb(rgb, amount):
    return tuple(max(0, min(255, int(c + amount))) for c in rgb)


def tile_pixels(size, tile, colors, grout, seed, crumbs=None):
    """Négyzetes csempe sakktábla mintában, 1 pixeles fugával, enyhe pixelzajjal."""
    rows = []
    for y in range(size):
        row = []
        for x in range(size):
            if x % tile == 0 or y % tile == 0:
                row.append(grout)
                continue
            base = colors[((x // tile) + (y // tile)) % len(colors)]
            n = noise(x, y, 0, seed)
            if crumbs and n < 0.004:
                row.append(crumbs)
            else:
                row.append(shade_rgb(base, (n - 0.5) * 14))
        rows.append(row)
    return rows


def wall_pixels():
    """A platform fala 8 × 4 studon (64 × 32 px): acél perem, fehér metrócsempe piros sávval, sötét lábazat."""
    rows = []
    for y in range(32):
        row = []
        for x in range(64):
            if y < 2:
                row.append((212, 218, 224) if y == 0 else (162, 170, 180))
            elif y == 2:
                row.append((114, 122, 132))
            elif y >= 29:
                row.append((58, 62, 70) if y > 29 else (44, 48, 54))
            else:
                ty = y - 3
                offset = 4 if (ty // 4) % 2 else 0
                if ty % 4 == 3 or (x + offset) % 8 == 7:
                    row.append((200, 204, 210))
                elif 12 <= ty < 16:
                    row.append(shade_rgb((217, 58, 43), (noise(x, y, 1, 4) - 0.5) * 16))
                else:
                    row.append(shade_rgb((247, 247, 242), (noise(x, y, 1, 5) - 0.5) * 10))
        rows.append(row)
    return rows


def write_textures(out_dir):
    import os

    from vox import write_png

    write_png(os.path.join(out_dir, "T_Conveyor_Arrows.png"), ARROW_W, ARROW_H, arrow_pixels())
    floor = tile_pixels(64, 16, [(226, 206, 168), (208, 184, 144)], (172, 148, 114), 21, crumbs=(194, 127, 44))
    write_png(os.path.join(out_dir, "T_Floor_Tiles.png"), 256, 256, upscale(floor))
    deck = tile_pixels(64, 16, [(198, 114, 72), (180, 98, 60)], (122, 72, 46), 22)
    write_png(os.path.join(out_dir, "T_Platform_Top.png"), 256, 256, upscale(deck))
    write_png(os.path.join(out_dir, "T_Platform_Wall.png"), 256, 128, upscale(wall_pixels()))

