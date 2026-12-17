# A sziget terve: minden méret Roblox világ koordinátában (stud). X = kelet, Y = fel, Z = dél.
# A telkek (Config.Plot): x [-190, 190]; 0. sor z [-120, -20], 1. sor z [20, 120]; az utca z [-18, 18].

SEED = 7

# Magasságok
SEA_Y = -4.3  # a tenger Part teteje (a játék hozza létre)
SHALLOW_Y = -4.0  # sekély víz gyűrű a part körül
BASE_Y = 0.0  # a völgy (telkek, utca, farm)
COAST_BOTTOM = -6.0  # a parti sziklafalak alja (a tenger alá ér)
N1_Y, N2_Y = 10.0, 26.0  # északi teraszok
S1_Y, S2_Y = 10.0, 24.0  # déli teraszok
TERRACE_INSET = 6.0  # a második szint ennyivel beljebb kezdődik a parttól

# Partvonal (felülről nézve az óramutató járásával egyezően megadva; a kód CCW-re fordítja)
COAST = [
    # észak, nyugatról keletre
    (-305, -200), (-240, -222), (-160, -214), (-80, -226), (0, -218), (80, -227), (160, -216), (230, -222),
    (282, -190),
    # kelet, északról délre (a strand z -55 .. 55)
    (300, -130), (290, -75), (272, -55), (268, -20), (270, 20), (272, 55), (290, 78), (300, 135), (284, 192),
    # dél, keletről nyugatra
    (228, 220), (160, 214), (80, 226), (0, 217), (-80, 227), (-160, 215), (-230, 222),
    # nyugat, délről északra
    (-290, 196), (-318, 160), (-330, 118), (-338, 70), (-330, 20), (-340, -30), (-328, -90), (-318, -150),
]

# Terasz frontvonalak (nyugatról keletre; a végeik a parton túl érnek, a kód levágja őket)
B1 = [(-336, -75), (-300, -72), (-262, -80), (-240, -100), (-222, -116), (-200, -126), (-150, -129), (-100, -125),
      (-50, -130), (0, -127), (50, -131), (100, -126), (150, -130), (195, -127), (225, -112), (250, -90), (268, -70),
      (288, -72)]
B2 = [(-326, -135), (-280, -128), (-250, -140), (-225, -152), (-180, -160), (-120, -166), (-60, -160), (0, -168),
      (60, -162), (120, -168), (180, -160), (225, -148), (255, -128), (275, -110), (296, -110)]
B1S = [(-250, 214), (-228, 180), (-210, 150), (-196, 130), (-150, 128), (-100, 131), (-50, 127), (0, 130), (50, 126),
       (100, 131), (150, 127), (196, 128), (226, 112), (252, 90), (270, 72), (290, 78)]
B2S = [(-215, 220), (-185, 185), (-150, 170), (-90, 166), (-30, 172), (30, 166), (90, 171), (150, 165), (200, 160),
       (235, 140), (262, 112), (296, 112)]

# Folyó: a forrás az északi szikla tövében (vízesés), a torkolat a nyugati parton
RIVER = [(-214, -111), (-212, -85), (-216, -55), (-213, -25), (-215, 0), (-214, 25), (-218, 50), (-232, 74),
         (-258, 92), (-290, 104), (-320, 112), (-345, 116)]
RIVER_HALF = 6.0
RIVER_BED_Y = -4.0
RIVER_WATER_Y = -1.9

# Vízesések: felső (N2 -> tavacska az N1-en), alsó (N1 -> a folyó forrása)
FALL_X = -214.0
POND_N1 = (-214.0, -140.0, 6.0)  # x, z, sugár
SPRING_N2 = (-214.0, -176.0, 4.0)

# Utca, szökőkút, híd
STREET = (-206.0, 266.0, 18.0)  # x0, x1, fél szélesség
FOUNTAIN = (0.0, 0.0)
SPAWN = (26.0, 0.0)  # a SpawnLocation ide kerül (a szökőkút mellé)
BRIDGE = dict(x0=-232.0, x1=-198.0, z=0.0, width=10.0, height=1.6)

# Tojás farm (a folyón túl, nyugaton): kerítés, kapu keletre; a tojások oszlopban, kelet felé néznek
FARM = dict(x0=-297.0, x1=-233.0, z0=-44.0, z1=44.0, gate=(-7.0, 7.0))
EGG_X = -252.0
EGG_Z = [-21.0, -7.0, 7.0, 21.0]
COOP = (-284.0, -24.0)
WELL = (-312.0, 30.0)

# Strand és stég (kelet)
BEACH_Z = (-62.0, 62.0)
PIER = dict(x0=262.0, x1=332.0, z=0.0, width=10.0, deck_y=0.8)
BOAT = (318.0, SEA_Y + 0.75, 12.5, 0.15)  # x, y, z, yaw

# Szobrok
STATUE_SCHNITZEL = (0.0, -196.0)  # N2 tetején, dél felé néz
STATUE_MALLET = (0.0, 190.0)  # S2 tetején

# Lépcsők: (melyik vonal, x a vonal mentén, alsó szint, felső szint, szélesség)
STAIRS = [
    ("B1", -282.0, BASE_Y, N1_Y, 8.0),
    ("B1", 214.0, BASE_Y, N1_Y, 8.0),
    ("B2", -70.0, N1_Y, N2_Y, 8.0),
    ("B2", 70.0, N1_Y, N2_Y, 8.0),
    ("B1S", -203.0, BASE_Y, S1_Y, 8.0),
    ("B1S", 214.0, BASE_Y, S1_Y, 8.0),
    ("B2S", -60.0, S1_Y, S2_Y, 8.0),
    ("B2S", 60.0, S1_Y, S2_Y, 8.0),
]
STEP_RISE = 1.0
STEP_RUN = 1.4
STEP_LANDING = 2.0  # a legfelső fok (pihenő) ennyivel hosszabb, egy szintben a gyeppel

# Ösvények (lépőkövek) a teraszokon és a nyugati részen
PATHS = [
    # N1: a nyugati lépcsőtől a keleti lépcsőig, a két N2 lépcső érintésével
    [(-282, -84), (-262, -96), (-236, -122), (-214, -131), (-150, -142), (-70, -146), (0, -147), (70, -146),
     (150, -144), (205, -130), (214, -124)],
    # N2: a lépcsőktől a szoborig
    [(-70, -170), (-50, -182), (-20, -188), (0, -186), (20, -188), (50, -182), (70, -170)],
    # S1
    [(-203, 136), (-170, 142), (-100, 146), (-60, 147), (0, 148), (60, 147), (130, 145), (190, 138), (214, 124)],
    # S2
    [(-60, 176), (-40, 184), (-14, 186), (0, 184), (14, 186), (40, 184), (60, 176)],
    # Nyugat: a hídtól a kerítés mentén a nyugati lépcsőig
    [(-228, -9), (-226, -30), (-228, -50), (-246, -56), (-270, -56), (-282, -60)],
]

# Ahova nem kerülhet kellék (fa, bokor, virág): (x0, z0, x1, z1)
KEEP_CLEAR = [
    (-196, -126, 196, -14),  # 0. sor telkek + szél
    (-196, 14, 196, 126),  # 1. sor telkek
    (-210, -20, 270, 20),  # utca
    (FARM["x0"] - 2, FARM["z0"] - 2, FARM["x1"] + 2, FARM["z1"] + 2),
    (-236, -8, -194, 8),  # híd
    (255, -10, 340, 10),  # stég
]
