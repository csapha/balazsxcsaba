-- Chef vizuál (GDD 3.6, 12.2): a szerver a plot.Chefs/Chef{i} attribútumaiba írja a körút fázisát,
-- a kliens ebből interpolálja a helyzetet és kirajzolja a chef figurát.
-- A figura voxel modell (tools/voxel/chef.py: Chef_Head / Hat / Torso / Arm / Leg, Config.VoxelModels); a blokkos
-- részek (rig.parts) a csontváza: azok mozognak, a voxel részek minden képkockán hozzájuk igazodnak
-- (syncVoxel). Amíg a meshek töltődnek (vagy ha nem sikerül), a blokkos figura látszik helyőrzőként.
--   séta: lábak/karok lengenek; schnitzelt visz: a kezében halom
--   alvás: lefekszik, és a tulajdonosnak "Wake up!" prompt (E / koppintás) → Remotes.WakeChef
--   GDD 10 VFX: alvás közben felszálló, imbolygó "Z" betűk és a horkolás ütemére fújódó, néha kipukkanó
--   buborék; ébresztéskor a játékos odalép, lehajol és kétszer felpofozza (Util/Slap, mindenki látja), a
--   második pofonra "BONK!" képregényes felirat napsugár-háttérrel, a feje körül keringő csillagok,
--   csillagszikra, és utána ~2,5 mp-ig sebesség-csíkok, ahogy visszarohan dolgozni.
--   GDD 10 Blackout (chefs 3x faster in the dark): speed lines while they walk, and a warm lamp glow on them so
--   they show in the dark (your own plot, or near the camera).
--   Effektek kikapcsolva: csak egy álló "Zzz" felirat. Low Mode: buborék csak a saját telken.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage.Shared.Config)
local Ui = require(ReplicatedStorage.Shared.Ui)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local EventState = require(ReplicatedStorage.Shared.EventState)
local SchnitzelModel = require(ReplicatedStorage.Shared.SchnitzelModel)
local VoxelModel = require(ReplicatedStorage.Shared.VoxelModel)
local LevelMix = require(ReplicatedStorage.Shared.LevelMix)
local State = require(script.Parent.Parent:WaitForChild("UI"):WaitForChild("State"))
local WorldSfx = require(script.Parent.Parent:WaitForChild("UI"):WaitForChild("WorldSfx"))
local Slap = require(script.Parent.Parent:WaitForChild("Util"):WaitForChild("Slap"))

local Palette = Config.Palette
local FLOOR = Config.Plot.FloorTop

local SKIN = Color3.fromRGB(240, 200, 160)
local PANTS = Color3.fromRGB(60, 60, 70)
local MAX_CARRIED_VISUAL = 6
local CARRIED_SIZE = Vector3.new(1.5, 0.25, 1.1)

local SNORE_PERIOD = 2.4 -- one breath: the bubble swells and shrinks, a "Z" floats up
local Z_COUNT = 3
local Z_COLOR = Color3.fromRGB(225, 240, 255)
local BUBBLE_COLOR = Color3.fromRGB(170, 225, 255)
local FX_DISTANCE = 120 -- sleep / wake effects only this close to the camera
local SNORE_DISTANCE = 45
local SLAP_REACH = 1.6 -- the player stands this far beside the chef's head to slap it
local SLAP_WALK_TIMEOUT = 1.3
local JOLT_TIME = 0.4 -- the chef's head snaps aside on a slap
local SPEED_LINES_TIME = 2.5 -- speed lines after the wake-up, while it walks
local SPEED_LINES = { -- (x, y) on the torso's back, local
	Vector2.new(-0.75, 0.7),
	Vector2.new(0.7, 0.25),
	Vector2.new(-0.35, -0.55),
	Vector2.new(0.45, 1.25),
	Vector2.new(0.1, -1.4),
}
-- A voxel részek: melyik modell, melyik blokkos részhez igazodik, és mennyivel van eltolva tőle (a fej és a
-- láb modellje elöl egy voxellel kilóg – orr / bajusz, cipőorr –, ezért a közepük 0,0625-tel előrébb van).
local VOXEL_PARTS = {
	{ name = "Torso", model = "Chef_Torso", bone = "Torso", offset = CFrame.new() },
	{ name = "Head", model = "Chef_Head", bone = "Head", offset = CFrame.new(0, 0.15, -0.0625) },
	{ name = "Hat", model = "Chef_Hat", bone = "Head", offset = CFrame.new(0, 1.7125, 0) },
	{ name = "LeftArm", model = "Chef_Arm", bone = "LeftArm", offset = CFrame.new(0.05, 0, 0) },
	{ name = "RightArm", model = "Chef_Arm", bone = "RightArm", offset = CFrame.new(-0.05, 0, 0) },
	{ name = "LeftLeg", model = "Chef_Leg", bone = "LeftLeg", offset = CFrame.new(0, 0, -0.0625) },
	{ name = "RightLeg", model = "Chef_Leg", bone = "RightLeg", offset = CFrame.new(0, 0, -0.0625) },
}
local VOXEL_NAMES = { "Chef_Torso", "Chef_Head", "Chef_Hat", "Chef_Arm", "Chef_Leg" }

