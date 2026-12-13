-- A schnitzel darabok kinézete (Voxel biblia): a voxel MeshPart sablont klónozza
-- (ReplicatedStorage.Assets.Schnitzels.<név>). Ha a sablon hiányzik, a régi egyszínű Part placeholder marad.
-- A sablonok a place-ben élnek, nem a Rojo-fában (a MeshPart MeshId-ját a Rojo nem tudja szinkronizálni).
-- Sablon-attribútumok: Level (melyik sütőszint terméke) vagy Event (event schnitzel sorszáma), Voxels (a modell mérete voxelben: X szél., Y mag., Z mély.).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Palette = require(script.Parent.Config.Palette)
local Rarities = require(script.Parent.Config.Rarities).List

local SchnitzelModel = {}

SchnitzelModel.Default = "SM_Schnitzel_01_SertesRantott"

-- Az alap darab (1. modell) ennyi voxel széles: a size.X erre vonatkozik, így a nagyobb modellek
-- (pl. a 48 voxeles óriás) arányosan nagyobbak maradnak.
local BASE_WIDTH = 32

local function folder(): Instance?
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	return assets and assets:FindFirstChild("Schnitzels")
end

local function template(name: string?): MeshPart?
	local templates = folder()
	local found = templates and templates:FindFirstChild(name or SchnitzelModel.Default)
	return if found and found:IsA("MeshPart") then found else nil
end

local byLevel: { [number]: string }? = nil

-- Melyik sablon tartozik egy sütőszinthez (a sablon Level attribútuma alapján); ha nincs, az alap darab.
function SchnitzelModel.nameForLevel(level: number): string
	if not byLevel then
		local templates = folder()
		if not templates then
			return SchnitzelModel.Default
		end
		local map = {}
		for _, t in templates:GetChildren() do
			local l = t:GetAttribute("Level")
			if typeof(l) == "number" then
				map[l] = t.Name
			end
		end
		byLevel = map
	end
	return (byLevel :: any)[level] or SchnitzelModel.Default
end

-- Event schnitzelek (16-29, Voxel biblia 5.2): a sablon Event attribútuma a sorszám, Level nincs rajtuk,
-- így a sütők sosem ezeket gyártják. Az eventek (Panírvihar, Schnitzel Rain, Ételkritikus) mutatják őket.
local byEvent: { [number]: string }? = nil

local function eventMap(): { [number]: string }
	if not byEvent then
		local templates = folder()
		if not templates then
			return {}
		end
		local map = {}
		for _, t in templates:GetChildren() do
			local n = t:GetAttribute("Event")
			if typeof(n) == "number" then
				map[n] = t.Name
			end
		end
		byEvent = map
	end
	return byEvent :: any
end

function SchnitzelModel.nameForEvent(number: number): string
	return eventMap()[number] or SchnitzelModel.Default
end

-- Véletlen event schnitzel; weights: sorszám -> súly (alap 1, 0 = kihagyva).
function SchnitzelModel.randomEvent(rng: Random, weights: { [number]: number }?): string
	local total, pool = 0, {}
	for number, name in eventMap() do
		local w = if weights and weights[number] then weights[number] else 1
		if w > 0 then
			total += w
			table.insert(pool, { name = name, w = w })
		end
	end
	local roll = rng:NextNumber() * total
	for _, entry in pool do
		roll -= entry.w
		if roll < 0 then
			return entry.name
		end
	end
	return SchnitzelModel.Default
end

