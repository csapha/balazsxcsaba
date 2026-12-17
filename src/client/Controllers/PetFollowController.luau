-- Követő petek (GDD 3.9): minden játékos aktív petjei a játékos mögött ívben követik, enyhén ugrálva.
-- A szerver a "EquippedPets" attribútumba írja: "Kutyus:0,Sarkany:1" (id:arany).
-- A pet 3D modellje (Shared.PetModel), ha van; különben placeholder blokkos figura (test + fej + fülek + szemek).
-- Az arany pet csillog (és a modelles arany pet aranyos derengést kap).
-- Legendás pet kikelésekor chat bejelentés (GDD 8: szerver announcement).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local PetModel = require(ReplicatedStorage.Shared.PetModel)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Ui = require(ReplicatedStorage.Shared.Ui)
local Chat = require(script.Parent.Parent.Util.Chat)
local Effects = require(script.Parent.Parent.UI.Effects)
local State = require(script.Parent.Parent.UI.State)

local PetConfig = Config.Pets
local Palette = Config.Palette

-- az aktív petek helye a játékoshoz képest (jobbra-hátra, hátra, balra-hátra)
local OFFSETS = {
	Vector3.new(3.2, 0, 3),
	Vector3.new(0, 0, 4.2),
	Vector3.new(-3.2, 0, 3),
	Vector3.new(0, 0, 6.5),
}
local FOLLOW_SPEED = 8

-- the ground below the HumanoidRootPart's centre (where a model pet's feet go), from the character's own rig
local function groundOffset(character: Model, root: BasePart): number
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if humanoid and humanoid.RigType == Enum.HumanoidRigType.R15 then
		return -(humanoid.HipHeight + root.Size.Y / 2)
	end
	return -(root.Size.Y / 2 + 2) -- R6: 2 stud legs
end

type PetVisual = {
	key: string,
	model: Model,
	parts: { [string]: BasePart }?, -- a blokkos figura részei; nil = 3D modell (PivotTo)
	cframe: CFrame?,
}

local PetFollowController = {}

local folder: Folder
local visuals: { [Player]: { PetVisual } } = {}
local shownEquipped: unknown = nil -- the local player's EquippedPets as shown, held while an egg reveal plays

local function part(name: string, size: Vector3, color: Color3, parent: Instance): BasePart
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.Color = color
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	p.CastShadow = false
	p.Material = Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

