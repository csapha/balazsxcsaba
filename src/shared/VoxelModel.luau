-- Feltöltött voxel modellek (sütők, tojások, telek elemek) futásidejű összerakása: Config.VoxelModels-ből.
-- A meshek asset ID-ból jönnek (AssetService:CreateMeshPartAsync), így git-tel átvihetők a fő place-be is,
-- nem kell a place-ben tárolt sablon. Meshenként egyszer töltünk be, utána klónozunk.
--
-- Két használat:
--   attach(holder, name, options): a modell egy "tartó" BasePart gyerekeként jelenik meg. A tartó alja = a modell
--     talpa, a tartó -Z oldala = a modell eleje (options.yaw: elforgatás a tartóhoz képest). Amíg a meshek
--     töltődnek (vagy ha nem sikerül), a tartó saját kinézete a helyőrző. A tartó "Placeholder" attribútumú
--     gyerekei a modell megjelenésekor törlődnek.
--   whenLoaded(names, fn) + create(name, cframe): szabad elhelyezés (pl. a futószalag szegmensei).
-- A modell gyökere a fő mesh ("Voxel" néven attach-nál), a többi rész (Glow, Glass, Tint, ...) a gyerekei.
local AssetService = game:GetService("AssetService")
local CollectionService = game:GetService("CollectionService")

local VoxelModels = require(script.Parent.Config.VoxelModels)

local VoxelModel = {}

-- a kliens ezt a taget forgatja (VoxelSpinController); a sebesség a "Spin" attribútum (rad/s)
VoxelModel.SpinTag = "VoxelSpin"

export type Options = {
	spin: number?, -- a kliens lassan forgatja az egész modellt (rad/s)
	fit: boolean?, -- arányos nagyítás / kicsinyítés, hogy a talpa kitöltse a tartót (X / Z)
	yaw: number?, -- elforgatás a függőleges tengely körül a tartóhoz képest (radián)
	lower: number?, -- a modell talpa ennyivel a tartó alja alatt (pl. az asztallap tartó, a modell a padlón áll)
	keepHolder: boolean?, -- a tartó látszik tovább (pl. a tábla, amire a keret kerül)
}

local GLASS_TRANSPARENCY = 0.45

local templates: { [string]: MeshPart } = {}
local loading: { [string]: { thread } } = {}
local failed: { [string]: boolean } = {}

local function loadMesh(id: string): MeshPart?
	if templates[id] then
		return templates[id]
	end
	if failed[id] then
		return nil
	end
	local waiting = loading[id]
	if waiting then
		table.insert(waiting, coroutine.running())
		coroutine.yield()
		return templates[id]
	end
	loading[id] = {}
	local ok, result = pcall(function()
		-- Precise: az "Automatic" részletesség távolról leegyszerűsíti a meshet, a vékony voxel lapokból
		-- (pl. a sütő slot talapzat) ettől darabok tűnnek el, mintha a földbe süllyednének. A voxel meshek
		-- kevés háromszögből állnak, így a teljes részletesség olcsó.
		return AssetService:CreateMeshPartAsync(Content.fromUri(id), {
			CollisionFidelity = Enum.CollisionFidelity.Box,
			RenderFidelity = Enum.RenderFidelity.Precise,
		})
	end)
	if ok then
		templates[id] = result
	else
		failed[id] = true
		warn(`[VoxelModel] nem sikerült betölteni: {id} ({result})`)
	end
	local threads = loading[id]
	loading[id] = nil
	for _, thread in threads do
		task.spawn(thread)
	end
	return templates[id]
end

local function meshIds(name: string): { string }
	local info = VoxelModels.Models[name]
	local ids = { info.Mesh }
	for _, part in info.Parts do
		table.insert(ids, part.Mesh)
	end
	return ids
end

function VoxelModel.info(name: string)
	return VoxelModels.Models[name]
end

-- A modell befoglaló mérete (minden résszel), a tartó mérete ehhez igazítható.
function VoxelModel.size(name: string): Vector3?
	local info = VoxelModels.Models[name]
	return info and info.Bounds.Max - info.Bounds.Min