-- A darab méretezése. Mesh: egy voxel = size.X / 32, az arányok maradnak; maxWidth a vízszintes
-- kiterjedést korlátozza (pl. a szalag szélessége), maxHeight a magasságot (pl. a fej feletti toronyban a
-- magas Torony modell). A placeholder pontosan size.
function SchnitzelModel.resize(part: BasePart, size: Vector3, maxWidth: number?, maxHeight: number?)
	if part:IsA("MeshPart") then
		local voxels = part:GetAttribute("Voxels")
		local unit = size.X / BASE_WIDTH
		if typeof(voxels) ~= "Vector3" then
			voxels = part.MeshSize
			unit = size.X / part.MeshSize.X
		end
		local width = math.max(voxels.X, voxels.Z)
		if maxWidth and width * unit > maxWidth then
			unit = maxWidth / width
		end
		if maxHeight and voxels.Y * unit > maxHeight then
			unit = maxHeight / voxels.Y
		end
		part.Size = voxels * unit
	else
		part.Size = size
	end
end

-- Új darab: Anchored, ütközés, query és touch nélkül (a szalagon sok van belőle).
function SchnitzelModel.new(size: Vector3, name: string?): BasePart
	local source = template(name)
	local part: BasePart
	if source then
		part = source:Clone()
		part:SetAttribute("BaseTexture", source.TextureID)
	else
		part = Instance.new("Part")
		part.Material = Enum.Material.SmoothPlastic
		part.Color = Palette.Schnitzel
	end
	SchnitzelModel.resize(part, size)
	part:SetAttribute("Model", name or SchnitzelModel.Default) -- újrahasznosításnál ebből látszik, melyik modell
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	return part
end

-- Egyszínűre festés (kiemelés; a ritkaságokhoz a setRarity való). A mesh ilyenkor a textúra helyett a színt
-- mutatja. color = nil → vissza az alap kinézetre.
function SchnitzelModel.paint(part: BasePart, color: Color3?, material: Enum.Material?)
	if part:IsA("MeshPart") then
		part.TextureID = if color then "" else (part:GetAttribute("BaseTexture") or part.TextureID)
		part.Color = color or Color3.new(1, 1, 1)
	else
		part.Color = color or Palette.Schnitzel
	end
	part.Material = material or Enum.Material.SmoothPlastic
end

-- Ritkaság-kinézet (Voxel biblia 6. fejezet): a ritkaság palettatextúrája (Rarities[i].Palette) + anyag,
-- effects = true esetén fény, csillogás, gyémántnál fénycsóva, Nagyinál pulzáló szivárvány Highlight.
-- Aranyon a "Spin" attribútum jelzi a szalagnak, hogy lassan forgassa.
local FX = "RarityFx" -- az effekt-példányok neve: cserénél / visszaállításnál ezeket töröljük
local SPARKLE = "rbxasset://textures/particles/sparkles_main.dds"

type Look = {
	material: Enum.Material,
	transparency: number?,
	light: Color3,
	brightness: number,
	range: number,
	sparkle: Color3,
	rate: number,
	spin: boolean?,
	beam: Color3?,
	rainbow: boolean?,
}

local LOOKS: { [string]: Look } = {
	Silver = { material = Enum.Material.Metal, light = Color3.fromHex("EEF4FF"), brightness = 0.6, range = 5, sparkle = Color3.fromHex("FFFFFF"), rate = 2.5 },
	Gold = { material = Enum.Material.Metal, light = Color3.fromHex("FFD23C"), brightness = 1, range = 7, sparkle = Color3.fromHex("FFE98A"), rate = 5, spin = true },
	Diamond = { material = Enum.Material.SmoothPlastic, transparency = 0.15, light = Color3.fromHex("7FE0FF"), brightness = 1.2, range = 8, sparkle = Color3.fromHex("E0FAFF"), rate = 4, beam = Color3.fromHex("7FE0FF") },
	Nagyi = { material = Enum.Material.SmoothPlastic, light = Color3.fromHex("FF6AD5"), brightness = 1.5, range = 9, sparkle = Color3.fromHex("FF7AB0"), rate = 6, rainbow = true },
}

-- Nagyi: a Highlight színe körbejár a szivárványon és lüktet (egy közös Heartbeat az összesre)
local rainbows: { [Highlight]: true } = setmetatable({}, { __mode = "k" }) :: any
local rainbowConnection: RBXScriptConnection? = nil

