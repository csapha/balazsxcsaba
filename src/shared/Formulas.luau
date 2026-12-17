-- GDD 4.1: ár / termelés képletek. A kliens is látja (megjelenítéshez).
local Config = require(script.Parent.Config)

local Ovens = Config.Ovens
local Sell = Config.Sell
local PlotConfig = Config.Plot

local Formulas = {}

-- Sütő ára, ha eddig `bought` darabot vettél (az aktuális generációban).
-- Sütő ára a `generation`-ben, ha abban a generációban eddig `bought` darabot vettél (GDD 4.1).
-- ár = alapár_gen × PriceGrowth^n × (1 + n / PriceScale)^PricePower
-- (PricePower = 0 → csak az exponenciális rész, a GDD 4.1 eredeti képlete)
function Formulas.ovenPrice(generation: number, bought: number): number
	local base = Ovens.BasePrice * Ovens.GenerationPriceGrowth ^ (generation - 1)
	local polynomial = (1 + bought / Ovens.PriceScale) ^ Ovens.PricePower
	return math.floor(base * Ovens.PriceGrowth ^ bought * polynomial + 0.5)
end

-- `count` darab sütő összára egymás után (GDD 4.1: "Vegyél 15/100" összeg = Σ ár).
function Formulas.ovenPriceSum(generation: number, bought: number, count: number): number
	local total = 0
	for i = 0, count - 1 do
		total += Formulas.ovenPrice(generation, bought + i)
	end
	return total
end

-- GDD 3.7: a generáció alapszintje (a "Vegyél" gombok ilyen szintű sütőt adnak).
function Formulas.generationLevel(generation: number): number
	return generation
end

function Formulas.maxGeneration(): number
	return #Ovens.GenerationThresholds + 1
end

-- A következő generációhoz szükséges összes vett sütő (nil, ha már a maximumon vagy).
function Formulas.nextGenerationThreshold(generation: number): number?
	return Ovens.GenerationThresholds[generation]
end

-- Egy Lv(level) sütés ennyi darab schnitzelt ad.
function Formulas.schnitzelUnits(level: number): number
	return math.max(1, math.floor(Ovens.UnitGrowth ^ (level - 1) + 0.5))
end

-- Egy "darab" a vendég rendelésében (Config.Play.Orders): a sütők átlagos sütésnyi darabszáma (min. 1).
function Formulas.pieceUnits(data: any): number
	local total, count = 0, 0
	for slot = 1, data.slots or #data.ovens do
		local level = data.ovens[slot] or 0
		if level > 0 then
			total += Formulas.schnitzelUnits(level)
			count += 1
		end
	end
	return if count > 0 then math.max(1, math.floor(total / count + 0.5)) else 1
end

-- Egy Lv(level) darab alapértéke $-ban (szorzók nélkül).
function Formulas.unitValue(level: number): number
	return Sell.UnitPrice * Ovens.ValueGrowth ^ (level - 1)
end

-- Egy Lv(level) sütés teljes értéke $-ban (darab × ár).
function Formulas.batchValue(level: number): number
	return Formulas.schnitzelUnits(level) * Formulas.unitValue(level)
end

-- Ritkaság-dobás egy sütésre (GDD 3.4). luck: esély-szorzó (gamepass, pet, boost – később),
-- a "Sima" kivételével minden esélyt szoroz. Visszaad: a ritkaság indexe a Config.Rarities.List-ben.
-- chanceMultipliers: ritkaságonkénti extra szorzó (pl. Arany Olaj event: { [3] = 5 }).
function Formulas.rollRarity(rng: Random, luck: number?, chanceMultipliers: { [number]: number }?): number
	local list = Config.Rarities.List
	local roll = rng:NextNumber()
	local accumulated = 0
	for index = #list, 2, -1 do
		local extra = if chanceMultipliers then chanceMultipliers[index] or 1 else 1
		accumulated += list[index].Chance * (luck or 1) * extra
		if roll < accumulated then
			return index
		end
	end
	return 1
end

-- A ritkaság-dobás várható érték-szorzója egy sütésre (Sima = 1×) az adott szerencsével.
-- Ugyanabban a sorrendben, mint a rollRarity (a legritkábbtól): nagy szerencsénél az esélyek összege 1 fölé
-- menne, de a dobás ott levágja – a gyakoribb ritkaságok csak a maradékot kapják.
function Formulas.rarityValueMultiplier(luck: number?): number
	local list = Config.Rarities.List
	local expected, rareChance = 0, 0
	for index = #list, 2, -1 do
		local chance = math.min(list[index].Chance * (luck or 1), math.max(0, 1 - rareChance))
		rareChance += chance
		expected += chance * list[index].UnitMult * list[index].ValueMult
	end
	return expected + math.max(0, 1 - rareChance)
end

