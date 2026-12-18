-- GDD 10 "Baking": the ovens breathe while they bake (they swell 1 → 1.03 over the bake, then a springy squash-pop
-- when the schnitzel is done), steam rises from the top and little oil bubbles pop on it. Synced to the same bake
-- cycle as the progress bar and the conveyor (Formulas.bakeCycle on the server time), so no network.
--
-- Client only: the voxel parts of the oven are moved / resized locally around the oven's foot (the server never
-- moves them). Skipped: a falling oven (OvenDropController), a spinning model (VoxelSpinController), Blackout.
-- Your own plot always; other plots only near the camera and with fewer particles. Low Mode: breathing on your own
-- plot only, no particles. Effects off: no particles.
-- GDD 10 "Random event" / Golden Oil: while it runs the oil turns gold: golden glowing bubbles, golden steam, gold
-- sparks popping out of the ovens and (your own plot) a faint golden glow rising over each oven; when it starts every
-- oven sparkles once.
-- GDD 10 "Random event" / Grandma's Visit (every oven bakes +1 level): grandma's love in the ovens: pink sparkles,
-- and on your own plot a warm pink glow on every oven and a little pixel heart floating up from it whenever a
-- schnitzel is done (at most one per oven every HEART_GAP seconds).
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Formulas = require(Shared:WaitForChild("Formulas"))
local EventState = require(Shared:WaitForChild("EventState"))
local Ui = require(Shared:WaitForChild("Ui"))
local VoxelModel = require(Shared:WaitForChild("VoxelModel"))
local State = require(script.Parent.Parent:WaitForChild("UI"):WaitForChild("State"))
local WorldSfx = require(script.Parent.Parent:WaitForChild("UI"):WaitForChild("WorldSfx"))

local BREATH_DISTANCE = 90 -- studs from the camera
local PARTICLE_DISTANCE = 60 -- other plots' ovens: particles only this close
local SWELL = 0.03 -- the oven grows this much (height) over one bake
local POP_DEPTH = 0.07 -- the squash right after the schnitzel is done
local POP_DECAY = 0.085 -- seconds
local POP_FREQUENCY = 24 -- radians / second of the spring
local DROP_SKIP = 0.6 -- seconds: a dropping oven is left alone (its fall moves the parts)
local STEAM_COLOR = Color3.fromRGB(250, 246, 238)
local OIL_COLOR = Color3.fromRGB(255, 205, 90)
local GOLDEN_OIL = "GoldenOil"
local GOLD = Color3.fromRGB(255, 196, 40)
local GOLD_LIGHT = Color3.fromRGB(255, 238, 150)
local GOLD_STEAM = Color3.fromRGB(255, 228, 160)
local GRANDMA = "Grandma"
local PINK = Color3.fromRGB(255, 110, 170)
local PINK_LIGHT = Color3.fromRGB(255, 200, 225)
local HEART_GAP = 2.5 -- seconds between two hearts of one oven
local HEART_MAX = 8 -- hearts in the air at once
-- the pixel heart (1 = pink, 2 = the white shine)
local HEART = {
	{ 0, 1, 1, 0, 1, 1, 0 },
	{ 1, 2, 1, 1, 1, 1, 1 },
	{ 1, 1, 1, 1, 1, 1, 1 },
	{ 0, 1, 1, 1, 1, 1, 0 },
	{ 0, 0, 1, 1, 1, 0, 0 },
	{ 0, 0, 0, 1, 0, 0, 0 },
}

local player = Players.LocalPlayer
local camera = workspace.CurrentCamera

type Rig = {
	voxel: Instance?,
	parts: { { part: BasePart, offset: CFrame, size: Vector3 } },
	dirty: boolean,
	seen: number,
	cycle: number?,
	emitter: Part?,
	steam: ParticleEmitter?,
	bubbles: ParticleEmitter?,
	sparks: ParticleEmitter?,
	golden: boolean,
	grandma: boolean,
	heartAt: number,
	connection: RBXScriptConnection,
	posed: boolean,
}

local OvenBakeController = {}

