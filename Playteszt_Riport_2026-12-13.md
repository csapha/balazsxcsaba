# Playteszt riport – 2026-12-13

Tesztelt verzió: `main` @ `5ea1429` (Csaba voxel sütők / tojások / pult fokozatok + UI frissítése).

**Hogyan teszteltem**
- A friss kódot Rojóval behúztam a Studióba. Minden szkript checksumja egyezett a lemezen lévővel.
- Studio play módban egy bot játszott helyettem: pontosan azokra a padekre lépett, mint egy új játékos (felvétel, leadás, pénz, vásárlás, merge, eladó, chef), a valódi $111 kezdőpénzről.
- Célzottan, a DevCommandon keresztül teszteltem:
  - a több darabos vásárlást és a Buy 100-at;
  - a generációváltást és a csillagokat;
  - a rebirth-öt;
  - a tojásnyitást és a petek esélyeit (100 000 dobás tojásonként);
  - a promptokat.
- A balance-ot a repó saját szimulátorával mértem (`tools/sim/simulate.luau`). Az alap futás 8 óra × 3 futás volt. Változatok:
  - pet nélkül;
  - sok tojással;
  - magasabb rebirth követelményekkel.

---

## 0. Javítások állapota (2026-12-13, 2. kör)

A developer productok kivételével minden pontot javítottam. Mindegyiket ellenőriztem a Studióban (play mód + DevCommand) és a szimulátorral.

| # | Mi | Állapot | Hol / hogyan |
|---|---|---|---|
| B1 | Gamepass / product ID-k | ⏸ **nem nyúltam hozzá** (kérésre) | Creator Hubon kell létrehozni, és beírni a `Config/Shop.luau`-ba |
| B2 | Gyors sütésnél elvesző sütések | ✅ | `OvenService.bakeTick`: az eltelt ciklusok mind megsülnek (ritkaságonként egy tételben, max 50 / tick). Teszt: 0,03 mp-es sütési idővel 10 mp alatt 305 sütés a várt 320-ból (a különbség a szalagon van). Előtte legfeljebb 100 lett volna. |
| B3 | Óriási tojás feliratok | ✅ | `PetService`: a felirat mérete `UDim2.new(3, 110, 2.2, 80)` (kis stud rész + fix pixel), a HUD-ot már nem takarja |
| B4 | Buy 100 nem merge-el a végén | ✅ | `OvenService.buy`: Auto Merge után még egy `mergeAll`. Teszt: 100 vétel után `7,6,3`, nincs pár. |
| B5 | Egymásra csúszó pad feliratok | ✅ | `Config/Plot.luau`: a chef padek lépcsőzve (Stack 6, Speed 8,5, Wake Boost 3,4), a Buy 15 / Buy 100 a ritkaság tábla alatt (2,6), a Collector / Drop Off felirat kisebb (7). A pad feliratok 85 studnál messzebbről nem látszanak. |
| B6 | Rebirth után rossz schnitzel modell | ✅ | `RebirthService.rebirth`: `state.levelMix = nil` |
| B7 | Túlbecsült bevétel nagy szerencsénél | ✅ | `Formulas.rarityValueMultiplier`: a dobás sorrendjében (a legritkábbtól) 1-nél levág |
| B8 | Csillag ár vs. lassú eladó | ✅ | Az ár marad (különben lassú eladóval a csillag szinte ingyen lenne). Helyette a Buy 100 gombon: „$3.069T · Upgrade Seller first!”, ha a sütők 1,5×-ét termelik annak, amit az eladó el tud adni (`Formulas.sellerBottleneck`). |
| B9 | `rbxassetid://203785492` hiba | ℹ️ nem a mi kódunk | A place-ben (szkriptek, képek, hangok, mesh-ek) sehol nincs. Mindig a karakter betöltésekor jön, valószínűleg a Studio teszt-avatar egyik eleme. |
| B10 | `lune` verzió | ✅ | `rokit install` lefutott, a `lune 0.11.1` megy |
| E1–E2 | A petek elszállították az economyt | ✅ | **Bevételhez igazodó tojás ár**: `max(alapár, IncomeSeconds × bevétel/mp)`; az IncomeSeconds tojásonként 20 / 40 / 90 / 180 (`Config/Pets.luau`, `Formulas.eggPrice`). A szerver ezzel számol, a kliens játékosonként írja ki a tojás feliratán és a promptokon. **Arany szorzó: 3 → 2.** |
| E3–E4 | Végjátéki fal, elfogyó tartalom | ✅ | **A csillag plafon rebirth-önként +1** (5 → 6 → … max 10): `Ovens.Stars.MaxPerRebirth / MaxCap`, `Formulas.maxStars`. A sütőn a csillagsor és a gomb (1/6) is követi. |
| E5 | Offline > online | ✅ | `Config/Offline.luau`: `MaxRate = 0.80`, `MaxSeconds = 16 óra` (a pass alapból így is x2-t ad: 30% → 60%) |
| E6 | Cash Vault 24 óra | ⏸ developer product, nem nyúltam hozzá | – |
| (E5) | Offline Claim x10 | ⏸ developer product, nem nyúltam hozzá | – |
| E7 | Az eladó a szűk keresztmetszet | ✅ | Eladás: szintenként legalább **+2 db/mp** (`Sell.LinearStep`; Lv10: 11 → 21 db/mp). Új tutorial lépés a „Buy another oven!” után: **„Sell faster! Upgrade the seller!”** (teszt: BuyMore → SellUpgrade → Free). |
| E8 | Grandma's Visit hatástalan Lv15-nél | ✅ | A max szintű sütő a +1 szint helyett **×2 értéket** süt (`Events.GrandmaVisit.MaxLevelValueMultiplier`), a leírás is frissült |
| E9 | Lv5 / első tojás gyorsabb a GDD-nél | ➖ szándékosan nem változtattam | A gyors eleje jó a megtartásnak. Javaslat: inkább a GDD célt kellene frissíteni. |
| – | Rebirth követelmények | ✅ újrahangolva | `{ 1.5e11, 1.5e13, 4e14, 2.5e15 }`, ×1,6 (lásd lent) |

