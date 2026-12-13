-- A telek felépítése kódból (GDD 3.1). A dobozok az ütközők, a feliratok gazdái és a helyőrzők; a voxel
-- modellek (Voxel biblia 9–10.: futószalag, tálca, slot, padek) ezekre kerülnek, amint a meshek betöltődtek.
-- A kód a part neveket és a Config.Plot pozíciókat használja.
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Ui = require(ReplicatedStorage.Shared.Ui)
local Formulas = require(ReplicatedStorage.Shared.Formulas)
local VoxelModel = require(ReplicatedStorage.Shared.VoxelModel)
local Billboard = require(script.Parent.Billboard)

local Palette = Config.Palette
local Layout = Config.Plot

export type PlotRefs = {
	index: number,
	origin: CFrame,
	model: Model,
	ovens: Folder,
	customers: Folder,
	chefs: Folder,
	generationBoard: { [string]: GuiObject },
	slotMarkers: { BasePart },
	pads: { [string]: BasePart },
	labels: { [string]: { [string]: TextLabel } },
	alerts: { [string]: BillboardGui },
	counterXpFill: Frame,
	counter: BasePart,
	sign: TextLabel,
}

local PlotBuilder = {}

local Textures = Config.VoxelModels.Textures

-- Pixel art textúra egy nagy felületre (padló, platform), studs: egy csempe mérete
local function addTexture(part: BasePart, face: Enum.NormalId, texture: string, u: number, v: number)
	local tex = Instance.new("Texture")
	tex.Name = `Tiles{face.Name}`
	tex.Texture = texture
	tex.Face = face
	tex.StudsPerTileU = u
	tex.StudsPerTileV = v
	tex.Parent = part
end

-- a kliens görgeti ezeket a textúrákat (ConveyorScrollController): Speed attribútum, stud/mp
PlotBuilder.ScrollTag = "ConveyorScroll"

-- Voxel modellek a padokra. yaw: a modell eleje (π = az utca felé, +Z), stand: a tartó (ütköző) magassága,
-- hogy a játékos a modell tetején álljon. A többi rálépős pad (nem asztal, nem Flat) a Pad_Button gombot
-- kapja, arányosan a pad méretére nagyítva; a párnája a pad színét veszi át.
local PAD_MODELS: { [string]: { model: string, yaw: number?, stand: number? } } = {
	Pickup = { model = "Collector_Tray" }, -- a belső alja = Pickup.Height (ott áll a halom)
	Merge = { model = "Merge_Pad", yaw = math.pi }, -- a felirat a spawn felől olvasható
	Collect = { model = "Cash_Pallet", stand = 0.75 }, -- a pénzkupacok az utca felé, a deszkán állsz
	Deposit = { model = "DropOff_Table" }, -- asztal: a lap teteje = Deposit.Height (ott áll a kupac)
}
local BUTTON_MODEL = "Pad_Button"

-- Futószalag elemek (plot.py): egy szegmens 4 stud, a vég 3 stud
local SEGMENT = 4
local END_LENGTH = 3
local BELT_WIDTH = 3.5 -- a sínek között
local ARROW_TILE = 2 -- egy nyíl hossza a haladás irányában

local function makePart(name: string, size: Vector3, cframe: CFrame, color: Color3, parent: Instance): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.Size = size
	part.CFrame = cframe
	part.Color = color
	part.Material = Enum.Material.SmoothPlastic
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = parent
	return part
end

local function titleInfo(adornee: BasePart, height: number, width: number, icon: string?): { [string]: TextLabel }
	return Billboard.new(adornee, {
		offset = Vector3.new(0, height, 0),
		size = Vector2.new(width, width * 0.4),
		-- messziről a sok pad felirat egymásra torlódott (playteszt 2026-12-13): csak a telek közeléből látszik
		maxDistance = 85,
		lines = {
			{ name = "Title", height = 0.55 },
			{ name = "Info", color = Palette.Money, height = 0.45, icon = icon },
		},
	})
