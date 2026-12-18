-- Sütők: vásárlás, merge, sütés tick (GDD 3.2, 3.3, 4.1, 12.1 OvenService).
-- A schnitzelek a szerveren csak számok (GDD 12.2); a szalagon guruló darabok kliens vizuálok.
local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Formulas = require(ReplicatedStorage.Shared.Formulas)
local NumberFormat = require(ReplicatedStorage.Shared.NumberFormat)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local LevelMix = require(ReplicatedStorage.Shared.LevelMix)
local AnalyticsService = require(script.Parent.AnalyticsService)
local EventState = require(ReplicatedStorage.Shared.EventState)
local Billboard = require(script.Parent.Parent.Lib.Billboard)
local VoxelModel = require(ReplicatedStorage.Shared.VoxelModel)
local PlotService = require(script.Parent.PlotService)
local IndexService = require(script.Parent.IndexService)
local CatchService = require(script.Parent.CatchService)

local Palette = Config.Palette
local Layout = Config.Plot

local BAKE_POLL = 0.1
local MAX_CATCHUP = 50 -- egy sütő legfeljebb ennyi sütést pótol egy tickben (szerver akadás után)
local MERGE_POP_TIME = 1.8
-- a merge animációnál (Config.MergeAnim) a felirat csak a landoláskor jelenik meg (a kliens addig rejti)
local MERGE_ANIM_POP_TIME = 3.4

local rng = Random.new()

local OvenService = {}

-- Megvett sütők könyvelése: az összes (generáció küszöb) és az aktuális generációban vett (ár).
local function countBought(state: PlotService.PlotState, amount: number)
	local data = state.data
	local raw = data()
	data.ovensBought(raw.ovensBought + amount)
	data.generationBought(raw.generationBought + amount)
end

-- Sütő vásárlás: a legalacsonyabb szabad slotra, a generáció alapszintjén (GDD 3.2, 3.7).
-- Annyit vesz, amennyi hely és pénz van (döntés 2026-11-12).
-- autoMerge: ha megtelik a sor, merge-el és folytatja (csak a 100-as gomb). Ha tele van és pár
-- sincs (minden sütő más szintű), a legalacsonyabb sütőbe "vesz bele" – így sosem akad el a játék.
-- Ha minden sütő Lv15, csillagot vesz (lásd buyStars). Visszaad: megvett sütők + csillagok száma.
function OvenService.buy(state: PlotService.PlotState, count: number, autoMerge: boolean?): number
	local data = state.data
	local raw = data()
	local bought = 0
	local level = Formulas.generationLevel(raw.generation)

	while bought < count do
		local slot = Formulas.firstFreeSlot(raw.ovens, raw.slots)
		if not slot and autoMerge and OvenService.mergeAll(state) > 0 then
			slot = Formulas.firstFreeSlot(raw.ovens, raw.slots)
		end

		if slot then
			local price = Formulas.ovenPrice(raw.generation, raw.generationBought)
			if raw.money < price then
				break
			end
			data.money(raw.money - price)
			AnalyticsService.sink(state.player, price, "Shop", "Oven")
			AnalyticsService.step(state.player, "FirstOven")
			data.ovens[slot](level)
			countBought(state, 1)
			if raw.stats.highestOven < level then
				data.stats.highestOven(level)
			end
			bought += 1
		elseif autoMerge then
			local used = OvenService.buyIntoLowest(state)
			if used == 0 then
				bought += OvenService.buyStars(state, count - bought)
				break
			end
			bought += used
		else
			break
		end
	end

	-- "Auto Merge": a vásárlás végén is összevon (különben a sor közepén párok maradnak)
	if autoMerge and bought > 0 then
		OvenService.mergeAll(state)
	end

	return bought
end