type Rig = {
	model: Model,
	parts: { [string]: BasePart },
	voxel: { MeshPart }?, -- a voxel részek a VOXEL_PARTS sorrendjében (nil: még a blokkos figura látszik)
	carried: { BasePart },
	carriedKey: string, -- a kézben lévő modellek ehhez az összetételhez készültek
	zzz: BillboardGui,
	letters: { TextLabel },
	staticZzz: TextLabel, -- effects off: just "Zzz"
	bubble: BasePart,
	bubbleShine: BasePart,
	trails: { Trail },
	lamp: PointLight, -- Blackout: the chef glows warm in the dark
	sleepSince: number?, -- os.clock() when it fell asleep (the animation phase)
	snore: Sound?, -- GDD 11.1: looped snoring while asleep and near the camera
	speedUntil: number, -- speed lines until (os.clock())
	slapping: number?, -- os.clock() when the local player started to slap it (the prompt is hidden)
	joltAt: number?, -- the last slap (os.clock()) and its side
	joltSide: number,
	prompt: ProximityPrompt,
	lastPosition: Vector3?,
	facing: number, -- Y forgatás (radián)
}

local ChefController = {}

local rigs: { [Configuration]: Rig } = {}
local startSlap: (chef: Configuration, rig: Rig) -> () -- (below)
local folder: Folder
local camera = workspace.CurrentCamera

local function part(name: string, size: Vector3, color: Color3, parent: Instance, shape: Enum.PartType?): BasePart
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.Color = color
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	p.Material = Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	if shape then
		p.Shape = shape
	end
	p.Parent = parent
	return p
end

-- Egy kézben vitt darab (alapból rejtve) a sütőszint modelljével.
local function newCarried(index: number, level: number, parent: Instance): BasePart
	local piece = SchnitzelModel.new(CARRIED_SIZE, SchnitzelModel.nameForLevel(level))
	SchnitzelModel.resize(piece, CARRIED_SIZE, 1.9, 0.7)
	piece.Name = `Carried{index}`
	piece.Transparency = 1
	piece.Parent = parent
	return piece
end