A szimulátor is frissült: a bevételhez igazodó tojás árral és a csillag plafonnal számol, és van új `--many-eggs` kapcsoló.

### Szimuláció a javítások után (8 óra × 3, aktív játékos, medián)

| Mérföldkő | Előtte | **Utána** | Pet nélkül (utána) | GDD cél |
|---|---|---|---|---|
| Első chef | 3:20 | 3:09 | 3:09 | 3–4 perc ✅ |
| Első tojás | 5:58 | 5:44 | – | 8–10 perc ⚠️ (E9) |
| Gen2 | 15:26 | 20:17 | 21:40 | 15–20 perc ✅ |
| Lv15 sütő | 27:24 | 51:59 | 1:04 ó | – |
| **Rebirth 1** | 37 perc | **53 perc** | 1:05 ó | 40–60 perc ✅ |
| **Rebirth 2** | 1:20 ó | **2:10 ó** | 2:46 ó | 100–140 perc ✅ |
| **Rebirth 5** | 5:27 ó (2/3) | **7:09 ó (3/3)** | nem éri el | 6–8 óra ✅ |
| **Leghosszabb várakozás 10 perc után** | 12 perc | **2:53 perc** | 8:54 perc | max ~5 perc ✅ |
| Bevétel 8 óránál, petek vs. pet nélkül | ~3000× | **~11×** | – | – |

A petek így is sokat számítanak, de már nem ők döntenek el mindent. Pet nélkül is végig lehet menni a játékon, csak lassabban.

Futtatás (a configban már ezek az értékek vannak):

```powershell
lune run tools/sim/simulate.luau -- 8 3 --gaps
```

---

## 1. Bugok

### Kritikus (kiadás előtt kell)

**B1. Élesben egyetlen Robux vásárlás sem működik.**
- Mi a gond:
  - `src/shared/Config/Shop.luau`: mind a 11 gamepass `GamePassId = 0`, és mind a 41 termék, akció és skin `ProductId = 0`.
  - Studióban ilyenkor a gomb ingyen odaadja a passt. Ez teszteléshez jó; a playtesten a bot véletlenül rálépett az Auto Collect padre, és megkapta.
  - Élesben viszont semmi nem történik, tehát nincs bevétel.