end

function PlotBuilder.build(index: number, parent: Instance): PlotRefs
	local origin = Formulas.plotOrigin(index)
	local floorTop = Layout.FloorTop

	local function at(x: number, y: number, z: number): CFrame
		return origin * CFrame.new(x, y, z)
	end

	local model = Instance.new("Model")
	model.Name = `Plot{index}`
	-- StreamingEnabled (GDD 12.2): a telek egyben jön / megy; a tulajdonosnak mindig betöltve (PlotService)
	model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	model:SetAttribute("Index", index)
	model:SetAttribute("Origin", origin)

	local refs = {
		index = index,
		origin = origin,
		model = model,
		pads = {},
		labels = {},
		alerts = {},
	} :: any

	-- Padló
	local floor =
		makePart("Floor", Vector3.new(Layout.Size.X, 1, Layout.Size.Y), at(0, floorTop - 0.5, 0), Palette.Floor, model)
	model.PrimaryPart = floor
	addTexture(floor, Enum.NormalId.Top, Textures.FloorTiles, 8, 8)

	-- Emelt platform a sütőknek; az eleje a fal a collector mögött
	local platform = Layout.Platform
	local platformTop = Formulas.platformTop()
	local backEdge = -Layout.Size.Y / 2
	local platformPart = makePart(
		"Platform",
		Vector3.new(Layout.Size.X, platform.Height, platform.FrontZ - backEdge),
		at(0, floorTop + platform.Height / 2, (platform.FrontZ + backEdge) / 2),
		Palette.Platform,
		model
	)
	-- terrakotta csempe a tetején, metrócsempe acél peremmel az oldalfalakon
	addTexture(platformPart, Enum.NormalId.Top, Textures.PlatformTop, 8, 8)
	for _, face in { Enum.NormalId.Front, Enum.NormalId.Back, Enum.NormalId.Left, Enum.NormalId.Right } do
		addTexture(platformPart, face, Textures.PlatformWall, 8, platform.Height)
	end

	-- 1. Sütősor: slot jelölők (a zárolt slotok rejtve) + mappa a sütőknek
	local slots = Instance.new("Folder")
	slots.Name = "Slots"
	slots.Parent = model
	refs.slotMarkers = {}
	-- a talapzat a platform tetején áll (0.02 studdal belesüllyesztve, hogy ne legyen rés), a sütő rá kerül
	-- (OvenService). Korábban a platformba volt süllyesztve, és a 0.04 studnyi kilógó rész laposabb szögből
	-- eltűnt / villogott.
	local slotSize = VoxelModel.size("Oven_Slot") or Vector3.new(5.8, 0.4, 5.8)
	for slot = 1, Config.Ovens.MaxSlots do
		local marker = makePart(
			`Slot{slot}`,
			Vector3.new(5.8, slotSize.Y, 5.8),
			origin * Formulas.slotCFrame(slot) * CFrame.new(0, slotSize.Y / 2 - 0.02, 0),
			Palette.SlotMarker,
			slots
		)
		marker.CanCollide = false
		VoxelModel.setVisible(marker, slot <= Config.Ovens.StartSlots)
		VoxelModel.attach(marker, "Oven_Slot")
		refs.slotMarkers[slot] = marker
	end

	local ovens = Instance.new("Folder")
	ovens.Name = "Ovens"
	ovens.Parent = model
	refs.ovens = ovens

	-- 2. Futószalag (két oldalról középre) + csúszda a fal széléig
	local conveyor = Layout.Conveyor
	local collector = Layout.Pads.Pickup
	local conveyorPart = makePart(
		"Conveyor",
		Vector3.new(conveyor.HalfLength * 2, conveyor.Height, conveyor.Width),
		at(collector.Position.X, platformTop + conveyor.Height / 2, conveyor.Z),
		Palette.Conveyor,
		model
	)
	local chuteLength = platform.FrontZ - conveyor.Z
	local chutePart = makePart(
		"Chute",
		Vector3.new(conveyor.Width, conveyor.Height, chuteLength),
		at(collector.Position.X, platformTop + conveyor.Height / 2, conveyor.Z + chuteLength / 2),
		Palette.Conveyor,
		model
	)
	PlotBuilder.buildConveyor(model, origin, { conveyorPart, chutePart })

	-- Ritkaság-esély tábla a falon, a collector mellett (GDD 3.4)
	local board = Layout.RarityBoard
	local boardPart = makePart(
		"RarityBoard",
		Vector3.new(board.Size.X, board.Size.Y, 0.2),
		at(board.X, floorTop + platform.Height / 2, platform.FrontZ + 0.1),
		Palette.Panel,
		model
	)
	PlotBuilder.buildRarityBoard(boardPart)
	VoxelModel.attach(boardPart, "Board_Frame_Rarity", { yaw = math.pi, keepHolder = true, lower = 0.6 })

	-- 6. Eladópult + placeholder vendégsor
	local counterConfig = Layout.Counter
	local counter = makePart(
		"Counter",
		counterConfig.Size,
		at(counterConfig.Position.X, floorTop + counterConfig.Size.Y / 2, counterConfig.Position.Y),
		Palette.Wood,
		model
	)
	-- Pult felirat: szint + sebesség, készlet, XP sáv (GDD 3.1: "pult szint + XP bar")
	refs.labels.Counter = Billboard.new(counter, {
		offset = Vector3.new(0, 6, 0),
		size = Vector2.new(12, 5.4),
		lines = {
			{ name = "Title", height = 0.36 },
			{ name = "Info", color = Palette.Money, height = 0.3, icon = Ui.Icons.Schnitzel },
			{ name = "Xp", color = Palette.Lemon, height = 0.2 },
		},
	})
	local xpBar = Instance.new("Frame")
	xpBar.Name = "XpBar"
	xpBar.LayoutOrder = 4
	xpBar.Size = UDim2.fromScale(0.7, 0.1)
	xpBar.BackgroundColor3 = Palette.Panel
	xpBar.BorderSizePixel = 0
	local xpFill = Instance.new("Frame")
	xpFill.Name = "Fill"
	xpFill.Size = UDim2.fromScale(0, 1)
	xpFill.BackgroundColor3 = Palette.Lemon
	xpFill.BorderSizePixel = 0
	xpFill.Parent = xpBar
	xpBar.Parent = refs.labels.Counter.Title.Parent
	refs.counterXpFill = xpFill
	refs.counter = counter
	PlotBuilder.setCounterStage(refs, 1)

	-- Sütő-generáció tábla (GDD 3.7): a GenerationService írja ki az állást
	local boardConfig = Layout.GenerationBoard
	local genBoard = makePart(
		"GenerationBoard",
		Vector3.new(0.5, boardConfig.Size.Y, boardConfig.Size.X),
		at(boardConfig.Position.X, floorTop + boardConfig.Size.Y / 2, boardConfig.Position.Y),
		Palette.Panel,
		model
	)
	refs.generationBoard = PlotBuilder.buildGenerationBoard(genBoard)
	-- fa keret a tábla körül (a tábla a -X felé néz, a keret szélessége a Z tengely mentén)
	VoxelModel.attach(genBoard, "Board_Frame_Generation", { yaw = math.pi / 2, keepHolder = true })

	-- Chef pihenőhely + a chefek állapota (a ChefService írja, a kliens rajzolja ki)
	local rest = Layout.ChefRest
	local restPart = makePart(
		"ChefRest",
		Vector3.new(rest.Size.X, 0.2, rest.Size.Y),
		at(rest.Position.X, floorTop + 0.1, rest.Position.Y),
		Palette.ChefRest,
		model
	)
	restPart.CanCollide = false
	VoxelModel.attach(restPart, "ChefRest_Rug")
	local restLabel = Billboard.new(restPart, {
		offset = Vector3.new(0, 3, 0),
		size = Vector2.new(10, 1.4),
		lines = { { name = "Title", color = Palette.White, height = 1 } },
	})
	restLabel.Title.Text = "Chef Rest"

	local chefs = Instance.new("Folder")
	chefs.Name = "Chefs"
	chefs.Parent = model
	refs.chefs = chefs

	-- Vendégek mappája (a CustomerService tölti fel a tulajdonos barátaival)
	local customers = Instance.new("Folder")
	customers.Name = "Customers"
	customers.Parent = model
	refs.customers = customers

	-- 3–8. Rálépős padek
	for key, pad in Layout.Pads do
		local height = pad.Height or 0.3
		local part
		if pad.Table then
			-- asztal: lap a megadott magasságban + 4 láb
			local thickness = 0.5
			part = makePart(
				key,
				Vector3.new(pad.Size.X, thickness, pad.Size.Y),
				at(pad.Position.X, floorTop + height - thickness / 2, pad.Position.Y),
				pad.Color,
				model
			)
			-- a lábak helyőrzők (a voxel asztal megjelenésekor eltűnnek), a lap marad ütközőnek
			local legHeight = height - thickness
			for _, corner in { Vector2.new(-1, -1), Vector2.new(1, -1), Vector2.new(-1, 1), Vector2.new(1, 1) } do
				local leg = makePart(
					`{key}Leg`,
					Vector3.new(0.6, legHeight, 0.6),
					at(
						pad.Position.X + corner.X * (pad.Size.X / 2 - 0.5),
						floorTop + legHeight / 2,
						pad.Position.Y + corner.Y * (pad.Size.Y / 2 - 0.5)
					),
					Palette.Wood,
					part
				)
				leg:SetAttribute("Placeholder", true)
			end
			local spec = PAD_MODELS[key]
			if spec then
				VoxelModel.attach(part, spec.model, { yaw = spec.yaw, lower = legHeight })
			end
		else
			-- a voxel modell (ha van) a tartó aljára kerül; a tartó magassága = ahol a játékos áll
			local spec = PAD_MODELS[key] or (not pad.Flat and { model = BUTTON_MODEL } or nil)
			local scale = 1
			local modelSize = spec and VoxelModel.size(spec.model)
			if spec and spec.model == BUTTON_MODEL and modelSize then
				scale = math.min(pad.Size.X / modelSize.X, pad.Size.Y / modelSize.Z)
				height = modelSize.Y * scale
			elseif spec and spec.stand then
				height = spec.stand
			end
			part = makePart(
				key,
				Vector3.new(pad.Size.X, height, pad.Size.Y),
				at(pad.Position.X, floorTop + height / 2, pad.Position.Y),
				pad.Color,
				model
			)
			-- nem Neon: a gomb párnája (Tint) a pad anyagát veszi át, neonnal túl rikító volt
			if spec then
				VoxelModel.attach(part, spec.model, { yaw = spec.yaw, fit = spec.model == BUTTON_MODEL })
			end
		end
		refs.pads[key] = part

		local labelHeight = pad.LabelHeight or 4.5
		local labels = titleInfo(
			part,
			labelHeight,
			pad.LabelWidth or math.max(pad.Size.X, 7),
			if key == "Pickup" or key == "Deposit" then Ui.Icons.Schnitzel else nil
		)
		labels.Title.Text = pad.Title
		refs.labels[key] = labels

		-- Szűk keresztmetszet jelzés: nagy piros "!" a felirat felett (alapból rejtve)
		local alert = Billboard.new(part, {
			offset = Vector3.new(0, labelHeight + 3.2, 0),
			size = Vector2.new(2.6, 2.6),
			maxDistance = 200,
			lines = { { name = "Mark", color = Palette.Danger, height = 1 } },
		})
		alert.Mark.Text = "!"
		local alertGui = alert.Mark.Parent :: BillboardGui
		alertGui.Name = "Alert"
		alertGui.AlwaysOnTop = true
		alertGui.Enabled = false
		refs.alerts[key] = alertGui
	end

	-- Tulajdonos tábla
	local post =
		makePart("SignPost", Vector3.new(1, 10, 1), at(Layout.Sign.X, floorTop + 5, Layout.Sign.Y), Palette.Wood, model)
	refs.sign = Billboard.new(post, {
		offset = Vector3.new(0, 7, 0),
		size = Vector2.new(16, 3),
		maxDistance = 300,
		lines = { { name = "Owner", color = Palette.Lemon, height = 1 } },
	}).Owner
	refs.sign.Text = "Free Plot"
	VoxelModel.attach(post, "Sign_Post")

	model.Parent = parent
	return refs