local function buildRig(chef: Configuration, plot: Model): Rig
	local model = Instance.new("Model")
	model.Name = `{plot.Name}_{chef.Name}`

	local parts = {
		Torso = part("Torso", Vector3.new(2, 2, 1), Palette.White, model),
		Head = part("Head", Vector3.new(1.2, 1.2, 1.2), SKIN, model),
		Hat = part("Hat", Vector3.new(1.3, 1.1, 1.1), Palette.White, model, Enum.PartType.Cylinder),
		LeftArm = part("LeftArm", Vector3.new(0.9, 2, 0.9), Palette.White, model),
		RightArm = part("RightArm", Vector3.new(0.9, 2, 0.9), Palette.White, model),
		LeftLeg = part("LeftLeg", Vector3.new(0.95, 2, 0.95), PANTS, model),
		RightLeg = part("RightLeg", Vector3.new(0.95, 2, 0.95), PANTS, model),
	}
	model.PrimaryPart = parts.Torso

	local carried = {}
	for i = 1, MAX_CARRIED_VISUAL do
		carried[i] = newCarried(i, 1, model)
	end

	-- the floating Z letters (animated in animateSleep) and the static "Zzz" for effects off
	local zzz = Instance.new("BillboardGui")
	zzz.Name = "Zzz"
	zzz.Size = UDim2.fromScale(4, 4)
	zzz.StudsOffsetWorldSpace = Vector3.new(0.8, 2.6, 0)
	zzz.LightInfluence = 0
	zzz.MaxDistance = FX_DISTANCE
	zzz.Enabled = false
	local letters = {}
	for i = 1, Z_COUNT do
		local letter = Instance.new("TextLabel")
		letter.Name = `Z{i}`
		letter.BackgroundTransparency = 1
		letter.AnchorPoint = Vector2.new(0.5, 0.5)
		letter.TextScaled = true
		letter.Text = "Z"
		letter.TextColor3 = Z_COLOR
		Ui.worldText(letter, 3)
		letter.Parent = zzz
		letters[i] = letter
	end
	local staticZzz = Instance.new("TextLabel")
	staticZzz.Name = "Static"
	staticZzz.BackgroundTransparency = 1
	staticZzz.AnchorPoint = Vector2.new(0.5, 0.5)
	staticZzz.Position = UDim2.fromScale(0.4, 0.6)
	staticZzz.Size = UDim2.fromScale(0.75, 0.38)
	staticZzz.TextScaled = true
	staticZzz.Text = "Zzz"
	staticZzz.TextColor3 = Palette.White
	Ui.worldText(staticZzz)
	staticZzz.Parent = zzz
	zzz.Parent = parts.Head

	-- the snore bubble (+ a little shine dot on it)
	local bubble = part("SnoreBubble", Vector3.one, BUBBLE_COLOR, model, Enum.PartType.Ball)
	bubble.Transparency = 1
	bubble.Material = Enum.Material.Glass
	bubble.Reflectance = 0.15
	bubble.CastShadow = false
	local bubbleShine = part("SnoreShine", Vector3.one * 0.2, Palette.White, model, Enum.PartType.Ball)
	bubbleShine.Transparency = 1
	bubbleShine.Material = Enum.Material.Neon
	bubbleShine.CastShadow = false

	-- speed lines: thin trails from the back of the torso
	local trails = {}
	for i, at in SPEED_LINES do
		local a0 = Instance.new("Attachment")
		a0.Position = Vector3.new(at.X, at.Y, 0.55)
		a0.Parent = parts.Torso
		local a1 = Instance.new("Attachment")
		a1.Position = Vector3.new(at.X, at.Y + 0.13, 0.55)
		a1.Parent = parts.Torso
		local trail = Instance.new("Trail")
		trail.Name = `SpeedLine{i}`
		trail.Attachment0 = a0
		trail.Attachment1 = a1
		trail.Color = ColorSequence.new(Palette.White)
		trail.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.05),
			NumberSequenceKeypoint.new(1, 1),
		})
		trail.WidthScale = NumberSequence.new(1, 0.2)
		trail.Lifetime = 0.22 + (i % 3) * 0.05
		trail.MinLength = 0.05
		trail.FaceCamera = true
		trail.LightEmission = 0.6
		trail.LightInfluence = 0
		trail.Enabled = false
		trail.Parent = parts.Torso
		trails[i] = trail
	end

	local lamp = Instance.new("PointLight")
	lamp.Name = "BlackoutLamp"
	lamp.Color = Color3.fromRGB(255, 200, 120)
	lamp.Brightness = 1.6
	lamp.Range = 11
	lamp.Shadows = false
	lamp.Enabled = false
	lamp.Parent = parts.Head

	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Wake up!"
	prompt.ObjectText = "Sleeping chef"
	prompt.Style = Enum.ProximityPromptStyle.Custom -- drawn by PromptController (UI Kit card)
	prompt:SetAttribute("Color", "Blue")
	prompt:SetAttribute("Icon", Ui.Icons.Energy)
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = Config.Chefs.WakeDistance - 2
	prompt.RequiresLineOfSight = false
	prompt.Enabled = false
	prompt.Parent = parts.Torso
	model.Parent = folder
	local rig: Rig
	prompt.Triggered:Connect(function()
		startSlap(chef, rig)
	end)
	rig = {
		model = model,
		parts = parts,
		carried = carried,
		carriedKey = "",
		zzz = zzz,
		letters = letters,
		staticZzz = staticZzz,
		bubble = bubble,
		bubbleShine = bubbleShine,
		trails = trails,
		lamp = lamp,
		speedUntil = 0,
		joltSide = 1,
		prompt = prompt,
		facing = 0,
	}
	VoxelModel.whenLoaded(VOXEL_NAMES, function()
		if not model.Parent then
			return
		end
		local voxel = {}
		for i, spec in VOXEL_PARTS do
			local mesh = VoxelModel.create(spec.model, CFrame.new())
			mesh.Name = "Voxel" .. spec.name
			mesh.CFrame = parts[spec.bone].CFrame * spec.offset
			mesh.Parent = model
			voxel[i] = mesh
		end
		for _, bone in parts do
			bone.Transparency = 1
		end
		rig.voxel = voxel
	end)
	return rig
end