- Szintén kitöltendő:
  - `Shop.Group.GroupId = 0`: így a csoport bónusz nem él;
  - `Shop.LaunchSale.EndsAt = 0`.
- Javítás: létrehozni a gamepassokat és a developer productokat a Creator Hubon, és beírni az ID-kat.

### Közepes

**B2. A nagyon gyors sütésnél elveszik a sebességbónusz egy része.**
- Hol: `OvenService.luau:443`.
- Mi a gond:
  - A szerver 0,1 mp-enként nézi a sütőket, és ha a ciklus előrelépett, *egy* sütést ad (`cycle > last`). Akkor is egyet, ha közben 2–3 ciklus telt el.
  - Ha a sütési idő 0,1 mp alá megy, a többlet sebesség elvész. Ez akkor fordul elő, ha a játékosnak arany Phoenix vagy Calf pete van, plusz x2 Baking passa és x2 Baking boostja; ilyenkor akár 0,04 mp is lehet.
  - A bevétel-becslés (`incomePerSecond`, offline kereset, csillag ár) közben a teljes sebességgel számol. A fizető játékosnak így a csillag drágább, és kevesebbet kap, mint amit a UI mutat.
- Javítás: `cycle - last` darab sütést számolni egyszerre (darab és érték × n, egy ritkaság-dobással vagy n dobással).

**B3. A tojások feliratai közelről óriásiak, és eltakarják a felső HUD-ot.**
- Hol: `PetService.luau:351`.
- Mi a gond:
  - A tojás feletti „név / ár / esélyek” BillboardGui 9 × 6,5 stud méretű (`UDim2.fromScale`).
  - A tojást csak 10 studon belülről lehet kinyitni, ezért nyitáskor a kamera mindig közel van. Ilyenkor a „Golden Mallet Phoenix 5%” stb. szöveg a képernyő teljes felső részét kitakarja, a My Plot / Eggs gombokat és az event időzítőt is (képernyőképpel ellenőrizve).
- Javítás:
  - fix pixel méret (`UDim2.fromOffset`), vagy
  - közelről kisebb (`DistanceLowerLimit` / `DistanceStep`), vagy
  - a feliratot magasabbra tenni és a sorokat ritkítani.

### Kicsi

**B4. A „Buy 100 (Auto Merge)” a végén nem merge-el.**
- Hol: `OvenService.buy`.
- Mi a gond:
  - Csak akkor merge-el, amikor megtelik a sor. 100 vétel után ez maradt:
    ```
    [7,5,4,1,1,1,1,1,1,1,3,1]
    ```
  - Ebben 7 Lv1 sütő áll összevonás nélkül, pedig a gomb neve Auto Merge.
- Javítás: `autoMerge` esetén a ciklus után még egy `mergeAll`.

**B5. A pad feliratok egymásra csúsznak.**
- Hol fordul elő:
  - A „Stack 3→4” és a „Speed +0%→+3%” chef-fejlesztés feliratai egymásba lógnak.
  - A „Buy 15” / „Buy 100” felirat rálóg a ritkaság táblára.
  - A „Collector” és a „Drop Off” felirat közelről nagyon nagy.
- Javítás: a szomszédos padek feliratait eltolni vagy kisebbre venni. Esetleg `MaxDistance`, hogy messziről ne torlódjanak.

**B6. Rebirth után a schnitzel-modellek szint-összetétele nem nullázódik.**
- Hol: `RebirthService.rebirth`. Ez a mi múltkori kódunk (LevelMix).
- Mi a gond:
  - A `state.levelMix` (a tálca, a fej feletti torony és a pult modelljeinek szintje) megmarad a rebirth után.
  - Az első felvétel / leadás után ezért rövid ideig még Lv15 modellek látszanak a Lv1-es schnitzelek helyett.
- Javítás: a rebirth-ben `state.levelMix = nil`.

