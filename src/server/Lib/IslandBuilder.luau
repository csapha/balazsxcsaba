-- A sziget (pálya a telkek körül) futásidejű felépítése a feltöltött meshekből (Config.IslandModels, a
-- tools/island generátor manifestje). A fő place-ben nincs tárolt modell: minden asset ID-ból jön.
--   * a nagy darabok (terasz szintek, víz, utca burkolat, híd, stég, farm, ...) világ koordinátában
--   * a kellékek (fák, bokrok, lámpák, házak, szélmalom, ...) sablonból klónozva az elhelyezések szerint
--   * tenger (nagy lap), láthatatlan határfalak a part mentén, és tartalék padló, amíg a talaj betöltődik
-- A place alap Baseplate-je eltűnik (eltakarná a tengert, a folyót és a strandot), a SpawnLocation a szökőkút
-- mellé kerül.
--
-- Betöltési idő (mérés 2026-12-17): a meshek letöltése ~0,5 mp, de az 5 nagy talaj darab pontos ütközőjének
-- (PreciseConvexDecomposition) kiszámítása futásidőben darabonként 4–7 mp, együtt 8–16 mp: addig nem volt pálya.
-- Ezért:
--   * gyorsítótár: ha a place-ben van ServerStorage.IslandCache (kész MeshPartok, az ütközővel együtt elmentve),
--     onnan klónozunk, számolás nélkül. Elkészítése / frissítése Studióban, szerkesztő módban, a parancssorból:
--         require(game.ServerScriptService.Server.Lib.IslandBuilder).bake()
--     majd a place mentése. A kulcs a mesh ID + ütközés típus: új feltöltés után a régi bejegyzés egyszerűen nem
--     talál, és az a darab futásidőben töltődik (lassan, de jól) – ilyenkor újra kell futtatni a bake()-et.
--   * gyorsítótár nélkül is: minden darab rögtön megjelenik, amint megjött (nem vár a leglassabbra).
local AssetService = game:GetService("AssetService")
local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")
local ServerStorage = game:GetService("ServerStorage")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local IslandModels = require(ReplicatedStorage.Shared.Config.IslandModels)

local IslandBuilder = {}

-- a kliens ezt a taget forgatja a saját Z tengelye körül (IslandController: szélmalom lapátok)
IslandBuilder.SpinTag = "IslandSpin"

local SPIN_SPEED = 0.9 -- rad/s
local WALL_HEIGHT = 90
local WALL_BOTTOM = -12
local SEA_SIZE = 2048

local FIDELITY = {
	Precise = Enum.CollisionFidelity.PreciseConvexDecomposition,
	Hull = Enum.CollisionFidelity.Hull,
	Box = Enum.CollisionFidelity.Box, -- lapos lemez (utca burkolat): a befoglaló doboz pont jó
	None = Enum.CollisionFidelity.Box,
}

type PartInfo = { Mesh: string, Center: Vector3, Size: Vector3, Collision: string, Kind: string }

-- mesh + ütközés szerint egyszer töltünk be, utána klónozunk
local templates: { [string]: MeshPart } = {}
local loading: { [string]: { thread } } = {}
local failed: { [string]: boolean } = {}

local CACHE_NAME = "IslandCache"

local function cacheName(id: string, collision: string): string
	return `{string.match(id, "%d+") or id}_{collision}`
end

local function loadMesh(id: string, collision: string): MeshPart?
	local key = `{id}|{collision}`
	if templates[key] then
		return templates[key]
	end
	local cache = ServerStorage:FindFirstChild(CACHE_NAME)
	local cached = cache and cache:FindFirstChild(cacheName(id, collision))
	if cached and cached:IsA("MeshPart") then
		templates[key] = cached
		return cached
	end
	if failed[key] then
		return nil
	end
	local waiting = loading[key]
	if waiting then
		table.insert(waiting, coroutine.running())
		coroutine.yield()
		return templates[key]
	end
	loading[key] = {}
	local ok, result = pcall(function()
		return AssetService:CreateMeshPartAsync(Content.fromUri(id), {
			CollisionFidelity = FIDELITY[collision] or Enum.CollisionFidelity.Box,
			RenderFidelity = Enum.RenderFidelity.Precise,
		})
	end)
	if ok then
		templates[key] = result
	else
		failed[key] = true
		warn(`[IslandBuilder] nem sikerült betölteni: {id} ({result})`)
	end
	local threads = loading[key]
	loading[key] = nil
	for _, thread in threads do
		task.spawn(thread)
	end
	return templates[key]
