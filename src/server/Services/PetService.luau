-- Petek (GDD 3.9): Tojás tér az utca közepén, tojásnyitás, leltár, felszerelés, törlés, arany pet.
-- A bónuszokat a Formulas.petBonuses számolja (pénz, sütés, szerencse, chef sebesség).
-- A többi játékos is látja a petjeidet: a "EquippedPets" játékos-attribútumból (PetFollowController).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Ui = require(ReplicatedStorage.Shared.Ui)
local Formulas = require(ReplicatedStorage.Shared.Formulas)
local VoxelModel = require(ReplicatedStorage.Shared.VoxelModel)
local NumberFormat = require(ReplicatedStorage.Shared.NumberFormat)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Guard = require(script.Parent.Parent.Lib.Guard)
local IslandBuilder = require(script.Parent.Parent.Lib.IslandBuilder)
local AnalyticsService = require(script.Parent.AnalyticsService)
local DataService = require(script.Parent.DataService)
local TutorialService = require(script.Parent.TutorialService)

local PetConfig = Config.Pets
local Palette = Config.Palette


local PetService = {}

local rng = Random.new()
-- Tojásnyitás közben ("Cracking...") eddig (os.clock) nem nyithat újra (Config.Pets.OpenCooldown)
local crackingUntil: { [Player]: number } = {}
local eggStands: { BasePart } = {}
local EGG_SPIN = 0.6 -- a tér tojásai ennyi rad/s-mal forognak (kliens oldalon)

-- A játékos petjeinek új állapota (egyben írjuk, egyszerűbb a replikáció).
local function writePets(player: Player, inventory: { any }, equipped: { number }, nextId: number)
	local data = DataService.get(player)
	if not data then
		return
	end
	data.pets({ inventory = inventory, equipped = equipped, nextId = nextId })

	-- a többi kliens ebből rajzolja ki a követő peteket: "Kutyus:0,Sarkany:1"
	local byUid = {}
	for _, pet in inventory do
		byUid[pet.uid] = pet
	end
	local parts = {}
	for _, uid in equipped do
		local pet = byUid[uid]
		if pet then
			table.insert(parts, `{pet.id}:{if pet.golden then 1 else 0}`)
		end
	end
	player:SetAttribute("EquippedPets", table.concat(parts, ","))
end

local function snapshot(player: Player): (any?, { any }, { number }, number)
	local data = DataService.get(player)
	if not data then
		return nil, {}, {}, 1
	end
	local raw = data()
	return raw, table.clone(raw.pets.inventory), table.clone(raw.pets.equipped), raw.pets.nextId
end

-- A Shop állítja be (ShopService.init): gamepass vásárlás indítása a tojás promptjairól (a ShopService
-- requireolja a PetService-t, ezért fordítva nem lehet).
PetService.requestPass = function(_player: Player, _key: string) end