**B7. Nagyon nagy szerencsénél túlbecsült bevétel.**
- Hol: `Formulas.rarityValueMultiplier`, `Formulas.luau:76`.
- Mi a gond:
  - A ritka esélyek összegét nem vágja 1-re. Kb. 28× szerencse felett (arany Lemon Dragon petek + Lucky pass + Luck boost) a ritkaságok összesen 100% fölé mennek.
  - A valódi dobás ilyenkor levágja őket, a várható érték viszont nem. A csillag ár és a bevétel-becslés így kb. 30–40%-kal túl magas.
- Javítás: a kumulált esélyt a dobás sorrendjében (a legritkábbtól) 1-nél levágni.

**B8. A csillag ára nem veszi figyelembe az eladó plafonját.**
- Hol: `Formulas.starPrice`.
- Mi a gond:
  - Az ár a sütők elméleti termeléséből jön, az `incomePerSecond` viszont az eladási sebességgel korlátoz.
  - Teszt: 14 Lv15 sütő, Lv0 eladó. Az első csillag $48B, a tényleges bevétel $51K/mp.
  - A Buy 100 ilyenkor is csillagot vesz (az elköltött pénz a sütőkbe megy), nem jelzi, hogy az eladó a szűk keresztmetszet.
- Javítás: a csillag árban is a `min(termelés, eladási plafon)` legyen. Vagy a Buy 100 előbb jelezze a bottlenecket.

**B9. Ismeretlen asset hiba a konzolban.**
- A `rbxassetid://203785492` minden indításkor 6× „Asset type does not match” hibát dob.
- Nem a mi kódunkban van (se a `src`-ben, se a place-ben nem találtam). Valószínűleg egy package (TopbarPlus?) alapértelmezett képe. Ártalmatlan, de zajos.

**B10. Szimulátor eszköz: a `lune` verziója nem egyezik.**
- A `rokit.toml` a `lune 0.11.1`-et kéri, telepítve csak a 0.11.0 van. A `lune run tools/sim/simulate.luau` emiatt egy félrevezető „A rendszer nem találja a megadott elérési utat” hibával áll le.
- Javítás:
  ```powershell
  rokit install
  ```

### Ellenőrizve, rendben van

- Tutorial lépések:
  - Buy → Merge → Pickup → Deposit → Collect → BuyMore → ajándék chef 3 percnél.
- Vásárlás:
  - A „Buy 3/5” sosem költ többet, mint ami van (2 sütőnyi pénzzel pontosan 2-t vesz).
- Generációváltás:
  - Az alapszint alatti sütők felfejlődnek, a generáción belüli ár újraindul.
- Rebirth:
  - Teljes nullázás, ×2 szorzó, +1 token, 10 → 14 slot.
  - Csak Studióban: a kezdőpénz `StudioStartMoney` (1 milliárd), ez szándékos.
- Csillagok:
  - A Buy 100 a legkevesebb csillagú sütőre vesz.
- Tojások:
  - Az esélyek pontosak (100 000 dobással ellenőrizve).
  - A nyitás levonja az árat, és a 0,6 mp-es cooldown működik.
  - A saját „Open / Open 3 / Fast Open” kártyák megjelennek.
- Kódok:
  - Játékosonként egyszer válthatók be.
- Event schnitzelek:
  - A Breadcrumb Storm alatt rendben hullanak.
- Konzol:
  - Új hiba nem jött a játék kódjából (csak a B9 és a Studio DataStore üzenetek).

---

## 2. Economy / balance

### Szimuláció – mostani értékek (aktív, „okos” játékos, medián)

| Mérföldkő | Mért | GDD cél |
|---|---|---|
| Első chef | 3:20 | 3–4 perc ✅ |
| Lv5 sütő | 2:58 | 6–8 perc ⚠️ gyors |
| Első tojás | 5:58 | 8–10 perc ⚠️ gyors |
| Gen2 | 15:26 | 15–20 perc ✅ |
| Lv15 sütő | 27:24 | – |
| **Rebirth 1** | **37 perc** | 40–60 perc ⚠️ |
| **Rebirth 2** | **1:20 óra** | 100–140 perc ❌ gyors |
| **Rebirth 5** | **5:27 óra** (csak 2/3 futás érte el) | 6–8 óra ⚠️ |
| Leghosszabb várakozás 10 perc után | **12 perc** | max ~5 perc ❌ |