-- Egy sütés darabszáma és értéke ritkasággal együtt.
function Formulas.bakeResult(level: number, rarityIndex: number): (number, number)
	local rarity = Config.Rarities.List[rarityIndex]
	local units = Formulas.schnitzelUnits(level) * rarity.UnitMult
	local value = units * Formulas.unitValue(level) * rarity.ValueMult
	return units, value
end

function Formulas.levelInfo(level: number)
	return Ovens.Levels[level]
end

function Formulas.maxLevel(): number
	return #Ovens.Levels
end

-- Sütési ciklus egy slotra a szerveridő alapján. A szerver és a kliens
-- ugyanezt számolja, így a progress bar és a szalag vizuál hálózat nélkül szinkronban van.
-- Visszaad: ciklus sorszáma, progress (0..1).
-- interval: sütési idő (mp), alapból Ovens.BakeInterval (pet bónusszal rövidebb, lásd bakeInterval).
function Formulas.bakeCycle(serverTime: number, slot: number, interval: number?): (number, number)
	local t = serverTime / (interval or Ovens.BakeInterval) + (slot - 1) / Ovens.MaxSlots
	local cycle = math.floor(t)
	return cycle, t - cycle
end

-- Eladás (db/mp) az eladási fejlesztés szintjén, mindig egész szám.
-- Szintenként legalább +1 db/mp, később +25% (amelyik a nagyobb): 1, 2, 3 ... 12, 14, 18, 22, 28 ...
function Formulas.sellRate(upgradeLevel: number): number
	return math.max(
		Sell.BaseRate + (Sell.LinearStep or 1) * upgradeLevel,
		math.floor(Sell.BaseRate * Sell.RateGrowth ^ upgradeLevel)
	)
end

function Formulas.sellUpgradePrice(upgradeLevel: number): number
	return math.floor(Sell.UpgradeBasePrice * Sell.UpgradePriceGrowth ^ upgradeLevel + 0.5)
end

-- Chef: a következő (+1) chef ára, ha már `count` chefed van (GDD 4.1).
function Formulas.chefHirePrice(count: number): number
	local chefs = Config.Chefs
	if count <= 0 then
		return chefs.FirstPrice
	end
	return math.floor(chefs.HireBase * chefs.HireGrowth ^ (count - 1) + 0.5)
end

-- Chef stat értéke a fejlesztési szinten (Stack / Speed / Stamina / AntiSleep).
function Formulas.chefStat(stat: string, level: number): number
	local s = Config.Chefs.Stats[stat]
	return math.min(s.Max, s.Start + s.Step * level)
end

-- Elérte-e a stat a maximumot (tovább nem fejleszthető).
function Formulas.chefStatMaxed(stat: string, level: number): boolean
	local s = Config.Chefs.Stats[stat]
	return s.Start + s.Step * level >= s.Max - 1e-9
end

function Formulas.chefStatPrice(stat: string, level: number): number
	local s = Config.Chefs.Stats[stat]
	return math.floor(s.PriceBase * s.PriceGrowth ^ level + 0.5)
end