-- Tele sor, nincs pár: egyszerre annyi alapszintű sütőt vesz, amennyiből összeáll a legalacsonyabb
-- sütő szintje (Lv k-hoz 2^(k - alapszint) darab), és rögtön összevonja vele (szabad slot nélkül),
-- majd kaszkád merge. Annyit vesz, amennyi kell, akkor is, ha 100-nál több (döntés 2026-11-12,
-- különben a sor elakad: pl. Gen4-ben egy Lv11-hez 128 sütő kell). Visszaad: megvett darab (0, ha nincs rá pénz).
function OvenService.buyIntoLowest(state: PlotService.PlotState): number
	local data = state.data
	local raw = data()
	local lowestSlot, lowest, needed, price = Formulas.intoLowest(raw)
	if not lowestSlot or raw.money < price then
		return 0
	end

	data.money(raw.money - price)
	AnalyticsService.sink(state.player, price, "Shop", "Oven")
	countBought(state, needed)
	data.ovens[lowestSlot](lowest + 1)
	data.stats.merges(raw.stats.merges + 1)
	AnalyticsService.step(state.player, "FirstMerge")
	data.stats.highestOven(math.max(raw.stats.highestOven, lowest + 1))
	state.mergePops = state.mergePops or {}
	state.mergePops[lowestSlot] = lowest + 1

	OvenService.mergeAll(state) -- kaszkád: ha így pár keletkezett, tovább görget
	return needed
end

-- Csillagok (döntés 2026-11-12): ha a sor tele van és minden sütő Lv15, a 100-as gomb
-- mindig a legkevesebb csillagú sütőre vesz csillagot, amíg van rá pénz (legfeljebb `budget` darabot).
-- Visszaad: megvett csillagok száma.
function OvenService.buyStars(state: PlotService.PlotState, budget: number): number
	local data = state.data
	local raw = data()
	local bought = 0
	while bought < budget do
		local slot, stars = Formulas.starTarget(raw.ovens, raw.ovenStars, raw.slots, Formulas.maxStars(raw))
		if not slot then
			break
		end
		local price = Formulas.starPrice(raw, stars)
		if raw.money < price then
			break
		end
		data.money(raw.money - price)
		AnalyticsService.sink(state.player, price, "Shop", "OvenStar")
		data.ovenStars[slot](stars + 1)
		state.starPops = state.starPops or {}
		state.starPops[slot] = stars + 1
		bought += 1
	end
	return bought
end

-- Merge: minden lehetséges pár összevonódik, alulról felfelé kaszkádban (GDD 3.3).
function OvenService.mergeAll(state: PlotService.PlotState): number
	local data = state.data
	local raw = data()
	local levels, count, merges = Formulas.merge(raw.ovens)
	if count == 0 then
		return 0
	end

	-- "Lv 7 – Ipari Fritőz!" felirat a végső szinttel minden érintett slotnál, és a merge animáció (GDD 3.3 / 10):
	-- slotonként csak az utolsó összevonás látszik (a kaszkád közbülső lépései nem)
	state.mergePops = state.mergePops or {}
	state.mergeAnims = state.mergeAnims or {}
	for _, merge in merges do
		if levels[merge.slot] == merge.level then
			state.mergePops[merge.slot] = merge.level
			state.mergeAnims[merge.slot] = {
				slot = merge.slot,
				from = merge.from,
				level = merge.level,
				isNew = IndexService.discoverOven(state.player, merge.level),
			}
		end
	end

	local highest = raw.stats.highestOven
	for _, level in levels do
		highest = math.max(highest, level)
	end

	data.ovens(levels)
	data.stats.merges(raw.stats.merges + count)
	if count > 0 then
		AnalyticsService.step(state.player, "FirstMerge")
	end
	data.stats.highestOven(highest)
	return count
end

-- "Lv 15 ★★☆☆☆": a Lv15 sütőn a csillagok is (az üres csillagok jelzik, hogy lehet még venni).
local function levelText(level: number, stars: number, maxStars: number?): string
	if level < Formulas.maxLevel() then
		return `Lvl {level}`
	end
	local max = maxStars or Config.Ovens.Stars.Max
	stars = math.clamp(stars, 0, max)
	return `Lvl {level} {string.rep("★", stars)}{string.rep("☆", max - stars)}`
end