### E1. Az egész economy a peteken múlik (a legnagyobb gond)

Ugyanez a szimuláció **pet nélkül**:

| | Petekkel (6 tojás / fajta) | Pet nélkül |
|---|---|---|
| Bevétel 1 óránál | $182B/mp | $59M/mp (**~3000× kevesebb**) |
| Rebirth 1 | 37 perc | **1:42 óra** |
| Rebirth 8 óra alatt | 5 | **1** |
| Leghosszabb várakozás | 12 perc | **38 perc** |

A pet bónuszok (pénz, sütési sebesség, szerencse) összeadódnak és egymást erősítik. Aki nem nyit tojást (vagy nem tudja, hogy kell), gyakorlatilag elakad. Aki sokat nyit, elszáll.

**E2. A tojások ára fix, a bevétel exponenciális.**

| Tojás | Ár | Ennyi mp bevétel 30 percnél | 1 óránál |
|---|---|---|---|
| Breadcrumb | $100K | ~0 | ~0 |
| Grandma's Golden | $10B | 7,5 mp | **0,05 mp** |

Kb. 45 perc után a tojások gyakorlatilag ingyen vannak. A 0,6 mp-es cooldownnal percenként ~100 tojás nyitható. A szimulátor tojásfajtánként csak 6-ot nyit, és **arany peteket egyáltalán nem modellez**, a valódi játékban ezért a fenti is optimista.

Az arany pet (5 azonos → 1, ×3 bónusz) a valóságban a következőt jelenti:
- 3 arany Grandma's Cat: **+2700% pénz (×28)**;
- arany Phoenix: +750% sütési sebesség (ez a B2-be is beleütközik).

Javaslatok, egyet vagy többet:
1. A tojás ára skálázódjon a bevétellel, mint az aura dobásé: `max(alapár, X mp bevétel)`. Vagy jöjjön új, drágább tojás minden rebirth-nél.
2. A pet pénzbónusz ne simán összeadódjon. Például a legjobb pet 100%, a 2. 50%, a 3. 25%. Vagy csökkenjen a Legendary értékek nagysága (3.0 → 1.0).
3. Az arany szorzó ×3 helyett ×2, vagy 5 helyett 10 pet kelljen hozzá.
4. A balance-t érdemes a pet nélküli és a petes játékos közé hangolni: a tutorialban az ingyen tojás jó, de a 2–3. tojásra is tereljük rá a játékost.

### E3. A sütő-létra 27 perc alatt elfogy

A Lv15 sütő 27 percnél megvan, utána csak csillag és eladó fejlesztés jön. 5 rebirth-nél ez 5× ugyanaz a 27 perc, ami ismétlődőnek fog tűnni.

Javaslat: minden rebirth adjon valami újat:
- új világ vagy skin (már tervben van, „hamarosan”);
- új generáció / Lv16+ sütő;
- új tojás.

### E4. Végjáték fal

A 4–5. rebirth után (≈5 óra) mind a 22 slot 5★ Lv15, és csak az eladó fejlesztése vehető, 4–12 perces várakozásokkal.
- A 6. rebirth követelménye 8e15 × 1,6 = 1,28e16. $1,7T/mp mellett ez **~2 óra** új tartalom nélkül.
- Javaslat:
  - a `RequirementGrowth` ne legyen 1,6, vagy
  - jöjjön új tartalom (lásd E3), vagy
  - a csillagok max száma nőjön a rebirth-ökkel (5 → 6 → 7).

### E5. Az offline kereset meghaladhatja az online-t

- Számítás: a 0,30 alap + 0,30 (OfflineRate perk 3 szint) = 0,6, ×2 az Offline gamepasszal = **120% az online bevétel**.
- Időtartam: legfeljebb **22 óra** (2 h + 10 h perk + 10 h pass).
- Az „Offline Claim x10” termékkel ez **12×** a teljes online bevétel 22 órára.
- Javaslat:
  - az arány legfeljebb 0,6–0,8 legyen (a pass is ezen belül);
  - az x10 legyen x3;
  - a max idő 12 óránál ne nőjön tovább.

### E6. Cash termékek vs. exponenciális bevétel

