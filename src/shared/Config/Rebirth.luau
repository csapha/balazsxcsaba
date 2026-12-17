-- GDD 3.8: Rebirth. Követelmény: ennyi pénzt kell keresni az utolsó rebirth óta (Data.cycleEarned).
-- (A GDD eredetileg "X sütő megvásárlása" – a balance szimulátor szerint az elakad, ha minden slot Lv15,
--  ezért keresett pénz lett; döntés 2026-11-12. A generációk továbbra is vett sütőhöz kötöttek.)
-- Döntések (2026-11-12):
--   teljes újrakezdés (pénz, sütők, generáció, eladó, chefek, pult, készletek);
--   megmarad: rebirth szám, tokenek, slotok, Index, statisztikák;
--   az 1–3. rebirth +4 slotot ad (10 → 14 → 18 → 22, szimmetrikusan);
--   a tokenek most gyűlnek, a rebirth-fa később jön (3.13 után); skinek / világok később.
return table.freeze({
	-- az 1., 2., 3., 4. rebirth követelménye ($ keresett pénz); utána mindig az előző × RequirementGrowth
	-- (a balance szimulátorral hangolva: tools/sim/simulate.luau)
	-- (régi értékekkel) szimuláció csillagokkal (aktív játékos): Rebirth 1 ≈ 40 perc, Rebirth 2 ≈ 1:41 óra, Rebirth 5 ≈ 6:10 óra
	-- (GDD 4.3; korábban, csillagok nélkül: $1T / $300T / $1.2Qa / $2.8Qa)
	-- Playteszt 2026-12-13: a bevételhez igazított tojás árak után újrahangolva (sim 8 ó × 3: R1 53 p, R2 2:10 ó,
	-- R5 7:09 ó, max várakozás 10 perc után 2:53 p). Előtte: { 2e12, 6e14, 3e15, 8e15 }.
	Requirements = table.freeze({ 1.5e11, 1.5e13, 4e14, 2.5e15 }),
	RequirementGrowth = 1.6,

	-- pénzszorzó: x(1 + rebirthek száma) → 1. = x2, 2. = x3, 3. = x4, 4. = x5, utána +1 / rebirth

	SlotsPerRebirth = 4,
	SlotRebirths = 3, -- az első ennyi rebirth ad slotot

	-- extra max chef rebirth-ök után (GDD 3.8: 3. rebirth +1 max chef)
	ChefBonus = table.freeze({ [3] = 1 }),

	TokensPerRebirth = 1,

	-- Rebirth-fa (GDD 3.8): állandó perkek Rebirth Tokenért, szintenként TokenCost token.
	-- Döntés (2026-11-12): mind a négy csoport; a fa a Rebirth ablak külön fülén.
	Tree = table.freeze({
		TokenCost = 1,
		Order = table.freeze({ "Money", "StartMoney", "StartChefs", "StartGeneration", "OfflineTime", "OfflineRate" }),
		-- A fa nézete (Client/UI/RebirthTree, 2026-12-17): méhsejt, a közepén a Rebirth hatszög, onnan hat ág.
		-- Egy perk minden szintje külön hatszög az ágán (Money 1..5); a mentés nem változott (perk → szint).
		-- A lépések { dq, dr } axiális lépések a lapos tetejű hatszögrácson: { 0, -1 } fel, { 0, 1 } le,
		-- { 1, -1 } jobbra fel, { 1, 0 } jobbra le, { -1, 0 } balra fel, { -1, 1 } balra le. Az i. szint az
		-- előző hatszögtől a Steps[i] lépésre van (ha kevesebb lépés van, mint szint, az utolsó ismétlődik).
		Branches = table.freeze({
			Money = table.freeze({ { 1, -1 }, { 1, -1 }, { 1, 0 }, { 1, -1 }, { 1, 0 } }),
			OfflineTime = table.freeze({ { -1, 0 }, { -1, 0 }, { -1, 1 }, { -1, 0 }, { -1, 1 } }),
			StartMoney = table.freeze({ { 1, 0 } }),
			OfflineRate = table.freeze({ { -1, 1 } }),
			StartGeneration = table.freeze({ { 0, -1 } }),
			StartChefs = table.freeze({ { 0, 1 } }),
		}),
		Perks = table.freeze({
			Money = table.freeze({ Name = "Money", Description = "+10% money per level", Step = 0.10, Max = 5 }),
			StartMoney = table.freeze({ Name = "Start Money", Description = "x10 starting money after rebirth", Step = 10, Max = 3 }),
			StartChefs = table.freeze({ Name = "Start Chefs", Description = "+1 chef after rebirth", Step = 1, Max = 3 }),
			StartGeneration = table.freeze({ Name = "Start Generation", Description = "+1 oven generation after rebirth", Step = 1, Max = 2 }),
			OfflineTime = table.freeze({ Name = "Offline Time", Description = "+2 hours of offline earnings", Step = 2 * 60 * 60, Max = 5 }),
			OfflineRate = table.freeze({ Name = "Offline Rate", Description = "+10% offline earnings", Step = 0.10, Max = 3 }),
		}),
	}),

	-- A rebirth ablakban "hamarosan"-ként jelennek meg (a tényleges tartalom később jön)
	ComingSoon = table.freeze({
		[2] = "New plot skin",
		[4] = "New world: Vienna Café",
	}),
	WorldEvery = 5, -- minden 5. rebirth-nél új világ (hamarosan)
})