-- A sütő egy tartó Part (ütköző, feliratok, attribútumok), rajta a szint voxel modellje (Config.VoxelModels,
-- Voxel biblia 7.2). A tartó mérete a modell befoglaló doboza; amíg a modell töltődik (vagy ha hiányzik),
-- a tartó a régi egyszínű helyőrző ajtóval. A tartó -Z oldala néz a szalag felé (a modell eleje).
local function buildOven(state: PlotService.PlotState, slot: number, level: number): BasePart
	local info = Formulas.levelInfo(level)
	local model = Config.VoxelModels.Ovens[level]
	local size = (model and VoxelModel.size(model)) or Layout.Ovens.Size

	local oven = Instance.new("Part")
	oven.Name = `Oven{slot}`
	oven.Anchored = true
	oven.Size = size
	-- a sütő a slot talapzatán áll (PlotBuilder: a talapzat 0.02 studdal a platformba süllyed)
	local plate = VoxelModel.size("Oven_Slot")
	local lift = if plate then plate.Y - 0.02 else 0
	oven.CFrame = state.plot.origin
		* Formulas.slotCFrame(slot)
		* CFrame.new(0, lift + size.Y / 2, 0)
		* CFrame.Angles(0, math.pi, 0)
	oven.Color = info.Color
	oven.Material = if level >= 13 then Enum.Material.Neon else Enum.Material.SmoothPlastic
	oven.TopSurface = Enum.SurfaceType.Smooth
	oven:SetAttribute("Slot", slot)
	oven:SetAttribute("Level", level)

	-- Sütőajtó (az eleje jól látszódjon)
	local door = Instance.new("Part")
	door.Name = "Door"
	door.Anchored = true
	door.CanCollide = false
	door.Size = Vector3.new(size.X * 0.7, size.Y * 0.45, 0.2)
	door.CFrame = oven.CFrame * CFrame.new(0, -size.Y * 0.1, -size.Z / 2 - 0.1)
	door.Color = Color3.fromRGB(40, 30, 25)
	door.Material = Enum.Material.Glass
	door:SetAttribute("Placeholder", true)
	door.Parent = oven

	if model then
		VoxelModel.attach(oven, model)
	end

	-- GDD 3.1 / 9.5: név + szint + progress bar a sütő felett
	local labels = Billboard.new(oven, {
		offset = Vector3.new(0, size.Y / 2 + 2.2, 0),
		size = Vector2.new(5.6, 2.4),
		maxDistance = 90,
		lines = {
			{ name = "Name", height = 0.45 },
			{ name = "Level", color = Palette.Lemon, height = 0.35 },
		},
	})
	labels.Name.Text = info.Name
	labels.Level.Text = levelText(level, 0)

	local bar = Instance.new("Frame")
	bar.Name = "Bar"
	bar.LayoutOrder = 3
	bar.Size = UDim2.fromScale(0.8, 0.12)
	bar.BackgroundColor3 = Palette.Panel
	bar.BorderSizePixel = 0
	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.Size = UDim2.fromScale(0, 1)
	fill.BackgroundColor3 = Palette.Gold
	fill.BorderSizePixel = 0
	fill.Parent = bar
	bar.Parent = labels.Name.Parent

	oven.Parent = state.plot.ovens
	return oven
end

local function syncOvens(state: PlotService.PlotState, raw: any)
	-- GDD 7.2: a vásárolt sütő "leesik az égből" (a kliens animálja, a "Drop" attribútum alapján);
	-- merge-nél, szintváltásnál és a belépéskori első felépítésnél nem
	local firstSync = state.ovenParts == nil
	state.ovenParts = state.ovenParts or {}
	for slot = 1, Config.Ovens.MaxSlots do
		local level = raw.ovens[slot] or 0
		local existing = state.ovenParts[slot]
		if not existing or existing:GetAttribute("Level") ~= level then
			local hadOven = existing ~= nil
			if existing then
				existing:Destroy()
				state.ovenParts[slot] = nil
			end
			existing = if level > 0 then buildOven(state, slot, level) else nil
			state.ovenParts[slot] = existing
			local merged = state.mergePops ~= nil and state.mergePops[slot] ~= nil
			if existing and not firstSync and not hadOven and not merged then
				existing:SetAttribute("Drop", true)
			end
		end

		-- csillagok: csak a felirat változik, a sütőt nem kell újraépíteni
		local stars = if level >= Formulas.maxLevel() then raw.ovenStars[slot] or 0 else 0
		local maxStars = Formulas.maxStars(raw)
		if existing and (existing:GetAttribute("Stars") ~= stars or existing:GetAttribute("MaxStars") ~= maxStars) then
			existing:SetAttribute("Stars", stars)
			existing:SetAttribute("MaxStars", maxStars)
			local label = existing:FindFirstChild("Level", true) :: TextLabel?
			if label then
				label.Text = levelText(level, stars, maxStars)
			end
		end
	end