A Cash Vault (24 óra bevétel, R$249) a 2. rebirth után dollárban hatalmas: azonnal minden csillag megvehető, a 2–3 órás tartalom kimarad. Ez nem feltétlen baj (pay-to-skip), de:
- a `cycleEarned` (rebirth követelmény) helyesen nem számolja a vett pénzt;
- a csillagok és az eladó viszont rögtön elfogynak.

Javaslat: a 24 órás csomag legyen 4–6 óra, vagy legyen „következő rebirth 25%-a” típusú.

### E7. Kezdő játékos: az eladó a szűk keresztmetszet

- A bot-teszt 6. percében 195 schnitzel várt a pultnál, 4 db/mp eladás mellett.
- Ok: a sütő szintenként 2× darabot ad, az eladó viszont az elején szintenként csak +1 db/mp-et (`max(1+szint, 1.25^szint)`).
- A piros „!” jelzi ezt, de új játékosnak nem egyértelmű.
- Javaslat:
  - a tutorialban legyen egy „Upgrade the seller!” lépés is, vagy
  - az eladó fejlesztés eleje legyen meredekebb (pl. +2 db/mp szintenként az első 10 szinten).

### E8. A „Grandma's Visit” event végjátékban nem csinál semmit

A +1 szint Lv15-nél le van vágva (`math.min(..., maxLevel)`), így ha minden sütő Lv15, az event hatástalan. Javaslat: Lv15-nél adjon ×2 értéket vagy +1 ideiglenes csillagot.

### E9. Apróság: a GDD célok eleje

A Lv5 sütő (2:58 vs. 6–8 perc) és az első tojás (5:58 vs. 8–10 perc) gyorsabb a GDD-nél, de ez inkább jó. Vagy a cél frissítendő, vagy az első sütők árát kell emelni (`PriceScale` 10 → 8).

### Hangolási próba: magasabb rebirth követelmények

> **Elavult (2. kör):** ez még a régi, fix tojás árakkal készült. A bevételhez igazodó tojás ár után a bevétel jóval kisebb, ezért a követelményeket végül *csökkenteni* kellett: `{ 1.5e11, 1.5e13, 4e14, 2.5e15 }`. Lásd a 0. fejezetet.

Két változatot futtattam (8 óra × 3 futás, minden más változatlan):

| `Rebirth.Requirements` / `RequirementGrowth` | Rebirth 1 | Rebirth 2 | Rebirth 5 | Leghosszabb várakozás |
|---|---|---|---|---|
| **Most:** 2e12, 6e14, 3e15, 8e15 / 1,6 | 37 perc | 1:20 ó | 5:27 ó | 12 perc |
| A: 5e12, 2e15, 1e16, 3e16 / 1,6 | 40 perc | 2:26 ó ❌ | nem éri el | 35 perc ❌ |
| **B: 3e12, 1,2e15, 5e15, 1,2e16 / 1,4** | 39 perc | **1:53 ó ✅** | **7:43 ó ✅** (1/3) | 16 perc |

Javaslat: a **B** értékek. Ezekkel a rebirth mérföldkövek a GDD céljain belül vannak.

A végjátéki várakozás viszont csak követelmény-hangolással nem javul: ehhez új tartalom kell (E3, E4). A szimuláció a peteket a mostani módon kezeli, tehát az E2 javítása után újra kell hangolni.

Futtatás:

```powershell
lune run tools/sim/simulate.luau -- 8 3 "Rebirth.Requirements=3e12,1.2e15,5e15,1.2e16" "Rebirth.RequirementGrowth=1.4"
```

---

## 3. Prioritási sorrend (javaslat)

1. **B1** – gamepass / product ID-k (enélkül nincs bevétel).
2. **E1 + E2** – pet balance (tojás ár skálázás + arany szorzó). Ez dönti el, hogy működik-e az egész economy.
3. **B2, B3** – sütési sebesség plafon, tojás feliratok.
4. **E5** – offline plafon (könnyű, config).
5. **Rebirth követelmények (B változat)**, majd újraszimulálás.
6. **E3 / E4** – új tartalom a végjátékra (új tojás, Lv16+, csillag plafon növelés).
7. A többi apróság (B4–B10, E6–E9).