local fxFolder: Folder
local rigs: { [BasePart]: Rig } = {}

local function foot(oven: BasePart): CFrame
	return oven.CFrame * CFrame.new(0, -oven.Size.Y / 2, 0)
end

-- the voxel parts, with their offset from the oven's foot (taken while the oven stands still)
local function capture(oven: BasePart, rig: Rig)
	rig.dirty = false
	rig.posed = false
	table.clear(rig.parts)
	local voxel = oven:FindFirstChild("Voxel")
	rig.voxel = voxel
	if not voxel or not voxel:IsA("BasePart") or CollectionService:HasTag(voxel, VoxelModel.SpinTag) then
		return
	end
	local base = foot(oven)
	for _, part in { voxel, table.unpack(voxel:GetDescendants()) } do
		if part:IsA("BasePart") and not CollectionService:HasTag(part, VoxelModel.SpinTag) then
			table.insert(rig.parts, { part = part, offset = base:ToObjectSpace(part.CFrame), size = part.Size })
		end
	end
end

local function makeEmitters(oven: BasePart, rig: Rig, own: boolean, golden: boolean, grandma: boolean)
	local size = oven.Size
	local part = Instance.new("Part")
	part.Name = "BakeFx"
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Transparency = 1
	part.Size = Vector3.new(size.X * 0.55, 0.1, size.Z * 0.55)
	part.CFrame = foot(oven) * CFrame.new(0, size.Y - 0.1, 0)
	part.Parent = fxFolder
	local rate = if own then 1 else 0.5

	local steam = Instance.new("ParticleEmitter")
	steam.Name = "Steam"
	steam.Texture = Ui.Textures.Soft
	steam.Color = ColorSequence.new(if golden then GOLD_STEAM else STEAM_COLOR)
	steam.LightInfluence = 0.4
	steam.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.15, 0.35),
		NumberSequenceKeypoint.new(1, 1),
	})
	steam.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.6),
		NumberSequenceKeypoint.new(1, 2.6),
	})
	steam.Lifetime = NumberRange.new(1.6, 2.4)
	steam.Speed = NumberRange.new(1.2, 2.2)
	steam.SpreadAngle = Vector2.new(12, 12)
	steam.Acceleration = Vector3.new(0.3, 0.4, 0) -- a little drift
	steam.Drag = 0.6
	steam.Rotation = NumberRange.new(0, 360)
	steam.RotSpeed = NumberRange.new(-25, 25)
	steam.Rate = 1.6 * rate * (if golden then 1.3 else 1)
	steam.Shape = Enum.ParticleEmitterShape.Box
	steam.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	steam.EmissionDirection = Enum.NormalId.Top
	steam.Parent = part

	local bubbles = Instance.new("ParticleEmitter")
	bubbles.Name = "OilBubbles"
	bubbles.Texture = Ui.Textures.Soft
	bubbles.Color = if golden
		then ColorSequence.new(GOLD_LIGHT, GOLD)
		else ColorSequence.new(Color3.fromRGB(255, 240, 190), OIL_COLOR)
	bubbles.LightEmission = if golden then 1 else 0.6
	bubbles.LightInfluence = 0
	bubbles.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.1),
		NumberSequenceKeypoint.new(0.8, 0.2),
		NumberSequenceKeypoint.new(1, 1),
	})
	-- they grow and then pop (shrink fast at the end)
	bubbles.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.12),
		NumberSequenceKeypoint.new(0.75, 0.38),
		NumberSequenceKeypoint.new(0.85, 0.5),
		NumberSequenceKeypoint.new(1, 0),
	})
	bubbles.Lifetime = NumberRange.new(0.35, 0.6)
	bubbles.Speed = NumberRange.new(0.6, 1.6)
	bubbles.SpreadAngle = Vector2.new(25, 25)
	bubbles.Acceleration = Vector3.new(0, -2, 0)
	bubbles.Rate = 5 * rate * (if golden then 1.6 else 1)
	bubbles.Shape = Enum.ParticleEmitterShape.Box
	bubbles.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	bubbles.EmissionDirection = Enum.NormalId.Top
	bubbles.Parent = part

	rig.emitter, rig.steam, rig.bubbles = part, steam, bubbles
	rig.golden = golden
	rig.grandma = grandma
	if grandma then
		-- Grandma's Visit: pink sparkles, and on your own plot a warm pink glow
		local love = Instance.new("ParticleEmitter")
		love.Name = "GrandmaSparks"
		love.Texture = Ui.Textures.ParticleStar
		love.Color = ColorSequence.new(PINK_LIGHT, PINK)
		love.LightEmission = 1
		love.LightInfluence = 0
		love.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0),
			NumberSequenceKeypoint.new(0.25, 0.55),
			NumberSequenceKeypoint.new(1, 0),
		})
		love.Lifetime = NumberRange.new(0.9, 1.4)
		love.Speed = NumberRange.new(1, 2.2)
		love.SpreadAngle = Vector2.new(30, 30)
		love.Acceleration = Vector3.new(0, 0.8, 0)
		love.Rotation = NumberRange.new(0, 360)
		love.RotSpeed = NumberRange.new(-60, 60)
		love.Rate = if own then 2.5 else 1
		love.Shape = Enum.ParticleEmitterShape.Box
		love.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
		love.EmissionDirection = Enum.NormalId.Top
		love.Parent = part
		rig.sparks = love
		if own then
			local light = Instance.new("PointLight")
			light.Color = PINK
			light.Brightness = 1.4
			light.Range = math.max(8, size.X * 1.6)
			light.Shadows = false
			light.Parent = part
		end
	end
	if not golden then
		return
	end

	-- Golden Oil: gold sparks popping out, and on your own plot a faint golden glow rising
	local sparks = Instance.new("ParticleEmitter")
	sparks.Name = "GoldSparks"
	sparks.Texture = Ui.Textures.ParticleStar
	sparks.Color = ColorSequence.new(GOLD_LIGHT, GOLD)
	sparks.LightEmission = 1
	sparks.LightInfluence = 0
	sparks.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(0.2, 0.75),
		NumberSequenceKeypoint.new(1, 0),
	})
	sparks.Transparency = NumberSequence.new(0, 0.4)
	sparks.Lifetime = NumberRange.new(0.5, 0.9)
	sparks.Speed = NumberRange.new(3, 6)
	sparks.SpreadAngle = Vector2.new(35, 35)
	sparks.Acceleration = Vector3.new(0, -9, 0)
	sparks.Rotation = NumberRange.new(0, 360)
	sparks.RotSpeed = NumberRange.new(-90, 90)
	sparks.Rate = if own then 3 else 1
	sparks.Shape = Enum.ParticleEmitterShape.Box
	sparks.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	sparks.EmissionDirection = Enum.NormalId.Top
	sparks.Parent = part
	rig.sparks = sparks

	if own then
		local bottom = Instance.new("Attachment")
		bottom.Parent = part
		local top = Instance.new("Attachment")
		top.Position = Vector3.new(0, math.max(3, size.Y * 0.9), 0)
		top.Parent = part
		local glow = Instance.new("Beam")
		glow.Name = "GoldGlow"
		glow.Attachment0 = bottom
		glow.Attachment1 = top
		glow.FaceCamera = true
		glow.Width0 = size.X * 0.7
		glow.Width1 = size.X * 0.25
		glow.Color = ColorSequence.new(GOLD_LIGHT, GOLD)
		glow.Transparency = NumberSequence.new(0.7, 1)
		glow.LightEmission = 1
		glow.LightInfluence = 0
		glow.Texture = Ui.Textures.Soft
		glow.TextureMode = Enum.TextureMode.Stretch
		glow.Segments = 1
		glow.Parent = part
	end