local function buildPet(id: string, golden: boolean): (Model, { [string]: BasePart }?)
	local mesh = PetModel.clone(id)
	if mesh then
		mesh.Name = id
		if golden then
			local glow = Instance.new("Highlight")
			glow.FillColor = Palette.RarityGold
			glow.FillTransparency = 0.55
			glow.OutlineTransparency = 1
			glow.DepthMode = Enum.HighlightDepthMode.Occluded
			glow.Parent = mesh
			local first = mesh:FindFirstChildWhichIsA("BasePart")
			if first then
				Ui.sparkles(first, Palette.RarityGold, 4)
			end
		end
		mesh.Parent = folder
		return mesh, nil
	end

	local definition = PetConfig.List[id]
	local color = if golden then Palette.RarityGold else (definition and definition.Color or Palette.White)
	local model = Instance.new("Model")
	model.Name = id

	local parts = {
		Body = part("Body", Vector3.new(1.6, 1.2, 2), color, model),
		Head = part("Head", Vector3.new(1.3, 1.2, 1.2), color, model),
		EarL = part("EarL", Vector3.new(0.35, 0.6, 0.3), color, model),
		EarR = part("EarR", Vector3.new(0.35, 0.6, 0.3), color, model),
		EyeL = part("EyeL", Vector3.new(0.2, 0.25, 0.05), Color3.new(0.1, 0.1, 0.1), model),
		EyeR = part("EyeR", Vector3.new(0.2, 0.25, 0.05), Color3.new(0.1, 0.1, 0.1), model),
	}
	if golden then
		for _, name in { "Body", "Head", "EarL", "EarR" } do
			parts[name].Material = Enum.Material.Neon
		end
		Ui.sparkles(parts.Body, Palette.RarityGold, 4) -- glowing star sparkles (not Roblox's default Sparkles)
	end

	model.Parent = folder
	return model, parts
end

local function poseParts(parts: { [string]: BasePart }, root: CFrame)
	parts.Body.CFrame = root
	local head = root * CFrame.new(0, 0.7, -1.1)
	parts.Head.CFrame = head
	parts.EarL.CFrame = head * CFrame.new(-0.4, 0.85, 0)
	parts.EarR.CFrame = head * CFrame.new(0.4, 0.85, 0)
	parts.EyeL.CFrame = head * CFrame.new(-0.3, 0.15, -0.61)
	parts.EyeR.CFrame = head * CFrame.new(0.3, 0.15, -0.61)
end

local function parseEquipped(value: unknown): { { id: string, golden: boolean } }
	local result = {}
	if type(value) ~= "string" or value == "" then
		return result
	end
	for entry in string.gmatch(value, "[^,]+") do
		local id, golden = string.match(entry, "^([^:]+):(%d)$")
		if id and PetConfig.List[id] then
			table.insert(result, { id = id, golden = golden == "1" })
		end
	end
	return result
end

local function clear(player: Player)
	for _, visual in visuals[player] or {} do
		visual.model:Destroy()
	end
	visuals[player] = nil
end

local function update(dt: number)
	local now = os.clock()
	for _, player in Players:GetPlayers() do
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		-- Settings: Other Players' Pets off → only your own pets follow
		local shown = player == Players.LocalPlayer or State.settings().otherPets
		local equipped = player:GetAttribute("EquippedPets")
		if player == Players.LocalPlayer then
			-- a freshly hatched pet joins only after the egg reveal; EggCrackingUntil (set by the server before the
			-- pets) covers the moment before the reveal's remote arrives
			local crackingUntil = player:GetAttribute("EggCrackingUntil")
			local cracking = type(crackingUntil) == "number" and workspace:GetServerTimeNow() < crackingUntil
			if Effects.isRevealing() or cracking then
				equipped = shownEquipped
			else
				shownEquipped = equipped
			end
		end
		local wanted = if root and shown then parseEquipped(equipped) else {}

		-- a lista igazítása a felszerelt petekhez (sorrendben): ami egyezik, marad, a többi újraépül
		local old = visuals[player] or {}
		local list: { PetVisual } = {}
		local kept = {}
		for i, want in wanted do
			-- the model flag in the key: a pet built before its template replicated is rebuilt once it arrives
			local key = `{want.id}:{want.golden}:{PetModel.has(want.id)}`
			local visual = old[i]
			if visual and visual.key == key then
				kept[visual] = true
				list[i] = visual
			else
				local model, parts = buildPet(want.id, want.golden)
				list[i] = { key = key, model = model, parts = parts, cframe = visual and visual.cframe }
			end
		end
		for _, visual in old do
			if not kept[visual] then
				visual.model:Destroy()
			end
		end
		visuals[player] = list

		if not root then
			continue
		end
		local rootPart = root :: BasePart
		local base = rootPart.CFrame
		local flat = CFrame.new(base.Position) * CFrame.fromOrientation(0, select(2, base:ToOrientation()), 0)
		local ground = groundOffset(character :: Model, rootPart)
		for i, visual in list do
			local offset = OFFSETS[i] or OFFSETS[#OFFSETS]
			local hop = math.abs(math.sin(now * 6 + i)) * 0.5
			local parts = visual.parts
			-- flying pets (Carp, Bee) carry a Hover attribute on their template: studs above the ground
			local hover = if parts then 0 else (visual.model:GetAttribute("Hover") or 0)
			local target = flat * CFrame.new(offset.X, (if parts then -2.2 else ground) + hover + hop, offset.Z)
			local current = visual.cframe or target
			local alpha = math.clamp(dt * FOLLOW_SPEED, 0, 1)
			visual.cframe = current:Lerp(target, alpha)
			if parts then
				poseParts(parts, visual.cframe :: CFrame)
			else
				visual.model:PivotTo(visual.cframe :: CFrame)
			end
		end
	end

	for player in visuals do
		if player.Parent ~= Players then
			clear(player)
		end
	end
end

local function onHatched(playerName: string, petId: string)
	local pet = PetConfig.List[petId]
	if not pet then
		return
	end
	local rarity = PetConfig.Rarities[pet.Rarity]
	Chat.announce(`🎉 {playerName} hatched {pet.Name} ({rarity.Name})!`, rarity.Color)
end

function PetFollowController.init()
	folder = Instance.new("Folder")
	folder.Name = "PetVisuals"
	folder.Parent = workspace

	RunService.RenderStepped:Connect(update)
	Players.PlayerRemoving:Connect(clear)
	Remotes.PetHatched.OnClientEvent:Connect(onHatched)
end

return PetFollowController