-- A kézben vitt darabok modellje a vitt sütések szintje szerint (CarryingMix), csak ha változott.
local function updateCarriedModels(rig: Rig, mixText: string, carrying: number)
	local key = `{mixText}|{math.min(carrying, MAX_CARRIED_VISUAL)}`
	if rig.carriedKey == key then
		return
	end
	rig.carriedKey = key
	local levels = LevelMix.distribute(LevelMix.decode(mixText), MAX_CARRIED_VISUAL)
	for i, piece in rig.carried do
		local level = levels[i] or 1
		if piece:GetAttribute("Model") ~= SchnitzelModel.nameForLevel(level) then
			piece:Destroy()
			rig.carried[i] = newCarried(i, level, rig.model)
		end
	end
end

-- A voxel részek a blokkos csontváz mai helyzetére (a pose és a pofon utáni fejrándulás után hívandó).
local function syncVoxel(rig: Rig)
	local voxel = rig.voxel
	if voxel then
		for i, spec in VOXEL_PARTS do
			voxel[i].CFrame = rig.parts[spec.bone].CFrame * spec.offset
		end
	end
end

-- A figura kirajzolása: root = a csípő magassága, a chef nézési irányába forgatva.
local function pose(rig: Rig, root: CFrame, walking: boolean, sleeping: boolean, carrying: number, now: number)
	local p = rig.parts
	if sleeping then
		-- hanyatt fekszik
		root = root * CFrame.new(0, -1.7, 0) * CFrame.Angles(-math.pi / 2, 0, 0)
	end

	local swing = if walking then math.sin(now * 10) * 0.7 else 0
	local holding = carrying > 0 and not sleeping

	local torso = root * CFrame.new(0, 1, 0)
	p.Torso.CFrame = torso
	p.Head.CFrame = torso * CFrame.new(0, 1.6, 0)
	p.Hat.CFrame = torso * CFrame.new(0, 2.65, 0) * CFrame.Angles(0, 0, math.pi / 2)

	-- pozitív X-forgatás → a kar előre lendül (a schnitzeleket maga előtt viszi)
	local armAngle = if holding then math.pi / 2.4 else swing
	p.LeftArm.CFrame = torso * CFrame.new(-1.45, 0.9, 0) * CFrame.Angles(armAngle, 0, 0) * CFrame.new(0, -0.9, 0)
	p.RightArm.CFrame = torso * CFrame.new(1.45, 0.9, 0) * CFrame.Angles(if holding then armAngle else -swing, 0, 0)
		* CFrame.new(0, -0.9, 0)
	p.LeftLeg.CFrame = root * CFrame.new(-0.5, 0, 0) * CFrame.Angles(-swing, 0, 0) * CFrame.new(0, -1, 0)
	p.RightLeg.CFrame = root * CFrame.new(0.5, 0, 0) * CFrame.Angles(swing, 0, 0) * CFrame.new(0, -1, 0)

	local visible = if holding then math.min(carrying, MAX_CARRIED_VISUAL) else 0
	local y = 0.2 - CARRIED_SIZE.Y / 2
	for i, piece in rig.carried do
		if i <= visible then
			piece.Transparency = 0
			piece.CFrame = torso * CFrame.new(0, y + piece.Size.Y / 2, -1.6) * CFrame.Angles(0, i * 0.4, 0)
			y += piece.Size.Y + 0.02
		else
			piece.Transparency = 1
		end
	end
end

local function smooth(x: number): number
	x = math.clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end

local function stopSnore(rig: Rig)
	if rig.snore then
		rig.snore:Destroy()
		rig.snore = nil
	end
end

local function hideSleepFx(rig: Rig)
	stopSnore(rig)
	rig.sleepSince = nil
	rig.zzz.Enabled = false
	rig.bubble.Transparency = 1
	rig.bubbleShine.Transparency = 1
end

-- tiny burst of droplets where the bubble popped
local function popBubble(position: Vector3)
	local holder = Instance.new("Part")
	holder.Name = "BubblePop"
	holder.Anchored = true
	holder.CanCollide = false
	holder.CanQuery = false
	holder.CanTouch = false
	holder.Transparency = 1
	holder.Size = Vector3.one * 0.2
	holder.CFrame = CFrame.new(position)
	holder.Parent = folder
	local emitter = Instance.new("ParticleEmitter")
	emitter.Texture = Ui.Textures.Soft
	emitter.Color = ColorSequence.new(BUBBLE_COLOR:Lerp(Palette.White, 0.4))
	emitter.LightEmission = 0.4
	emitter.LightInfluence = 0
	emitter.Rate = 0
	emitter.Lifetime = NumberRange.new(0.25, 0.4)
	emitter.Speed = NumberRange.new(4, 7)
	emitter.SpreadAngle = Vector2.new(180, 180)
	emitter.Acceleration = Vector3.new(0, -18, 0)
	emitter.Size = NumberSequence.new(0.22, 0)
	emitter.Transparency = NumberSequence.new(0.2, 1)
	emitter.Parent = holder
	emitter:Emit(8)
	task.delay(0.6, function()
		holder:Destroy()
	end)