end

-- Grandma's Visit: a pixel heart pops out of the oven and floats up, swaying, then fades
local heartsInAir = 0
local function heart(oven: BasePart)
	if heartsInAir >= HEART_MAX then
		return
	end
	heartsInAir += 1
	local gui = Instance.new("BillboardGui")
	gui.Name = "GrandmaHeart"
	gui.Adornee = oven
	gui.Size = UDim2.fromScale(1.4, 1.2)
	gui.LightInfluence = 0
	gui.MaxDistance = 120
	local rise = oven.Size.Y / 2 + 0.6
	gui.StudsOffsetWorldSpace = Vector3.new(0, rise, 0)
	local group = Instance.new("Frame")
	group.Size = UDim2.fromScale(1, 1)
	group.BackgroundTransparency = 1
	group.Parent = gui
	local pixels = {}
	local scale = Instance.new("UIScale")
	scale.Scale = 0
	scale.Parent = group
	local rows, columns = #HEART, #HEART[1]
	for y, row in HEART do
		for x, cell in row do
			if cell ~= 0 then
				local pixel = Instance.new("Frame")
				pixel.BorderSizePixel = 0
				pixel.BackgroundColor3 = if cell == 2 then Color3.new(1, 1, 1) else PINK
				pixel.Position = UDim2.fromScale((x - 1) / columns, (y - 1) / rows)
				pixel.Size = UDim2.fromScale(1 / columns + 0.005, 1 / rows + 0.005)
				pixel.Parent = group
				table.insert(pixels, pixel)
			end
		end
	end
	gui.Parent = fxFolder
	local sway = (math.random() - 0.5) * 1.6
	TweenService:Create(scale, TweenInfo.new(0.3, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
	TweenService:Create(gui, TweenInfo.new(1.8, Enum.EasingStyle.Sine, Enum.EasingDirection.Out), {
		StudsOffsetWorldSpace = Vector3.new(sway, rise + 4.2, 0),
	}):Play()
	-- (the pixels fade themselves: a fading CanvasGroup in a billboard turns dark)
	task.delay(1.1, function()
		local fade = TweenInfo.new(0.7)
		for _, pixel in pixels do
			TweenService:Create(pixel, fade, { BackgroundTransparency = 1 }):Play()
		end
	end)
	task.delay(1.85, function()
		heartsInAir -= 1
		gui:Destroy()
	end)
end

local function dropEmitters(rig: Rig)
	if rig.emitter then
		rig.emitter:Destroy()
	end
	rig.emitter, rig.steam, rig.bubbles, rig.sparks = nil, nil, nil, nil
end

local function rest(rig: Rig, oven: BasePart)
	if not rig.posed then
		return
	end
	rig.posed = false
	local base = foot(oven)
	for _, entry in rig.parts do
		if entry.part.Parent then
			entry.part.CFrame = base * entry.offset
			entry.part.Size = entry.size
		end
	end
end

local function remove(oven: BasePart)
	local rig = rigs[oven]
	if rig then
		rig.connection:Disconnect()
		dropEmitters(rig)
		rigs[oven] = nil
	end
end

local function rigFor(oven: BasePart): Rig
	local rig = rigs[oven]
	if rig then
		return rig
	end
	rig = {
		voxel = nil,
		parts = {},
		dirty = true,
		seen = os.clock(),
		posed = false,
		golden = false,
		grandma = false,
		heartAt = 0,
		connection = nil :: any,
	}
	-- the voxel model arrives / changes later (VoxelModel.attach after loading)
	rig.connection = oven.DescendantAdded:Connect(function(d)
		if d:IsA("BasePart") then
			rig.dirty = true
		end
	end)
	rigs[oven] = rig
	return rig
end

-- height scale over one bake: slow swell, then the spring of the pop (progress 0 = the schnitzel just came out)
local function breath(progress: number, interval: number): number
	local since = progress * interval
	local swell = SWELL * progress * progress * (3 - 2 * progress) -- smoothstep
	local pop = -POP_DEPTH * math.exp(-since / POP_DECAY) * math.cos(since * POP_FREQUENCY)
	return 1 + swell + pop
end

local CRUNCH_DISTANCE = 35

local function update(plots: Instance, now: number)
	local settings = State.settings()
	local low = settings.lowMode
	local particles = settings.effects and not low
	local blackout = EventState.is("Blackout")
	local golden = EventState.is(GOLDEN_OIL)
	local grandma = EventState.is(GRANDMA)
	local cameraPos = camera.CFrame.Position
	local clock = os.clock()
	local seen = {}

	for _, plot in plots:GetChildren() do
		local ovens = plot:FindFirstChild("Ovens")
		if not ovens then
			continue
		end
		local own = plot:GetAttribute("OwnerId") == player.UserId
		if low and not own then
			continue
		end
		local interval = plot:GetAttribute("BakeInterval")
		interval = if typeof(interval) == "number" and interval > 0 then interval else nil

		for _, oven in ovens:GetChildren() do
			if not oven:IsA("BasePart") then
				continue
			end
			local slot = oven:GetAttribute("Slot")
			if typeof(slot) ~= "number" then
				continue
			end
			local distance = (oven.Position - cameraPos).Magnitude
			if distance > BREATH_DISTANCE then
				continue
			end
			seen[oven] = true
			local rig = rigFor(oven)
			if oven:GetAttribute("Drop") and clock - rig.seen < DROP_SKIP then
				continue -- still falling
			end
			if rig.dirty or rig.voxel ~= oven:FindFirstChild("Voxel") then
				capture(oven, rig)
			end

			local cycle, progress = Formulas.bakeCycle(now, slot, interval)
			local popped = rig.cycle ~= nil and cycle > rig.cycle
			rig.cycle = cycle

			-- particles
			local wantParticles = particles and not blackout and (own or distance < PARTICLE_DISTANCE)
			if rig.emitter and (rig.golden ~= golden or rig.grandma ~= grandma) then
				-- Golden Oil / Grandma's Visit started / ended: the oil changes colour (a sparkle when it starts)
				dropEmitters(rig)
				if wantParticles then
					makeEmitters(oven, rig, own, golden, grandma)
					if rig.sparks then
						rig.sparks:Emit(if own then 10 else 4)
					end
				end
			end
			if wantParticles and not rig.emitter then
				makeEmitters(oven, rig, own, golden, grandma)
			elseif not wantParticles and rig.emitter then
				dropEmitters(rig)
			end
			-- GDD 11.1: the schnitzel comes out with a crunch (own plot, or another plot close by)
			if popped and not blackout and (own or distance < CRUNCH_DISTANCE) then
				WorldSfx.play("Crunch", oven, if own then 1 else 0.95)
			end
			if popped and rig.steam and rig.bubbles then
				rig.steam:Emit(if own then 3 else 1)
				rig.bubbles:Emit(if own then 4 else 2)
				if rig.sparks then
					rig.sparks:Emit(if own then 4 else 1)
				end
				if grandma and own and clock - rig.heartAt >= HEART_GAP then
					rig.heartAt = clock
					heart(oven)
				end
			end

			-- breathing
			if blackout or #rig.parts == 0 then
				rest(rig, oven)
				continue
			end
			local y = breath(progress, interval or 2)
			local xz = 1 + (1 - y) * 0.5 -- keeps the volume roughly
			local scale = Vector3.new(xz, y, xz)
			local base = foot(oven)
			for _, entry in rig.parts do
				local part = entry.part
				if part.Parent then
					local o = entry.offset
					part.CFrame = base * CFrame.new(o.Position * scale) * o.Rotation
					part.Size = entry.size * scale
				end
			end
			rig.posed = true
			if rig.emitter then
				rig.emitter.CFrame = base * CFrame.new(0, (oven.Size.Y - 0.1) * y, 0)
			end
		end
	end

	-- out of range or gone: back to rest, no emitters
	for oven, rig in rigs do
		if not seen[oven] then
			if oven.Parent then
				rest(rig, oven)
			end
			remove(oven)
		end
	end
end

function OvenBakeController.init()
	fxFolder = Instance.new("Folder")
	fxFolder.Name = "BakeFx"
	fxFolder.Parent = workspace

	task.spawn(function()
		local plots = workspace:WaitForChild("Plots")
		RunService.RenderStepped:Connect(function()
			update(plots, workspace:GetServerTimeNow())
		end)
	end)
end

return OvenBakeController