end

-- A sütő talppontja a slotban (a tartó Part alja, ugyanaz az elforgatás): a merge animáció ebből indul.
local function ovenGround(state: PlotService.PlotState, slot: number): CFrame
	local plate = VoxelModel.size("Oven_Slot")
	local lift = if plate then plate.Y - 0.02 else 0
	return state.plot.origin * Formulas.slotCFrame(slot) * CFrame.new(0, lift, 0) * CFrame.Angles(0, math.pi, 0)
end

local function popText(state: PlotService.PlotState, slot: number, text: string, time: number?)
	local oven = state.ovenParts and state.ovenParts[slot]
	if not oven then
		return
	end
	local labels = Billboard.new(oven, {
		offset = Vector3.new(0, oven.Size.Y / 2 + 5.5, 0),
		size = Vector2.new(9, 1.6),
		maxDistance = 120,
		lines = { { name = "Text", color = Palette.Lemon, height = 1 } },
	})
	labels.Text.Text = text
	local gui = labels.Text.Parent :: BillboardGui
	gui.Name = "MergePop"
	gui.AlwaysOnTop = true
	Debris:AddItem(gui, time or MERGE_POP_TIME)
end

local function showMergePops(state: PlotService.PlotState)
	local anims = state.mergeAnims
	state.mergeAnims = nil
	local pops = state.mergePops
	if pops then
		state.mergePops = nil
		for slot, level in pops do
			local animated = anims ~= nil and anims[slot] ~= nil
			popText(state, slot, `Lvl {level}: {Formulas.levelInfo(level).Name}!`, if animated then MERGE_ANIM_POP_TIME else nil)
		end
	end
	if anims and next(anims) then
		local list = {}
		for slot, anim in anims do
			-- csak ha a sütő tényleg ott áll (egy későbbi vásárlás / rebirth közben átírhatta)
			local oven = state.ovenParts and state.ovenParts[slot]
			if oven and oven:GetAttribute("Level") == anim.level then
				anim.target = ovenGround(state, slot)
				anim.source = ovenGround(state, anim.from)
				table.insert(list, anim)
			end
		end
		table.sort(list, function(a, b)
			return a.slot < b.slot
		end)
		if #list > 0 then
			Remotes.OvensMerged:FireAllClients(state.plot.model, list)
		end
	end

	local starPops = state.starPops
	if starPops then
		state.starPops = nil
		for slot, stars in starPops do
			local multiplier = Formulas.starMultiplier(Formulas.maxLevel(), stars)
			popText(state, slot, `{stars}★: x{multiplier} value!`)
		end
	end
end