end

-- Sleep animation: Z letters float up and wobble, the bubble swells with the snore (and every third breath it
-- pops). Called every frame while the chef sleeps.
local function animateSleep(rig: Rig, clock: number, isOwner: boolean, near: boolean)
	local settings = State.settings()
	local effects = settings.effects
	rig.sleepSince = rig.sleepSince or clock
	rig.zzz.Enabled = near
	rig.staticZzz.Visible = not effects
	local elapsed = clock - rig.sleepSince

	for i, letter in rig.letters do
		letter.Visible = effects
		if not effects then
			continue
		end
		local p = (elapsed / (SNORE_PERIOD * 1.25) + (i - 1) / Z_COUNT) % 1
		local size = 0.22 + p * 0.26
		letter.Size = UDim2.fromScale(size, size)
		letter.Position = UDim2.fromScale(0.2 + p * 0.5 + math.sin(p * math.pi * 3) * 0.08, 0.92 - p * 0.8)
		letter.Rotation = -18 + p * 34
		local fade = 1 - math.min(smooth(p / 0.15), 1 - smooth((p - 0.65) / 0.35))
		letter.TextTransparency = fade
		local stroke = letter:FindFirstChildOfClass("UIStroke")
		if stroke then
			stroke.Transparency = fade
		end
	end

	local bubbleOn = effects and near and (isOwner or not settings.lowMode)
	if not bubbleOn then
		rig.bubble.Transparency = 1
		rig.bubbleShine.Transparency = 1
		return
	end
	local breath = elapsed / SNORE_PERIOD
	local cycle = math.floor(breath)
	local s = breath - cycle
	local pops = cycle % 3 == 2 -- every third breath the bubble pops at its biggest
	local inflate = if s < 0.62 then smooth(s / 0.62) else 1 - smooth((s - 0.62) / 0.38)
	local popped = pops and s >= 0.62
	if pops and s >= 0.62 and rig.bubble.Transparency < 1 then
		popBubble(rig.bubble.Position)
	end
	local head = rig.parts.Head.Position
	local diameter = 0.25 + inflate * (if pops then 1.25 else 0.95)
	local base = head + Vector3.new(0, 0.55, 0) + rig.parts.Torso.CFrame.LookVector * 0.35
	rig.bubble.Size = Vector3.one * diameter
	rig.bubble.CFrame = CFrame.new(base + Vector3.new(0, diameter / 2, 0))
	rig.bubble.Transparency = if popped then 1 else 0.45
	rig.bubbleShine.Size = Vector3.one * math.max(0.06, diameter * 0.18)
	rig.bubbleShine.CFrame = CFrame.new(base + Vector3.new(-diameter * 0.22, diameter * 0.75, -diameter * 0.18))
	rig.bubbleShine.Transparency = if popped then 1 else 0.1
end