end

-- Párhuzamos betöltés; yieldel, amíg mind megjött (vagy hibázott).
local function loadAll(list: { PartInfo })
	local remaining = #list
	if remaining == 0 then
		return
	end
	local caller = coroutine.running()
	for _, info in list do
		task.spawn(function()
			loadMesh(info.Mesh, info.Collision)
			remaining -= 1
			if remaining == 0 and coroutine.status(caller) == "suspended" then
				task.spawn(caller)
			end
		end)
	end
	if remaining > 0 then
		coroutine.yield()
	end
end

local function clone(info: PartInfo, name: string, cframe: CFrame, scale: number): MeshPart?
	local template = templates[`{info.Mesh}|{info.Collision}`]
	if not template then
		return nil
	end
	local part = template:Clone()
	part.Name = name
	part.Anchored = true
	part.CanTouch = false
	local solid = info.Collision ~= "None"
	part.CanCollide = solid
	-- a nem ütköző díszek ne takarják el a kamerát (a kamera sugara átmegy rajtuk)
	part.CanQuery = solid
	if scale ~= 1 then
		part.Size *= scale
	end
	part.CFrame = cframe
	if info.Kind == "glow" then
		local lamp = Config.Sky.Lamp
		part.Material = Enum.Material.Neon
		part.Color = lamp.Color
		part.CastShadow = false
		local light = Instance.new("PointLight")
		light.Range = lamp.LightRange
		light.Brightness = lamp.LightBrightness
		light.Color = lamp.Color
		light.Shadows = false
		light.Parent = part
	else
		part.TextureID = Config.VoxelModels.Palette
		part.Color = Color3.new(1, 1, 1)
		part.Material = Enum.Material.SmoothPlastic
		-- a lapos díszek (víz, virágok, burkolat, fű) ne vessenek árnyékot
		if info.Kind == "water" or (info.Kind == "deco" and not solid) then
			part.CastShadow = false
		end
	end
	if info.Kind == "spin" then
		part:SetAttribute("Spin", SPIN_SPEED)
		CollectionService:AddTag(part, IslandBuilder.SpinTag)
	end
	return part
end

local function propParts(name: string): { PartInfo }
	local list = {}
	for _, info in IslandModels.Props[name] or {} do
		table.insert(list, info)
	end
	return list
end

-- Egy kellék (pl. "Nest") a megadott talppontra: CFrame = a kellék talpának közepe, a yaw már benne.
-- Yieldel, amíg a meshek betöltődnek.
function IslandBuilder.prop(name: string, cframe: CFrame, scale: number?, parent: Instance?): Model?
	local parts = IslandModels.Props[name]
	if not parts then
		return nil
	end
	loadAll(propParts(name))
	local s = scale or 1
	local model = Instance.new("Model")
	model.Name = name
	local partNames = {}
	for partName in parts do
		table.insert(partNames, partName)
	end
	table.sort(partNames)
	for _, partName in partNames do
		local info = parts[partName]
		local part = clone(info, partName, cframe * CFrame.new(info.Center * s), s)
		if part then
			part.Parent = model
		end
	end
	if not model:FindFirstChildWhichIsA("BasePart") then
		model:Destroy()
		return nil
	end
	model.Parent = parent
	return model
end

local function invisiblePart(name: string, size: Vector3, cframe: CFrame, parent: Instance): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.Transparency = 1
	part.CanTouch = false
	part.CanQuery = false
	part.CastShadow = false
	part.Size = size
	part.CFrame = cframe
	part.Parent = parent
	return part
end

-- Tartalék padló a völgyben és a farmon (teteje y = 0), amíg a talaj meshei töltődnek.
local function buildFallbackFloors(parent: Instance): { BasePart }
	local floors = {}
	for index, rect in IslandModels.FallbackFloors do
		local x0, z0, x1, z1 = rect[1], rect[2], rect[3], rect[4]
		local size = Vector3.new(x1 - x0, 4, z1 - z0)
		local center = CFrame.new((x0 + x1) / 2, -2, (z0 + z1) / 2)
		table.insert(floors, invisiblePart(`FallbackFloor{index}`, size, center, parent))
	end
	return floors