end

function VoxelModel.isLoaded(name: string): boolean
	if not VoxelModels.Models[name] then
		return false
	end
	for _, id in meshIds(name) do
		if not templates[id] then
			return false
		end
	end
	return true
end

-- Betölti a modellek összes meshét (párhuzamosan). Yieldel. true, ha mind megvan.
function VoxelModel.loadAll(names: { string }): boolean
	local ids = {}
	for _, name in names do
		if not VoxelModels.Models[name] then
			return false
		end
		for _, id in meshIds(name) do
			table.insert(ids, id)
		end
	end
	local remaining = #ids
	local caller = coroutine.running()
	for _, id in ids do
		task.spawn(function()
			loadMesh(id)
			remaining -= 1
			if remaining == 0 and coroutine.status(caller) == "suspended" then
				task.spawn(caller)
			end
		end)
	end
	if remaining > 0 then
		coroutine.yield()
	end
	for _, name in names do
		if not VoxelModel.isLoaded(name) then
			return false
		end
	end
	return true
end

function VoxelModel.load(name: string): boolean
	return VoxelModel.loadAll({ name })
end

-- Háttérben betölt több modellt (pl. szerver induláskor az összes sütőt).
function VoxelModel.preload(names: { string })
	for _, name in names do
		task.spawn(VoxelModel.load, name)
	end
end

-- fn azonnal fut, ha minden modell betöltődött; különben háttérben, ha (és amikor) mind megjött.
function VoxelModel.whenLoaded(names: { string }, fn: () -> ())
	local ready = true
	for _, name in names do
		if not VoxelModel.isLoaded(name) then
			ready = false
			break
		end
	end
	if ready then
		fn()
		return
	end
	task.spawn(function()
		if VoxelModel.loadAll(names) then
			fn()
		end
	end)
end

local function clonePart(id: string, scale: number): MeshPart
	local part = templates[id]:Clone()
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Massless = true
	if scale ~= 1 then
		part.Size *= scale
	end
	return part
end

-- A Tint rész a tartó színét és anyagát követi (pl. a gombok párnája a pad színét).
local function followTint(part: BasePart, source: BasePart)
	local function sync()
		part.Color = source.Color
		part.Material = source.Material
	end
	sync()
	source:GetPropertyChangedSignal("Color"):Connect(sync)
	source:GetPropertyChangedSignal("Material"):Connect(sync)
end

-- Új példány (a meshek már be vannak töltve). cframe: a modell talpának közepe, a modell eleje a cframe -Z
-- iránya. scale: arányos nagyítás. tintSource: a Tint részek ennek a színét / anyagát veszik át.
function VoxelModel.create(name: string, cframe: CFrame, scale: number?, tintSource: BasePart?): MeshPart
	local info = VoxelModels.Models[name]
	assert(info and VoxelModel.isLoaded(name), `[VoxelModel] nincs betöltve: {name}`)
	local s = scale or 1
	local bounds = info.Bounds
	local center = (bounds.Min + bounds.Max) / 2
	local rootCFrame = cframe * CFrame.new(-center.X * s, -bounds.Min.Y * s, -center.Z * s)

	local main = clonePart(info.Mesh, s)
	main.Name = name
	main.TextureID = VoxelModels.Palette
	main.Color = Color3.new(1, 1, 1)
	main.Material = Enum.Material.SmoothPlastic
	main.CFrame = rootCFrame

	for _, partInfo in info.Parts do
		local part = clonePart(partInfo.Mesh, s)
		part.Name = partInfo.Name
		part.CFrame = rootCFrame * CFrame.new(partInfo.Offset * s)
		if partInfo.Kind == "Glow" then
			part.Material = Enum.Material.Neon
			part.Color = partInfo.Color
			part.CastShadow = false
		elseif partInfo.Kind == "Glass" then
			part.Material = Enum.Material.Glass
			part.Color = partInfo.Color
			part.Transparency = GLASS_TRANSPARENCY
			part:SetAttribute("BaseTransparency", GLASS_TRANSPARENCY)
			part.CastShadow = false
		elseif partInfo.Kind == "Tint" then
			if tintSource then
				followTint(part, tintSource)
			else
				part.Color = Color3.fromRGB(220, 60, 50)
				part.Material = Enum.Material.SmoothPlastic
			end
		else
			part.TextureID = VoxelModels.Palette
			part.Color = Color3.new(1, 1, 1)
			part.Material = Enum.Material.SmoothPlastic
		end
		if info.SpinPart == partInfo.Name then
			part:SetAttribute("Spin", 1.6)
			CollectionService:AddTag(part, VoxelModel.SpinTag)
		end
		part.Parent = main
	end
	return main