end

-- A pult kinézete a szintjéből (Config.Sell.Counter.Stages): a modell eleje az utca felé (+Z) néz, a
-- felirat a modell fölé kerül. A SellService minden frissítéskor hívja (azonos fokozatnál nem csinál semmit).
function PlotBuilder.setCounterStage(refs: PlotRefs, stage: number)
	local name = Config.VoxelModels.Counters[stage]
	if not name then
		return
	end
	local counter = refs.counter
	VoxelModel.attach(counter, name, { yaw = math.pi })
	local size = VoxelModel.size(name)
	if size then
		-- a modell teteje a pult Part közepétől; a felirat ennél 3 studdal feljebb
		local top = size.Y - counter.Size.Y / 2
		local offset = math.max(6, top + 3.2)
		counter:SetAttribute("LabelOffset", offset)
		local gui = refs.labels.Counter.Title.Parent :: BillboardGui
		gui.StudsOffsetWorldSpace = Vector3.new(0, offset, 0)
	end
end

-- A futószalag voxel elemei + a görgetett nyilak. A fő szalag két végéről középre fut (x = collector X),
-- ott a csúszda +Z felé a platform széléig. holders: a szürke dobozok, a modellek megjelenésekor eltűnnek
-- (ütközőnek maradnak).
function PlotBuilder.buildConveyor(model: Model, origin: CFrame, holders: { BasePart })
	local conveyor = Layout.Conveyor
	local x0 = Layout.Pads.Pickup.Position.X
	local z0 = conveyor.Z
	local frontZ = Layout.Platform.FrontZ
	local top = Formulas.platformTop()

	-- {modell, x, z, yaw}; a yaw a modell lokális tengelyeihez (plot.py: a szalag a modell -X irányába mutat,
	-- a vég motorja a +X oldalon, a csomópont nyitott oldala a modell -Z oldalán)
	local pieces = { { "Conveyor_Junction", x0, z0, math.pi } }
	local count = math.ceil((conveyor.HalfLength - END_LENGTH - SEGMENT / 2) / SEGMENT)
	for _, side in { -1, 1 } do
		local yaw = if side > 0 then 0 else math.pi
		table.insert(pieces, { "Conveyor_End", x0 + side * (conveyor.HalfLength - END_LENGTH / 2), z0, yaw })
		for i = 0, count - 1 do
			table.insert(pieces, { "Conveyor_Straight", x0 + side * (SEGMENT + i * SEGMENT), z0, 0 })
		end
	end
	local chuteStart = z0 + SEGMENT / 2
	local chuteCount = math.max(1, math.round((frontZ - chuteStart) / SEGMENT))
	for k = 0, chuteCount - 1 do
		local z = frontZ - SEGMENT / 2 - (chuteCount - 1 - k) * SEGMENT
		local name = if k == chuteCount - 1 then "Conveyor_Spout" else "Conveyor_Straight"
		table.insert(pieces, { name, x0, z, math.pi / 2 })
	end

	VoxelModel.whenLoaded({ "Conveyor_Straight", "Conveyor_End", "Conveyor_Junction", "Conveyor_Spout" }, function()
		local folder = Instance.new("Folder")
		folder.Name = "ConveyorModel"
		for _, piece in pieces do
			local cframe = origin * CFrame.new(piece[2], top, piece[3]) * CFrame.Angles(0, piece[4], 0)
			VoxelModel.create(piece[1], cframe).Parent = folder
		end
		folder.Parent = model
		for _, holder in holders do
			holder.Transparency = 1
		end
	end)

	-- Nyilak a gumiszalagon. A Top lapon a textúra U tengelye a Part -X irányába mutat (Studióban mérve),
	-- ezért a hordozó Part -X tengelye a haladás iránya; a kliens (ConveyorScrollController) erre görgeti.
	local beltTop = top + conveyor.Height
	local runLength = conveyor.HalfLength - END_LENGTH - SEGMENT / 2
	local runCenter = (SEGMENT / 2 + conveyor.HalfLength - END_LENGTH) / 2
	local runs = {
		-- {közép x, közép z, hossz, yaw}
		{ x0 - runCenter, z0, runLength, math.pi }, -- bal ág: +X felé (középre)
		{ x0 + runCenter, z0, runLength, 0 }, -- jobb ág: -X felé (középre)
		{ x0, (chuteStart + frontZ - 0.5) / 2, frontZ - 0.5 - chuteStart, math.pi / 2 }, -- csúszda: +Z felé
	}
	for i, run in runs do
		local carrier = Instance.new("Part")
		carrier.Name = `ConveyorArrows{i}`
		carrier.Anchored = true
		carrier.CanCollide = false
		carrier.CanQuery = false
		carrier.CanTouch = false
		carrier.CastShadow = false
		carrier.Transparency = 1
		carrier.Size = Vector3.new(run[3], 0.05, BELT_WIDTH)
		carrier.CFrame = origin * CFrame.new(run[1], beltTop + 0.04, run[2]) * CFrame.Angles(0, run[4], 0)
		local texture = Instance.new("Texture")
		texture.Name = "Arrows"
		texture.Texture = Config.VoxelModels.Textures.ConveyorArrows
		texture.Face = Enum.NormalId.Top
		texture.StudsPerTileU = ARROW_TILE
		texture.StudsPerTileV = BELT_WIDTH
		texture:SetAttribute("Speed", conveyor.Speed)
		CollectionService:AddTag(texture, PlotBuilder.ScrollTag)
		texture.Parent = carrier
		carrier.Parent = model
	end