-- GDD 3.9: tojás dobás – súlyozott véletlen pet a tojás listájából. Visszaad: pet id.
-- luck (opcionális, pl. VIP terület 1.1): a legelső (leggyakoribb) kivételével minden pet súlya ×luck.
function Formulas.rollEgg(rng: Random, eggIndex: number, luck: number?): string?
	local egg = if eggIndex == 0 then Config.Pets.RobuxEgg else Config.Pets.Eggs[eggIndex] -- 0: Golden Egg (Robux)
	if not egg then
		return nil
	end
	local function weight(index: number, entry: any): number
		return if index > 1 then entry[2] * (luck or 1) else entry[2]
	end
	local total = 0
	for index, entry in egg.Pets do
		total += weight(index, entry)
	end
	local roll = rng:NextNumber() * total
	for index, entry in egg.Pets do
		roll -= weight(index, entry)
		if roll < 0 then
			return entry[1]
		end
	end
	return egg.Pets[#egg.Pets][1]
end

-- GDD 6.2 VIP terület a Tojás téren (a tojások mögött): közép (világ) és méret (X, Z).
function Formulas.vipArea(): (Vector3, Vector2)
	local area = Config.Shop.Vip.Area
	return Config.Pets.Plaza.Center + area.Offset, area.Size
end

function Formulas.insideVipArea(position: Vector3): boolean
	local center, size = Formulas.vipArea()
	local offset = position - center
	return math.abs(offset.X) <= size.X / 2 and math.abs(offset.Z) <= size.Y / 2
end

-- Pult: ennyi XP kell a `level` → `level + 1` szintlépéshez.
function Formulas.counterXpNeeded(level: number): number
	local counter = Sell.Counter
	return math.floor(counter.XpBase * counter.XpGrowth ^ (level - 1) + 0.5)
end

-- A pult vizuális fokozata (1–5) a szintből (Config.Sell.Counter.Stages).
function Formulas.counterStage(level: number): number
	local stage = 1
	for i, from in Sell.Counter.Stages do
		if level >= from then
			stage = i
		end
	end
	return stage
end

-- Pult: tartós árbónusz a szintből (Lv1 = x1, Lv2 = x1.02 ...).
function Formulas.counterPriceMultiplier(level: number): number
	return 1 + Sell.Counter.PriceBonusPerLevel * (level - 1)
end

-- Pult: vendégsor hossza a szintből.
function Formulas.customerCount(level: number): number
	local counter = Sell.Counter
	return math.min(counter.MaxCustomers, counter.BaseCustomers + (level - 1) // counter.LevelsPerCustomer)
end

-- GDD 3.8: a következő (rebirths + 1.) rebirth követelménye: ennyi pénzt kell keresni az utolsó rebirth óta.
function Formulas.rebirthRequirement(rebirths: number): number
	local list = Config.Rebirth.Requirements
	local index = rebirths + 1
	if index <= #list then
		return list[index]
	end
	return list[#list] * Config.Rebirth.RequirementGrowth ^ (index - #list)
end

-- Rebirth pénzszorzó: x(1 + rebirthek száma).
function Formulas.rebirthMultiplier(rebirths: number): number
	return 1 + rebirths
end

-- Feloldott sütő slotok a rebirthek számából.
function Formulas.rebirthSlots(rebirths: number): number
	local rebirth = Config.Rebirth
	return math.min(
		Ovens.MaxSlots,
		Ovens.StartSlots + rebirth.SlotsPerRebirth * math.min(rebirths, rebirth.SlotRebirths)
	)
end

-- GDD 6.2: van-e a játékosnak ilyen gamepassa (data.passes, a ShopService tölti).
function Formulas.hasPass(data: any, key: string): boolean
	local passes = data and data.passes
	return passes ~= nil and passes[key] == true
end

-- GDD 6.3: időszakos boost hátralévő ideje (mp, 0 = nem aktív). now: os.time().
function Formulas.boostRemaining(data: any, key: string, now: number?): number
	local boosts = data and data.timedBoosts
	local expires = if boosts then boosts[key] else nil
	if not expires then
		return 0
	end
	return math.max(0, expires - (now or os.time()))
end

function Formulas.boostActive(data: any, key: string, now: number?): boolean
	return Formulas.boostRemaining(data, key, now) > 0
end

-- A Shop pénzszorzója: x2 Money pass, VIP, x2 Money boost.
function Formulas.shopMoneyMultiplier(data: any): number
	local shop = Config.Shop
	local multiplier = 1
	if Formulas.hasPass(data, "DoubleMoney") then
		multiplier *= shop.PassEffects.DoubleMoney
	end
	if Formulas.hasPass(data, "VIP") then
		multiplier *= shop.PassEffects.VIP
	end
	if Formulas.boostActive(data, "Money") then
		multiplier *= shop.BoostEffects.Money
	end
	-- GDD 6.4: csoporttagoknak +10%
	if data and data.shop and data.shop.inGroup then
		multiplier *= 1 + shop.Group.MoneyBonus
	end
	return multiplier
end

-- Rebirth Skip (döntés 2026-11-15): az aktuális lépcső terméke (a következő rebirth sorszáma szerint),
-- és hogy most vehető-e (a követelmény legalább MinProgress része megvan).
function Formulas.rebirthSkipProduct(rebirths: number): string
	local upcoming = rebirths + 1
	for _, tier in Config.Shop.RebirthSkip.Tiers do
		if upcoming <= tier.UpTo then
			return tier.Product
		end
	end
	return Config.Shop.RebirthSkip.Tiers[#Config.Shop.RebirthSkip.Tiers].Product
end

function Formulas.rebirthSkipReady(data: any): boolean
	local progress = data.cycleEarned / Formulas.rebirthRequirement(data.rebirths)
	return progress >= Config.Shop.RebirthSkip.MinProgress
end

-- Max chefek száma (alap + rebirth bónuszok + "+2 Chef Slots" gamepass).
function Formulas.maxChefs(rebirths: number, data: any?): number
	local max = Config.Chefs.MaxChefs
	for required, bonus in Config.Rebirth.ChefBonus do
		if rebirths >= required then
			max += bonus
		end
	end
	if Formulas.hasPass(data, "ChefSlots") then
		max += Config.Shop.PassEffects.ChefSlots
	end
	return max
end

-- Aktív pet helyek ("+1 Pet Slot" gamepass).
function Formulas.petSlots(data: any): number
	local slots = Config.Pets.ActiveSlots
	if Formulas.hasPass(data, "PetSlot") then
		slots += Config.Shop.PassEffects.PetSlot
	end
	return slots
end

-- A chefek nem alszanak el (Tireless Chefs gamepass vagy Chef Energy Drink boost).
function Formulas.chefsTireless(data: any): boolean
	return Formulas.hasPass(data, "TirelessChefs") or Formulas.boostActive(data, "ChefEnergy")
end

-- Ritkaság-szerencse (1 = alap): pet / aura bónusz × Lucky gamepass × x2 Luck boost.
function Formulas.luck(data: any): number
	local luck = 1 + Formulas.boosts(data).Luck
	if Formulas.hasPass(data, "Lucky") then
		luck *= Config.Shop.PassEffects.Lucky
	end
	if Formulas.boostActive(data, "Luck") then
		luck *= Config.Shop.BoostEffects.Luck
	end
	return luck
end

-- GDD 5.1: a Kezdőcsomag hátralévő ideje (mp, 0 = már nem vehető).
function Formulas.starterRemaining(data: any, now: number?): number
	local shop = data and data.shop
	if not shop or shop.starterBought or shop.firstJoin <= 0 then
		return 0
	end
	return math.max(0, shop.firstJoin + Config.Shop.StarterDays * 86400 - (now or os.time()))
end

-- GDD 5.1: a mai napi akció (UTC naponta vált) és a következő váltásig hátralévő mp.
function Formulas.dailyDeal(now: number?): (number, number)
	local t = now or os.time()
	local day = t // 86400
	local deals = Config.Shop.Deals
	return day % #deals + 1, (day + 1) * 86400 - t
end

-- Eladáskori pénzszorzó: pult szint × rebirth × pet / aura × rebirth-fa × Shop (gamepass, boost).
function Formulas.moneyMultiplier(data: any): number
	return Formulas.counterPriceMultiplier(data.counter.level)
		* Formulas.rebirthMultiplier(data.rebirths)
		* (1 + Formulas.boosts(data).Money)
		* (1 + Formulas.perkValue(data, "Money"))
		* Formulas.shopMoneyMultiplier(data)
end

-- GDD 3.11: Index pénzbónusz a teljesített kategóriákból (1 = nincs bónusz).
-- masks: kategóriánként a felfedezések bitmaszkja (a játékos IndexOvens / IndexRarities / IndexPets / IndexAuras attribútuma).
local INDEX_COUNTS = {
	Ovens = #Config.Ovens.Levels,
	Rarities = #Config.Rarities.List,
	Pets = #Config.Pets.Order,
	Auras = #Config.Auras.Order,
}
function Formulas.indexComplete(category: string, mask: number?): boolean
	return (mask or 0) == 2 ^ INDEX_COUNTS[category] - 1
end

function Formulas.indexMoneyBonus(masks: { [string]: number? }): number
	local bonus = 1
	for category, value in Config.Index.Bonuses do
		if Formulas.indexComplete(category, masks[category]) then
			bonus += value
		end
	end
	return bonus
end

-- GDD 8: Friend Boost pénzszorzó a szerveren lévő barátok számából (1 = nincs bónusz).
function Formulas.friendMoneyBonus(friends: number): number
	return 1 + math.min(friends * Config.Game.FriendBoostPerFriend, Config.Game.FriendBoostMax)
end

-- Rebirth-fa: egy perk teljes hatása (szint × lépés). A "StartMoney" szorzó: 10^szint.
function Formulas.perkLevel(data: any, perk: string): number
	local perks = data.rebirthPerks
	return if perks then perks[perk] or 0 else 0
end

function Formulas.perkValue(data: any, perk: string): number
	local definition = Config.Rebirth.Tree.Perks[perk]
	local level = Formulas.perkLevel(data, perk)
	if perk == "StartMoney" then
		return definition.Step ^ level
	end
	return definition.Step * level
end

-- GDD 3.13: offline arány és max idő (a rebirth-fával nő).
-- (+ "Offline x2 + 12h" gamepass: x2 arány, +10 óra)
function Formulas.offlineRate(data: any): number
	local rate = Config.Offline.BaseRate + Formulas.perkValue(data, "OfflineRate")
	if Formulas.hasPass(data, "OfflineBoost") then
		rate *= Config.Shop.PassEffects.OfflineRate
	end
	return math.min(rate, Config.Offline.MaxRate)
end

function Formulas.offlineMaxSeconds(data: any): number
	local seconds = Config.Offline.BaseMaxSeconds + Formulas.perkValue(data, "OfflineTime")
	if Formulas.hasPass(data, "OfflineBoost") then
		seconds += Config.Shop.PassEffects.OfflineExtraSeconds
	end
	return math.min(seconds, Config.Offline.MaxSeconds)
end

-- Offline kereset `seconds` távollét után: becsült bevétel × arány × min(idő, max). Visszaad: pénz, számolt mp.
function Formulas.offlineEarnings(data: any, seconds: number): (number, number)
	local counted = math.clamp(seconds, 0, Formulas.offlineMaxSeconds(data))
	return math.floor(Formulas.incomePerSecond(data) * Formulas.offlineRate(data) * counted), counted
end

-- GDD 3.9: az aktív petek bónuszai típusonként összeadva (0.25 = +25%). Az arany pet GoldenMultiplier-szeres.
function Formulas.petBonuses(data: any): { Money: number, BakeSpeed: number, Luck: number, ChefSpeed: number }
	local totals = { Money = 0, BakeSpeed = 0, Luck = 0, ChefSpeed = 0 }
	local pets = data.pets
	if not pets then
		return totals
	end
	local byUid = {}
	for _, pet in pets.inventory do
		byUid[pet.uid] = pet
	end
	for _, uid in pets.equipped do
		local pet = byUid[uid]
		local definition = pet and Config.Pets.List[pet.id]
		if definition then
			local multiplier = if pet.golden then Config.Pets.GoldenMultiplier else 1
			totals[definition.Bonus] += definition.Value * multiplier
		end
	end
	return totals
end

-- GDD 3.10: az aktív aura bónusza (típus, érték); szintenként × szint.
function Formulas.auraBonusValue(id: string, level: number): number
	local aura = Config.Auras.List[id]
	if not aura then
		return 0
	end
	return aura.Value * math.clamp(level, 1, Config.Auras.MaxLevel)
end

-- Az összes aktív bónusz (petek + aura) típusonként – ezt használja a játékmenet.
function Formulas.boosts(data: any): { Money: number, BakeSpeed: number, Luck: number, ChefSpeed: number }
	local totals = Formulas.petBonuses(data)
	local auras = data.auras
	if auras and auras.equipped ~= "" then
		local aura = Config.Auras.List[auras.equipped]
		local level = auras.owned[auras.equipped]
		if aura and level then
			totals[aura.Bonus] += Formulas.auraBonusValue(auras.equipped, level)
		end
	end
	return totals
end

-- GDD 3.10: súlyozott aura dobás. Visszaad: aura id.
function Formulas.rollAura(rng: Random): string
	local list = Config.Auras.List
	local total = 0
	for _, id in Config.Auras.Order do
		total += list[id].Chance
	end
	local roll = rng:NextNumber() * total
	for _, id in Config.Auras.Order do
		roll -= list[id].Chance
		if roll < 0 then
			return id
		end
	end
	return Config.Auras.Order[1]
end

-- Pénzes aura dobás ára: ennyi mp-nyi bevétel, de legalább MinRollPrice.
function Formulas.auraRollPrice(data: any): number
	local auras = Config.Auras
	return math.max(auras.MinRollPrice, math.floor(Formulas.incomePerSecond(data) * auras.RollIncomeSeconds))
end

-- Egy tojás ára a játékosnak: az alapár, de legalább IncomeSeconds mp-nyi bevétel (Config.Pets.Eggs).
-- Így a tojás a késői játékban sem ingyenes (a petek nem szállítják el az economyt).
function Formulas.eggPrice(eggIndex: number, data: any?): number
	local egg = Config.Pets.Eggs[eggIndex]
	if not egg then
		return math.huge
	end
	if not data or not egg.IncomeSeconds then
		return egg.Price
	end
	return math.max(egg.Price, math.floor(Formulas.incomePerSecond(data) * egg.IncomeSeconds))
end

-- Egy pet bónusza (UI-hoz).
function Formulas.petBonusValue(id: string, golden: boolean): number
	local definition = Config.Pets.List[id]
	if not definition then
		return 0
	end
	return definition.Value * (if golden then Config.Pets.GoldenMultiplier else 1)
end

-- Sütési idő (mp) a pet "Sütés" bónuszával: BakeInterval / (1 + bónusz), és a Shop: x2 Baking pass / boost.
function Formulas.bakeInterval(data: any): number
	local speed = 1 + Formulas.boosts(data).BakeSpeed
	if Formulas.hasPass(data, "DoubleBake") then
		speed *= Config.Shop.PassEffects.DoubleBake
	end
	if Formulas.boostActive(data, "Bake") then
		speed *= Config.Shop.BoostEffects.Bake
	end
	return Ovens.BakeInterval / speed
end

-- Csillagok (döntés 2026-11-12): a Lv15 sütő csillagonként +Bonus értéket ad (csak a max szinten számít).
function Formulas.starMultiplier(level: number, stars: number?): number
	if level < Formulas.maxLevel() or not stars or stars <= 0 then
		return 1
	end
	return 1 + Ovens.Stars.Bonus * math.min(stars, Ovens.Stars.MaxCap)
end

-- Csillag plafon sütőnként: alap Max, rebirth-önként +MaxPerRebirth, legfeljebb MaxCap (minden rebirth ad
-- valami újat a végjátékra, és nem fogy el a vehető tartalom a következő rebirth előtt).
function Formulas.maxStars(data: any?): number
	local settings = Ovens.Stars
	local rebirths = if data then data.rebirths or 0 else 0
	return math.min(settings.MaxCap, settings.Max + settings.MaxPerRebirth * rebirths)
end

-- A következő (stars + 1.) csillag ára egy sütőre: egy csillag nélküli Lv15 sütő várható bevételének
-- (pénzszorzókkal, pet sütési sebességgel és a ritkaságok átlagával) PriceSeconds mp-e, csillagonként × PriceGrowth.
-- A szorzók benne vannak, így minden rebirth után ugyanannyi ideig tart a csillagozás.
-- (Az eladó plafonját szándékosan NEM nézi: különben lassú eladóval – pl. rebirth után – a csillag szinte
-- ingyen lenne, és utána az eladó fejlesztésével a teljes hasznát hozná. Helyette a Buy 100 gomb jelez,
-- ha az eladó a szűk keresztmetszet: Formulas.sellerBottleneck.)
function Formulas.starPrice(data: any, stars: number): number
	local settings = Ovens.Stars
	local rarity = Formulas.rarityValueMultiplier(Formulas.luck(data))
	local perSecond = Formulas.batchValue(Formulas.maxLevel())
		/ Formulas.bakeInterval(data)
		* Formulas.moneyMultiplier(data)
		* rarity
	return math.floor(perSecond * settings.PriceSeconds * settings.PriceGrowth ^ stars + 0.5)
end

-- Igaz, ha a sütők jóval többet termelnek, mint amit az eladó el tud adni (a csillag / több sütő ilyenkor
-- alig hoz többet: előbb az eladót érdemes fejleszteni).
function Formulas.sellerBottleneck(data: any): boolean
	local units = Formulas.production(data.ovens, Formulas.bakeInterval(data), data.ovenStars)
	return units > Formulas.sellRate(data.upgrades.sellSpeed) * 1.5
end

-- A tele sor legalacsonyabb sütője (a 100-as gomb ebbe "vásárol bele"). Visszaad: slot, szint (nil, ha üres).
function Formulas.lowestOven(levels: { number }, slots: number): (number?, number)
	local lowestSlot, lowest = nil, math.huge
	for slot = 1, slots do
		local level = levels[slot] or 0
		if level > 0 and level < lowest then
			lowestSlot, lowest = slot, level
		end
	end
	return lowestSlot, lowest
end

-- Tele sor, nincs pár: a 100-as gomb "belevásárlása" a legalacsonyabb sütőbe (Lv k-hoz 2^(k - alapszint)
-- alapszintű sütő kell, annyi, amennyi – akár 100-nál több). Visszaad: slot, szint, darab, összár
-- (slot = nil, ha nincs mibe: üres sor, minden sütő Lv15, vagy az alapszint alatti sütő).
function Formulas.intoLowest(data: any): (number?, number, number, number)
	local base = Formulas.generationLevel(data.generation)
	local slot, lowest = Formulas.lowestOven(data.ovens, data.slots)
	if not slot or lowest >= Formulas.maxLevel() or lowest < base then
		return nil, 0, 0, 0
	end
	local needed = 2 ^ (lowest - base)
	return slot, lowest, needed, Formulas.ovenPriceSum(data.generation, data.generationBought, needed)
end

-- Csillag-vásárlás célpontja: ha a sor tele van és minden sütő Lv15, a legkevesebb csillagú sütő.
-- Visszaad: slot, jelenlegi csillagszám (nil, ha még nem lehet / minden sütő max csillagos).
-- maxStars: a játékos csillag plafonja (Formulas.maxStars), alapból Ovens.Stars.Max.
function Formulas.starTarget(
	levels: { number },
	stars: { number }?,
	slots: number,
	maxStars: number?
): (number?, number)
	local maxLevel = Formulas.maxLevel()
	local cap = maxStars or Ovens.Stars.Max
	local target, fewest = nil, math.huge
	for slot = 1, slots do
		if (levels[slot] or 0) < maxLevel then
			return nil, 0
		end
		local count = if stars then stars[slot] or 0 else 0
		if count < cap and count < fewest then
			target, fewest = slot, count
		end
	end
	return target, if target then fewest else 0
end

-- A sütők átlagos termelése (ritkaság nélkül): darab/mp és $/mp (szorzók nélkül).
-- stars: slotonkénti csillagszám (opcionális) – csak az értéket növeli, a darabszámot nem.
function Formulas.production(levels: { number }, interval: number?, stars: { number }?): (number, number)
	local bakeInterval = interval or Ovens.BakeInterval
	local units, value = 0, 0
	for slot, level in levels do
		if level > 0 then
			units += Formulas.schnitzelUnits(level) / bakeInterval
			local multiplier = Formulas.starMultiplier(level, if stars then stars[slot] else nil)
			value += Formulas.batchValue(level) * multiplier / bakeInterval
		end
	end
	return units, value
end

-- Becsült bevétel $/mp: a termelés, de legfeljebb amennyit a pult el tud adni, szorzókkal.
-- (Pénzbónuszokhoz, később offline kereset és bevétel-skálázott pénzcsomagok – GDD 3.13, 5.)
function Formulas.incomePerSecond(data: any): number
	local units, value = Formulas.production(data.ovens, Formulas.bakeInterval(data), data.ovenStars)
	if units <= 0 then
		return 0
	end
	local sellCap = Formulas.sellRate(data.upgrades.sellSpeed) * (value / units)
	return math.min(value, sellCap) * Formulas.moneyMultiplier(data)
end

-- Merge szimuláció (GDD 3.3): 2 azonos szintű sütő → 1 eggyel magasabb, kaszkádban alulról felfelé.
-- Az eredmény az alacsonyabb sorszámú slotba kerül, a másik slot felszabadul.
-- Visszaad: új szint-lista, összevonások száma, összevonások listája (slot: ide került az új sütő, from: a
-- felszabadult slot, level: az új szint).
function Formulas.merge(levels: { number }): ({ number }, number, { { slot: number, from: number, level: number } })
	local result = table.clone(levels)
	local merges = {}
	local maxLevel = Formulas.maxLevel()

	for level = 1, maxLevel - 1 do
		local slots = {}
		for slot, l in result do
			if l == level then
				table.insert(slots, slot)
			end
		end
		for i = 1, #slots - 1, 2 do
			result[slots[i]] = level + 1
			result[slots[i + 1]] = 0
			table.insert(merges, { slot = slots[i], from = slots[i + 1], level = level + 1 })
		end
	end

	return result, #merges, merges
end

-- A legalacsonyabb szabad slot a feloldott `slots` darabon belül.
function Formulas.firstFreeSlot(levels: { number }, slots: number): number?
	for slot = 1, slots do
		if (levels[slot] or 0) == 0 then
			return slot
		end
	end
	return nil
end

-- A platform teteje (itt állnak a sütők és a szalag).
function Formulas.platformTop(): number
	return PlotConfig.FloorTop + PlotConfig.Platform.Height
end

-- Egy sütő slot telek-lokális helye. Visszaad: X, Z, és hogy az első sorban van-e
-- (az első sor sütői hátrafelé, a szalag felé néznek).
-- Szimmetrikus kiosztás: a slotok középről kifelé, felváltva bal–jobb párokban:
--   1–12 hátsó sor, 13–24 első sor (középen a csúszda), 25 a hátsó sor közepe.
function Formulas.slotPosition(slot: number): (number, number, boolean)
	local ovens = PlotConfig.Ovens
	local perRow = ovens.PerSide * 2
	local index, z, front
	if slot <= perRow then
		index, z, front = slot, ovens.BackZ, false
	elseif slot <= perRow * 2 then
		index, z, front = slot - perRow, ovens.FrontZ, true
	else
		return 0, ovens.BackZ, false
	end
	local distance = (index + 1) // 2 -- 1, 1, 2, 2, 3, 3 ...
	local side = if index % 2 == 1 then -1 else 1 -- bal, jobb, bal, jobb ...
	return side * distance * ovens.Spacing, z, front
end

-- Egy sütő slot telek-lokális CFrame-je a platform tetején, a szalag felé fordítva.
function Formulas.slotCFrame(slot: number): CFrame
	local x, z, front = Formulas.slotPosition(slot)
	local cframe = CFrame.new(x, Formulas.platformTop(), z)
	if front then
		cframe *= CFrame.Angles(0, math.pi, 0)
	end
	return cframe
end

-- A schnitzel útja a sütőtől a collectorig (telek-lokális pontok):
-- a szalagon középre → csúszdán előre a fal széléig → le a collectorra.
function Formulas.conveyorPath(slot: number): { Vector3 }
	local conveyor = PlotConfig.Conveyor
	local collector = PlotConfig.Pads.Pickup
	local x = Formulas.slotPosition(slot)
	local top = Formulas.platformTop() + conveyor.Height + 0.2
	local collectorTop = PlotConfig.FloorTop + (collector.Height or 0.3) + 0.2
	return {
		Vector3.new(x, top, conveyor.Z),
		Vector3.new(collector.Position.X, top, conveyor.Z),
		Vector3.new(collector.Position.X, top, PlotConfig.Platform.FrontZ - 0.5),
		Vector3.new(collector.Position.X, collectorTop, collector.Position.Y),
	}
end

-- Mennyi idő alatt ér a schnitzel a sütőtől a collectorig (mp).
function Formulas.travelTime(slot: number): number
	local path = Formulas.conveyorPath(slot)
	local length = 0
	for i = 2, #path do
		length += (path[i] - path[i - 1]).Magnitude
	end
	return length / PlotConfig.Conveyor.Speed
end

-- A telek világbeli origója (6 telek: 2 sor × 3, középen utca).
-- A telek eleje (+Z lokális) mindig az utca felé néz.
function Formulas.plotOrigin(index: number): CFrame
	local column = (index - 1) % PlotConfig.Columns
	local row = (index - 1) // PlotConfig.Columns
	local x = (column - (PlotConfig.Columns - 1) / 2) * PlotConfig.SpacingX
	if row == 0 then
		return CFrame.new(x, 0, -PlotConfig.RowOffsetZ)
	end
	return CFrame.new(-x, 0, PlotConfig.RowOffsetZ) * CFrame.Angles(0, math.pi, 0)
end

-- GDD 8: napi jutalom és playtime ajándékok (Config.Rewards) --------------------------------------------

local DAY = 86400

-- UTC napszám (a szerveren os.time(), a kliensen workspace:GetServerTimeNow()).
function Formulas.rewardDay(time: number): number
	return time // DAY
end

-- Mp a következő UTC napig.
function Formulas.secondsToNextDay(time: number): number
	return DAY - time % DAY
end

-- Pénzjutalom: `minutes` perc a jelenlegi becsült bevételből, legalább minutes × MinMoneyPerMinute.
function Formulas.rewardMoney(data: any, minutes: number): number
	local income = Formulas.incomePerSecond(data) * 60 * minutes
	return math.floor(math.max(income, minutes * Config.Rewards.MinMoneyPerMinute) + 0.5)
end

-- Napi jutalom állapota a `today` napon: felvehető-e, és melyik nap (1..7) jutalma a következő
-- (ha már felvette ma: a holnapi). Kimaradt nap → újra az 1. nap; a 7. után is az 1. jön.
function Formulas.dailyStatus(daily: { streak: number, lastDay: number }, today: number): (boolean, number)
	local length = #Config.Rewards.Daily
	if daily.lastDay == today then
		return false, daily.streak % length + 1
	end
	if daily.streak > 0 and daily.lastDay == today - 1 then
		return true, daily.streak % length + 1
	end
	return true, 1
end

-- Playtime ajándékok az aznapi játékidő alapján (`playtime.day ~= today` → új nap, minden nulláról indul).
-- Visszaad: felvehető ajándékok száma, a következő (még nem nyitott) ajándék indexe és hátralévő ideje mp-ben
-- (nil, ha mára már minden nyitva van).
function Formulas.playtimeStatus(
	playtime: { day: number, seconds: number, claimed: number },
	today: number
): (number, number?, number)
	local seconds = if playtime.day == today then playtime.seconds else 0
	local claimed = if playtime.day == today then playtime.claimed else 0
	local ready, nextIndex, remaining = 0, nil, 0
	for index, gift in Config.Rewards.Playtime do
		local needed = gift.Minutes * 60
		if seconds >= needed then
			if not bit32.btest(claimed, 2 ^ (index - 1)) then
				ready += 1
			end
		elseif not nextIndex then
			nextIndex, remaining = index, needed - seconds
		end
	end
	return ready, nextIndex, remaining
end

-- GDD 6.4: Schnitzel Pass (Config.SeasonPass) ------------------------------------------------------------

-- Fut-e a szezon `now` időpontban (studio: Studióban a lejárt szezon is fut, Config.SeasonPass.StudioAlwaysActive).
function Formulas.seasonActive(now: number, studio: boolean?): boolean
	local pass = Config.SeasonPass
	if studio and pass.StudioAlwaysActive then
		return true
	end
	return now >= pass.Season.StartsAt and now < pass.Season.EndsAt
end

function Formulas.seasonMaxTier(): number
	return #Config.SeasonPass.Free
end

-- Ennyi XP kell a `tier`. szinthez (az 1. szint 0 XP-nél nyitva van).
function Formulas.seasonTierStart(tier: number): number
	local pass = Config.SeasonPass
	local steps = math.max(0, tier - 1)
	return steps * pass.TierBase + pass.TierStep * steps * (steps - 1) / 2
end

-- A szint `xp`-ből: (szint 1..max, XP a szinten belül, a következő szinthez kellő XP; a max szinten 0).
function Formulas.seasonTier(xp: number): (number, number, number)
	local max = Formulas.seasonMaxTier()
	local tier = 1
	while tier < max and xp >= Formulas.seasonTierStart(tier + 1) do
		tier += 1
	end
	if tier >= max then
		return max, 0, 0
	end
	local start = Formulas.seasonTierStart(tier)
	return tier, xp - start, Formulas.seasonTierStart(tier + 1) - start
end

-- Felvehető-e a jutalom (track: "Free" | "Premium"): elérte a szintet, Premiumnál megvan a Premium, még nem vette fel.
-- (A szezon futását a hívó nézi.)
function Formulas.seasonClaimable(pass: any, track: string, tier: number): boolean
	if tier < 1 or tier > Formulas.seasonMaxTier() or tier ~= math.floor(tier) then
		return false
	end
	if Formulas.seasonTier(pass.xp) < tier then
		return false
	end
	local bit = 2 ^ (tier - 1)
	if track == "Free" then
		return not bit32.btest(pass.free, bit)
	elseif track == "Premium" then
		return pass.premium and not bit32.btest(pass.paid, bit)
	end
	return false
end

-- Hány jutalom vehető fel most (mindkét sávon).
function Formulas.seasonReadyCount(pass: any): number
	local count = 0
	for tier = 1, Formulas.seasonTier(pass.xp) do
		for _, track in { "Free", "Premium" } do
			if Formulas.seasonClaimable(pass, track, tier) then
				count += 1
			end
		end
	end
	return count
end

return Formulas
