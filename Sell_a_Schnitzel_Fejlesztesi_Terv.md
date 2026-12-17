# 🥩 Sell a Schnitzel – Fejlesztési terv (GDD)

> Roblox tycoon / idle-merge játék. Műfaji inspiráció: a "Sell All the Pizza" típusú **sütővásárlás → merge → eladás → rebirth** körforgás.
> Fontos: a mechanikák műfaji szinten átvehetők, de **minden asset, UI, név, szöveg és hang saját** legyen – ne másoljunk át logót, ikont, layoutot 1:1-ben. A schnitzel téma (klopfolás, panírozás, sistergő olaj, nagyi konyhája) bőven ad saját identitást.

---

## 0. Tartalom

1. [Játék összefoglaló](#1-játék-összefoglaló)
2. [Core loop](#2-core-loop)
3. [Rendszerek részletesen](#3-rendszerek-részletesen)
4. [Balance és számok](#4-balance-és-számok)
5. [Shop tartalma](#5-shop-tartalma)
6. [Monetizáció](#6-monetizáció)
7. [Első 10 perc (FTUE) – hogyan fogjuk meg a játékost](#7-első-10-perc-ftue--hogyan-fogjuk-meg-a-játékost)
8. [Retenció és social rendszerek](#8-retenció-és-social-rendszerek)
9. [UI design](#9-ui-design)
10. [VFX](#10-vfx)
11. [SFX és zene](#11-sfx-és-zene)
12. [Technikai architektúra (Roblox)](#12-technikai-architektúra-roblox)
13. [Analytics / KPI-k](#13-analytics--kpi-k)
14. [Fejlesztési ütemterv](#14-fejlesztési-ütemterv)
15. [Kockázatok és nyitott kérdések](#15-kockázatok-és-nyitott-kérdések)

---

## 1. Játék összefoglaló

| | |
|---|---|
| **Név** | Sell a Schnitzel |
| **Műfaj** | Tycoon / Idle / Merge, multiplayer szerver (6–8 játékos, mindenkinek saját telek) |
| **Platform** | Roblox (PC, mobil, konzol – **mobile-first** UI) |
| **Célcsoport** | 8–16 év, rövid sessionök (5–20 perc), sok visszatérés naponta |
| **Pitch** | Vegyél sütőket, merge-eld őket egyre durvább fritőzökké, a ropogós schnitzeleket add el a sorban álló vendégeknek, vegyél chefeket akik dolgoznak helyetted – aztán rebirth és kezdd újra nagyobb szorzóval. |
| **Fantázia** | "Kis büfétől a világ legnagyobb schnitzel-birodalmáig." |

**Három pillér:**
1. **Állandó számnövekedés** – mindig van valami, amire épp majdnem elég a pénz (5–30 mp-en belül).
2. **Kielégítő merge** – két sütő összeütközik, klopfolás, BUMM, nagyobb sütő. Ez a játék "juice"-a.
3. **Automatizálás** – a chefek miatt a játékos érzi, hogy "birodalmat" épít, és offline is termel.

---

## 2. Core loop

```
┌──────────────┐    ┌──────────────┐    ┌───────────────┐    ┌──────────────┐
│ Sütőt veszel │ →  │ Sütő süt     │ →  │ Schnitzel a   │ →  │ Elviszed a   │
│ (gombra lépsz)│    │ (szalagra)   │    │ gyűjtőtálcára │    │ pulthoz      │
└──────────────┘    └──────────────┘    └───────────────┘    └──────┬───────┘
        ▲                                                           │
        │           ┌──────────────┐    ┌───────────────┐           ▼
        └───────────│ Pénzt felveszed│ ← │ Vendégek    │ ← ─ ─ ─ ─ ─ ┘
                    │ (pénzkupac)   │    │ megveszik    │
                    └──────────────┘    └───────────────┘
```

**Rövid loop (5–30 mp):** gombra lépés → sütő vásárlás → merge → pénzfelvétel.
**Közepes loop (5–15 perc):** chefek fejlesztése, eladási sebesség, sütő-generáció upgrade, random event.
**Hosszú loop (30–90 perc):** Rebirth (X db sütő megvásárlása) → állandó pénzszorzó, új sütő-skinek, új terület.
**Meta loop (napok):** petek, aurák, Index (gyűjtemény), napi jutalmak, ranglista.

---

## 3. Rendszerek részletesen

### 3.1 Telek (Base) felépítése

Minden játékos kap egy saját telket a szerveren. Elrendezés (balról jobbra, ahogy a játékos halad):

1. **Sütősor** – 1 sorban 10 sütőhely (bővíthető 15 → 20 → 25 slotra). Felettük lebegő név + szint + kis progress bar (meddig süt).
2. **Futószalag** – a sütők elé teszi a kész schnitzelt, a szalag a **gyűjtőtálcába** (Merge-asztal mellett) viszi.
3. **Gombsor a szalag előtt** (fizikai, rálépős gombok, mint a tycoonokban):
   - `Vegyél 1-et` – `Vegyél 3-at` – `Vegyél 15-öt` – `Vegyél 100-at (Auto Merge)`
   - Robux gombok közéjük ékelve (sárga): `Sütési sebesség x2`, `Szerencsés Schnitzel x2`
4. **Merge-pad** – nagy lila/bordó platform "MERGE" felirattal. Rálépve minden lehetséges merge lefut.
5. **Chef-részleg** – chef-fejlesztő gombok + "Chef pihenőhely".
6. **Eladópult (büfé ablak)** – vendégsor, felette: `X 🥩 / mp`, pult szint + XP bar.
7. **Pénzkupac (raklap)** – ide gyűlik a bevétel, rálépve felveszed.
8. **Sütő-generáció upgrade tábla** – "Következő generáció: 1.1K / 10K sütő".

> Tipp: a telek **lineáris** legyen, a játékos szeme balról jobbra haladjon, mindig a következő drágább gomb felé.

### 3.2 Sütők

- Vásárláskor a sütő a **legalacsonyabb szabad slotra** kerül, a jelenlegi **generáció alapszintjén** (kezdetben Lv1).
- Minden sütő X másodpercenként 1 schnitzelt süt (lásd balance tábla), a schnitzel kirepül a szalagra.
- **Ha tele a sorod**, a "Vegyél" gomb pirosan villog → "Merge-elj!" tooltip. Ez tanítja a merge-et.
- Sütő ritkaság-esély: minden kisütött schnitzel kap egy ritkaság-dobást (lásd 3.4).

**Sütő szintek (saját nevekkel):**

| Lv | Név | Vizuális téma |
|---|---|---|
| 1 | Rozsdás Lábas | horpadt lábas gázrózsán |
| 2 | Kempingfőző | kis gázpalack, zöld |
| 3 | Téglasütő | piros tégla |
| 4 | Acél Serpenyő | fényes acél |
| 5 | Nagyi Tűzhelye | retro zománcos, virágmintás |
| 6 | Olajsütő | sárga fritőz, buborékok |
| 7 | Ipari Fritőz | dupla kosár, gőz |
| 8 | Réz Serpenyő | réz, csillogás |
| 9 | Arany Fritőz | arany + szikra |
| 10 | Gyémánt Fritőz | kristály, kék fény |
| 11 | Vulkán Fritőz | láva olaj |
| 12 | Jégsárkány Sütő | jég + lila tűz |
| 13 | Űr-Fritőz | UFO forma, neon |
| 14 | Kvantum Klopfoló | glitch effekt |
| 15 | A Végső Schnitzelgép | szivárvány aura, saját zenei stinger |

(Későbbi update-ekben 16–25 szint jöhet új világokkal.)

### 3.3 Merge rendszer

- **2 azonos szintű sütő → 1 db eggyel magasabb szintű.**
- Merge-padra lépve: az összes lehetséges pár összevonódik, alulról felfelé (kaszkád: két Lv1 → Lv2, ha már volt Lv2, akkor az kettő → Lv3 stb.).
- **Auto Merge**: a `Vegyél 100-at` gomb automatikusan merge-el; a Robux `Auto Merge` gamepass mindig, minden vásárlás után merge-el.
- Merge animáció (fontos a juice miatt!): a két sütő felrepül, egy óriás **húsklopfoló** lecsap rájuk, porfelhő + panírmorzsa, kiugrik az új sütő, szint-felirat pop-up (`Lv 7 – Ipari Fritőz!`). Első alkalommal minden szintnél "ÚJ SÜTŐ FELFEDEZVE!" banner + bekerül az Indexbe.

### 3.4 Schnitzel ritkaságok

| Ritkaság | Esély | Ár-szorzó | Kinézet |
|---|---|---|---|
| Sima Bécsi | maradék | x1 | aranybarna |
| Ezüst Schnitzel | 3% | x5 | ezüst csillogás |
| Arany Schnitzel | 0.5% | x25 | arany, csillag partikula |
| Gyémánt Schnitzel | 0.1% | x150 | kék kristály panír |
| **Nagyi Titkos Receptje** | 0.001% | x10 000 | szivárvány, szerver-szintű announcement |

- A `Szerencsés Schnitzel x2` gamepass + petek + luck boost duplázzák az esélyeket (a "Sima" kivételével).
- Nagyi Titkos Receptje esetén **globális chat üzenet** a szerveren: "🎉 [játékos] kisütötte NAGYI TITKOS RECEPTJÉT!" → social proof, FOMO.

### 3.5 Eladás (pult)

- A schnitzelek a gyűjtőtálcába kerülnek (kapacitás: 50, bővíthető).
- A **játékos** vagy a **chefek** felveszik és a pulthoz viszik (a játékos stack-je: 10 db kezdetben, karakter fején tornyosul – vicces vizuál).
- A pult **Eladási sebesség** (db/mp) alapján adja el a pultra tett schnitzeleket a vendégeknek → pénz a raklapra.
- **Pult szint + XP**: minden eladott schnitzel XP-t ad, pult-szintlépéskor kis pénzbónusz és több vendég jelenik meg (vizuálisan hosszabb sor).
- Pénz felvétele: rálépsz a raklapra (vagy `Auto Collect` gamepass).

> Szándékos szűk keresztmetszet: **termelés ↔ szállítás ↔ eladás**. A játékos mindig azt fejleszti, ami épp a bottleneck → ez ad döntést egy idle játékba. A UI jelezze is: piros "!" ikon azon a rendszeren, ami épp a szűk keresztmetszet.

### 3.6 Chefek (botok)

A chefek NPC-k, akik a tálcáról a pulthoz hordják a schnitzelt (később: automatikusan merge-elnek is, ha megveszed a "Főchef" fejlesztést).

| Statisztika | Mit csinál | Kezdő | Lépés | Max |
|---|---|---|---|---|
| **+1 Chef** | új chef NPC | 1 chef | +1 | 10 (rebirth-ökkel 15) |
| **Stack (kapacitás)** | hány schnitzelt visz egyszerre | 3 | +1 | 25 |
| **Speed (gyorsaság)** | mozgási sebesség | +0% | +3%/szint (később +4%, +5%) | +150% |
| **Stamina (kitartás)** | mennyi ideig dolgozik alvás előtt | 40 mp | +10 mp | 600 mp |
| **Anti-Sleep (ébresztő)** | felébresztés után boost | +10 mp boost | +5 mp | 60 mp |

**Alvás mechanika (aktív játékot jutalmaz):**
- Ha elfogy a stamina, a chef elalszik (ZZZ partikula, horkolás SFX), 20 mp múlva magától felkel.
- A játékos odamegy és **"Ébreszd fel!"** prompt (E / tap) → fakanállal fejbe kocogtatja → chef azonnal felkel + Anti-Sleep boost (gyorsabb egy ideig).
- Ez aktív interakciót ad az idle loopban, és értelmet ad a Stamina fejlesztésnek.
- `Robux: Soha nem alvó chefek` gamepass (lásd monetizáció).

**Chef ritkaságok (későbbi fázis):** a +1 Chef gomb mellett "Chef Gacha" ticketből – Gyakornok, Szakács, Főszakács, Sztárséf – különböző alap statokkal. Ez a meta-progresszió egyik csatornája.

### 3.7 Sütő-generáció (Oven Upgrade)

- Az összes eddig vásárolt sütő száma alapján: 1 000 / 10 000 / 50 000 ... vásárlás után **a "Vegyél" gomb már Lv2-es (majd Lv3, Lv4) sütőt ad**.
- Az ár ugrik (x1.8), de a vásárlások sokkal hatékonyabbak. Ez a közép-játékos "nagy pillanat".

### 3.8 Rebirth

| Rebirth | Követelmény | Jutalom |
|---|---|---|
| 1 | 5 000 sütő vásárolva | x2 pénz |
| 2 | 12 000 sütő | x3 pénz + új telek-skin |
| 3 | 25 000 sütő | x4 pénz + +1 max chef |
| 4 | 50 000 | x5 + új világ (Bécsi Kávéház) |
| 5+ | x2 előzőhöz képest | +1 szorzó / rebirth, minden 5.-nél új világ |

- Reseteli: pénz, sütők, chef-fejlesztések, pult szint.
- Megmarad: petek, aurák, Index, Robux gamepassok, rebirth tokenek, kozmetikumok.
- **Rebirth Token**: minden rebirth ad 1 tokent → Rebirth fán állandó perk-ek (pl. +5% offline kereset, kezdő 3 chef, kezdés Lv2 sütővel).
- **Rebirth Skip (Robux)**: azonnal megkapod a rebirth jutalmat, **progress megmarad** (erős, de fair: csak 1 szinttel ugrik).

### 3.9 Petek (Egg Pets)

- Tojások (itt: **"Panírtojás"** – tojás + morzsa téma!) pénzért és Robuxért.
- Petek bónuszai: pénz x, sütési sebesség x, szerencse x, chef sebesség x.
- 3 pet aktívan, slot bővíthető (gamepass). Pet merge: 5 azonos → arany változat.
- Pet témák: Klopfoló Kutyus, Morzsa Macska, Tojás Csibe, Kolbász Tacskó, Paprika Sárkány, Uborkasaláta Béka stb.

### 3.10 Aurák

- Ritka, gacha-szerű kozmetikai + kis buff (pl. +3% pénz). "Aura dobás" ticketből, amit playtime ajándékból / eventből kapsz.
- Aura a karakter körül: lángok, morzsaeső, olajbuborékok, villám. Erős flex-elem a szerveren.

### 3.11 Index (gyűjtemény)

- Sütők, schnitzel ritkaságok, petek, aurák, chefek. Minden kategória teljesítéséért állandó bónusz (pl. "Összes sütő felfedezve: +10% pénz").
- A collectorokat hosszú távon itt tartja.

### 3.12 Random eventek (5–7 percenként)

Kijelzés: "Következő esemény: 05:39" a képernyő tetején.

| Event | Hatás | Időtartam |
|---|---|---|
| **Ebédcsúcs** | vendégek x2, eladási sebesség x2 | 60 mp |
| **Arany Olaj** | arany schnitzel esély x5 | 45 mp |
| **Panírvihar** | égből schnitzelek hullanak, gyűjtsd őket | 30 mp |
| **Ételkritikus** | egy VIP vendég jön, ha 30 mp-en belül kiszolgálod: nagy pénz | 30 mp |
| **Nagyi Látogatás** | minden sütő +1 szint ideiglenesen | 30 mp |
| **Áramszünet** (ritka, vicces) | sütők leállnak, de chefek x3 gyorsak | 20 mp |

Az eventek szerver-szintűek → mindenki egyszerre éli meg, közös hype.

### 3.13 Offline kereset

- Kilépéskor a termelés 30%-a fut tovább, max 2 óra (fejleszthető 12 óráig Rebirth fán / gamepassal).
- Belépéskor popup: `Claim` (x1) – `Claim x2` (rövid reklám / Rewarded Video, ha elérhető, egyébként napi 1 ingyen) – `Claim x10` (Robux dev product).

---

## 4. Balance és számok

### 4.1 Alap képletek

> Frissítve 2026-11-15: a játékban és a `src/shared/Config/` modulokban lévő értékek (az eredeti tervhez képest
> eltérések: "A" bevételi modell, polinomiális sütőár, csillagok, rebirth követelmény a körben keresett pénz).

```
Sütő ár (n = eddig vett sütők száma az aktuális generációban):
    ár(n) = Alapár_gen × (1 + n/10)²
    Alapár_gen: Gen1 = 50$, Gen2 = 90$, Gen3 = 162$ ... (×1.8 generációnként)
    → "Vegyél 3/5/15/100" összeg = Σ ár
    Tele sor, pár nélkül: a 100-as gomb 2^(Lv − alapszint) sütőt vesz bele a legalacsonyabb sütőbe

Sütő termelés ("A" modell: szintenként 4× bevétel, a merge mindig duplázza a termelést):
    sütés = 2 mp-enként (÷ (1 + pet/aura sütési sebesség))
    darab / sütés(Lv) = 2^(Lv−1)          → Lv1 = 1, Lv15 = 16 384
    $ / darab(Lv)     = 1$ × 2^(Lv−1)     → Lv1 = 1$, Lv15 = 16 384$
    Csillagok (csak Lv15): érték × (1 + 0.5 × csillag), max 5★ = 3.5×; a rebirth nullázza
    Csillag ára = egy Lv15 sütő bevételének (minden szorzóval) 120 mp-e × 3^(meglévő csillagok)

Ritkaság (sütésenként, a darabszámot ÉS az árat is szorozza):
    Ezüst 3% (2 × 2.5), Arany 0.5% (5 × 5), Gyémánt 0.1% (10 × 15), Nagyi 0.001% (100 × 100)

Eladási bevétel:
    bevétel = darab értéke × pult_szint_szorzó × rebirth_szorzó × (1 + pet/aura pénz) × (1 + rebirth-fa pénz) × Index bónusz
    pult_szint_szorzó = 1 + 0.02 × (szint − 1)
    rebirth_szorzó    = 1 + rebirthek száma

Pult eladási sebesség:
    db/mp = max(1 + szint, ⌊1.25^szint⌋)    (fejlesztésenként min. +1, később +25%)
    fejlesztés ára = 50 × 1.35^szint
    Pult XP: 1 eladott darab = 1 XP, következő szint: 100 × 2^(szint−1) XP

Chef fejlesztések ára (globálisak, minden chefre):
    +1 Chef   = első 1 500$, utána 7 500 × 2.6^(chefek_száma−1)   (max 10, a 3. rebirth után 11)
    Stack     = 600   × 1.45^szint   (3 + szint sütés / kör, max 25)
    Speed     = 1 200 × 1.40^szint   (+3% / szint, max +150%)
    Stamina   = 300   × 1.35^szint   (40 + 10 × szint mp munka, max 600)
    Anti-Sleep= 1 000 × 1.50^szint   (10 + 5 × szint mp boost ébresztés után, max 60)

Rebirth követelmény (az adott körben keresett pénz):
    $2T → $600T → $3Qa → $8Qa, utána mindig ×1.6
```

### 4.2 Sütő szint tábla

Egy sütés 2 mp-enként (szorzók nélkül, csillag nélkül, a ritkaságok nélkül):

| Lv | Név | Darab / sütés | $ / darab | Bevétel $ / mp | Ennyi Lv1 sütőből áll |
|---|---|---|---|---|---|
| 1 | Rozsdás Lábas | 1 | $1 | 0.5 | 1 |
| 2 | Kempingfőző | 2 | $2 | 2 | 2 |
| 3 | Téglasütő | 4 | $4 | 8 | 4 |
| 4 | Acél Serpenyő | 8 | $8 | 32 | 8 |
| 5 | Nagyi Tűzhelye | 16 | $16 | 128 | 16 |
| 6 | Olajsütő | 32 | $32 | 512 | 32 |
| 7 | Ipari Fritőz | 64 | $64 | 2.05K | 64 |
| 8 | Réz Serpenyő | 128 | $128 | 8.19K | 128 |
| 9 | Arany Fritőz | 256 | $256 | 32.8K | 256 |
| 10 | Gyémánt Fritőz | 512 | $512 | 131K | 512 |
| 11 | Vulkán Fritőz | 1 024 | $1.02K | 524K | 1 024 |
| 12 | Jégsárkány Sütő | 2 048 | $2.05K | 2.10M | 2 048 |
| 13 | Űr-Fritőz | 4 096 | $4.10K | 8.39M | 4 096 |
| 14 | Kvantum Klopfoló | 8 192 | $8.19K | 33.6M | 8 192 |
| 15 | A Végső Schnitzelgép | 16 384 | $16.4K | 134M (5★: 470M) | 16 384 |

### 4.3 Pacing célok (ingyenes játékos, aktív játék)

| Mérföldkő | Cél idő | Mit érez a játékos |
|---|---|---|
| Első sütő | 0–10 mp | "Azonnal csinálok valamit" |
| Első merge | 30–45 mp | "WOW, nagyobb lett" |
| Első chef | 3–4 perc | "Már helyettem dolgoznak" |
| Lv5 sütő | 6–8 perc | új vizuál (Nagyi Tűzhelye) |
| Első random event | 5–7 perc | meglepetés |
| Első pet tojás | 8–10 perc | gacha izgalom |
| Gen2 sütők | 15–20 perc | nagy ugrás |
| Rebirth 1 | 40–60 perc | "újrakezdem, de 2x gyorsabban" |
| Rebirth 2 | +60–80 perc | |
| Rebirth 5 | ~6–8 óra össz. játékidő | új világ |

**Szabály:** a következő megvehető dolog ára ne legyen soha több, mint a jelenlegi **30 mp-nyi bevétel** az első 10 percben, és **2–3 perc** a mid-game-ben. Ha egy upgrade 5 percnél messzebb van, a játékos unatkozik → event/pet/chef töltse ki.

### 4.4 Bottleneck-egyensúly

Cél: mindhárom rendszer nagyjából egy szinten legyen, felváltva legyen bottleneck.
- Termelés (sütők) ≈ szállítás (chefek: `chef_db × stack / körút_idő`) ≈ eladás (pult db/mp).
- Szimuláció: írj egy egyszerű **Python/Luau szimulátort**, ami egy "okos játékost" futtat (mindig a legjobb ROI-jú fejlesztést veszi), és kiadja a mérföldkövek idejét. Ezzel tuningold a konstansokat, ne kézzel!

### 4.5 Számformátum

`1.2K, 15.6M, 3.4B, 1.1T, 2.5Qa, 7.8Qi, ...` – max 4 értékes jegy. A fő számláló animáltan "pörög" fel.

---

## 5. Shop tartalma

A Shop egy UI ablak (bal oldali menüből) + a telken lévő fizikai gombok (azonnali vásárlás, kontextusban → jobb konverzió).

### 5.1 Fülek

**① Ajánlatok (Featured)**
- Kezdőcsomag (csak egyszer, első 3 napban, időzítővel)
- Napi akció (rotáló, -30%)
- Limitált event ajánlat

**② Gamepassok (állandó)** – lásd 6.2

**③ Pénz (Cash) csomagok** – az aktuális bevételhez skálázva (pl. "15 perc bevétel", "1 óra bevétel", "6 óra bevétel") → minden szinten értékes marad.

**④ Boostok (időszakos)**
- x2 Pénz 15 perc / 1 óra
- x2 Szerencse 15 perc
- x2 Sütési sebesség 15 perc
- Chef Energiaital (chefek nem alszanak 30 percig)

**⑤ Tojások / Petek**
- Pénzes tojások (3–4 db, egyre drágább, jobb petek)
- Robux tojás (exkluzív petek), 1x / 3x / 10x nyitás

**⑥ Kozmetikumok**
- Telek témák (Bécsi Kávéház, Falusi Lakodalom, Űrbázis, Halloween)
- Karakter kalapok (szakácssapka variánsok), kötények, fakanál/klopfoló "fegyver" skinek
- Aurák (néhány közvetlenül megvehető, de a legjobbak csak gachából)
- Trail-ek (panírmorzsa nyom)

**⑦ Kódok** – beváltó mező (pl. like-célok: "Új kód 5 600 like-nál!" tábla a pályán).

---

## 6. Monetizáció

### 6.1 Elvek

- **Fair to Play, Fun to Pay**: ingyen is végig lehet játszani, a fizetés gyorsít + flex.
- A Robux gombok **fizikailag ott vannak, ahol a vágy keletkezik** (Auto Collect a pénzkupac mellett, Cooking Speed a sütő gombok között, Anti-sleep a chefeknél).
- Soha ne blokkoljunk tartalmat Robux mögé; a premium tartalom legyen kozmetikus vagy kényelmi.
- Árak tesztelése A/B-vel (Roblox Price Optimization).

### 6.2 Gamepassok (egyszeri vásárlás)

| Gamepass | Hatás | Javasolt ár (R$) |
|---|---|---|
| **x2 Pénz** | minden bevétel x2 örökre | 199 |
| **x2 Sütési sebesség** | sütők 2x gyorsabban | 149 |
| **Auto Collect** | pénz automatikusan felvéve | 99 |
| **Auto Merge** | minden vásárlás után automatikus merge | 129 |
| **Szerencsés Schnitzel x2** | ritkaság esélyek x2 | 149 |
| **Fáradhatatlan Chefek** | chefek soha nem alszanak | 249 |
| **+2 Chef slot** | +2 max chef | 179 |
| **VIP** | x1.5 pénz, VIP chat tag, VIP terület, exkluzív pet, napi VIP ajándék | 399 |
| **+1 Pet slot** | 4. aktív pet | 99 |
| **Gyors tojásnyitás / 3x nyitás** | | 149 |
| **Offline x2 + 12h limit** | | 129 |

### 6.3 Dev Productok (ismételhető)

| Termék | Ár (R$) | Megjegyzés |
|---|---|---|
| Pénzcsomagok (S/M/L/XL) | 25 / 79 / 199 / 499 | bevétel-skálázott |
| Offline Claim x10 | 15–39 | belépéskor, impulzus |
| Rebirth Skip | 49 → skálázódik | progress megmarad |
| x2 Boostok (15 perc) | 19–29 | |
| Robux tojás 1x / 3x / 10x | 49 / 129 / 399 | exkluzív petek |
| Aura dobás | 25 | |
| **Troll / fun termékek** | 5–15 | pl. "Nagy Ugrás" (szuperugrás), "Schnitzel-eső mindenkire a szerveren", "Klopfold meg a szervert" (mindenki rázkódik) – olcsó, impulzus, social |
| Kezdőcsomag | 49 (90%+ értéknek tűnjön) | x2 pénz 1 óra + ritka pet + 100K cash |

### 6.4 Egyéb bevételi csatornák

- **Premium Payouts**: Roblox Premium tagoknak extra napi jutalom → hosszabb játékidő → több payout.
- **Rewarded Video Ads** (ha az élmény engedi és a korhatár megfelelő): Offline Claim x2, ingyen tojás.
- **Group jutalom**: csatlakozz a csoporthoz → +10% pénz, exkluzív kalap.
- **Like-célok + kódok**: likeolási ösztönzés → algoritmus.
- **Sorozat-alapú Season Pass** (későbbi fázis): 30 napos "Schnitzel Pass" ingyenes + premium (≈ 299 R$) sávval.

### 6.5 Fizetési pontok időzítése

| Mikor | Ajánlat |
|---|---|
| 2. perc | semmi! Csak élvezze. |
| 5–8. perc | első csendes Robux gomb észrevétel (sárga gombok a pályán) |
| Első chef elalvás | "Fáradhatatlan Chefek" ajánlat kis toast-ban (egyszer) |
| Első rebirth előtt | Rebirth Skip bemutatása |
| 2. session belépés | Offline Claim x10, Kezdőcsomag időzítővel |
| Ritka schnitzel után | "Szerencse x2" gamepass ajánlat (egyszer) |

Ne legyen felugró ablak 10 percen belül többször – frusztrál és rontja a retenciót.

---

## 7. Első 10 perc (FTUE) – hogyan fogjuk meg a játékost

**Cél: 30 mp alatt az első "WOW", 3 perc alatt egy automata gép, 10 perc alatt egy cél, amiért visszajön.**

### 7.1 Betöltőképernyő
- Saját logó: "SELL A SCHNITZEL" – sistergő, ropogós betűk, egy klopfoló lecsap a logóra (animált).
- Progress bar schnitzel formájú, ami "panírozódik" ahogy telik.
- `Koppints a kihagyáshoz` – ne tartsuk fel a játékost.
- Háttérben finom ismétlődő minta (schnitzel + citromkarika + klopfoló ikonok).

### 7.2 Spawn és első 60 mp (lépésről lépésre)
1. **0 mp** – A játékos a saját telkén spawnol, a kamera rövid (2 mp) "drón-repülés" a telek felett, majd vissza a karakterre. Egy chef NPC integet: "Szia! Segíts beindítani a büfét!"
2. **3 mp** – Arany nyíl + lüktető fénycsík a padlón a `Vegyél 1-et` gombhoz. Kezdő pénz: **pontosan elég 2 sütőre** (400$).
3. **8 mp** – Megveszi → sütő leesik az égből (BUMM, porfelhő), azonnal süt.
4. **12 mp** – Nyíl újra a gombra, megveszi a 2.-at.
5. **15 mp** – Nyíl a Merge-padra: "Két egyforma sütő? MERGE!" → klopfoló animáció → Lv2 sütő. **Ez a hook.**
6. **20–40 mp** – Schnitzel a tálcán → nyíl: "Vidd a pulthoz!" → vendégek ujjonganak → pénz a raklapon → nyíl: "Vedd fel a pénzt!" → pénz "beszívódik" a számlálóba hangos csilingeléssel.
7. **45 mp** – A pénz épp elég 1 új sütőre + a nyíl visszavezet. Innentől a loop magától megy.

### 7.3 2–10. perc
- **~3. perc**: az első chef **ingyen** jár ("Ajándék chef a nyitáshoz!"). Látja, hogy a chef hordja a schnitzelt → automatizálás élmény.
- **~4. perc**: az első chef elalszik → tutorial: "Ébreszd fel!" → megtanulja az interakciót.
- **~5. perc**: az első random event (Panírvihar) – **az első event fixen 5 percnél jön**, nem véletlenszerűen.
- **~7. perc**: ingyen tojás (első pet) – gacha élmény ingyen.
- **~9. perc**: Quest panel megjelenik: 3 rövid küldetés (pl. "Érj el Lv6 sütőt", "Adj el 500 schnitzelt") → konkrét célok.
- **~10. perc**: Rebirth gomb megjelenik halványan "2%" kijelzővel → hosszú távú cél látható.

### 7.4 FTUE szabályok
- Szöveg minimum, ikon + nyíl maximum (a célközönség nem olvas).
- Minden tutorial lépés átugorható, de nyíl marad.
- Az első 10 percben **nincs veszteség-élmény**, nincs fizetős felugró ablak.
- Lokalizáció: magyar + angol induláskor (Roblox auto-translate a többire, de a kulcsszövegek kézzel).

---

## 8. Retenció és social rendszerek

| Rendszer | Leírás |
|---|---|
| **Napi bejelentkezési jutalom** | 7 napos ciklus, a 7. nap nagy jutalom (ritka pet) |
| **Playtime ajándékok** | ajándékdoboz ikon visszaszámlálóval (pl. 0:51) – 5, 10, 15, 25, 40, 60 perc |
| **Napi / heti questek** | 3 napi, 5 heti, Rebirth Token / tojás jutalom |
| **Friend Boost** | minden barát a szerveren +10% pénz (max +50%) – "Friend Boost: +0%" kijelzés bal lent |
| **Ranglisták** | szerver (leaderstats: Pénz) + globális (össz. eladott schnitzel, rebirthek) fizikai táblákon a spawnnál |
| **Like-cél tábla** | "Új kód 5 600 like-nál!" progress bar a pályán |
| **Szerver announcement** | ritka schnitzel / pet kihúzás mindenki látja |
| **Látogatás** | más telkére el lehet sétálni, megnézni a sütősorát – flex |
| **Update ritmus** | 1–2 hetente kis update (új pet / event), havonta nagyobb (új világ / sütők) |

---

## 9. UI design

### 9.1 Stílus irány
- **Vastag, kerekített, "cartoon chunky"** stílus: vastag sötét körvonal (3–4px), belső fény, enyhe 3D (alsó árnyék), mint a modern simulator játékoknál – de **saját színpaletta**.
- Font: kerek, vastag display font (Roblox-on pl. **Fredoka One** vagy **Luckiest Guy**), minden felirat fehér + sötét stroke.
- Minden gomb **nyomásra összemegy (0.9 scale) és visszaugrik** (TweenService, Back easing).

### 9.2 Színpaletta (schnitzel téma)

| Szerep | Szín | Hex |
|---|---|---|
| Fő (panír arany) | aranybarna | `#F2A93B` |
| Kiemelés | citromsárga | `#FFE14D` |
| Pénz | élénk zöld | `#5BD94A` |
| Robux / prémium | sárga + Robux ikon | `#FFC21A` |
| Veszély / bezár | paradicsompiros | `#E8433A` |
| Háttér panel | meleg sötétbarna (85% átlátszó) | `#3B2418` |
| Ritkaság színek | Ezüst `#C9D3DD`, Arany `#FFC93C`, Gyémánt `#5CD6FF`, Nagyi: szivárvány gradiens | |

A háttér-téma a **bécsi/magyar konyha** hangulata: piros-fehér kockás abrosz minta a paneleken, fa textúra, citromkarika és petrezselyem díszek.

### 9.3 HUD elrendezés (mobile-first)

```
┌────────────────────────────────────────────────────────────────┐
│ [≡][💬]        [ 🏠 Telkem ] [ 🥚 Tojások ]        [🎟️][⚙️]    │
│                Következő esemény: 05:39            [Ranglista] │
│                                                                │
│ [🔄 Rebirth 2%]                                  [Nagy Ugrás]  │
│ [📖 Index    ]                                    R$ 15        │
│ [✨ Aurák    ]                                                 │
│ [🐶 Petek    ]                                  [x2 Pénz  R$] │
│ [🎁 0:51     ]                                  [x2 Seb.  R$] │
│                                                                │
│ 🎟️ 45                                                          │
│ $12.0K                    🥩 x 150 148            [x1][x1.1][x2]│
│ Barát boost: +0%                                  szorzók       │
└────────────────────────────────────────────────────────────────┘
```

- **Bal oldal**: menü gombok, ikonos, nagy (min. 70×70 px mobilon).
- **Bal alul**: valuták (ticket, pénz), barát boost.
- **Lent középen**: legfontosabb szám – **schnitzel készlet**, nagy, animált.
- **Jobb alul**: aktív szorzók (pénz, pet, rebirth, event) ikonokkal – rákattintva magyarázat.
- **Jobb oldal**: Robux ajánlatok (max 2–3, ne legyen zsúfolt).
- **Fent**: navigáció (Telkem / Tojások teleport) + event időzítő.

### 9.4 Ablakok (Rebirth, Shop, Offline, Petek)
- Fejléc: színes sáv ikonnal balra kilógva, cím, piros X jobbra.
- Tartalom: sötét, enyhén átlátszó panel, elmosott háttér (BlurEffect).
- Akciógombok alul: piros (alap) – sárga (x2) – zöld (x10 / legjobb érték), a **legjobb ajánlat a legnagyobb és legfényesebb**.
- Megnyitás: scale 0.6 → 1.05 → 1.0 (pop), bezárás gyors fade.

### 9.5 3D világ UI (BillboardGui)
- Gombok felett: cím fehérrel (`Vegyél 3-at`), ár zölddel (`$606`), Robux gomboknál sárga ikon.
- Ha nincs elég pénz: ár pirosra vált + lassú pulzálás tilt helyett.
- Sütők felett: név + szint + vékony progress bar.
- Floor decal-ok: "+5.2K $" pénzkupac értéke a padlón.

---

## 10. VFX

| Esemény | VFX |
|---|---|
| Sütő vásárlás | égből leesik, landoláskor porgyűrű + kis kamera rázkódás |
| Sütés közben | olajbuborékok, gőz, a sütő ritmikusan "lélegzik" (scale 1→1.03) |
| Schnitzel kiugrik | kis ív, aranyszín csillanás, panírmorzsa partikulák |
| **Merge** | 2 sütő felemelkedik → óriás klopfoló lecsap → fehér villanás + shockwave gyűrű + morzsa robbanás + "LV 8!" felirat felugrik, szivárvány a 10+ szinteken |
| Ritka schnitzel | Ezüst: csillanás; Arany: csillageső; Gyémánt: kék fénynyaláb az égbe; Nagyi: szivárvány oszlop + konfetti az egész szerveren |
| Pénz felvétel | bankjegyek repülnek a HUD pénzszámlálóba (screen-space), a számláló felpörög és megugrik |
| Chef alszik | ZZZ partikula, buborék |
| Chef felébresztés | csillag a fej felett, "pof!" képregényes felirat, sebesség-csíkok utána |
| Rebirth | képernyő fehérre villan, telek "összecsukódik" és újraépül, nagy "x3 PÉNZ!" felirat |
| Random event | képernyő-szélen színes vignetta + banner felülről lecsúszva |
| Tojásnyitás | tojás remeg, repedések, panír-robbanás, pet kiugrik ritkaság-színű fénnyel |
| Aura | folyamatos partikula a karakter körül (lángok, olajcseppek, villám) |

**Teljesítmény:** mobilon partikula-limit (max ~200 aktív/telek), LOD: más játékosok telkén kevesebb effekt. Grafikai beállítás szerint skálázás.

---

## 11. SFX és zene

### 11.1 Hangeffektek

| Esemény | Hang |
|---|---|
| Gomb UI | rövid "pop" / "bloop" |
| Gombra lépés (fizikai) | mély "kattanás" + pénztárgép "cha-ching" |
| Sütés | halk, loopolt **sistergés** (olaj) – távolságfüggő |
| Schnitzel kiugrik | ropogós "crunch" |
| **Merge** | felhúzó "whoosh" → **klopfoló csapás (THUD)** → csilingelő szint-fel arpeggio (szintenként magasabb hangon!) |
| Ritka schnitzel | ritkaságonként egyre epikusabb fanfár |
| Pénz felvétel | érmezuhatag, a számláló pörgésére gyors tick-ek |
| Chef horkol | vicces horkolás (több variáns) |
| Chef ébresztés | fakanál "konk" + meglepett "huh!" |
| Vendég eladás | vidám "mmm!" / "köszi!" hangfoszlányok (gibberish nyelv, nem kell lokalizálni) |
| Rebirth | nagy whoosh + kórus "aaah" + basszus drop |
| Event indul | csengő + harsona |

**Szabály:** minden gyakori hang 3–5 variánssal és ±5% hangmagasság randomizálással, hogy ne legyen idegesítő. Minden hangnak volume slider (Beállítások: Zene / SFX külön).

### 11.2 Zene
- Fő téma: vidám, pattogós **polka / bécsi keringő × modern lo-fi/chiptune** fúzió (harmonika, tuba, pizzicato + modern dob). Ez nagyon egyedi hangulatot ad.
- Event zene: gyorsabb tempó, ugyanaz a dallam.
- Rebirth / új világ: saját variáció (pl. Kávéház – zongora jazz).
- Zene ~ -18 LUFS, SFX alá, hogy ne fárasszon.
- Csak saját vagy Roblox licencelt (Creator Store, APM) zene!

---

## 12. Technikai architektúra (Roblox)

### 12.1 Mappastruktúra (Rojo-val ajánlott)

```
src/
├── ServerScriptService/
│   ├── Services/
│   │   ├── DataService.lua        -- ProfileStore/ProfileService mentés
│   │   ├── PlotService.lua        -- telek kiosztás, sütő slotok
│   │   ├── OvenService.lua        -- vásárlás, merge, termelés tick
│   │   ├── SellService.lua        -- pult, vendégek, pénz raklap
│   │   ├── ChefService.lua        -- chef AI (state machine)
│   │   ├── RebirthService.lua
│   │   ├── PetService.lua
│   │   ├── EventService.lua       -- random eventek, szerver-szintű
│   │   ├── MonetizationService.lua-- ProcessReceipt, gamepass cache
│   │   └── AnalyticsService.lua   -- Roblox AnalyticsService funnel-ek
├── ReplicatedStorage/
│   ├── Shared/
│   │   ├── Config/                -- ÖSSZES balance szám itt (OvenConfig, ChefConfig, PriceConfig)
│   │   ├── Formulas.lua           -- ár/termelés képletek (kliens is látja megjelenítéshez)
│   │   └── NumberFormat.lua
│   └── Remotes/
├── StarterPlayerScripts/
│   ├── Controllers/ (UIController, VFXController, SoundController, TutorialController)
└── StarterGui/
```

### 12.2 Kulcs-elvek
- **Szerver az igazság**: minden pénz, vásárlás, merge szerver oldalon számolódik. A kliens csak kér (`RemoteFunction: BuyOven(amount)`), a szerver validál.
- **Termelés nem fizikai**: a schnitzelek **számként** léteznek a szerveren, a szalagon guruló modellek csak kliens-oldali vizuálok (poololva, max ~30 látható). Különben szétfagy a szerver.
- **Tick rendszer**: szerver 1 mp-enként számolja a termelést/eladást aggregáltan; a kliens interpolálja a számlálót.
- **Chef AI**: kliens-oldali vizuális NPC-k, a szerver csak a "körút ciklust" szimulálja időalapon → olcsó és csalás-biztos.
- **Mentés**: ProfileStore (session locking), auto-save 60 mp-enként + kilépéskor + `BindToClose`. Verziózott adatséma migrációval.
- **ProcessReceipt**: idempotens, a vásárlás ID-t mentsd a profilba, csak mentés után adj `PurchaseGranted`-ot.
- **Big number**: 1e308 felett kell egy BigNum könyvtár (pl. mantissa+exponens), vagy cap-eld a játékot. Már a tervezésnél dönts!
- **Anti-exploit**: remote rate limit, távolság-ellenőrzés a gombokhoz, szerver oldali cooldown.
- **Teljesítmény**: StreamingEnabled, telkek közti távolság, mobil 60 FPS cél low-end eszközön is.

---

## 13. Analytics / KPI-k

| Metrika | Cél |
|---|---|
| D1 retenció | ≥ 30% |
| D7 retenció | ≥ 10% |
| Átlagos session hossz | ≥ 15 perc |
| FTUE befejezés (első merge) | ≥ 90% |
| Első chef megvétele | ≥ 75% |
| Első rebirth | ≥ 30% (D1-ig) |
| Payer konverzió | 2–5% |
| ARPDAU | tesztelés után benchmark |
| Like/dislike arány | ≥ 85% |

**Funnel események** (Roblox AnalyticsService `LogOnboardingFunnelStepEvent`): betöltés → első sütő → első merge → első eladás → első pénzfelvétel → első chef → első tojás → első rebirth.
**Economy események**: minden pénz forrás/nyelő (`LogEconomyEvent`), hogy lásd hol akad el a progresszió.

---

## 14. Fejlesztési ütemterv

| Fázis | Időtartam | Tartalom |
|---|---|---|
| **0. Prototípus** | 1–2 hét | szürke dobozos telek, sütővásárlás, merge, eladás, pénz – csak a loop. **Kérdés: szórakoztató-e 5 percig?** |
| **1. Vertical slice** | 2–3 hét | chefek (stamina/stack/speed), 10 sütő szint modellekkel, merge VFX/SFX, FTUE, mentés |
| **2. Alpha** | 2–3 hét | rebirth, petek + tojások, random eventek, offline kereset, shop UI, gamepassok |
| **3. Polish + Beta** | 2 hét | UI polish, hangok, zene, mobil optimalizáció, balance szimulátor, zárt teszt barátokkal (10–20 fő) |
| **4. Soft launch** | 1–2 hét | publikus, kis reklám (Sponsored/Ads ~ kis budget), KPI figyelés, gyors balance javítások |
| **5. Live ops** | folyamatos | kéthetente update, havi új világ, szezonális eventek (Halloween, Karácsony – "Karácsonyi rántott ponty" event!), Schnitzel Pass |

**MVP must-have:** sütő vásárlás, merge, eladás, chefek 4 stattal, rebirth, mentés, 3–4 gamepass, FTUE.
**Nice-to-have később:** aurák, chef gacha, Index bónuszok, világok, trading.

---

## 15. Kockázatok és nyitott kérdések

| Kockázat | Kezelés |
|---|---|
| Túl hasonlít az eredetire | saját art, saját UI layout, saját nevek, schnitzel-specifikus mechanikák (klopfolás, panírtojás, nagyi), saját zene |
| Unalmas mid-game | eventek, questek, Gen upgrade-ek, chef-alvás interakció |
| Szerver lag sok entitástól | számalapú szimuláció, kliens-oldali vizuálok poolozva |
| Pay-to-win érzet | gamepassok kényelmi/gyorsító, nincs Robux-exkluzív progresszió-fal |
| Balance szétesik nagy számoknál | szimulátor + Config modulban minden szám + BigNum döntés előre |

**Nyitott kérdések, amiket érdemes eldönteni:**
1. Legyen-e **trading** (petek)? → növeli a retenciót, de scam-moderálás kell.
2. Hány játékos/szerver? (6 javasolt a telek-méret miatt)
3. Rewarded video ad – a célközönség és a Roblox szabályok szerint engedélyezett-e?
4. Világok témái a rebirth-ök után (Bécsi Kávéház, Magyar Lakodalom, Űr-büfé, Kalóz konyha?)
5. Legyen-e kooperatív elem (közös szerver-cél, pl. "A szerver 1M schnitzelt ad el → mindenki kap jutalmat")?

---

## Eddigi kész dolgok

> Állapot: 2026-12-16. A kód a `src/` mappában van (Rojo), minden szám a `src/shared/Config/` modulokban állítható.
> A voxel modellek elkészültek és a játékban vannak (lásd "Modellek – állapot" lent); ami még helyőrző: a chefek és a vendégek (blokkos figurák), a 7 exkluzív pet.
> Ahol eltértünk az eredeti tervtől, azt **Eltérés** jelöli.

### Modellek – állapot (2026-12-16)
- ✅ **Schnitzelek:** mind a 29 típus (Voxel biblia 5.) + ritkaság-változatok, a fő place-ben: `ReplicatedStorage.Assets.Schnitzels` (Balázs).
- ✅ **Sütők** Lv1–15, **tojások** (5, a Golden Egg is), **telek elemek** (szalag, collector, slot talapzat, Merge Pad, gombok, pénz raklap, Drop Off asztal, táblák, chef pihenő), **pult** 5 fokozat – `tools/voxel/`, futásidőben töltve (`VoxelModel`).
- ✅ **Petek:** a 16 tojásos pet modellje a place-ben: `ReplicatedStorage.Assets.Pets.<petId>` (`Shared/PetModel.luau`); a követő pet, a Pets ablak, az Index és a tojásnyitás ezt használja, modell nélkül a régi blokkos figura.
- ✅ **Tojás fél-héjak** a tojásnyitás animációhoz (`tools/voxel/egg_halves.py`, `assets/models/egg_halves.json`).
- ❌ Még nincs modell: 7 exkluzív pet (Golden Crackling Pig, Lemon Zest Dragon, Head Chef Bear, Schnitzel King, VIP Golden Poodle, Crispy Hedgehog, Golden Schnitzel Griffin), chef és vendég figura, díszletek (Voxel biblia 10.: klopfoló, fakanál, szakácssapka, tányér, citrom, menütábla, olajos hordó, morzsás zsák, kockás asztal), Nagyi ritkaság fejkendő prop (opcionális).
- (A 6. Monetizáció, a 4.4 szimulátor és a 7. FTUE eredetileg a "nem a mi feladatunk" listán volt, de azóta mind elkészült – lásd lent.)

### Ami még hiányzik a tervből (átnézve 2026-12-16, kód + Studio)
**Kiadás előtt kell:**
1. **Gamepass / dev product ID-k** (B1): mind 0 a `Config/Shop.luau`-ban (53 db) → enélkül nincs bevétel. Group ID is 0.
2. **Schnitzel Pass 1. szezon meghosszabbítva** (2026-12-17): 30 helyett 60 nap, **2027-01-15 00:00 UTC**-ig tart (`Config/SeasonPass.luau`, az `Id` maradt 1, így a haladás megmarad). Addigra kell a 2. szezon (új `Id`, dátumok, jutalmak).
3. **Mobilon kipróbálni** (szorzók panel, Pass ablak, HUD) – eddig csak PC-n volt teszt.
4. **Valódi DataStore-ral tesztelni** a mentést és a migrációt (eddig csak Mock).

**Juice (10–11. fejezet) – a "kielégítő merge" pillér még hiányzik:**
5. **Merge animáció:** most csak a "Lv 7 – Ipari Fritőz!" felirat van. Kell: sütők felemelkednek → óriás klopfoló lecsap (a klopfoló modell is kell) → villanás, shockwave, morzsa, "ÚJ SÜTŐ FELFEDEZVE!" banner.
6. **VFX:** sütés közbeni buborék / gőz / "lélegzés", schnitzel kiugrás csillanás, ritka schnitzel effektek (Gyémánt fénynyaláb, Nagyi szivárvány oszlop), pénzfelvételkor a HUD-ba repülő bankjegyek, chef ébresztés "pof!", rebirth "összecsukódó" telek.
7. **Hangok:** csak UI hangok vannak (16 db). Hiányzik: sistergés loop, crunch, merge whoosh → THUD → szintenként emelkedő arpeggio, ritkaság fanfárok, horkolás, fakanál "konk", vendég "mmm!", event csengő. Hangonként 3–5 variáns + pitch random.
8. **Zene** (11.2) + zene-csúszka a Settingsben.

**Retenció (8. fejezet):**
9. **Napi / heti questek** + Quest panel a 9. percben (az ikon már fel van töltve: `Ui.Icons.Quests`).
10. **Ranglisták** (szerver leaderstats + globális táblák a spawnnál).
11. **Like-cél tábla** a pályán (a kódrendszer kész, csak a tábla és a kódok kellenek).

**Tartalom / később (Nice-to-have):**
12. Golden Egg a világban (a modell kész, csak a Shopból / rejtett fülről érhető el).
13. Kozmetikumok: kalapok, kötények, klopfoló / fakanál skinek (modell kell), megvehető aurák, group exkluzív kalap; a telek témák feloldási módja.
14. Chef gacha (ritkaságok), Főchef auto-merge, világok (rebirth 4 / minden 5.), Lv16+ sütők, event schnitzelek (16–29) bekötése eventekhez (pl. karácsonyi rántott ponty).
15. Lokalizáció: döntés szerint most csak angol (7.4 eltérés).

### Nem a mi feladatunk / most nem kell (döntés 2026-11-15, frissítve 2026-12-16)
- Trading (15. fejezet 1. kérdés) – nincs eldöntve.

### Munkanapló – 2026-11-16
- **Shop** új "cukorka" kinézet (Gamepasses, Featured, Items), **UI optimalizálás**, új **event bejelentés**, saját **részecske textúrák**, **chef a pihenőn alszik**, **tooltip javítás** (részletek az 5. Shop alatt).
- **Szimulátor lefutott** (`lune` most a `rokit.toml`-ban), csillagokkal együtt – lásd 4.4.
- **Schnitzel Pass** (GDD 6.4) – lásd lent.
- **Új betöltőképernyő** a Kit stílusában (7. FTUE alatt).
- **Javítás – szöveg-gradiens:** a Kit feliratainak fehér → szürke gradiense sok helyen éles vágás volt a betűk közepén (pl. "New buttons unlocked!", HUD menü feliratai). Ok: a gradiens akkor mérte a szövegsávot, amikor a TextBounds még 0 volt (betűtípus töltődik / épp csatolt elem), és utána nem mérte újra. Most nem mér 0-s TextBounds-szal, és a TextBounds változását is figyeli (mint az EggDrop Kit). Studióban: előtte 217 feliratból 206 volt hibás, utána 229-ből 0.

### Munkanapló – 2026-11-15
Ami ma elkészült (a részletek lent, a saját fejezetükben):
- **Feltöltve GitHubra** a csillagok, a végjátéki belevásárlás, az event ikonok és a `DevService` (`e3c45bd`).
- **Új schnitzel ikon** a pult (Counter), a leadó asztal (Drop Off) és a fej feletti számláló feliratán (a régi hús-emoji helyett).
- **Index mentése** (3.11): a felfedezések a mentésbe kerülnek (`index`), és megmaradnak rebirthkor.
- **Régi mentések:** a migráció egy helyen (`DataService.migrate`); egy `ovenStars` / `index` nélküli mentéssel kipróbálva (ProfileStore Mock).
- **Apróság:** `OvenService.buy` a megvett csillagokat is beleszámolja a visszaadott darabszámba.
- **4.1 / 4.2 táblák** frissítve a játék valódi számaira.
- **Napi jutalom + playtime ajándékok** (8.): egy "Rewards" TopbarPlus ikon, egy ablak két füllel (Daily Rewards, Playtime Gifts), az EggDrop játék Daily Rewards elrendezésével.
- **Új ajándék ikon** feltöltve Robloxra (`Ui.Icons.Gift` / `Daily`).
- **Settings** TopbarPlus ikon, két füllel:
  - Settings: Sound Effects hangerő; Low Mode, Visual Effects, Popup Texts; a többiek petjei és schnitzel-tornyai ki- / bekapcsolhatók. Mentve, a görgetősáv nem látszik.
  - Codes (5.1 ⑦): kódok beváltása (`Config.Codes`).
- **Friend Boost** (8.): +10% eladási ár barátonként a szerveren (max +50%), kijelzés a HUD bal alsó sarkában.
- **Ablak fejléc fülenként:** a fejléc színe és ikonja a kiválasztott fület követi (Settings / Codes, Daily / Playtime Gifts).
- **Javítás:** a HUD felső gombjai (My Plot, Eggs) a TopbarPlus ikonok óta a képernyő fölé csúsztak; javítva (`Kit.luau`).
- **Szorzók panel** (9.3) jobb alul: pénz, sütési sebesség, szerencse, chef sebesség, event; rámutatva / koppintva a bontás.
- **Technikai rész** (12–13. fejezet): remote rate limit (`Guard`), távolság-ellenőrzés, analytics (onboarding funnel + pénz események), StreamingEnabled, BigNum döntés.

### Mit tudnánk még csinálni (a fentieken kívül)
- **8. Retenció:** napi / heti questek (a Schnitzel Pass XP forrásai közé is bekerülhetnek), globális ranglisták (az EggDrop játékból átvehető), like-cél tábla a pályán, közös szerver-cél (15. fejezet, 5. kérdés).
- **10–11. VFX és hangok kódból:** merge villanás, sütővásárlás porgyűrű, alvó chef ZZZ, sistergés, merge "THUD", horkolás (Creator Store hangok); később zene + zene-csúszka a Settingsben.
- Chef ritkaságok (chef gacha), Főchef auto-merge, telek-skinek és világok.

### Alapok
- Rojo projekt + Wally csomagok (Vide, DataServiceTyped / ProfileStore, Networker, Signal), `rojo serve` működik.
- 6 játékos / szerver, mindenkinek saját telek; belépéskor automatikus kiosztás és teleport, tulajdonos tábla.
- Mentés ProfileStore-ral (Studióban alapból mock, nem ment; Studióban $1B kezdőpénz a teszteléshez).
- Csak Studióban: `ServerStorage.DevCommand` (BindableFunction, `DevService`) – a szerver command barból / MCP-ből olvassa és írja a játékos adatát, és meghívja a service-függvényeket (`get` / `set` / `call`), mert a command bar külön module cache-t használ.
- A régi mentések migrációja egy helyen: `DataService.migrate` (a ProfileStore `Reconcile()` után fut, a `DevCommand`-dal tesztelhető).
- HUD (mobile-first): pénz (felpörgő számláló), nálad lévő schnitzel + értéke, bal oldali menü (Rebirth, Index, Petek, Aurák), fent navigáció (🏠 Telkem, 🥚 Tojások) és event időzítő.
- Számformátum (4.5): 1.2K, 15.6M, 3.4B …

### 3.1–3.3 Telek, sütők, merge
- Szimmetrikus telek: emelt platform, rajta 2 sütősor, köztük futószalag középre → csúszda → **Collector** a fal tövében.
- 15 sütőszint a tervbeli nevekkel; sütő felett név, szint, progress bar.
- 10 slot (kezdőpénz $100); bővítés 14 → 18 → 22-re az 1–3. rebirth jutalmaként (**Eltérés:** a terv pénzes / +5-ös bővítést nem írt elő pontosan).
- Vásárló gombok: 1 / 3 / 5 / 15 (merge nélkül) és 100 (Auto Merge); a 6. hely a Robux gombnak marad. A 100-as gomb tele sorban a legalacsonyabb sütőbe "vásárol bele" (annyit vesz, amennyi kell, akár 100-nál többet), ha pedig minden sütő Lv15, csillagot vesz (lásd lent: Csillagok).
- MERGE pad: kaszkád merge, "Lv 7 – Ipari Fritőz!" felirat (a teljes animáció a 10. fejezetben).
- **Eltérés – gazdaság ("A" modell):** a sütő szintje duplázza a darabszámot **és** az árat is (szintenként 4× bevétel).

### 3.4 Ritkaságok
- Ezüst / Arany / Gyémánt / Nagyi Titkos Receptje minden sütésnél; a ritka darab színesen világít a szalagon, felirat a sütő felett, Nagyinál szerver-szintű chat üzenet.
- Esélytábla a falon a collector mellett.
- **Eltérés:** a ritkaság a darabszámot és az árat is szorozza, a kettő szorzata a tervbeli ár-szorzó (Ezüst 2×2.5, Arany 5×5, Gyémánt 10×15, Nagyi 100×100).

### 3.5 Eladás
- Collector (nincs kapacitás), halom a collectoron, felvételkor "+n" minőségenként; a nálad lévő schnitzel a fejeden tornyosul.
- Leadó asztal a pult előtt (repülő darabok animáció), az asztalon a pult készlete látszik.
- Pult: eladási sebesség (egész szám, min. +1 / +25% fejlesztésenként), pult szint + XP (szintlépéskor pénzbónusz, +2% ár, hosszabb sor), pénz raklap.
- Vendégek: a telek tulajdonosának Roblox barátai, az utcáról jönnek, sorba állnak, kiszolgálás után schnitzellel távoznak.
- Piros "!" a szűk keresztmetszeten (collector / eladó / sütők).

### 3.6 Chefek
- U alakú chef-részleg: +1 Chef (első $1 500, max 10), Stack (sütés/kör), Gyorsaság, Kitartás, Ébresztő – globális fejlesztések.
- Chefek a collectorból a leadó asztalra hordanak (szerver időalapú szimuláció, kliens rajzolja őket).
- Elalszanak ("Zzz"), 20 mp múlva felkelnek, vagy "Ébreszd fel!" prompttal azonnal + boost.

### 3.7 Sütő-generációk
- Generáció-tábla + "Generáció váltás" gomb: Gen2–Gen6 (1K / 10K / 50K / 200K / 1M vett sütő), ár ×1.8 generációnként.
- Váltáskor a régi, alacsonyabb sütők felfejlődnek az új alapszintre.

### 3.8 Rebirth + rebirth-fa
- Rebirth ablak (követelmény, jutalom, mi veszik el / mi marad, kétlépcsős megerősítés), fehér villanás + "x2 PÉNZ!" effekt.
- Pénzszorzó x(1 + rebirthek), +1 token, +4 slot az 1–3.-nál, +1 max chef a 3.-nál; teljes újrakezdés.
- **Eltérés:** a követelmény **az adott körben keresett pénz** ($2T → $600T → $3Qa → $8Qa, utána ×1.6), nem a vett sütők száma – különben végjátékban (minden slot Lv15) elakad.
- Rebirth-fa (külön fül): Pénz, Kezdőpénz, Kezdő chefek, Kezdő generáció, Offline idő, Offline arány – szintenként 1 token.

### 3.9 Petek
- Tojás tér (2026-12-14 óta a sziget tojás farmján, a folyón túl), 4 tojás ($100K / $1M / $100M / $10B), 16 pet, 5 ritkaság; tojásnyitás animáció, legendás petnél chat bejelentés.
- Bónuszok: Pénz, Sütés (gyorsabb sütők), Szerencse, Chef sebesség; 3 aktív pet.
- Pet ablak: leltár (max 50), felszerelés, törlés, 5 azonos → arany pet (3× bónusz). A petek követik a játékost.

### 3.10 Aurák
- 8 aura (Gyakori → Mitikus), részecske-effekt a karakter körül (mindenki látja), dobás-animáció.
- Ticket: 10 perc játékidőnként ingyen + pénzért is dobható; duplikátum → szintlépés (max 5); 1 aktív aura.

### 3.11 Index
- Fülek: Sütők, Ritkaságok, Petek, Aurák; teljesítésért +10% / +10% / +15% / +15% pénz.
- Mentve (`index`, kategóriánként bitmaszk), megmarad rebirthkor; ami megvan (sütők a sorban, petek, aurák), az mindig felfedezettnek számít.

### 3.12 Random eventek
- 5–7 percenként (Studióban 60–90 mp), banner + színes keret, időzítő a HUD-on.
- Ebédcsúcs, Arany Olaj, Panírvihar (közös, az utcán), Ételkritikus (VIP vendég), Nagyi Látogatás, Áramszünet.

### 3.13 Offline kereset
- A becsült bevétel 30%-a, max 2 óra (rebirth-fával 60% / 12 óra); "Üdv újra!" ablak belépéskor.
- **Eltérés:** most csak sima Claim; az x2 / x10 a monetizációval jön.

### 8. Napi jutalom + playtime ajándékok (2026-11-15) – ✅ Studióban tesztelve
- Egy TopbarPlus ikon bal fent (**Rewards**, ajándékdoboz): egy ablakot nyit két füllel, **Daily Rewards** és **Playtime Gifts**; megnyitáskor arra a fülre ugrik, ahol van felvehető jutalom, a fülgombon piros "!". Az ikon felirata "Claim!", ha van felvehető, különben a következő ajándékig hátralévő idő. Piros értesítés, amíg van felvehető jutalom (kioldásra nem tűnik el, csak felvételkor).
- **Napi jutalom:** 7 napos sorozat, naponta (UTC nap) egyszer: 5 perc bevétel, 2 ticket, 10 perc bevétel, 3 ticket, 20 perc bevétel, 5 ticket, 7. nap: Wooden Spoon Owl pet (Epic, +40% sütés). Ha kimarad egy nap, újra az 1. naptól; a 7. után is az 1. jön.
- **Playtime ajándékok:** az aznapi (UTC) játékidő alapján 5 / 10 / 15 / 25 / 40 / 60 percnél: pénz (2 / 5 / 10 perc bevétel) és ticket (1 / 2 / 3), naponta egyszer. Napi és nem munkamenet-idő, így kilépés-belépéssel nem lehet újra felvenni.
- A pénzjutalom a jelenlegi becsült bevételből számol, legalább $100 / perc (az elején is érjen valamit); nem számít bele a rebirth követelménybe. Tele pet leltárnál a pet helyett 30 perc bevétel.
- Visszajelzés: pénz / ticket → felugró felirat a feje felett, pet → a tojásnyitás animáció.
- Kód: `Config.Rewards`, `RewardService`, `Formulas.dailyStatus / playtimeStatus / rewardMoney`, kliens: `RewardsWindow` (két fül; az EggDrop játék Daily Rewards ablakának elrendezése: 1–6. nap 3 × 2 rácsban, nagy 7. nap koronával, streak-sáv + óra; a kártyák: `RewardParts`), `RewardsController`. Mentés: `daily`, `playtime`.
- **Eltérés:** a GDD 9.3 a playtime ajándékot a bal oldali menübe tette; most a napi jutalommal közös ablakban van (TopbarPlus ikon), a bal oldali 2 × 2-es menü így nem bővül.

### Beállítások + kódok + Friend Boost (2026-11-15) – ✅ Studióban tesztelve
- **Settings** TopbarPlus ikon (fogaskerék, a Rewards ikon mellett): ablak két füllel.
  - **Settings** (az EggDrop játék csúszkája és kapcsolói, szekciókban). Azonnal hatnak, 0,6 mp múlva a szerverre mennek és mentődnek (`settings`; kulcsok, alapértékek, ellenőrzés: `Shared/Settings`):
    - AUDIO: **Sound Effects** hangerő. Zene még nincs, ezért zene-csúszka sincs (GDD 11.2).
    - GRAPHICS: **Low Mode** (nincs árnyék, nincs elmosás az ablakok mögött, a többiek szalagján nem gurul schnitzel, a sajátodon max 10), **Visual Effects** (aura részecskék és fények, az event színes kerete), **Popup Texts** (a fej feletti "+$" / "+n").
    - OTHER PLAYERS: **Their Pets** (a többiek petjei), **Their Stacks** (a schnitzel-torony a többiek feje felett).
  - **Codes** (GDD 5.1 ⑦): kód beírása + REDEEM; kis- / nagybetű és szóköz nem számít, mindegyik egyszer váltható be (mentés: `codes`). Visszajelzés az ablakban (zöld / piros) és a jutalom felirata a fej felett.
  - Kódok: `Config.Codes` (most: `SCHNITZEL` = 10 perc bevétel, `RELEASE` és `NAGYI` = 3 ticket, `CRISPY` = 10 perc x2 Money boost; lejárat opcionális). Új kódhoz egy új sor kell (like-célok, GDD 8).
  - **Összefésülés a Shoppal (2026-11-15):** a Shop saját kódbeváltása (`Config.Shop.Codes`, `shop.codes`) megszűnt, egy kódrendszer maradt (`RewardService`, mentés: `codes`); a Shop kódjai átkerültek, a kód jutalma lehet Shop boost is (`ShopService.addBoost`).
- **Friend Boost** (GDD 8): minden Roblox barát ugyanazon a szerveren +10% eladási ár, max +50% (`Config.Game.FriendBoostPerFriend / FriendBoostMax`, `FriendService`). A HUD bal alul mutatja: "Friend Boost: +20%" (barát nélkül szürke +0%). Az offline keresetbe és a jutalom-pénzbe nem számít bele.
  - Mellette kis zöld **"+" gomb**: a Roblox saját meghívó ablaka (`SocialService:PromptGameInvite`), hogy a játékos behívja a barátait.
- Mellékjavítás: a HUD felső gombjai (My Plot, Eggs) a TopbarPlus ikonok óta a képernyő fölé csúsztak, mert a Kit a TopbarStandard `AbsolutePosition`-jét képernyő-koordinátának vette (a Roblox a felső sáv alól méri). Javítva (`Kit.luau`).

### 4.4 Balance szimulátor
- `tools/sim/simulate.luau` (lune): a játék saját Config + Formulas moduljaival futtat egy "okos játékost", és kiírja a 4.3 mérföldköveket.
- `--gaps` kapcsoló: kiírja a leghosszabb várakozásokat (mikor, mire várt a játékos, milyen sütőkkel).
- **Eltérés:** sütőár 200 × 1.001ⁿ helyett **50 × (1 + n/10)²** (a régi árral a játék 4 perc alatt "elszállt"; az olcsóbb eleje a 30 mp-es szabály miatt kell, a 100. sütőtől ugyanannyi, mint a korábbi 200 × (1 + n/20)²).

**Futtatás 2026-11-16** (8 óra, 5 futás, csillagokkal; `lune run tools/sim/simulate.luau -- 8 5`), medián:
első chef 3:12, Lv5 2:45, első tojás 5:42, Gen2 15:42, Lv15 27:43, Rebirth 1 33:55, első csillag 45:19,
Rebirth 2 1:20 ó, Rebirth 5 5:27 ó (4/5 futás érte el 8 óra alatt). Leghosszabb várakozás: első 10 percben 31 mp,
utána 12:12 perc – ez a végjátékban van (~7:20 ó, a 4. rebirth után mind a 22 sütő Lv15 / 5★, a következő rebirthre
vár, közben csak eladó fejlesztést tud venni). Az "első merge 1 mp" azért van, mert a kezdőpénz pontosan 2 sütő
(a tutorial vezetése a szimulátorban nincs benne). **Nincs hangolva**, csak futtatva.

### 4.3 Pacing hangolás (2026-11-13)
- Az első 10 percben a leghosszabb várakozás **1:30 → 27 mp** (cél ~30 mp).
- Új értékek: sütő alapár $50, kezdőpénz $100, első chef $1 500, Panírtojás $100K, Gen2 küszöb 1 000 sütő.
- Eredmény (szimulátor, medián): első merge 21 mp, első chef 3:17, Lv5 ~3 perc, első tojás ~5–7 perc, Gen2 ~18 perc, Rebirth 1 ~37–40 perc.
- **Eltérés a 4.3 céloktól:** az első merge (cél 30–45 mp) és a Lv5 (cél 6–8 perc) korábban jön – a 30 mp-es szabály fontosabb.

### Csillagok + végjátéki várakozás (2026-11-15) – ✅ Studióban tesztelve, ✅ szimulátor 2026-11-16
> **Studio teszt (2026-11-15, MCP-vel, `DevService`):**
> 1. ✅ Tele sor, pár nélkül (Gen4, legalacsonyabb Lv11): a gomb "Upgrade Lv 11 → 12" / $2.525M; rálépve 128 sütőt vett pontosan ennyiért, utána kaszkád merge 12 → 15.
> 2. ✅ Minden sütő Lv15: "Buy Star ★ (1/5)" / $23.98B, a sütő felett "Lv 15 ☆☆☆☆☆". $1T-ből 10× 1★ + 10× 2★ (mindig a legkevesebb csillagú sütőre), a levont összeg fillérre stimmel. Felugró felirat: "3★: x2.5 value!".
> 3. ✅ Darab/sütés 0★ és 5★ mellett is 16 384; érték/darab (Classic) pontosan 3.5×.
> 4. ✅ Minden sütő 5★: "ALL MAXED ★" / "Time to Rebirth!" (sárga), rálépve nem von le pénzt.
> 5. ✅ Régi mentés betöltése (2026-11-15, ProfileStore Mock): egy `ovenStars` és `index` nélküli, 10 slotos mentésnél a `Reconcile()` pótolja a hiányzó kulcsokat, a `DataService.migrate` 25 elemre tölti fel a sütőket és a csillagokat, az offline kereset is kiszámolódik. Élesben (valódi DataStore) még nem volt kipróbálva.
> 6. ✅ Rebirth után a csillagok és a sütők nullázódnak (14 slot); a "RESETS" sorban ott van a "stars".
> 7. ✅ **A szimulátor lefutott 2026-11-16** (lásd 4.4). Előtte becslés: Számolás: a csillagár valóban ~120 mp termelés (az eladó-fejlesztés Lv60-ig összesen ~$12.7B, a végjátékban nem korlát). Egy kör (minden sütő +1★) ideje a sütők számától független: ~3 / 6 / 13 / 32 / 80 perc (1★…5★), összesen ~2:15 óra. Csillagok nélkül 10 Lv15 sütővel a $2T ~25 perc.

- **Gond volt:** a végjátékban 20–45 percet kellett várni a következő rebirthre, mert tele sornál a 100-as gomb csak ≤ 100 sütős belevásárlást csinált (Gen4-ben egy Lv11-hez már 128 kell), és ha minden slot Lv15, nem volt mit venni.
- **Belevásárlás:** tele sornál, pár nélkül a 100-as gomb annyi sütőt vesz, amennyi a legalacsonyabb sütő következő szintjéhez kell (akár 100-nál többet). A gomb felirata ilyenkor: "Upgrade Lv 11 → 12" + ár. (`Formulas.intoLowest`, a szimulátor is ezt használja.)
- **Csillagok:** ha a sor tele van és minden sütő Lv15, a 100-as gomb csillagot vesz mindig a legkevesebb csillagú sütőre, amíg van rá pénz. Max 5★, csillagonként +50% érték (5★ = 3.5×), a darabszám nem változik. A rebirth nullázza.
  - Ár: egy Lv15 sütő valós bevételének (pénzszorzók, pet sütési sebesség, ritkaság-átlag) 120 mp-e, csillagonként ×3.
  - A sütő felett: "Lv 15 ★★☆☆☆", vásárláskor felirat ("3★: x2.5 value!"); a gomb: "Buy Star ★ (3/5)" + ár, ha minden sütő 5★: "ALL MAXED ★ – Time to Rebirth!".
  - Mentés: `ovenStars` (slotonként). Kód: `OvenService.buyStars`, `Formulas.starPrice / starTarget / starMultiplier`.
- **Rebirth követelmény:** $2T / $600T / $3Qa / $8Qa (×1.6 utána). A szimulátor szerint ezzel: Rebirth 1 ~40 perc, Rebirth 2 ~1:41 óra, Rebirth 5 ~6:10 óra, a leghosszabb várakozás 37 → 17 perc.

### 9.3 Szorzók panel (2026-11-15) – ✅ Studióban tesztelve
- Jobb alul egy sor kis csempe (ikon + érték), a GDD 9.3 "[x1][x1.1][x2]" helyén: **Event** (csak ha a futó event szorzós: Lunch Rush x2, Golden Oil x5, Grandma's Visit +1 Lv, Blackout x3), **Chef Speed**, **Luck**, **Bake Speed** (csak ha van ilyen bónusz), **Money** (mindig).
- Rámutatva (egér) / koppintva (2 mp) tooltip a bontással, pl. "Money x5.22 – Rebirth: x3, Counter Lv 6: +10%, Pets: +10%, Rebirth tree: +20%, Friend Boost: +20%"; az eventnél a leírás és a hátralévő idő.
- A Money ugyanaz a szorzat, amivel a szerver elad (pult szint × rebirth × pet/aura × rebirth-fa × Index × Friend Boost); Studióban összevetve: panel x5.22, szerver 5.2272.
- Érintőképernyőn a sor a Roblox ugrás gombja fölé kerül (nagy képernyőn 150, kicsin 100 px-szel feljebb). **Mobilon még nem volt kipróbálva.**
- Kód: `UI/Multipliers.luau`; közös képletek: `Formulas.indexMoneyBonus`, `Formulas.friendMoneyBonus` (az `IndexService` és a `FriendService` is ezeket használja).

### 12–13. Technikai rész (2026-11-15) – ✅ Studióban tesztelve
- **Remote rate limit:** minden kliens → szerver remote a `Lib/Guard.luau`-n megy át (`Guard.connect`), játékosonként és remote-onként token bucket, a keretek: `Config.Security.RemoteLimits` (pl. RedeemCode 0,5/mp, max 3 egyszerre). A túl sok kérést eldobja (Studióban figyelmeztet). Teszt: RedeemCode 6 gyors kérésből 3 ment át.
- **Távolság-ellenőrzés:** a rálépős padokat eddig is a szerver nézte (pozíció alapján), a chef ébresztés és a tojásnyitás is ellenőrzött; most egy helyen: `Guard.near`. Új: a Panírvihar schnitzel felvétele (a `Touched` mellé a karakter max. 12 studra lehet).
- **Analytics** (`Services/AnalyticsService.luau`, Roblox AnalyticsService):
  - Onboarding funnel: Loaded → FirstOven → FirstMerge → FirstSale → FirstCollect → FirstChef → FirstEgg → FirstRebirth; játékosonként egyszer (mentés: `funnel` bitmaszk). Régi mentésnél a migráció a már teljesített lépéseket elküldöttnek jelöli.
  - Economy: minden pénzforrás (eladás felvétele, pult szintlépés, offline, napi / playtime / kód, Ételkritikus, Panírvihar) és nyelő (sütő, csillag, eladó fejlesztés, chef, tojás, aura dobás). Játékosonként és tételenként összegyűjtve, percenként egyszer küldi (a Roblox korlátai miatt), kilépéskor is.
  - Studióban az output mutatja, mi menne el (`Config.Game.AnalyticsDebug`). Az adatok a Creator Hub → Analytics oldalon jelennek meg (élesben).
- **StreamingEnabled:** a place-ben már be volt kapcsolva (1024 stud sugár, a teljes pálya ~400 × 240 stud). A telkek egyben streamelődnek (Atomic), a saját telek a tulajdonosnál mindig betöltve marad (`PersistentPerPlayer`). A "My Plot" teleport a telek modellje nélkül is működik (az origót számolja).
- **A Shop / FTUE kódja is (összefésülés 2026-11-15):** a ShopBuy, ToastSeen, CosmeticAction, TutorialIntroDone, TutorialSkip remote is a `Guard`-on megy; az analytics a Robuxért kapott pénzt (IAP), a VIP / Premium napi ajándékot, az Auto Collect bevételt és a trail vásárlást is naplózza. A szorzók panel a Shop szorzóit is mutatja (x2 Money pass, VIP, x2 Money / Luck / Baking boost hátralévő idővel, Group), Studióban összevetve: panel x6, szerver 6.000. Az ajánlat-toast a szorzók sora fölé került.
- **BigNum döntés:** nincs BigNum, a pénz sima double (max ~1.8e308). A rebirth követelmény ×1.6-tal nő, a szorzó csak lineárisan, így a gyakorlatban nem érhető el. A számformátum 1e63-ig (Vg) rövidítéssel, felette tudományos alakkal ír (1.23e64), végtelen / NaN esetén "∞" / "0".

### 5. Shop (+ 6.2 gamepassok, 6.3 dev productok) – 2026-11-15
- Shop ablak az új UI Kit stílusában (Kit.window, fülek, animált kártyák, szalagok, vásárlás-effekt); a Shop gomb a bal oldali menüben, a 2×2-es rács alatt. Egyszerre egy ablak: X-szel vagy másik gombbal záródik.
- Fülek: **Featured** (Kezdőcsomag az első 3 napban időzítővel, napi akció (20–40%) naponta váltva), **Gamepasses** (mind a 11), **Cash** (15 p / 1 ó / 6 ó / 24 ó bevétel + Offline Claim x10), **Boosts** (x2 Money 15 p / 1 ó, x2 Luck, x2 Baking, Chef Energy Drink – halmozódnak, visszaszámlálóval), **Eggs & Auras** (Aura Roll), **Codes** (beváltó mező, `Config.Shop.Codes`).
- Működő hatások: x2 Money, x2 Baking, Auto Collect, Auto Merge, Lucky x2, Tireless Chefs, +2 Chef, +1 Pet slot, Offline x2 + 12 óra, VIP (x1.5 pénz); pénzcsomagok, boostok, aura dobás, Offline x10, Kezdőcsomag.
- Vásárlás: gamepass – PromptGamePassPurchase + belépéskor UserOwnsGamePassAsync; dev product – ProcessReceipt (a teljesített vásárlások listája a mentésben, nem teljesül kétszer).
- **A Roblox ID-k még nincsenek** (`Config/Shop.luau`, GamePassId / ProductId = 0): Studióban a 0-s ID-jű termék ingyen teljesül (teszt), élesben "SOON". A napi akcióknak saját (kedvezményes árú) ProductId kell.
- **Eltérés – árak (döntés 2026-11-15, mérsékeltebb a 6.2 / 6.3-nál):** gamepassok 49–299 (x2 Money 149, VIP 299, x2 Baking / Lucky / +2 Chef / Fast Egg 99, Tireless 129, Auto Merge / +1 Pet / Offline 79, Auto Collect 49); pénz 19 / 49 / 99 / 249; boostok 15–39; Aura 19; Robux tojás 39 / 99 / 299; Kezdőcsomag 49; Offline x10 25.
- **Akciós érzés csak igaz eszközökkel** (nincs kamu áthúzott ár): a Shop a valódi Roblox árat mutatja (GetProductInfo), és csak akkor húzza át a normál árat, ha a valódi ár tényleg alacsonyabb.
  - Napi akció: áthúzott normál ár + kedvezményes ár (saját, olcsóbb ProductId).
  - Bevezető akció a gamepassokra: `Config.Shop.LaunchSale` (EndsAt + gamepassonként eltérő, fix kedvezmény 20–40%), "up to -40%" sáv visszaszámlálóval; az akció idejére a Creator Hubon tényleg le kell venni az árat. Studióban az első belépéstől 7 napig előnézet.
  - Értékcímkék: kiszámolt "x1.6 / x4.6 VALUE" (mennyiség / Robux a legkisebb csomaghoz mérve), "BEST VALUE"; a Kezdőcsomagon "ONLY ONCE" és "The 1h x2 Money alone is R$ 39".
- **Bővítés (2026-11-15), minden működik:**
  - **Golden Egg** 1x / 3x / 10x: 4 exkluzív pet (Golden Crackling Pig, Lemon Zest Dragon, Head Chef Bear, Schnitzel King 5%), kicsit erősebbek a 4. tojás petjeinél; nem számítanak az Indexbe.
  - **Fast Egg** pass: 3 tojás egyszerre, rövidebb várakozás és gyors animáció.
  - **VIP**: [VIP] arany címke a név felett és a chatben; VIP terület a tojások mögött (csak VIP léphet be, bent +10% esély a ritkább petekre); VIP Golden Poodle pet egyszer; napi ajándék (30 perc bevétel + 1 aura ticket).
  - **Rebirth Skip** (döntés: nullázás NÉLKÜL – a sütők, a pénz, a generáció megmarad): a követelmény ≥ 25%-ától; ár a következő rebirth szerint: 1–2. R$ 49, 3–5. R$ 99, 6–10. R$ 199, utána R$ 399.
  - **Troll termékek**: Super Jump (R$ 5, 30 mp), Schnitzel Rain (R$ 15, 20 mp arany schnitzel az utcán, bárki felveheti), Tenderize the Server (R$ 10, mindenki képernyője rázkódik + chat üzenet).
  - **Event ajánlat**: random event alatt egy hozzá illő termék olcsóbban (pl. Golden Oil alatt x2 Luck R$ 11), visszaszámlálóval.
  - **Kozmetikumok fül** (döntés: most csak trail-ek és telek-színek): 4 trail (Breadcrumb $1M játékpénzért, Golden Sparkle, Paprika Fire, Rainbow), 5 telek téma (Classic, Vienna Café, Village Wedding, Space Base, Halloween – padló, platform, pult, oszlop színe).
  - **Robux padek a telken** (GDD 6.1): x2 Baking a 6. vásárló helyen, Auto Collect a pénz raklap mellett, Tireless Chefs a chefeknél ("OWNED", ha megvan).
  - **Ajánlat-toastok** (GDD 6.5): chef elalszik → Tireless Chefs, Arany+ schnitzel → Lucky x2, rebirth 50%-nál → Rebirth Skip, későbbi belépés → Kezdőcsomag; mindegyik egyszer, 10 percen belül max 1, az első 5 percben semmi.
  - **Premium** napi ajándék (15 perc bevétel + 1 ticket); **Group** +10% pénz (`Config.Shop.Group.GroupId` – még 0).
  - **Offline ablak**: "CLAIM x10" gomb a sima felvétel alatt.
- Még nincs: kalapok / kötények / klopfoló skinek (modellek kellenek), megvehető aurák, group exkluzív kalap.
- **Átrendezés (2026-11-15, letisztultabb):** 5 fül – **Featured** (felül nagy VIP banner, alatta Starter Pack banner, és csak 2 kártya: Napi akció + Event ajánlat), **Gamepasses** (a VIP nélkül), **Items** (Cash / Boosts / Fun szekciókkal), **Eggs & Auras**, **Cosmetics**. A **Rebirth Skip** a Rebirth ablakba került (a REBIRTH gomb mellé, tooltippel). A **Kódok** kikerültek a Shopból – a Beállítások ablakba kerülnek (a szerver oldal kész: `Remotes.RedeemCode`, `Config.Shop.Codes`).
- **Még letisztultabb (2026-11-15):** a Gamepasses fülön csak 6 marad (x2 Money, x2 Baking, Auto Collect, Lucky x2, +2 Chef, +1 Pet). A többi ott jelenik meg, ahol értelme van: **Tireless Chefs** – chef-pad + toast, ha elalszik a chef; **Offline x2 + 12h** és **Offline Claim x10** – csak az Offline ablakban; **Open 3 Eggs** (R$ 99, örökre 3 tojás egyszerre) és **Fast Open** (R$ 49) – a tojásoknál külön promptként (R / F billentyű; gamepass nélkül a vásárlást indítja). Az **Auto Merge** gamepass kikerült (ott a 100-as gomb). **Items**: Cash (1 ó / 6 ó / 24 ó), Boosts (x2 Money 15 p / 1 ó, x2 Luck), Fun (3). A **telek témák** kikerültek a Shopból – később feloldhatók lesznek (a rendszer kész). Az x2 Baking és a Chef Energy boost csak napi akcióként / event ajánlatként jöhet.
- **Végső felépítés (2026-11-15): 3 fül** – Featured, Gamepasses, Items. Az **Eggs & Auras** (Golden Egg, Aura Roll) és a **Cosmetics** (trail-ek) fül is kikerült; a rendszerük kész marad (`Tab = "Hidden"`), később máshol jöhetnek. A napi akciók: x2 Money 1 ó, Cash Chest, x2 Luck, Cash Bag.
- **Gamepasses fül új kinézet (2026-11-16, az Egg Drop boltja alapján):** felül széles kiemelt kártya (x2 Money, "DOUBLE YOUR MONEY!"), alatta kéthasábos rács, a magányos utolsó kártya széles lesz. Kártyánként: paletta színátmenet, lassan forgó napsugár, nagy matrica ikon (rugós belépés, hoverre nő), csillogás, címke ("PERMANENT"), cím, zöld előny sor (Perk), kétsoros leírás (Details), zöld Robux-ár gomb (OWNED kék, SOON szürke), akciós ár áthúzva a "-33%" szalag mellett. Az árak az egész Shopban a Roblox Robux-jelével.
- **A Shop többi füle is (2026-11-16):** a Featured bannerek és az Items kártyái is ugyanazt a színes (cukorka) felületet kapták: paletta színátmenet, forgó napsugár, hoverre növő ikon.
- **UI optimalizálás (2026-11-16, a licenseplaterng mintájára):** a Pets ablak kártyái egyszer épülnek fel (50 hely), nyitáskor csak az első 12 kerül a fába, a többi a nyitó animáció után képkockánként 6-osával (Motion.reveal), bezárás után ugyanígy ki. A fülös ablakokban (Shop, Index) csak a kiválasztott fül oldala van a fában (Kit.tabPage), a rejtett oldalt nem rendezi újra a motor. A végtelen animációk (gombok csillogása, forgó napsugarak, Auras / Pets / Rewards) csak akkor futnak, ha az elem a játékban van (Motion.loop). Mérés Studióban (45 pet): nyitott Shop 1463 → 683 elem, Index 1196 → 690; a legrosszabb képkocka nyitáskor Pets 17,6 → 9,0 ms, Shop 19,1 → 8,8 ms.
- **Event bejelentés (2026-11-16):** a színes (cukorka) lap helyett csak egy halvány, elmosott fekete sáv van mögötte, ami oldalra elhalványul; az ikon és a cím (az event színében) középen egymás mellett, alatta a leírás.
- **Saját részecske textúrák (2026-11-16, ui-resources.com):** a Roblox alap Sparkles / tűz / füst helyett: fénylő négyágú csillag (Panírvihar schnitzelek, arany petek, csillogó aurák, `Ui.sparkles`), Kek lángja és füstje (tűz / füst aurák). Az asset ID-k: `Ui.Textures.ParticleStar / ParticleFlame / ParticleSmoke`.
- **Chef alvás a pihenőn (2026-11-16):** ha elfogy a stamina, a chef nem ott alszik el, ahol épp jár (eddig sokszor a collector / leadó padon), hanem átsétál a Chef Rest négyzetre (toRest fázis), és ott alszik; a helyek középről kifelé töltődnek (max 17 chef). Felkelés után onnan folytatja: ha visz sütést, a leadó asztalhoz megy, különben a collectorhoz.
- **Tooltip javítás (2026-11-16):** a Kit tooltip buboréka a kilógó mutatót is beleszámolta az automatikus méretébe, ezért ~4 px-lel magasabb lett a tartalmánál (sötét „3D” sáv az alján). A mutató most külön rétegben van; minden tooltipre hat.
- **Creator Hub teendő**: minden gamepass / dev product létrehozása és az ID beírása a `Config/Shop.luau`-ba (GamePassId / ProductId); a napi akcióknak, event ajánlatoknak, a 4 Rebirth Skip lépcsőnek és a Schnitzel Pass két termékének (SeasonPremium, SeasonSkip) saját ProductId kell.

### 6.4 Schnitzel Pass (2026-11-16) – ✅ Studióban tesztelve
- **TopbarPlus "Pass" ikon** (csillag) a Rewards és a Settings között: felirat "Tier 7" vagy "Claim!", piros értesítés, amíg van felvehető jutalom; a tutorial fő lépései alatt és (élesben) szezonon kívül nem látszik; új szintnél csilingel + "Pass Tier 5!" felirat a fej felett.
- **Szezon:** 1. szezon "Crispy Beginnings", 2026-11-16 → 2026-12-16 (30 nap). Studióban mindig fut (`StudioAlwaysActive`). Új szezon: új `Id` + dátumok + jutalmak a `Config/SeasonPass.luau`-ban; a mentés az Id alapján nullázódik.
- **30 szint, két sáv:** Free és Premium. Az 1. szint rögtön nyitva. Szint ára 150 + 15 × (szint − 2) XP, összesen 10 440 XP (napi ~30 perc játékkal ~3 hét, napi 1 órával ~1,5 hét).
- **Jutalmak:** pénz (perc bevétel), aura ticket, boost (x2 Money / Luck / Baking / Chef Energy), Golden Egg, rebirth token (kevés, Free 2, Premium 4 – ne legyen pay-to-win), trail, pet. Free 30: **Crispy Hedgehog** (Epic, +150% Luck), Premium 15: **Lemon Zest Trail**, Premium 30: **Golden Schnitzel Griffin** (Exclusive, +350% Money). A szezon petek exkluzívak, nem számítanak az Indexbe.
- **Pass XP:** játék 5 XP / perc, merge 2 XP (napi max 150), napi jutalom 60, playtime ajándék 20, kikelt pet 5 (napi max 100; a Pass-ból kapott pet nem számít), rebirth 250. A szerver másodpercenként összeveti az adatot az előző állapottal, így a többi service-hez nem kellett nyúlni.
- **Robux:** Premium (R$ 199, `Shop.Products.SeasonPremium`, szezononként újra megvehető) és +1 Tier (R$ 29, `SeasonSkip`). Mindkettő ProductId = 0 → Creator Hubon létre kell hozni.
- **Ablak** (Kit stílus, két fül): **Pass** – csillag jelvény a szinttel, XP sáv, szezon óra; vízszintesen görgethető sáv (oszloponként egy cukorka "TIER 3" tábla: sárga = a te szinted, kicsit nagyobb; narancs = elért; szürke = még nem – döntés 2026-11-16, a pöttyös haladás-vonal helyett; fent Free, lent Premium kártya koronával, Premium nélkül elsötétítve), alul UNLOCK PREMIUM / +1 TIER / CLAIM ALL. Nyitáskor odagörget az első felvehető jutalomhoz; a jelvényre koppintva vissza a saját szintedre. **Earn XP** – 3 × 2 színes (cukorka) kártya forrásonként: nagy matrica, fent "+5 XP", alul a név; a napi korlátos forrásoknál (merge, tojás) "TODAY 40/150" sáv. (Az első, sötét listás változat csúnya volt, lecserélve.)
- A kártyák nem pulzálnak (döntés 2026-11-16), a felvehetők sárgák, a napsugaruk lassan forog; az oszlopok nyitás után képkockánként 3-asával jönnek be (Motion.reveal).
- Kód: `Config/SeasonPass.luau`, `Formulas.seasonTier / seasonTierStart / seasonClaimable / seasonReadyCount / seasonActive`, `Services/SeasonPassService.luau`, `UI/SeasonPassWindow.luau`, `Controllers/SeasonPassController.luau`; remote: `SeasonClaim`, `SeasonTier`; mentés: `seasonPass`.
- Studio teszt: merge XP + napi korlát, szintlépés, Claim All (4 Free jutalom), Premium vásárlás, +1 Tier, max szint, pet / Golden Egg / trail / token jutalom. **Mobilon még nem volt kipróbálva.**

### 7. FTUE – az első 10 perc (2026-11-15)
- **Betöltőképernyő** (`src/first/LoadingScreen.client.luau`, ReplicatedFirst), **új kinézet 2026-11-16** (a régi sötétbarna, csempés változat csúnya volt): a játék cukorka (Kit) stílusában, sima elemekből (a Kit itt még nincs betöltve). Meleg narancs színátmenet, lassan forgó napsugár, sötétebb szélek, a háttérben lassan hulló schnitzelek; a logó ("SELL A" + nagy arany "SCHNITZEL" vastag fekete körvonallal, felette lebegő schnitzel matrica) rugózva "lecsapódik", kicsit megrázza a képet, morzsák repülnek szét; Kit-stílusú töltősáv (sötét kapszula, arany cukorka kitöltés, "LOADING... 64%", a csík végén schnitzel lovagol); alatta "TIP:" sor; jobb alul zöld SKIP gomb. A játék UI betöltésekor zár be, de legalább 5,5 mp-ig látszik (a sáv ez alatt egyenletesen töltődik; SKIP-pel azonnal), kiúszáskor kicsit nagyobbodik.
- **Kezdőpénz pontosan 2 sütő** ($111), így 15 mp körül jön az első merge (a "hook").
- **Tutorial lépések** (`Config/Tutorial.luau`, szerver: TutorialService, kliens: UI/Tutorial): Welcome → Buy an oven → Buy one more → MERGE → Grab the schnitzels → Bring them to the counter → Take your money → Buy another oven. Vezetés: arany fénycsík a padlón a célig, ugráló nyíl a cél felett, chef buborék fent 2–4 szóval és SKIP gombbal (a nyíl marad).
- **Javított vezetés (2026-11-15):** a cél pulzáló arany körvonalat (Highlight), fényoszlopot és lüktető gyűrűt kap a padlón + nagy ugráló nyíl; képernyőszéli mutató távolsággal, ha a cél nincs a képen; "Nice!" / "Great!" minden teljesített lépés után (szikrák + hang); a buborékban lépés-pöttyök (●●●○○) és mini ábra (pl. sütő + sütő = jobb sütő). A repülő kamera rögtön a betöltés után jön, a tutorial megvárja (Remotes.TutorialIntroDone, max 25 mp).
- **2–10. perc:** ajándék chef ~3. percnél ("FREE" a +1 Chef padon), "Wake him up!", amikor először elalszik egy chef; az első event fixen a Panírvihar az 5. percben; ingyen tojás ~7. percnél (az 1. tojás "Open (FREE)").
- **HUD gombok a fő lépések után** (döntés 2026-11-16, a 2026-11-15-i haladás szerinti helyett): a vezetett fő lépések alatt egy menü gomb sem látszik (a Premium/VIP napi ajándék sem jön ilyenkor, így nem hoz elő aura ticketet és nem rontja el a pontosan 2 sütős kezdőpénzt); a fő lépések végén (vagy SKIP után) mind egyszerre megjelenik "pop" animációval, hanggal, a chef bemutatja ("New buttons unlocked!"). A visszatérő játékos mindent lát. Újrabelépéskor a beragadt "Wake him up!" lépés visszaáll szabad játékra.
- **Repülő kamera** a telek felett az első belépéskor (2 mp), a **vásárolt sütő leesik az égből** (porfelhő + hang; merge-nél nem).
- A tutorial 10 perc után kész (ha az egyszeri lépések megvoltak), 15 perc után mindenképp. A régi mentéseknél (már van haladás) kész; Studióban `Config.Tutorial.StudioEnabled`.
- **SKIP TUTORIAL** gomb a buborékban (két koppintás: "SURE?"): az egész tutorialt átugorja, minden HUD gomb megjelenik (döntés 2026-11-15, a lépésenkénti buborék-elrejtés helyett).
- **Csak angol szöveg** (döntés 2026-11-15).
- Még nincs: Quest panel (9. perc) – a 8. fejezettel.

### Voxel sütők és tojások (2026-12-13) – ✅ Studióban tesztelve
- A schnitzeleket és ritkaságaikat Balázs készítette (a fő place-ben élnek); a **15 sütőt** (Voxel biblia 7.2) és az **5 tojást** mi csináltuk.
- **Generátor:** `tools/voxel/` (sima Python, csomag nélkül): `vox.py` (paletta, voxel modell, greedy meshing, GLB + paletta PNG), `eggs.py`, `ovens.py` (a modellek kódból), `build.py` (`python tools/voxel/build.py all` → `assets/models/eggs.glb`, `ovens.glb` + manifest), `render_preview.py` (Blender előnézet), `export_luau.py` (→ `Config/VoxelModels.luau`).
- **Szabályok:** 1 közös paletta textúra (`T_Palette_Voxel.png`, 256×256), flat shading, sötétebb alj/él, világosabb tető; a világító részek (`!` kód) külön Neon mesh, az üveg (`~` kód) külön átlátszó mesh. Sütő: 0,15 stud/voxel (32 voxel = 4,8 stud, max 6 stud széles), tojás: 0,2 stud/voxel. Mesh-enként 1,8–5,6 ezer háromszög.
- **Feltöltés:** Open Cloud (YouCsabiYou fiók), a paletta Image, a két GLB Model asset; a mesh ID-k és a részek eltolása `assets/models/roblox_ids.json`-ban (Studióból kiolvasva). A Roblox importer a modell elejét a mesh −Z oldalára forgatja.
- **Játékban:** `Shared/VoxelModel.luau` futásidőben rakja össze (`AssetService:CreateMeshPartAsync`, mesh-enként egyszer, utána klón), így git-tel megy át a fő place-be is, nem kell a place-be menteni semmit. A sütő/tojás egy tartó Part (ütköző, feliratok, promptok), méret = a modell befoglaló doboza; amíg tölt (vagy ha nem sikerül), a régi színes helyőrző látszik. A szerver induláskor előtölti a sütőket.
- A tér tojásai lassan forognak, a Lv14 klopfolója lebegve pörög (`Controllers/VoxelSpinController.luau`, csak kliens). A Golden Egg (Robux tojás) modellje is kész (`Egg_05_Golden`), de még nincs a világban.
- **Fő place:** ha más fiók vagy csoport a tulajdonosa, a meshek betöltéséhez jogosultság kellhet; ilyenkor az ottani tulajdonos töltse fel újra a GLB-ket, és frissítse a `roblox_ids.json`-t (lásd `export_luau.py`).

### Voxel telek elemek (2026-12-13) – ✅ Studióban tesztelve
- **Modellek** (`tools/voxel/plot.py`, Voxel biblia 9–10.): futószalag (egyenes 4 stud, vég motorházzal, középső csomópont, csúszda vég), gyűjtőtálca (10 × 7, sütőpapírral), sütő slot talapzat (sárga-fekete szegély), Merge Pad (mályva, neon perem, "MERGE" felirat, keresztbe tett klopfolók), rálépős gomb (szürke foglalat + párna), pénz raklap (Cash pad), Drop Off asztal (kockás abrosz, alul polc tányérokkal és citromos ládával). A méretek a `Config.Plot`-hoz igazodnak.
- **Paletta:** új színek a végére (pénzzöld J01–J03, mályva O01–O03), a paletta újra fel lett töltve (a régi cellák nem mozdultak).
- **Bekötés (`PlotBuilder`):** a szürke dobozok maradnak ütközőnek és a feliratok gazdájának, a modell rájuk kerül (`VoxelModel.attach`). A futószalag 25 elemből áll (`VoxelModel.create`). A gombok párnája (`Tint` rész) a pad színét és anyagát követi, így a Next Generation gomb továbbra is sárga neonra vált. A 7 × 7 és 8 × 8 gombok arányosan nagyobbak. A zárolt slotok rejtve (`VoxelModel.setVisible`). Az asztal a padlón áll, a lapja maradt az ütköző (a halom ugyanott van).
- **Szalag nyilak:** félátlátszó fehér nyíl textúra a gumiszalagon, a kliens görgeti a szalag sebességével (`Controllers/ConveyorScrollController.luau`). A Top lapon a textúra a Part −X irányába mutat, ezt Studióban mértük.
- Még hátra (biblia): díszletek (klopfoló, fakanál, szakácssapka, tányér, citrom, menütábla, olajos hordó, morzsás zsák), 23 pet / chef.

### Pult fokozatok és telek kinézet (2026-12-13) – ✅ Studióban tesztelve
- **Pult (`tools/voxel/counters.py`, Voxel biblia 8.):** 5 fokozat, mindegyik 16 stud széles, kétoldalas felirattal (a vevők és a játékos is olvassa): 1. fa stand piros-fehér ponyvával, 2. rózsaszín büfé kioszk felhajtott ablakokkal és sütővel, 3. bisztró téglával, zöld ponyvával, izzósorral és üveg vitrinnel, 4. bécsi kávéház sötét fával, márvány pulttal, csillárral, réz kávégéppel, 5. drive-in neon "DRIVE IN" felirattal és forgó óriás schnitzel táblával.
- **Szint → fokozat:** `Config.Sell.Counter.Stages = {1, 3, 6, 10, 15}`, `Formulas.counterStage(level)`. A biblia 1/10/25/50/100 szintjei a duplázódó XP mellett elérhetetlenek lettek volna (a 15. szint már kb. 1,6 millió eladott schnitzel). A szürke pult doboz marad ütközőnek, a modell szintlépéskor cserélődik (`PlotBuilder.setCounterStage`), a felirat és a szintlépés felugró szöveg a modell magasságához igazodik.
- **`VoxelModel.attach`:** másik modellel újrahívva lecseréli a régit (a régi addig látszik, amíg az új betöltődik), azonos modellel nem csinál semmit. Új opció: `keepHolder` (a tartó látszik tovább, pl. a tábla a keretben).
- **Telek:** pixel art textúrák (4×-es nagyítás, éles fugák): homokszínű kockás csempe a padlón morzsákkal, terrakotta csempe a sütő platform tetején, fehér metrócsempe piros sávval és acél peremmel a platform oldalfalain. Új modellek (`plot.py`): tulajdonos tábla oszlopon schnitzel képpel, fa keret a generáció táblának és a ritkaság táblának, zöld szőtt szőnyeg párnákkal a chef pihenőn. Kerítés nincs, hogy ne zárjon el utat.
- **Javítások playtest után:** (1) a sütő modellek nem jelentek meg, mert a sütő Part a telekre kerülés előtt kapja a modellt, és a csere-logika ezt kihagyta (`VoxelModel.attach` most szülő nélküli tartóval is épít). (2) A slot talapzat a platformba volt süllyesztve, csak 0,04 stud lógott ki, ami messziről / lapos szögből eltűnt vagy félig kilógónak látszott: most a platformon áll, a sütők 0,38 studdal feljebb, a talapzaton. (3) A voxel meshek `RenderFidelity = Precise`-szel töltődnek (az Automatic távolról szétszedte a vékony lapokat). (4) A gombok párnája nem Neon többé (túl rikító volt), a Next Generation gomb csak a színével jelzi, ha lehet váltani.

### A sziget – pálya a telkek körül (2026-12-14) – ✅ Studióban tesztelve
- **Kinézet:** rajzfilmes, izometrikus voxel sziget (referencia kép alapján): a völgyben a telkek és az utca, körben két szintes, csíkos sziklás teraszok (északon 10 / 26, délen 10 / 24 stud) faragott lépcsőkkel, vízesések és tavacskák, folyó fahíddal, nyugaton kerítéses **tojás farm** (ól, kút, szénabálák, tökök), keleten homokos strand stéggel, csónakkal, napernyőkkel. A szökőkút az utca közepén áll, a teraszokon schnitzel szobor és klopfoló szobor, szélmalom, házikók, piaci standok.
- **Színek:** a teraszok tetejére 29 virágos rét (2 studos pixel cellák, rétenként más színpár), a peremeken csomós virágszegély, virágzó bokrok, vegyes fák (kerek, almás, virágzó, őszi, nyír, fenyő, egy óriásfa). A fák nem lógnak egymásba, a lépcsők és ösvények előtt szabad sáv van.
- **Generátor:** `tools/island/` (Python + Blender): `layout.py` (méretek, helyek), `geo.py` (geometria, ütközés nyilvántartás), `ground.py` (talaj raszter, elhelyezési szabályok), `props.py` (kellék modellek), `make_island.py` (építés, Blender előnézet, GLB export + `assets/models/island.json` manifest), `check_clipping.py` (gyors ellenőrzés: semmi nem lóg egymásba, nem süllyed a talajba, nem lebeg, nem áll sziklafal tövében), `mesh_check.py` (pontos háromszög szintű ellenőrzés Blenderben), `export_luau.py` (→ `Config/IslandModels.luau`).
- **Méret:** 27 nagy darab + 38 kellék sablon (362 elhelyezés), összesen kb. 146 ezer háromszög, egyik mesh sem lépi át a 20 ezres határt. A paletta 146 színre bővült (I01–I31 sziget színek a végén, a régi cellák nem mozdultak), újra fel lett töltve.
- **Feltöltés:** egy GLB Model asset (`SchnitzelIsland`) + az új paletta; a mesh ID-k a `roblox_ids.json` `island` részében (Studióból kiolvasva).
- **Játékban (`Lib/IslandBuilder.luau`, a `PlotBuilder.buildWorld` hívja):** futásidőben, asset ID-kból épül (a fő place-be nem kell menteni semmit). A teraszok, lépcsők, híd, stég, farm, szökőkút pontos ütközőt kapnak, a fák törzse és a házak burok ütközőt, a virágok, fű, víz, ösvények nem ütköznek (és a kamerát sem takarják). Tenger lap, láthatatlan falak a part mentén, tartalék padló, amíg a talaj töltődik. A place `Baseplate`-je eltűnik (eltakarná a tengert), a `SpawnLocation` a szökőkút mellé kerül. A lámpák izzója Neon + fény, a szélmalom lapátjai forognak (`Controllers/IslandController.luau`, csak kliens).
- **Tojás tér:** a farmra költözött (`Config.Pets.Plaza`: közép −252, 0, 0, a tojások Z mentén sorban, kelet felé néznek), a tojások szalma fészekben ülnek, a VIP sáv mögöttük (`Config.Shop.Vip.Area`), az "Eggs" teleport elé visz.
- **Ellenőrizve:** betöltés kb. 8 mp; 7400 pontos sugár teszt: a járható felület 97%-a 0,1 studon belül a terv szerinti magasságban, a sziklák ütközője legfeljebb 2–3,5 studdal lóg ki a perem tetejénél; minden lépcső megmászható, a híd és az utca járható.

### Égbolt, tojás panel, skill fa, chef modell (2026-12-17)
- **Égbolt és fények:** `Config/Sky.luau` (skybox, Lighting, Atmosphere, színkorrekció, lámpák), a szerver `IslandBuilder.buildSky()` állítja be. Nincs dinamikus felhő.
- **Sziget betöltés:** a kész meshek az ütközőikkel a place-ben vannak (`ServerStorage.IslandCache`), így a sziget ~0,2 mp alatt áll össze (előtte 8–16 mp). Új sziget mesh feltöltése után Studióban, szerkesztő módban: `require(game.ServerScriptService.Server.Lib.IslandBuilder).bake()`, majd a place mentése. A gyorsítótár a place-ben van, nem a gitben.
- **Tojás panel:** egy közös kártya a tojás mellett (esélyek + a három nyitás gomb egy sorban), fix méret a világban (`EggOddsController`). A tojás neve, a tutorial nyíl és a VIP tábla is fix világbeli méretű.
- **Rebirth fa:** méhsejt skill fa teljes képernyőn (`UI/RebirthTree.luau`, elrendezés: `Config.Rebirth.Tree.Branches`); amíg nyitva van, a többi UI eltűnik. A mentés és a szerver nem változott.
- **Chef modell:** voxel figura öt meshből (`tools/voxel/chef.py`, `Chef_*` a `Config.VoxelModels`-ben), a `ChefController` a régi blokkos csontvázhoz igazítja. ⚠ A részek illesztése Studióban képen nem lett ellenőrizve, csak játékban szemre.
- **Dev VFX panel:** `V` billentyűvel elrejthető.
- **Schnitzel Pass:** az 1. szezon 2027-01-15-ig tart.

### Későbbre hagyva
- Lásd fent: "Ami még hiányzik a tervből" (2026-12-16, a teljes lista) és "Modellek – állapot".

---

*Utolsó frissítés: 2026-12-16*
