# Clipping ellenőrzés: felépíti a szigetet (tiszta Python), majd megnézi, hogy
#  - két különböző elem primitívjei nem metszik-e egymást (alapterület + magasság),
#  - a talajon álló elemek tényleg a talajon állnak-e, nem lógnak-e le a peremen, nincsenek-e vízben,
#  - semmi nem nyúlik bele egy magasabb terasz sziklafalába (pl. fa lomb).
# Kilépési kód: 0 ha nincs hiba, 1 ha van.
import sys

import make_island


def main():
    w = make_island.build_world()
    issues = make_island.check(w)
    print(f"elemek: {len(w.rec.elements)}, primitívek: {len(w.rec.prims)}, elhelyezések: {len(w.placements)}")
    if not issues:
        print("Nincs clipping, minden elem a talajon és a peremektől távol áll.")
        return 0
    print(f"{len(issues)} hiba:")
    for line in issues:
        print("  " + line)
    return 1


if __name__ == "__main__":
    sys.exit(main())