local function update()
	local plots = workspace:FindFirstChild("Plots")
	if not plots then
		return
	end
	local now = workspace:GetServerTimeNow()
	local clock = os.clock()
	local seen = {}
	local blackout = EventState.is("Blackout") and State.settings().effects

	for _, plot in plots:GetChildren() do
		local origin = plot:GetAttribute("Origin")
		local chefs = plot:FindFirstChild("Chefs")
		if typeof(origin) ~= "CFrame" or not chefs then
			continue
		end
		local isOwner = plot:GetAttribute("OwnerId") == Players.LocalPlayer.UserId

		for _, chef in chefs:GetChildren() do
			if not chef:IsA("Configuration") then
				continue
			end
			local phase = chef:GetAttribute("Phase")
			local from = chef:GetAttribute("From")
			local to = chef:GetAttribute("To")
			if typeof(from) ~= "Vector3" or typeof(to) ~= "Vector3" then
				continue
			end
			seen[chef] = true

			local rig = rigs[chef]
			if not rig then
				rig = buildRig(chef, plot :: Model)
				rigs[chef] = rig
			end

			local start = chef:GetAttribute("Start") or now
			local duration = chef:GetAttribute("Duration") or 0
			local alpha = if duration > 0 then math.clamp((now - start) / duration, 0, 1) else 1
			local position = from:Lerp(to, alpha)
			local walking = (phase == "toCollector" or phase == "toTable" or phase == "toRest") and alpha < 1
			local sleeping = phase == "sleep"

			-- a menetirány felé fordul; álló helyzetben megtartja az irányt
			local delta = to - from
			if walking and delta.Magnitude > 0.01 then
				rig.facing = math.atan2(-delta.X, -delta.Z)
			end

			local root = origin * CFrame.new(position.X, FLOOR + 2, position.Z) * CFrame.Angles(0, rig.facing, 0)
			local carrying = chef:GetAttribute("Carrying") or 0
			updateCarriedModels(rig, chef:GetAttribute("CarryingMix") or "", carrying)
			pose(rig, root, walking, sleeping, carrying, clock)
			if rig.joltAt and clock - rig.joltAt < JOLT_TIME then
				-- the head snaps aside from the slap and wobbles back (the hat with it)
				local x = (clock - rig.joltAt) / JOLT_TIME
				local amount = math.sin(x * math.pi * 2.5) * (1 - x) * 0.6 * rig.joltSide
				local head = rig.parts.Head.CFrame
				local turned = head * CFrame.Angles(0, amount, amount * 0.4)
				rig.parts.Hat.CFrame = turned * head:ToObjectSpace(rig.parts.Hat.CFrame)
				rig.parts.Head.CFrame = turned
			end
			syncVoxel(rig)

			local near = (rig.parts.Head.Position - camera.CFrame.Position).Magnitude < FX_DISTANCE
			if sleeping then
				animateSleep(rig, clock, isOwner, near)
				local snoreNear = (rig.parts.Head.Position - camera.CFrame.Position).Magnitude < SNORE_DISTANCE
				if snoreNear and not rig.snore and not rig.slapping then
					rig.snore = WorldSfx.loop("Snore", rig.parts.Head)
				elseif not snoreNear and rig.snore then
					stopSnore(rig)
				end
			elseif rig.sleepSince then
				hideSleepFx(rig)
			end
			local lines = walking and (clock < rig.speedUntil or (blackout and (isOwner or near)))
			rig.lamp.Enabled = blackout and (isOwner or near)
			for _, trail in rig.trails do
				trail.Enabled = lines
			end
			if rig.slapping and (not sleeping or clock - rig.slapping > Slap.Duration + SLAP_WALK_TIMEOUT + 1) then
				rig.slapping = nil
			end
			rig.prompt.Enabled = sleeping and isOwner and not rig.slapping
		end
	end

	-- eltűnt chefek (pl. kilépett a tulajdonos) figuráinak törlése
	for chef, rig in rigs do
		if not seen[chef] then
			rig.model:Destroy()
			rigs[chef] = nil
		end
	end
end

-- Stars circling the head after the bonk (followed every frame: it stands up and runs off).
type Orbit = { gui: BillboardGui, image: ImageLabel, rig: Rig, index: number, start: number }
local orbits: { Orbit } = {}
local STAR_COUNT = 5
local STAR_TIME = 1.6

local function updateOrbits(clock: number)
	for i = #orbits, 1, -1 do
		local orbit = orbits[i]
		local t = clock - orbit.start
		if t >= STAR_TIME or not orbit.rig.model.Parent then
			orbit.gui:Destroy()
			table.remove(orbits, i)
			continue
		end
		local angle = t * math.pi * 2 * 1.3 + orbit.index * math.pi * 2 / STAR_COUNT
		orbit.gui.StudsOffsetWorldSpace = Vector3.new(math.cos(angle) * 1.25, 1.05 + math.sin(angle * 2) * 0.1, math.sin(angle) * 0.75)
		local grow = smooth(t / 0.15) * (1 - smooth((t - (STAR_TIME - 0.35)) / 0.35))
		-- the ones behind the head are a little smaller (depth)
		local depth = 0.8 + 0.2 * (1 - (math.sin(angle) + 1) / 2)
		orbit.gui.Size = UDim2.fromScale(0.85 * grow * depth, 0.85 * grow * depth)
		orbit.image.Rotation = t * 260
	end
end