local function render(state: PlotService.PlotState, raw: any)
	syncOvens(state, raw)
	showMergePops(state)

	-- a kliens ebből számolja a progress bart és a szalag vizuált (pet "Sütés" bónusszal rövidebb)
	state.plot.model:SetAttribute("BakeInterval", Formulas.bakeInterval(raw))

	for slot, marker in state.plot.slotMarkers do
		VoxelModel.setVisible(marker, slot <= raw.slots)
	end

	local labels = state.plot.labels
	local hasFree = Formulas.firstFreeSlot(raw.ovens, raw.slots) ~= nil
	local _, merges = Formulas.merge(raw.ovens)

	-- Vásárló gombok: teljes ár; piros, ha nincs rá elég pénz (GDD 9.5)
	for key, pad in Layout.Pads do
		local count = pad.BuyCount
		if not count then
			continue
		end
		local label = labels[key]
		local title, price = pad.Title, Formulas.ovenPriceSum(raw.generation, raw.generationBought, count)
		-- GDD 3.2: ha tele a sor, a gomb piros → "Merge-elj!" (az Auto Merge gomb sosem akad el)
		local full = not hasFree and not pad.AutoMerge
		local maxed = false
		local sellerSlow = false

		-- Auto Merge gomb tele sorban, pár nélkül: belevásárlás a legalacsonyabb sütőbe, vagy csillag
		if pad.AutoMerge and not hasFree and merges == 0 then
			local intoSlot, lowest, _, intoPrice = Formulas.intoLowest(raw)
			local maxStars = Formulas.maxStars(raw)
			local starSlot, stars = Formulas.starTarget(raw.ovens, raw.ovenStars, raw.slots, maxStars)
			if intoSlot then
				title, price = `Upgrade Lvl {lowest} → {lowest + 1}`, intoPrice
			elseif starSlot then
				title, price = `Buy Star ★ ({stars + 1}/{maxStars})`, Formulas.starPrice(raw, stars)
				-- a csillag a sütők értékét növeli; ha az eladó nem győzi, előbb azt érdemes fejleszteni
				sellerSlow = Formulas.sellerBottleneck(raw)
			elseif Formulas.lowestOven(raw.ovens, raw.slots) then
				maxed = true
			end
		end

		label.Title.Text = if full then "FULL! Merge!" elseif maxed then "ALL MAXED ★" else title
		label.Title.TextColor3 = if full then Palette.Danger elseif maxed then Palette.Lemon else Palette.White
		label.Info.Text = if maxed
			then "Time to Rebirth!"
			elseif sellerSlow then `{NumberFormat.money(price)} · Upgrade Seller first!`
			else NumberFormat.money(price)
		label.Info.TextColor3 = if maxed
			then Palette.Lemon
			elseif not full and raw.money >= price then Palette.Money
			else Palette.Danger
	end

	labels.Merge.Info.Text = if merges > 0 then `{merges} merge{if merges == 1 then "" else "s"}` else "no pairs"
	labels.Merge.Info.TextColor3 = if merges > 0 then Palette.Lemon else Palette.White
end

-- A szalagon lévő sütések akkor kerülnek a collectorba, amikor odaérnek
-- (ugyanakkor, amikor a kliens vizuálja), így a halom és a felvétel szinkronban van.
local function deliverArrived(state: PlotService.PlotState, now: number)
	local pending = state.pending
	if not pending or #pending == 0 then
		return
	end

	local raw = state.data()
	local tray = raw.tray
	local count, units, value = 0, 0, 0
	local rarityCount = table.clone(tray.rarityCount)
	local rarityUnits = table.clone(tray.rarityUnits)
	local rarityValue = table.clone(tray.rarityValue)
	local stages = LevelMix.stages(state) -- melyik szintű modell látszik a halomban (csak vizuál)

	for i = #pending, 1, -1 do
		local bake = pending[i]
		if bake.arriveAt <= now then
			local bakes = bake.bakes or 1 -- egy tétel több sütés is lehet (nagyon rövid sütési idő)
			count += bakes
			units += bake.units
			value += bake.value
			rarityCount[bake.rarity] += bakes
			rarityUnits[bake.rarity] += bake.units
			rarityValue[bake.rarity] += bake.value
			local level = bake.level or 1
			stages.trayCount[level] = (stages.trayCount[level] or 0) + bakes
			stages.trayUnits[level] = (stages.trayUnits[level] or 0) + bake.units
			table.remove(pending, i)
		end
	end

	if count > 0 then
		local trayValue = state.data.tray
		trayValue.count(tray.count + count)
		trayValue.units(tray.units + units)
		trayValue.value(tray.value + value)
		trayValue.rarityCount(rarityCount)
		trayValue.rarityUnits(rarityUnits)
		trayValue.rarityValue(rarityValue)
	end
end