local function startRainbow(highlight: Highlight)
	rainbows[highlight] = true
	if rainbowConnection or not RunService:IsClient() then
		return
	end
	rainbowConnection = RunService.Heartbeat:Connect(function()
		local t = os.clock()
		local color = Color3.fromHSV((t * 0.3) % 1, 0.65, 1)
		local fill = 0.8 + math.sin(t * 4) * 0.08 -- halvány, hogy a szivárványos paletta átlátsszon
		for h in rainbows do
			if h.Parent then
				h.FillColor = color
				h.OutlineColor = color
				h.FillTransparency = fill
			else
				rainbows[h] = nil
			end
		end
	end)
end

local function addEffects(part: BasePart, look: Look)
	local light = Instance.new("PointLight")
	light.Name = FX
	light.Color = look.light
	light.Brightness = look.brightness
	light.Range = look.range
	light.Shadows = false
	light.Parent = part

	local sparkles = Instance.new("ParticleEmitter")
	sparkles.Name = FX
	sparkles.Texture = SPARKLE
	sparkles.Color = ColorSequence.new(look.sparkle)
	sparkles.LightEmission = 1
	sparkles.Rate = look.rate
	sparkles.Lifetime = NumberRange.new(0.6, 1.2)
	sparkles.Speed = NumberRange.new(0.5, 1.5)
	sparkles.SpreadAngle = Vector2.new(180, 180)
	sparkles.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(1, 0) })
	sparkles.Parent = part

	if look.beam then
		-- kék fénycsóva felfelé
		local bottom = Instance.new("Attachment")
		bottom.Name = FX
		bottom.Parent = part
		local top = Instance.new("Attachment")
		top.Name = FX
		top.Position = Vector3.new(0, 6, 0)
		top.Parent = part
		local beam = Instance.new("Beam")
		beam.Name = FX
		beam.Attachment0 = bottom
		beam.Attachment1 = top
		beam.Color = ColorSequence.new(look.beam)
		beam.LightEmission = 1
		beam.FaceCamera = true
		beam.Width0 = 0.9
		beam.Width1 = 0.1
		beam.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.3), NumberSequenceKeypoint.new(1, 1) })
		beam.Parent = part
	end

	if look.rainbow then
		local highlight = Instance.new("Highlight")
		highlight.Name = FX
		highlight.DepthMode = Enum.HighlightDepthMode.Occluded
		highlight.OutlineTransparency = 0.2
		highlight.Parent = part
		startRainbow(highlight)
	end
end

function SchnitzelModel.setRarity(part: BasePart, rarityIndex: number?, effects: boolean?)
	for _, child in part:GetChildren() do
		if child.Name == FX then
			child:Destroy()
		end
	end
	local rarity = Rarities[rarityIndex or 1]
	local look = rarity and LOOKS[rarity.Id]
	if part:GetAttribute("Rarity") then
		part.Transparency = 0 -- a gyémánt átlátszóságát visszaállítjuk
	end
	part:SetAttribute("Rarity", if look then rarityIndex else nil)
	part:SetAttribute("Spin", if look and look.spin and effects then true else nil)
	if not look then
		SchnitzelModel.paint(part)
		return
	end

	if part:IsA("MeshPart") and rarity.Palette then
		part.TextureID = rarity.Palette
		part.Color = Color3.new(1, 1, 1)
		part.Material = look.material
		part.Transparency = look.transparency or 0
	else
		SchnitzelModel.paint(part, rarity.Color, Enum.Material.Neon)
	end
	if effects then
		addEffects(part, look)
	end
end

-- A placeholder Partoknál használt váltakozó árnyalat (a mesh-nek saját textúrája van, azt nem színezzük).
function SchnitzelModel.tint(part: BasePart, color: Color3)
	if not part:IsA("MeshPart") then
		part.Color = color
	end
end

return SchnitzelModel
