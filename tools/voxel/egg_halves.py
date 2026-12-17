# Nyitható tojások a tojásnyitás animációhoz: ugyanazok a voxelek, mint a Tojás tér tojásainál (eggs.py), de üregesen
# és egy körbefutó cikcakk törésvonal mentén két részre vágva.
#   <Tojás>_Open        fő mesh = az alsó fél (a talpa a tojás talpa, így a VoxelModel ugyanúgy helyezi el)
#   <Tojás>_Open_Top    a felső fél, külön rész ("Top"), a nyitáskor lerepül
# Csukva pont olyan, mint az eredeti tojás (a két fél közti lapok nem látszanak); szétnyitva a héj pereme fehér,
# a belseje halványsárga. A két csoport mesh-ei külön zárt felületek (Model.separate_groups).
import math

import eggs
from vox import Model

SHELL = 2.2  # a héj vastagsága voxelben (ennél mélyebben a tojás üres)
SPLIT = 0.5  # a törésvonal közepe a tojás magasságának arányában
TEETH = 7  # cikcakk fogak körben
AMPLITUDE = 1.6  # a fogak fél magassága voxelben
RIM = "W01"  # a törésvonal pereme
INSIDE = "Y01"  # a héj belső fala


def split_y(angle):
    """A törésvonal magassága az adott irányban (0 = elöl). Elöl völgy van, így az arcok / díszek a felső félen maradnak."""
    k = (angle / (2 * math.pi) * TEETH + 0.5) % 1
    return eggs.H * SPLIT + AMPLITUDE * (abs(2 * k - 1) * 2 - 1)


def opened(build):
    def make():
        full = build()
        c = eggs.W / 2
        m = Model(f"{full.name}_Open", seed=full.seed)
        m.separate_groups = True

        def hollow(x, y, z):
            if y <= 1:  # a talp tele marad
                return False
            r = eggs.radius(y) - SHELL
            dx, dz = x + 0.5 - c, z + 0.5 - c
            return r > 0 and dx * dx + dz * dz < r * r

        def is_top(x, y, z):
            return y >= split_y(math.atan2(x + 0.5 - c, z + 0.5 - c))

        kept = {}
        for (x, y, z), (code, _) in full.vox.items():
            if not hollow(x, y, z):
                kept[(x, y, z)] = (code, "Top" if is_top(x, y, z) else "Main")
        neighbours = ((1, 0, 0), (-1, 0, 0), (0, 1, 0), (0, -1, 0), (0, 0, 1), (0, 0, -1))
        for (x, y, z), (code, group) in kept.items():
            inner, rim, outer = False, False, False
            for dx, dy, dz in neighbours:
                n = (x + dx, y + dy, z + dz)
                if n in kept:
                    if kept[n][1] != group:
                        rim = True
                elif n in full.vox:  # kivájt belső voxel mellett
                    inner = True
                else:  # a tojás külső felülete
                    outer = True
            # a külső felület marad az eredeti színű, így csukva a tojás pont olyan, mint a téren
            if not outer:
                code = RIM if rim else INSIDE if inner else code
            m.vox[(x, y, z)] = (code, group)
        return m

    return make


MODELS = [
    {"name": f"{entry['name']}_Open", "build": opened(entry["build"]), "unit": entry["unit"]} for entry in eggs.MODELS
]