end

local function applyVisible(model: Instance, visible: boolean)
	for _, part in { model, table.unpack(model:GetDescendants()) } do
		if part:IsA("BasePart") then
			local base = part:GetAttribute("BaseTransparency")
			part.Transparency = if visible then (if typeof(base) == "number" then base else 0) else 1
		end
	end
end

local function build(holder: BasePart, name: string, options: Options?)
	local opts = options or {}
	local scale = 1
	if opts.fit then
		local size = VoxelModel.size(name) :: Vector3
		local yawed = opts.yaw and math.abs(math.sin(opts.yaw)) > 0.5
		local sx = if yawed then size.Z else size.X
		local sz = if yawed then size.X else size.Z
		scale = math.min(holder.Size.X / sx, holder.Size.Z / sz)
	end
	local ground = holder.CFrame
		* CFrame.new(0, -holder.Size.Y / 2 - (opts.lower or 0), 0)
		* CFrame.Angles(0, opts.yaw or 0, 0)
	local main = VoxelModel.create(name, ground, scale, holder)
	main.Name = "Voxel"
	if opts.spin then
		main:SetAttribute("Spin", opts.spin)
		CollectionService:AddTag(main, VoxelModel.SpinTag)
	end
	if holder:GetAttribute("VoxelHidden") then
		applyVisible(main, false)
	end

	-- a helyőrző eltűnik (a tartó marad ütközőnek és a feliratok/promptok gazdájának)
	if not opts.keepHolder then
		holder.Transparency = 1
	end
	for _, child in holder:GetChildren() do
		if child:GetAttribute("Placeholder") then
			child:Destroy()
		end
	end
	main.Parent = holder
end

-- A modellt a tartóra illeszti. Ha a meshek már betöltődtek, azonnal; különben háttérben, amikor megjöttek
-- (ha a tartót addig eltávolították, nem csinál semmit). Másik modellel újrahívva lecseréli (pl. a pult
-- fokozatai): a régi addig látszik, amíg az új be nem töltődött. Ugyanazzal a modellel nem csinál semmit.
function VoxelModel.attach(holder: BasePart, name: string, options: Options?)
	if not VoxelModels.Models[name] or holder:GetAttribute("VoxelModel") == name then
		return
	end
	holder:SetAttribute("VoxelModel", name)
	-- a tartó itt még lehet szülő nélkül (pl. a sütő Part, amit a hívó csak utána tesz a telekre)
	local function place()
		if holder:GetAttribute("VoxelModel") ~= name then
			return
		end
		local previous = holder:FindFirstChild("Voxel")
		if previous then
			previous:Destroy()
		end
		build(holder, name, options)
	end
	if VoxelModel.isLoaded(name) then
		place()
		return
	end
	task.spawn(function()
		-- ha a tartót a betöltés alatt eltávolították, nem kell modell
		if VoxelModel.load(name) and holder.Parent then
			place()
		end
	end)
end

-- A tartó (és a rajta lévő modell) láthatósága, pl. a zárolt sütő slotoké. A később megérkező modell is
-- ehhez igazodik.
function VoxelModel.setVisible(holder: BasePart, visible: boolean)
	holder:SetAttribute("VoxelHidden", not visible or nil)
	local voxel = holder:FindFirstChild("Voxel")
	if voxel then
		applyVisible(voxel, visible)
	else
		holder.Transparency = if visible then 0 else 1
	end
end

return VoxelModel