-- Sütés: minden sütő BakeInterval mp-enként süt; a sütés a szalagon a collectorba gurul (nincs korlát).
local function bakeTick()
	local now = workspace:GetServerTimeNow()

	-- GDD 3.12 eventek: Áramszünet (nem süt), Arany Olaj (arany esély x5), Nagyi Látogatás (+1 szint)
	local event = EventState.config()
	local blackout = EventState.is("Blackout")
	local chanceMultipliers = if event then event.RarityChanceMultipliers else nil
	local levelBonus = if event then event.OvenLevelBonus or 0 else 0
	local maxLevel = Formulas.maxLevel()
	-- Nagyi Látogatás a max szintű sütőnél: a +1 szint helyett értékszorzó (különben végjátékban hatástalan)
	local maxLevelMultiplier = if event then event.MaxLevelValueMultiplier or 1 else 1

	for player, state in PlotService.all() do
		local raw = state.data()
		state.lastCycle = state.lastCycle or {}
		state.pending = state.pending or {}

		-- GDD 3.9: pet bónuszok (sütési sebesség, szerencse)
		local interval = Formulas.bakeInterval(raw)
		local luck = Formulas.luck(raw) -- pet / aura + Shop (Lucky pass, x2 Luck boost)

		-- ha a sütési idő változik, a ciklus-sorszám ugrik: ilyenkor újraindul a számolás (nem süt "visszamenőleg")
		if state.lastInterval ~= interval then
			state.lastInterval = interval
			table.clear(state.lastCycle)
		end

		for slot = 1, Config.Ovens.MaxSlots do
			local level = raw.ovens[slot] or 0
			if level <= 0 then
				state.lastCycle[slot] = nil
				continue
			end
			local cycle = Formulas.bakeCycle(now, slot, interval)
			local last = state.lastCycle[slot]
			state.lastCycle[slot] = cycle
			if last and cycle > last and not blackout then
				-- Nagyon rövid sütési időnél (pet + x2 pass + boost) egy tick alatt több ciklus is eltelik:
				-- mind megsül (a szerver akadása után legfeljebb MAX_CATCHUP).
				local bakes = math.min(cycle - last, MAX_CATCHUP)
				local bakeLevel = math.min(level + levelBonus, maxLevel)
				local multiplier = Formulas.starMultiplier(level, raw.ovenStars[slot])
				if level + levelBonus > maxLevel then
					multiplier *= maxLevelMultiplier
				end

				-- GDD 3.4: minden sütés kap egy ritkaság-dobást; ritkaságonként egy tételben megy a szalagra
				local byRarity: { [number]: number } = {}
				for _ = 1, bakes do
					local rarityIndex = Formulas.rollRarity(rng, luck, chanceMultipliers)
					byRarity[rarityIndex] = (byRarity[rarityIndex] or 0) + 1
				end
				for rarityIndex, count in byRarity do
					local units, value = Formulas.bakeResult(bakeLevel, rarityIndex)
					-- Config.Play.Catch: egy ritka sütés néha kiugrik a sütőből, és el lehet kapni (CatchService)
					local loose = CatchService.tryRelease(state, slot, {
						units = units,
						value = value * multiplier,
						rarity = rarityIndex,
						level = bakeLevel,
					})
					if loose then
						count -= 1
						IndexService.discoverRarity(player, rarityIndex)
						Remotes.RareBake:FireAllClients(state.plot.index, slot, rarityIndex, player.DisplayName)
						if count <= 0 then
							continue
						end
					end
					-- csillagok: a Lv15 sütő értéke csillagonként +50% (a darabszám nem változik)
					table.insert(state.pending, {
						arriveAt = now + Formulas.travelTime(slot),
						units = units * count,
						value = value * multiplier * count,
						rarity = rarityIndex,
						level = bakeLevel,
						bakes = count,
					})

					IndexService.discoverRarity(player, rarityIndex)
					if rarityIndex > 1 and not loose then
						Remotes.RareBake:FireAllClients(state.plot.index, slot, rarityIndex, player.DisplayName)
					end
				end
			end
		end

		deliverArrived(state, now)
	end
end

function OvenService.init()
	-- a sütő modellek meshei háttérben betöltődnek, mire az első játékos telke felépül
	VoxelModel.preload(Config.VoxelModels.Ovens)
	for key, pad in Layout.Pads do
		local count = pad.BuyCount
		if count then
			local autoMerge = pad.AutoMerge == true
			PlotService.registerPad(key, {
				enter = function(_player, state)
					OvenService.buy(state, count, autoMerge)
				end,
			})
		end
	end
	PlotService.registerPad("Merge", {
		enter = function(_player, state)
			OvenService.mergeAll(state)
		end,
	})
	PlotService.addRenderer(render)
end

function OvenService.start()
	task.spawn(function()
		while true do
			task.wait(BAKE_POLL)
			bakeTick()
		end
	end)
end

return OvenService