end

-- Láthatatlan falak a part mentén (kicsit a víz felett kívül), hogy senki ne sétáljon a tengerbe.
local function buildBoundary(parent: Instance)
	local folder = Instance.new("Folder")
	folder.Name = "Boundary"
	for index, seg in IslandModels.Boundary do
		local a = Vector3.new(seg[1], 0, seg[2])
		local b = Vector3.new(seg[3], 0, seg[4])
		local length = (b - a).Magnitude
		if length < 0.01 then
			continue
		end
		local mid = (a + b) / 2 + Vector3.new(0, WALL_BOTTOM + WALL_HEIGHT / 2, 0)
		-- a szakaszok találkozásánál ne legyen rés: kicsit hosszabb a fal
		invisiblePart(
			`Wall{index}`,
			Vector3.new(1, WALL_HEIGHT, length + 1.5),
			CFrame.lookAt(mid, mid + (b - a)),
			folder
		)
	end
	folder.Parent = parent
end

local function buildSea(parent: Instance)
	local sea = IslandModels.Sea
	local part = Instance.new("Part")
	part.Name = "Sea"
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.CastShadow = false
	part.Size = Vector3.new(SEA_SIZE, 1, SEA_SIZE)
	part.CFrame = CFrame.new(0, sea.Y - 0.5, 0)
	part.Color = sea.Color
	part.Material = Enum.Material.SmoothPlastic
	part.Parent = parent
end

-- A place SpawnLocation-jei a sziget spawn pontjára (a szökőkút mellé); ha nincs, létrehoz egyet.
local function placeSpawn(parent: Instance)
	local spawnPoint = IslandModels.Spawn
	local found = false
	for _, item in workspace:GetDescendants() do
		if item:IsA("SpawnLocation") then
			found = true
			item.Anchored = true
			item.CanCollide = false
			item.Transparency = 1
			for _, child in item:GetChildren() do
				if child:IsA("Decal") then
					child.Transparency = 1
				end
			end
			item.CFrame = CFrame.new(spawnPoint.X, spawnPoint.Y - item.Size.Y / 2 + 0.3, spawnPoint.Z)
		end
	end
	if not found then
		local spawn = Instance.new("SpawnLocation")
		spawn.Name = "IslandSpawn"
		spawn.Anchored = true
		spawn.Size = Vector3.new(8, 0.4, 8)
		spawn.CFrame = CFrame.new(spawnPoint)
		spawn.Neutral = true
		spawn.Duration = 0
		spawn.Transparency = 1
		spawn.CanCollide = false
		spawn.Parent = parent
	end
end

-- Az ég és a világ színei (Config.Sky): a Lighting, az Atmosphere és egy színkorrekció ("WorldGrade"). A place
-- alap szürke Atmosphere-je kimosta a színeket. Az égbolt saját kép (festett felhőkkel), dinamikus felhő nincs.
local function buildSky()
	local sky = Config.Sky
	for property, value in sky.Lighting do
		(Lighting :: any)[property] = value
	end
	local atmosphere = Lighting:FindFirstChildOfClass("Atmosphere") or Instance.new("Atmosphere")
	for property, value in sky.Atmosphere do
		(atmosphere :: any)[property] = value
	end
	atmosphere.Parent = Lighting
	local grade = Lighting:FindFirstChild("WorldGrade") or Instance.new("ColorCorrectionEffect")
	grade.Name = "WorldGrade"
	for property, value in sky.Grade do
		(grade :: any)[property] = value
	end
	grade.Parent = Lighting
	local bloom = Lighting:FindFirstChildOfClass("BloomEffect") or Instance.new("BloomEffect")
	for property, value in sky.Bloom do
		(bloom :: any)[property] = value
	end
	bloom.Parent = Lighting
	local skybox = Lighting:FindFirstChildOfClass("Sky") or Instance.new("Sky")
	for property, value in sky.Skybox do
		(skybox :: any)[property] = value
	end
	skybox.Parent = Lighting
	local clouds = workspace.Terrain:FindFirstChildOfClass("Clouds")
	if clouds then
		clouds:Destroy()
	end