local function bonkText(rig: Rig)
	local gui = Instance.new("BillboardGui")
	gui.Name = "Bonk"
	gui.Size = UDim2.fromScale(6, 4)
	gui.StudsOffsetWorldSpace = Vector3.new(0, 2.6, 0)
	gui.AlwaysOnTop = true
	gui.LightInfluence = 0
	gui.MaxDistance = FX_DISTANCE

	local scale = Instance.new("UIScale")
	scale.Scale = 0
	scale.Parent = gui

	local burst = Instance.new("ImageLabel")
	burst.Name = "Burst"
	burst.BackgroundTransparency = 1
	burst.AnchorPoint = Vector2.new(0.5, 0.5)
	burst.Position = UDim2.fromScale(0.5, 0.5)
	burst.Size = UDim2.fromScale(0.95, 1.3)
	burst.Image = Ui.Textures.Sunburst
	burst.ImageColor3 = Palette.Lemon
	burst.ImageTransparency = 0.05
	burst.Parent = gui

	local label = Instance.new("TextLabel")
	label.Name = "Text"
	label.BackgroundTransparency = 1
	label.AnchorPoint = Vector2.new(0.5, 0.5)
	label.Position = UDim2.fromScale(0.5, 0.52)
	label.Size = UDim2.fromScale(0.8, 0.5)
	label.Rotation = -10
	label.TextScaled = true
	label.Text = "BONK!"
	label.TextColor3 = Color3.fromRGB(255, 92, 70)
	Ui.worldText(label, 4)
	label.Parent = gui
	gui.Parent = rig.parts.Head

	-- pop in (overshoot), wobble a moment, then rise and fade
	TweenService:Create(scale, TweenInfo.new(0.28, Enum.EasingStyle.Back, Enum.EasingDirection.Out, 0, false, 0), {
		Scale = 1,
	}):Play()
	TweenService:Create(burst, TweenInfo.new(1.1, Enum.EasingStyle.Linear), { Rotation = 40 }):Play()
	TweenService:Create(label, TweenInfo.new(0.12, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, 3, true, 0.25), {
		Rotation = -4,
	}):Play()
	task.delay(0.75, function()
		local info = TweenInfo.new(0.4, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		TweenService:Create(gui, info, { StudsOffsetWorldSpace = Vector3.new(0, 3.8, 0) }):Play()
		TweenService:Create(burst, info, { ImageTransparency = 1 }):Play()
		TweenService:Create(scale, info, { Scale = 0.8 }):Play()
		Ui.fadeText(label, info)
	end)
	task.delay(1.2, function()
		gui:Destroy()
	end)
end

local function starBurst(rig: Rig)
	local attachment = Instance.new("Attachment")
	attachment.Position = Vector3.new(0, 0.7, 0)
	attachment.Parent = rig.parts.Head
	local emitter = Ui.sparkles(attachment, Palette.Lemon, 0)
	emitter.Speed = NumberRange.new(7, 12)
	emitter.Drag = 6
	emitter.Lifetime = NumberRange.new(0.4, 0.7)
	emitter:Emit(14)
	task.delay(1, function()
		attachment:Destroy()
	end)
end

-- GDD 10 chef wake-up, on the second slap: "BONK!" comic text, stars around the head, a star burst, then speed
-- lines. The first slap only snaps its head aside, with a little white burst.
local function slapHit(rig: Rig, index: number)
	local clock = os.clock()
	rig.joltAt = clock
	rig.joltSide = if index % 2 == 1 then 1 else -1
	local near = (rig.parts.Head.Position - camera.CFrame.Position).Magnitude < FX_DISTANCE
	if near then
		WorldSfx.play2D("ChefSlap", if index == 1 then 1.15 else 1)
		if index == #Config.Chefs.SlapHits then
			-- GDD 11.1: the wooden "konk" and a surprised "huh?" a moment later (also with effects off)
			stopSnore(rig)
			WorldSfx.play("Bonk", rig.parts.Head)
			task.delay(0.45, function()
				if rig.parts.Head.Parent then
					WorldSfx.play("Huh", rig.parts.Head)
				end
			end)
		end
	end
	if not State.settings().effects or not near then
		return
	end
	if index < #Config.Chefs.SlapHits then
		local attachment = Instance.new("Attachment")
		attachment.Parent = rig.parts.Head
		local emitter = Ui.sparkles(attachment, Palette.White, 0)
		emitter.Speed = NumberRange.new(5, 8)
		emitter.Drag = 6
		emitter.Lifetime = NumberRange.new(0.25, 0.45)
		emitter:Emit(7)
		task.delay(0.8, function()
			attachment:Destroy()
		end)
		return
	end
	hideSleepFx(rig)
	bonkText(rig)
	starBurst(rig)
	rig.speedUntil = clock + SPEED_LINES_TIME
	for i = 1, STAR_COUNT do
		local gui = Instance.new("BillboardGui")
		gui.Name = "DizzyStar"
		gui.Size = UDim2.fromScale(0, 0)
		gui.LightInfluence = 0
		local image = Instance.new("ImageLabel")
		image.BackgroundTransparency = 1
		image.AnchorPoint = Vector2.new(0.5, 0.5)
		image.Position = UDim2.fromScale(0.5, 0.5)
		image.Size = UDim2.fromScale(1, 1)
		image.Image = Ui.Icons.Star
		image.Parent = gui
		gui.Parent = rig.parts.Head
		table.insert(orbits, { gui = gui, image = image, rig = rig, index = i, start = clock })
	end
end

local controls: any
local function setControls(enabled: boolean)
	if not controls then
		-- (the default PlayerModule may not be there: then the walk can be overridden by the player, and the slap
		-- itself holds the character in place by anchoring it)
		local scripts = Players.LocalPlayer:FindFirstChildOfClass("PlayerScripts")
		local playerModule = scripts and scripts:FindFirstChild("PlayerModule")
		local ok, module = pcall(function()
			return if playerModule then (require(playerModule :: any) :: any):GetControls() else nil
		end)
		controls = if ok and module then module else false
	end
	if controls then
		if enabled then
			controls:Enable()
		else
			controls:Disable()
		end
	end
end

-- The local player's "Wake up!": walks up beside the chef's head, turns to it, tells the server (which wakes it
-- on the last slap and shows the slaps to everyone) and slaps. The controls are off meanwhile.
startSlap = function(chef: Configuration, rig: Rig)
	if rig.slapping then
		return
	end
	local character = Players.LocalPlayer.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not character or not humanoid or not root or humanoid.Health <= 0 then
		Remotes.WakeChef:FireServer(chef:GetAttribute("Index"))
		return
	end
	rig.slapping = os.clock()

	task.spawn(function()
		-- the spot beside the head, on the player's side of the chef
		local head = rig.parts.Head.Position
		local side = rig.parts.Torso.CFrame.RightVector * Vector3.new(1, 0, 1)
		side = if side.Magnitude > 0.01 then side.Unit else Vector3.xAxis
		if (root.Position - head):Dot(side) < 0 then
			side = -side
		end
		local spot = head + side * SLAP_REACH
		spot = Vector3.new(spot.X, root.Position.Y, spot.Z)

		setControls(false)
		humanoid:MoveTo(spot)
		local started = os.clock()
		while os.clock() - started < SLAP_WALK_TIMEOUT do
			local flat = (root.Position - spot) * Vector3.new(1, 0, 1)
			if flat.Magnitude < 0.3 then
				break
			end
			task.wait()
		end
		humanoid:Move(Vector3.zero)

		if chef:GetAttribute("Phase") ~= "sleep" or not character.Parent then
			setControls(true)
			return
		end
		local autoRotate = humanoid.AutoRotate
		humanoid.AutoRotate = false
		root.CFrame = CFrame.lookAt(root.Position, Vector3.new(head.X, root.Position.Y, head.Z))
		root.AssemblyLinearVelocity = Vector3.zero
		local wasAnchored = root.Anchored
		root.Anchored = true

		Remotes.WakeChef:FireServer(chef:GetAttribute("Index"))
		local length = Slap.play(character, function(index)
			slapHit(rig, index)
		end)
		task.wait(length)
		if root.Parent then
			root.Anchored = wasAnchored
		end
		humanoid.AutoRotate = autoRotate
		setControls(true)
	end)
end

-- Remotes.ChefWoke: someone slaps a chef awake. The waker's own client is already playing it (startSlap); the
-- others play the slaps on the plot owner's character.
local function onChefWoke(plotIndex: number, chefIndex: number)
	for chef, rig in rigs do
		local plot = chef.Parent and chef.Parent.Parent
		if plot and plot.Name == `Plot{plotIndex}` and chef:GetAttribute("Index") == chefIndex then
			if rig.slapping then
				return
			end
			local owner = Players:GetPlayerByUserId(plot:GetAttribute("OwnerId") or 0)
			local character = owner and owner.Character
			if character then
				Slap.play(character, function(index)
					slapHit(rig, index)
				end)
			else
				for index, at in Config.Chefs.SlapHits do
					task.delay(at, slapHit, rig, index)
				end
			end
			return
		end
	end
end

function ChefController.init()
	folder = Instance.new("Folder")
	folder.Name = "ChefVisuals"
	folder.Parent = workspace

	RunService.RenderStepped:Connect(function()
		update()
		updateOrbits(os.clock())
	end)
	Remotes.ChefWoke.OnClientEvent:Connect(onChefWoke)
end

return ChefController