end

-- A ritkaság-esélyek kiírása a falra (a Config.Rarities alapján, így mindig naprakész).
-- Legfeljebb két tizedes (96.4%, 0.5%); ami ennél kisebb, az "<0.01%" (ne legyen belőle 0%).
local function formatChance(chance: number): string
	local percent = chance * 100
	if percent > 0 and percent < 0.005 then
		return "<0.01%"
	end
	local text = string.format("%.2f", percent)
	text = (text:gsub("0+$", ""))
	text = (text:gsub("%.$", ""))
	return text .. "%"
end

function PlotBuilder.buildRarityBoard(boardPart: BasePart)
	local gui = Instance.new("SurfaceGui")
	gui.Name = "Chances"
	gui.Face = Enum.NormalId.Back -- +Z: a játékos felé
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 40
	gui.LightInfluence = 0
	gui.Adornee = boardPart

	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	layout.Padding = UDim.new(0.01, 0)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = gui

	local rarities = Config.Rarities.List
	local normalChance = 1
	for i = 2, #rarities do
		normalChance -= rarities[i].Chance
	end

	local entries = { { "Chance", "rarity", Palette.White } }
	for i, rarity in rarities do
		local chance = if i == 1 then normalChance else rarity.Chance
		table.insert(entries, { rarity.Name, formatChance(chance), rarity.Color })
	end

	for order, entry in entries do
		local column = Instance.new("Frame")
		column.LayoutOrder = order
		column.BackgroundTransparency = 1
		column.Size = UDim2.fromScale(0.95 / #entries, 0.9)
		column.Parent = gui

		for row, line in { { entry[1], 0, 0.5 }, { entry[2], 0.5, 0.5 } } do
			local label = Instance.new("TextLabel")
			label.BackgroundTransparency = 1
			label.Position = UDim2.fromScale(0, line[2])
			label.Size = UDim2.fromScale(1, line[3])
			label.Font = Enum.Font.FredokaOne
			label.TextScaled = true
			label.TextWrapped = true
			label.Text = line[1]
			label.TextColor3 = if row == 1 then entry[3] else Palette.White
			Ui.worldText(label)
			label.Parent = column
		end
	end

	gui.Parent = boardPart
end

-- Sütő-generáció tábla: cím, jelenlegi generáció, következő generáció + progress sáv.
-- A tábla a telek közepe felé (-X) néz.
function PlotBuilder.buildGenerationBoard(board: BasePart): { [string]: GuiObject }
	local gui = Instance.new("SurfaceGui")
	gui.Name = "Generation"
	gui.Face = Enum.NormalId.Left -- -X: a telek közepe felé
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 40
	gui.LightInfluence = 0
	gui.Adornee = board

	local layout = Instance.new("UIListLayout")
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	layout.Padding = UDim.new(0.03, 0)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = gui

	local refs = {}
	for order, line in
		{
			{ "Title", 0.2, Palette.Gold },
			{ "Current", 0.2, Palette.White },
			{ "Next", 0.17, Palette.Lemon },
		}
	do
		local label = Instance.new("TextLabel")
		label.Name = line[1]
		label.LayoutOrder = order
		label.BackgroundTransparency = 1
		label.Size = UDim2.fromScale(0.92, line[2])
		label.Font = Enum.Font.FredokaOne
		label.TextScaled = true
		label.TextColor3 = line[3]
		Ui.worldText(label)
		label.Text = ""
		label.Parent = gui
		refs[line[1]] = label
	end
	refs.Title.Text = "OVEN GENERATION"

	local bar = Instance.new("Frame")
	bar.Name = "Bar"
	bar.LayoutOrder = 4
	bar.Size = UDim2.fromScale(0.85, 0.1)
	bar.BackgroundColor3 = Palette.Stroke
	bar.BorderSizePixel = 0
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.5, 0)
	corner.Parent = bar
	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.Size = UDim2.fromScale(0, 1)
	fill.BackgroundColor3 = Palette.Lemon
	fill.BorderSizePixel = 0
	local fillCorner = corner:Clone()
	fillCorner.Parent = fill
	fill.Parent = bar
	bar.Parent = gui
	refs.Fill = fill

	gui.Parent = board
	return refs
end

-- Közös talaj + utca + spawn (csak ha a place-ben még nincs).
function PlotBuilder.buildWorld(parent: Instance)
	if not workspace:FindFirstChild("Baseplate") and not workspace:FindFirstChild("Ground") then
		local ground = makePart("Ground", Vector3.new(460, 1, 260), CFrame.new(0, -0.5, 0), Palette.Ground, parent)
		ground.Material = Enum.Material.Grass
	end

	local street = makePart("Street", Vector3.new(400, 0.1, 36), CFrame.new(0, 0.05, 0), Palette.Street, parent)
	street.CanCollide = false

	if not workspace:FindFirstChildWhichIsA("SpawnLocation", true) then
		local spawn = Instance.new("SpawnLocation")
		spawn.Name = "StreetSpawn"
		spawn.Anchored = true
		spawn.Size = Vector3.new(8, 0.4, 8)
		spawn.CFrame = CFrame.new(0, 0.2, 0)
		spawn.Neutral = true
		spawn.Duration = 0
		spawn.Transparency = 1
		spawn.CanCollide = false
		spawn.Parent = parent
	end
end

return PlotBuilder
