# Props (Voxel bible chapter 10). 0.15 stud / voxel like the ovens; the game scales them up when needed
# (the merge mallet is shown giant).
#   Prop_Mallet  meat tenderizer: wooden handle with a red grip, steel head, pyramid spikes on both striking faces.
#                Handle along +y, head on top, striking faces on -x and +x. Pivot (game side): the handle's bottom.
from vox import Model

UNIT = 0.15

HEAD_X0, HEAD_X1 = 0, 13   # head length (x)
HEAD_Y0, HEAD_Y1 = 22, 29  # head height (y)
HEAD_Z0, HEAD_Z1 = 0, 7    # head depth (z)
HANDLE_X0, HANDLE_X1 = 5, 8
HANDLE_Z0, HANDLE_Z1 = 2, 5


def mallet():
    m = Model("Prop_Mallet", seed=301)

    # handle: wood stripes, red grip at the bottom, steel end cap
    def wood(x, y, z):
        return "F03" if (y // 2) % 2 else "F02"

    m.box(HANDLE_X0, 2, HANDLE_Z0, HANDLE_X1, HEAD_Y0 - 1, HANDLE_Z1, wood)

    def grip(x, y, z):
        return "M02" if (x + y + z) % 3 == 0 else "M01"

    m.box(HANDLE_X0, 2, HANDLE_Z0, HANDLE_X1, 9, HANDLE_Z1, grip)
    m.box(HANDLE_X0 - 1, 0, HANDLE_Z0 - 1, HANDLE_X1 + 1, 1, HANDLE_Z1 + 1, "A02")  # end cap
    m.box(HANDLE_X0 - 1, 10, HANDLE_Z0 - 1, HANDLE_X1 + 1, 10, HANDLE_Z1 + 1, "F01")  # grip edge
    m.box(HANDLE_X0 - 1, HEAD_Y0 - 2, HANDLE_Z0 - 1, HANDLE_X1 + 1, HEAD_Y0 - 1, HANDLE_Z1 + 1, "A01")  # collar

    # head: brushed steel bands, dark edges
    def steel(x, y, z):
        return ("A04", "A03", "A03", "A02")[(y - HEAD_Y0) % 4]

    m.box(HEAD_X0, HEAD_Y0, HEAD_Z0, HEAD_X1, HEAD_Y1, HEAD_Z1, steel)
    m.edges(HEAD_X0, HEAD_Y0, HEAD_Z0, HEAD_X1, HEAD_Y1, HEAD_Z1, "A01")
    m.box(HEAD_X0 + 2, HEAD_Y1 + 1, HEAD_Z0 + 2, HEAD_X1 - 2, HEAD_Y1 + 1, HEAD_Z1 - 2, "A03")  # top bevel
    m.box(HEAD_X0 + 3, HEAD_Y1 + 1, HEAD_Z0 + 3, HEAD_X1 - 3, HEAD_Y1 + 1, HEAD_Z1 - 3, "A04")

    # striking faces: a checkerboard of spikes, the tips one voxel further out and brighter
    for face_x, out1, out2 in ((HEAD_X0, HEAD_X0 - 1, HEAD_X0 - 2), (HEAD_X1, HEAD_X1 + 1, HEAD_X1 + 2)):
        for y in range(HEAD_Y0 + 1, HEAD_Y1):
            for z in range(HEAD_Z0 + 1, HEAD_Z1):
                if (y + z) % 2 == 0:
                    m.set(out1, y, z, "A03")
                if (y - HEAD_Y0) % 3 == 2 and (z - HEAD_Z0) % 3 == 2:
                    m.set(out1, y, z, "A03")
                    m.set(out2, y, z, "A04")

    m.attributes["Pivot"] = "HandleBottom"
    m.shade(bottom=True, top=True, top_chance=0.15, skip=("A01",))
    return m


MODELS = [
    {"name": "Prop_Mallet", "build": mallet, "unit": UNIT},
]