end

-- A place alap talaja (Baseplate) eltakarná a tengert, a folyót és a strandot.
local function removeBaseplate()
	local baseplate = workspace:FindFirstChild("Baseplate")
	if baseplate and baseplate:IsA("BasePart") then
		baseplate:Destroy()
	end
end

-- Felépíti a szigetet a parent alá. Nem yieldel: a meshek háttérben töltődnek, addig a tartalék padló tart.
function IslandBuilder.build(parent: Instance)
	removeBaseplate()
	buildSky()
	local island = Instance.new("Model")
	island.Name = "Island"
	island.Parent = parent

	local floors = buildFallbackFloors(island)
	buildBoundary(island)
	buildSea(island)
	placeSpawn(parent)

	task.spawn(function()
		-- 1. a nagy darabok (a talaj a legfontosabb, ezen állnak a játékosok)
		local started = os.clock()
		-- minden darab rögtön megjelenik, amint betöltődött (nem vár a leglassabbra: gyorsítótár nélkül a nagy
		-- talaj darabok pontos ütközője másodpercekig számolódik)
		local pieces = Instance.new("Folder")
		pieces.Name = "Pieces"
		pieces.Parent = island
		local remaining = 0
		local terrainOk = true
		local caller = coroutine.running()
		for name, info in IslandModels.Pieces do
			remaining += 1
			task.spawn(function()
				loadMesh(info.Mesh, info.Collision)
				local part = clone(info, name, CFrame.new(info.Center), 1)
				if part then
					part.Parent = pieces
				elseif info.Kind == "terrain" then
					terrainOk = false
				end
				remaining -= 1
				if remaining == 0 and coroutine.status(caller) == "suspended" then
					task.spawn(caller)
				end
			end)
		end
		if remaining > 0 then
			coroutine.yield()
		end
		-- a tartalék padló a talaj helyén maradna (a strandon a homok fölött lebegne): ha megvan a talaj, eltűnik
		if terrainOk then
			for _, floor in floors do
				floor:Destroy()
			end
		end

		local piecesAt = os.clock()

		-- 2. kellékek
		local propsFolder = Instance.new("Folder")
		propsFolder.Name = "Props"
		local all = {}
		for name in IslandModels.Props do
			for _, info in propParts(name) do
				table.insert(all, info)
			end
		end
		loadAll(all)
		for index, placement in IslandModels.Placements do
			local name, x, y, z, yaw, scale = table.unpack(placement)
			local cframe = CFrame.new(x, y, z) * CFrame.Angles(0, yaw, 0)
			IslandBuilder.prop(name, cframe, scale, propsFolder)
			if index % 60 == 0 then
				task.wait()
			end
		end
		propsFolder.Parent = island
		print(string.format("[IslandBuilder] sziget kész: darabok %.1f mp, kellékekkel %.1f mp", piecesAt - started, os.clock() - started))
	end)
	return island
end

-- Gyorsítótár készítése (Studio, szerkesztő mód, parancssor): minden sziget mesh a kész ütközőjével a
-- ServerStorage.IslandCache mappába. Utána a place-t menteni kell. Yieldel (a pontos ütközők miatt ~20 mp).
function IslandBuilder.bake(): Folder
	local old = ServerStorage:FindFirstChild(CACHE_NAME)
	if old then
		old:Destroy()
	end
	local list: { PartInfo } = {}
	for _, info in IslandModels.Pieces do
		table.insert(list, info)
	end
	for name in IslandModels.Props do
		for _, info in propParts(name) do
			table.insert(list, info)
		end
	end
	loadAll(list)
	local cache = Instance.new("Folder")
	cache.Name = CACHE_NAME
	local count = 0
	for _, info in list do
		local name = cacheName(info.Mesh, info.Collision)
		local template = templates[`{info.Mesh}|{info.Collision}`]
		if template and not cache:FindFirstChild(name) then
			local copy = template:Clone()
			copy.Name = name
			copy.Anchored = true
			copy.Parent = cache
			count += 1
		end
	end
	cache.Parent = ServerStorage
	print(`[IslandBuilder] gyorsítótár kész: {count} mesh (ServerStorage.{CACHE_NAME}); mentsd el a place-t`)
	return cache
end

return IslandBuilder