-- multi: az "Open 3" prompt (Open 3 Eggs gamepass: egyszerre 3 tojás, amennyire pénz és hely van).
-- Fast Open gamepass: rövidebb várakozás és gyors animáció.
function PetService.openEgg(player: Player, eggIndex: number, multi: boolean?): string?
	local egg = PetConfig.Eggs[eggIndex]
	local stand = eggStands[eggIndex]
	if not egg or not stand then
		return nil
	end

	local current = DataService.get(player)
	local fast = current ~= nil and Formulas.hasPass(current(), "FastEgg")
	local triple = multi == true and current ~= nil and Formulas.hasPass(current(), "TripleEgg")
	local now = os.clock()
	if crackingUntil[player] and now < crackingUntil[player] then
		return nil
	end

	-- távolság-ellenőrzés (GDD 12.2): a prompt mellett a szerver is megnézi, hogy a tojásnál áll-e
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if
		not root or not Guard.near(player, stand.Position, PetConfig.Plaza.OpenDistance + Config.Security.EggOpenSlack)
	then
		return nil
	end

	local raw, inventory, equipped, nextId = snapshot(player)
	-- GDD 7.3: a tutorial ingyen tojása (az 1. tojás egyszer ingyen, egyesével)
	local free = raw ~= nil and TutorialService.eggFree(raw, eggIndex)
	local price = if free then 0 elseif raw then Formulas.eggPrice(eggIndex, raw) else egg.Price
	if not raw or #inventory >= PetConfig.MaxInventory or raw.money < price then
		return nil
	end
	local count = if triple and not free then PetConfig.MultiOpenCount else 1
	if price > 0 then
		count = math.min(count, math.floor(raw.money / price))
	end
	count = math.min(count, PetConfig.MaxInventory - #inventory)
	-- GDD 6.2 VIP terület: bentről nyitva a ritkább petek esélye nagyobb
	local luck = if Formulas.hasPass(raw, "VIP") and Formulas.insideVipArea(root.Position)
		then 1 + Config.Shop.Vip.EggLuck
		else 1

	local hatched = {}
	for _ = 1, count do
		local petId = Formulas.rollEgg(rng, eggIndex, luck)
		if not petId then
			break
		end
		local uid = nextId
		nextId += 1
		table.insert(inventory, { uid = uid, id = petId, golden = false })
		-- ha van szabad aktív hely, rögtön felszereljük
		if #equipped < Formulas.petSlots(raw) then
			table.insert(equipped, uid)
		end
		table.insert(hatched, petId)
	end
	if #hatched == 0 then
		return nil
	end
	-- a nyitás animációjának idejére zárva (tojásonként); a kliens addig "Cracking..."-et ír a promptokra
	local duration = (if fast then PetConfig.FastEggCooldown else PetConfig.OpenCooldown) * #hatched
	crackingUntil[player] = now + duration
	player:SetAttribute("EggCrackingUntil", workspace:GetServerTimeNow() + duration)

	local data = DataService.get(player)
	data.money(raw.money - price * #hatched)
	if price > 0 then
		AnalyticsService.sink(player, price * #hatched, "Shop", `Egg{eggIndex}`)
	end
	AnalyticsService.step(player, "FirstEgg")
	if free then
		TutorialService.event(player, "EggOpened")
	end
	writePets(player, inventory, equipped, nextId)

	for _, petId in hatched do
		Remotes.EggOpened:FireClient(player, eggIndex, petId, fast)
		local rarity = PetConfig.Rarities[PetConfig.List[petId].Rarity]
		if rarity.Announce then
			Remotes.PetHatched:FireAllClients(player.DisplayName, petId)
		end
	end
	return hatched[1]
end

-- GDD 6.3 Golden Egg (Robux, már kifizetve): count db exkluzív pet, a leltár-limittől függetlenül.
function PetService.openRobuxEgg(player: Player, count: number): { string }
	local raw, inventory, equipped, nextId = snapshot(player)
	if not raw then
		return {}
	end
	local fast = Formulas.hasPass(raw, "FastEgg") or count > 1
	local hatched = {}
	for _ = 1, count do
		local petId = Formulas.rollEgg(rng, 0)
		if petId then
			local uid = nextId
			nextId += 1
			table.insert(inventory, { uid = uid, id = petId, golden = false })
			if #equipped < Formulas.petSlots(raw) then
				table.insert(equipped, uid)
			end
			table.insert(hatched, petId)
		end
	end
	writePets(player, inventory, equipped, nextId)
	for _, petId in hatched do
		Remotes.EggOpened:FireClient(player, 0, petId, fast)
		local rarity = PetConfig.Rarities[PetConfig.List[petId].Rarity]
		if rarity.Announce then
			Remotes.PetHatched:FireAllClients(player.DisplayName, petId)
		end
	end
	return hatched
end

-- Pet ajándék (pl. Shop Kezdőcsomag): a leltárba kerül (a leltár-limittől függetlenül, mert fizetett),
-- és ha van szabad aktív hely, fel is szereljük. Visszaad: sikerült-e.
function PetService.give(player: Player, petId: string): boolean
	local raw, inventory, equipped, nextId = snapshot(player)
	if not raw or not PetConfig.List[petId] then
		return false
	end
	local uid = nextId
	table.insert(inventory, { uid = uid, id = petId, golden = false })
	if #equipped < Formulas.petSlots(raw) then
		table.insert(equipped, uid)
	end
	writePets(player, inventory, equipped, nextId + 1)
	return true
end

-- Ajándék pet (napi jutalom, GDD 8): tojás nélkül a leltárba, ha van szabad aktív hely, fel is szereli.
-- Visszaad: igaz, ha sikerült (hamis, ha tele a leltár vagy nincs ilyen pet).
function PetService.grant(player: Player, petId: string): boolean
	local raw, inventory, equipped, nextId = snapshot(player)
	if not raw or not PetConfig.List[petId] or #inventory >= PetConfig.MaxInventory then
		return false
	end
	table.insert(inventory, { uid = nextId, id = petId, golden = false })
	if #equipped < PetConfig.ActiveSlots then
		table.insert(equipped, nextId)
	end
	writePets(player, inventory, equipped, nextId + 1)
	return true
end

local function indexOfUid(list: { any }, uid: number, field: string?): number?
	for i, item in list do
		local value = if field then item[field] else item
		if value == uid then
			return i
		end
	end
	return nil
end

local actions = {}

function actions.equip(player: Player, uid: unknown)
	local raw, inventory, equipped, nextId = snapshot(player)
	if not raw or type(uid) ~= "number" or not indexOfUid(inventory, uid, "uid") then
		return
	end
	if indexOfUid(equipped, uid) or #equipped >= Formulas.petSlots(raw) then
		return
	end
	table.insert(equipped, uid)
	writePets(player, inventory, equipped, nextId)
end

function actions.unequip(player: Player, uid: unknown)
	local raw, inventory, equipped, nextId = snapshot(player)
	local index = raw and type(uid) == "number" and indexOfUid(equipped, uid)
	if not index then
		return
	end
	table.remove(equipped, index)
	writePets(player, inventory, equipped, nextId)
end

function actions.delete(player: Player, uid: unknown)
	local raw, inventory, equipped, nextId = snapshot(player)
	local index = raw and type(uid) == "number" and indexOfUid(inventory, uid, "uid")
	if not index then
		return
	end
	table.remove(inventory, index)
	local equippedIndex = indexOfUid(equipped, uid :: number)
	if equippedIndex then
		table.remove(equipped, equippedIndex)
	end
	writePets(player, inventory, equipped, nextId)
end

-- 5 azonos (nem arany) pet → 1 arany. Elsőként a nem felszerelteket használja fel;
-- ha felszereltet is felhasznált, a helyére az új arany pet kerül.
function actions.golden(player: Player, petId: unknown)
	local raw, inventory, equipped, nextId = snapshot(player)
	if not raw or type(petId) ~= "string" or not PetConfig.List[petId] then
		return
	end

	local candidates = {}
	for _, pet in inventory do
		if pet.id == petId and not pet.golden then
			table.insert(candidates, pet.uid)
		end
	end
	if #candidates < PetConfig.GoldenCount then
		return
	end
	table.sort(candidates, function(a, b)
		local aEquipped = indexOfUid(equipped, a) ~= nil
		local bEquipped = indexOfUid(equipped, b) ~= nil
		if aEquipped ~= bEquipped then
			return not aEquipped
		end
		return a < b
	end)

	local usedEquipped = false
	for i = 1, PetConfig.GoldenCount do
		local uid = candidates[i]
		local index = indexOfUid(inventory, uid, "uid")
		if index then
			table.remove(inventory, index)
		end
		local equippedIndex = indexOfUid(equipped, uid)
		if equippedIndex then
			table.remove(equipped, equippedIndex)
			usedEquipped = true
		end
	end

	local uid = nextId
	table.insert(inventory, { uid = uid, id = petId, golden = true })
	if usedEquipped or #equipped < Formulas.petSlots(raw) then
		table.insert(equipped, uid)
	end
	writePets(player, inventory, equipped, nextId + 1)
end

-- A talapzat helyén a sziget szalma fészke (a tojás alja 2 studnál ül benne); amíg töltődik (vagy ha nem
-- sikerül), a fa talapzat látszik.
local function placeNest(pedestal: BasePart, base: Vector3, index: number)
	task.spawn(function()
		local yaw = index * 1.7
		local nest = IslandBuilder.prop("Nest", CFrame.new(base) * CFrame.Angles(0, yaw, 0), 1, pedestal.Parent)
		if nest and pedestal.Parent then
			nest.Name = `EggNest{index}`
			pedestal.Transparency = 1
		elseif nest then
			nest:Destroy()
		end
	end)
end

-- Tojás tér (a farmon): 4 talapzat tojással, felirat (név, ár, esélyek) és "Nyisd ki" prompt.
local function buildPlaza()
	local folder = Instance.new("Folder")
	folder.Name = "EggPlaza"
	folder.Parent = workspace

	local plaza = PetConfig.Plaza
	local count = #PetConfig.Eggs
	for index, egg in PetConfig.Eggs do
		local base = plaza.Center + plaza.Along * ((index - (count + 1) / 2) * plaza.Spacing)

		local pedestal = Instance.new("Part")
		pedestal.Name = `EggPedestal{index}`
		pedestal.Anchored = true
		pedestal.Size = Vector3.new(6, 2, 6)
		pedestal.CFrame = CFrame.new(base + Vector3.new(0, 1, 0))
		pedestal.Color = Palette.Wood
		pedestal.Material = Enum.Material.WoodPlanks
		pedestal.Parent = folder
		placeNest(pedestal, base, index)

		-- a tojás: tartó Part (ütköző, felirat, promptok), rajta a voxel modell, ami lassan forog (így a tér
		-- mindkét oldaláról látszik a díszítése). Amíg a modell töltődik, a régi gömb a helyőrző.
		local eggSize = (egg.Model and VoxelModel.size(egg.Model)) or Vector3.new(4, 5, 4)
		local eggPart = Instance.new("Part")
		eggPart.Name = `Egg{index}`
		eggPart.Anchored = true
		eggPart.Size = eggSize
		eggPart.CFrame = CFrame.new(base + Vector3.new(0, 2 + eggSize.Y / 2, 0))
		eggPart.Color = egg.Color
		eggPart.Material = Enum.Material.SmoothPlastic
		local mesh = Instance.new("SpecialMesh")
		mesh.MeshType = Enum.MeshType.Sphere
		mesh:SetAttribute("Placeholder", true)
		mesh.Parent = eggPart
		eggPart:SetAttribute("EggIndex", index)
		eggPart.Parent = folder
		eggStands[index] = eggPart
		if egg.Model then
			VoxelModel.attach(eggPart, egg.Model, { spin = EGG_SPIN })
		end

		-- felirat: csak név + ár, a világban fix méretben (stud: a tojással együtt nő / zsugorodik, a kamera
		-- zoomja nem változtatja a tojáshoz mért méretét; playteszt 2026-12-17). Az esélyeket a kliens mutatja
		-- egy kártyán a promptok mellett, amikor a tojásnál állsz (PromptController, "EggOdds" attribútum).
		local gui = Instance.new("BillboardGui")
		gui.Name = "EggInfo"
		gui.Size = UDim2.fromScale(10, 2.3) -- BillboardGui-nál a Scale studban értendő
		gui.StudsOffsetWorldSpace = Vector3.new(0, eggSize.Y / 2 + 1.6, 0)
		gui.LightInfluence = 0
		gui.MaxDistance = 140
		local layout = Instance.new("UIListLayout")
		layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
		layout.SortOrder = Enum.SortOrder.LayoutOrder
		layout.Parent = gui

		local lines = {
			{ "Name", egg.Name, Palette.White, 0.56 },
			-- az ár a játékos bevételétől függ (Formulas.eggPrice): a kliens írja át játékosonként
			{ "Price", NumberFormat.money(egg.Price), Palette.Money, 0.44 },
		}
		for order, line in lines do
			local label = Instance.new("TextLabel")
			label.Name = line[1]
			label.LayoutOrder = order
			label.BackgroundTransparency = 1
			label.Size = UDim2.fromScale(1, line[4])
			label.Font = Enum.Font.FredokaOne
			label.TextScaled = true
			label.Text = line[2]
			label.TextColor3 = line[3]
			Ui.worldText(label)
			label.Parent = gui
		end
		gui.Parent = eggPart

		local prompt = Instance.new("ProximityPrompt")
		prompt.ActionText = `Open ({NumberFormat.money(egg.Price)})`
		prompt.ObjectText = egg.Name
		prompt.Style = Enum.ProximityPromptStyle.Custom -- drawn by the client's PromptController (UI Kit card)
		prompt:SetAttribute("Color", "Pink")
		prompt:SetAttribute("Icon", Ui.Icons.Egg)
		prompt:SetAttribute("EggOdds", index) -- a kliens az esély kártyát a promptok mellé teszi
		-- a tojás promptjait nem a PromptController rajzolja, hanem a tojás közös panelje (EggOddsController):
		-- esélyek + a három gomb egy kártyán, a világban fix méretben
		prompt:SetAttribute("Panel", true)
		prompt.KeyboardKeyCode = Enum.KeyCode.E
		prompt.HoldDuration = 0
		prompt.MaxActivationDistance = plaza.OpenDistance
		prompt.RequiresLineOfSight = false
		prompt.Parent = eggPart
		prompt.Triggered:Connect(function(player)
			PetService.openEgg(player, index)
		end)

		-- GDD 6.2 (döntés 2026-11-15): a tojásnál lehet 1-et vagy 3-at nyitni; a 3-as nyitás az "Open 3 Eggs"
		-- gamepass (örökre), mellette a "Fast Open" gamepass. Gamepass nélkül a prompt a vásárlást indítja.
		-- A szövegüket / láthatóságukat játékosonként a kliens állítja (ShopEffectsController, "EggPrompt").
		local function extraPrompt(kind: string, row: number, key: Enum.KeyCode, passKey: string, open: (Player) -> ())
			local extra = Instance.new("ProximityPrompt")
			extra.Name = `{kind}Prompt`
			extra.ActionText = kind
			extra.ObjectText = egg.Name
			extra.Style = Enum.ProximityPromptStyle.Custom
			extra:SetAttribute("Color", "Yellow")
			extra:SetAttribute("Icon", Ui.Icons.Egg)
			extra:SetAttribute("Row", row)
			extra:SetAttribute("EggPrompt", kind)
			extra:SetAttribute("EggPrice", egg.Price)
			extra:SetAttribute("Panel", true)
			extra.KeyboardKeyCode = key
			extra.HoldDuration = 0
			extra.MaxActivationDistance = plaza.OpenDistance
			extra.RequiresLineOfSight = false
			extra.Parent = eggPart
			extra.Triggered:Connect(function(player)
				local data = DataService.get(player)
				if data and Formulas.hasPass(data(), passKey) then
					open(player)
				else
					PetService.requestPass(player, passKey)
				end
			end)
		end
		extraPrompt("Open3", 1, Enum.KeyCode.R, "TripleEgg", function(player)
			PetService.openEgg(player, index, true)
		end)
		extraPrompt("FastOpen", 2, Enum.KeyCode.F, "FastEgg", function(_player) end)
	end
end

function PetService.init()
	buildPlaza()
end

function PetService.start()
	Guard.connect(Remotes.PetAction, function(player, action: unknown, arg: unknown)
		local handler = type(action) == "string" and actions[action]
		if handler then
			handler(player, arg)
		end
	end)

	-- belépéskor a követő petek attribútuma
	local function setup(player: Player)
		local data = DataService.wait(player)
		if not data then
			return
		end
		local raw = data()
		writePets(player, raw.pets.inventory, raw.pets.equipped, raw.pets.nextId)
	end
	Players.PlayerAdded:Connect(setup)
	for _, player in Players:GetPlayers() do
		task.spawn(setup, player)
	end
	Players.PlayerRemoving:Connect(function(player)
		crackingUntil[player] = nil
	end)
end

return PetService
