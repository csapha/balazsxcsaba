-- GDD 10 "Random event" / Breadcrumb Storm (EventService): the world part of the event (the banner and the coloured
-- screen edges are EventController's).
--   - when it starts, dark blocky (voxel style) storm clouds sail in from both sides over the street and stay there,
--     rocking slowly; rain falls from them, the picture gets a little greyer
--   - the schnitzels come out of the clouds (EventService drops them from DROP_HEIGHT over the street): a little
--     cloud puff where one appears, a golden streak while it falls
--   - one on the ground has a pulsing golden ring and a light pillar, so it is seen from far away
--   - picked up: a burst of stars and crumbs; gone without anyone: a soft poof
--   - when it ends, the clouds sail out to the sides and fade
-- The falling pieces of the Schnitzel Rain product (the same folder) get the same streak / ring, without the clouds.
-- Effects off: none of this. Low Mode: fewer cloud blocks, thinner rain, no streaks (the rings stay: they help to
-- find the pieces).
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local EventState = require(Shared:WaitForChild("EventState"))
local Ui = require(Shared:WaitForChild("Ui"))
local State = require(script.Parent.Parent:WaitForChild("UI"):WaitForChild("State"))

local STORM = "PanirStorm"
-- the drop area (EventService: X ±STREET_HALF_WIDTH, Z ±STREET_HALF_DEPTH, from DROP_HEIGHT)
local STREET_HALF_WIDTH = 150
local DROP_HEIGHT = 60
local CLOUD_COUNT = 10
local CLOUD_Y = DROP_HEIGHT + 4 -- the cloud's middle: the pieces appear in its lower half
local CLOUD_TRAVEL = 140 -- they come in from this far out to the sides
local ARRIVE_TIME = 2.2
local LEAVE_TIME = 3
local FX_DISTANCE = 220 -- puffs only this close to the camera
local LANDED_SPEED = 1.5
local PICKUP_RADIUS = 7

local GOLD = Color3.fromRGB(255, 205, 80)
local CLOUD_TOP = Color3.fromRGB(238, 238, 244)
local CLOUD_BOTTOM = Color3.fromRGB(196, 194, 206)
local CRUMB = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Color3.fromRGB(232, 178, 92)),
	ColorSequenceKeypoint.new(0.5, Color3.fromRGB(205, 140, 62)),
	ColorSequenceKeypoint.new(1, Color3.fromRGB(176, 112, 48)),
})

type Cloud = {
	model: Model,
	blocks: { BasePart },
	offsets: { CFrame }, -- each block relative to the cloud's middle
	home: Vector3,
	side: number, -- -1: comes from -X, 1: from +X
	delay: number,
	phase: number,
}

type Drop = {
	part: BasePart,
	trail: Trail?,
	marker: Part?,
	ring: Decal?,
	landed: boolean,
	sampleAt: number,
	sampleY: number,
	slowFor: number,
	last: Vector3,
	phase: number,
}

local StormFxController = {}

local camera = workspace.CurrentCamera
local fxFolder: Folder
local tint: ColorCorrectionEffect
local clouds: { Cloud } = {}
local cloudState: "none" | "arriving" | "leaving" = "none"
local cloudClock = 0
local rainPart: Part?
local drops: { [BasePart]: Drop } = {}
local storming = false

local function effectsOn(): boolean
	return State.settings().effects
end

local function near(position: Vector3): boolean
	return (camera.CFrame.Position - position).Magnitude <= FX_DISTANCE
end

local function smooth(x: number): number
	x = math.clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end

local function holder(position: Vector3): Part
	local part = Instance.new("Part")
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Transparency = 1
	part.Size = Vector3.one * 0.2
	part.CFrame = CFrame.new(position)
	part.Parent = fxFolder
	return part
end

-- a one-off burst; the holder goes when the particles are gone
local function burst(position: Vector3, texture: string, color: ColorSequence, count: number, speed: number, size: number)
	local part = holder(position)
	local emitter = Instance.new("ParticleEmitter")
	emitter.Texture = texture
	emitter.Color = color
	local glow = texture == Ui.Textures.ParticleStar
	emitter.LightEmission = if glow then 1 else 0
	emitter.LightInfluence = if glow then 0 else 1
	emitter.Rate = 0
	emitter.SpreadAngle = Vector2.new(180, 180)
	emitter.Speed = NumberRange.new(speed * 0.5, speed)
	emitter.Acceleration = if glow then Vector3.zero else Vector3.new(0, -30, 0)
	emitter.Drag = if glow then 4 else 1
	emitter.Lifetime = NumberRange.new(0.45, 0.8)
	emitter.Rotation = NumberRange.new(0, 360)
	emitter.RotSpeed = NumberRange.new(-120, 120)
	emitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, size),
		NumberSequenceKeypoint.new(1, 0),
	})
	emitter.Transparency = NumberSequence.new(0.1, 1)
	emitter.Parent = part
	emitter:Emit(count)
	task.delay(1, function()
		part:Destroy()
	end)
end

-- the cloud puff where a piece comes out
local function cloudPuff(position: Vector3)
	local part = holder(position)
	local emitter = Instance.new("ParticleEmitter")
	emitter.Texture = Ui.Textures.Soft
	emitter.Color = ColorSequence.new(CLOUD_TOP, CLOUD_BOTTOM)
	emitter.LightInfluence = 0.6
	emitter.Rate = 0
	emitter.SpreadAngle = Vector2.new(180, 180)
	emitter.Speed = NumberRange.new(2, 5)
	emitter.Drag = 3
	emitter.Lifetime = NumberRange.new(0.6, 1)
	emitter.Rotation = NumberRange.new(0, 360)
	emitter.Size = NumberSequence.new(3, 6)
	emitter.Transparency = NumberSequence.new(0.2, 1)
	emitter.Parent = part
	emitter:Emit(5)
	task.delay(1.2, function()
		part:Destroy()
	end)
end

---------------------------------------------------------------------------------------------------------------------
-- the clouds

local function block(size: Vector3, color: Color3): Part
	local part = Instance.new("Part")
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Material = Enum.Material.SmoothPlastic
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Color = color
	part.Size = size
	return part
end

-- one blocky cloud: a flat dark base, lighter bumps on top (sizes in whole studs: the voxel look)
local function makeCloud(home: Vector3, side: number, delay: number, low: boolean): Cloud
	local model = Instance.new("Model")
	model.Name = "StormCloud"
	local blocks: { BasePart } = {}
	local offsets: { CFrame } = {}
	local function add(size: Vector3, offset: Vector3, color: Color3)
		local part = block(size, color)
		part.Parent = model
		table.insert(blocks, part)
		table.insert(offsets, CFrame.new(offset))
	end
	local length = math.random(30, 38) -- (neighbours overlap a little: no gaps over the street)
	local depth = math.random(26, 32) -- the street is 28 wide
	add(Vector3.new(length, 4, depth), Vector3.new(0, -2, 0), CLOUD_BOTTOM)
	add(Vector3.new(length - 6, 4, depth - 4), Vector3.new(math.random(-2, 2), 2, 0), CLOUD_BOTTOM:Lerp(CLOUD_TOP, 0.5))
	local bumps = if low then 2 else 4
	for i = 1, bumps do
		local size = math.random(7, 11)
		local x = (i - (bumps + 1) / 2) * (length / (bumps + 0.5)) + math.random(-2, 2)
		add(Vector3.new(size, size - 2, size), Vector3.new(x, 3 + size / 2 - 1, math.random(-4, 4)), CLOUD_TOP)
	end
	model.Parent = fxFolder
	return {
		model = model,
		blocks = blocks,
		offsets = offsets,
		home = home,
		side = side,
		delay = delay,
		phase = math.random() * math.pi * 2,
	}
end

local function rain(low: boolean): Part
	local part = Instance.new("Part")
	part.Name = "StormRain"
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Transparency = 1
	part.Size = Vector3.new(STREET_HALF_WIDTH * 2 + 20, 1, 34)
	part.CFrame = CFrame.new(0, DROP_HEIGHT - 2, 0)
	part.Parent = fxFolder
	local drops = Instance.new("ParticleEmitter")
	drops.Name = "Rain"
	drops.Texture = Ui.Textures.Soft
	drops.Shape = Enum.ParticleEmitterShape.Box
	drops.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	drops.EmissionDirection = Enum.NormalId.Bottom
	drops.Orientation = Enum.ParticleOrientation.VelocityParallel
	drops.Color = ColorSequence.new(Color3.fromRGB(205, 215, 235))
	drops.LightInfluence = 0.6
	drops.LightEmission = 0.2
	drops.Size = NumberSequence.new(0.32)
	drops.Squash = NumberSequence.new(2.6) -- long thin streaks along the fall
	drops.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.1, 0.45),
		NumberSequenceKeypoint.new(0.9, 0.5),
		NumberSequenceKeypoint.new(1, 1),
	})
	drops.Lifetime = NumberRange.new(0.85, 0.95)
	drops.Speed = NumberRange.new(60, 66)
	drops.SpreadAngle = Vector2.new(3, 3)
	drops.Rate = if low then 90 else 320
	drops.Parent = part
	return part
end

local function arrive()
	for _, cloud in clouds do
		cloud.model:Destroy()
	end
	clouds = {}
	local low = State.settings().lowMode
	local gap = STREET_HALF_WIDTH * 2 / (CLOUD_COUNT - 1)
	for i = 1, CLOUD_COUNT do
		local x = -STREET_HALF_WIDTH + (i - 1) * gap + math.random(-4, 4)
		local home = Vector3.new(x, CLOUD_Y + math.random(-2, 2), math.random(-3, 3))
		local side = if x < 0 then -1 else 1
		-- the middle ones come last (the two fronts meet)
		local delay = (1 - math.abs(x) / STREET_HALF_WIDTH) * 0.6 + math.random() * 0.15
		table.insert(clouds, makeCloud(home, side, delay, low))
	end
	cloudState = "arriving"
	cloudClock = 0
	if rainPart then
		rainPart:Destroy()
	end
	rainPart = rain(low)
end

local function leave()
	if cloudState == "none" then
		return
	end
	cloudState = "leaving"
	cloudClock = 0
	if rainPart then
		(rainPart:FindFirstChildOfClass("ParticleEmitter") :: ParticleEmitter).Enabled = false
		local old = rainPart
		task.delay(1.2, function()
			old:Destroy()
		end)
		rainPart = nil
	end
end

local function moveClouds(dt: number)
	if cloudState == "none" then
		return
	end
	cloudClock += dt
	local finished = true
	for _, cloud in clouds do
		local k -- 0 = far out at the side (invisible), 1 = home
		if cloudState == "arriving" then
			k = smooth((cloudClock - cloud.delay) / ARRIVE_TIME)
		else
			k = 1 - smooth((cloudClock - (0.6 - cloud.delay)) / LEAVE_TIME)
		end
		if cloudState == "leaving" and k > 0 then
			finished = false
		end
		local bob = math.sin(cloudClock * 0.7 + cloud.phase)
		local middle = cloud.home
			+ Vector3.new(cloud.side * CLOUD_TRAVEL * (1 - k), bob * 0.5, 0)
		local frame = CFrame.new(middle) * CFrame.Angles(0, 0, math.rad(bob * 1.2))
		local transparency = 1 - k
		for i, part in cloud.blocks do
			part.CFrame = frame * cloud.offsets[i]
			part.Transparency = transparency
			part.CastShadow = false -- (the shadow made the street too dark)
		end
	end
	if cloudState == "leaving" and finished then
		for _, cloud in clouds do
			cloud.model:Destroy()
		end
		clouds = {}
		cloudState = "none"
	end
end

-- on while the storm runs: clouds + rain + the darker picture
local function setStorm(on: boolean)
	on = on and effectsOn()
	if on == storming then
		return
	end
	storming = on
	if on then
		arrive()
	else
		leave()
	end
	TweenService:Create(tint, TweenInfo.new(if on then ARRIVE_TIME else LEAVE_TIME, Enum.EasingStyle.Sine), {
		TintColor = if on then Color3.fromRGB(240, 240, 248) else Color3.new(1, 1, 1),
		Brightness = if on then -0.02 else 0,
		Contrast = if on then 0.03 else 0,
		Saturation = if on then -0.1 else 0,
	}):Play()
end

---------------------------------------------------------------------------------------------------------------------
-- the pieces

-- a falling / lying piece: puff + streak while it falls, ring + pillar once it lies
local function track(part: Instance)
	if not part:IsA("BasePart") or drops[part] then
		return
	end
	local drop: Drop = {
		part = part,
		landed = false,
		sampleAt = os.clock(),
		sampleY = part.Position.Y,
		slowFor = 0,
		last = part.Position,
		phase = math.random() * math.pi * 2,
	}
	drops[part] = drop
	if not effectsOn() then
		return
	end
	if part.Position.Y > DROP_HEIGHT - 10 and near(part.Position) then
		cloudPuff(part.Position)
	end
	if not State.settings().lowMode then
		local a0 = Instance.new("Attachment")
		a0.Position = Vector3.new(0, 0.3, 0)
		a0.Parent = part
		local a1 = Instance.new("Attachment")
		a1.Position = Vector3.new(0, -0.3, 0)
		a1.Parent = part
		local trail = Instance.new("Trail")
		trail.Attachment0 = a0
		trail.Attachment1 = a1
		trail.FaceCamera = true
		trail.Lifetime = 0.4
		trail.MinLength = 0.2
		trail.WidthScale = NumberSequence.new(1.4, 0)
		trail.Color = ColorSequence.new(Color3.new(1, 0.95, 0.75), GOLD)
		trail.Transparency = NumberSequence.new(0.15, 1)
		trail.LightEmission = 1
		trail.LightInfluence = 0
		trail.Texture = Ui.Textures.Soft
		trail.Parent = part
		drop.trail = trail
	end
end

local function makeMarker(drop: Drop)
	local marker = Instance.new("Part")
	marker.Name = "StormMarker"
	marker.Anchored = true
	marker.CanCollide = false
	marker.CanQuery = false
	marker.CanTouch = false
	marker.Transparency = 1
	marker.Size = Vector3.new(3.6, 0.05, 3.6)
	marker.Parent = fxFolder
	local ring = Instance.new("Decal")
	ring.Face = Enum.NormalId.Top
	ring.Texture = Ui.Textures.Ring
	ring.Color3 = GOLD
	ring.Parent = marker
	local bottom = Instance.new("Attachment")
	bottom.Parent = marker
	local top = Instance.new("Attachment")
	top.Position = Vector3.new(0, 7, 0)
	top.Parent = marker
	local beam = Instance.new("Beam")
	beam.Attachment0 = bottom
	beam.Attachment1 = top
	beam.FaceCamera = true
	beam.Width0 = 1.3
	beam.Width1 = 0.3
	beam.Color = ColorSequence.new(GOLD)
	beam.Transparency = NumberSequence.new(0.35, 1)
	beam.LightEmission = 1
	beam.LightInfluence = 0
	beam.Texture = Ui.Textures.Soft
	beam.TextureMode = Enum.TextureMode.Stretch
	beam.Segments = 1
	beam.Parent = marker
	drop.marker = marker
	drop.ring = ring
end

local function untrack(part: Instance)
	local drop = drops[part :: BasePart]
	if not drop then
		return
	end
	drops[part :: BasePart] = nil
	if drop.marker then
		drop.marker:Destroy()
	end
	if not effectsOn() or not near(drop.last) then
		return
	end
	-- picked up = a character was right there when it went
	local picked = false
	for _, other in Players:GetPlayers() do
		local root = other.Character and other.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if root and (root.Position - drop.last).Magnitude <= PICKUP_RADIUS then
			picked = true
			break
		end
	end
	local low = State.settings().lowMode
	if picked then
		burst(drop.last + Vector3.new(0, 0.6, 0), Ui.Textures.ParticleStar, ColorSequence.new(GOLD), if low then 6 else 14, 14, 1.3)
		if not low then
			burst(drop.last + Vector3.new(0, 0.4, 0), Ui.Textures.Soft, CRUMB, 10, 16, 0.6)
		end
	else
		burst(drop.last + Vector3.new(0, 0.3, 0), Ui.Textures.Soft, ColorSequence.new(Color3.fromRGB(235, 220, 195)), 4, 3, 2.2)
	end
end

local function step(dt: number)
	moveClouds(dt)
	if not next(drops) then
		return
	end
	local effects = effectsOn()
	local clock = os.clock()
	for part, drop in drops do
		if not part.Parent then
			continue
		end
		drop.last = part.Position
		-- lying = hardly moving; the speed comes from the replicated positions over a short window (the client has
		-- no velocity for the server's parts, and positions do not arrive every frame)
		local elapsed = clock - drop.sampleAt
		if not drop.landed and elapsed >= 0.1 then
			local vy = (part.Position.Y - drop.sampleY) / elapsed
			drop.sampleAt = clock
			drop.sampleY = part.Position.Y
			if math.abs(vy) < LANDED_SPEED then
				drop.slowFor += elapsed
			else
				drop.slowFor = 0
			end
			if drop.slowFor >= 0.15 then
				drop.landed = true
				if drop.trail then
					drop.trail.Enabled = false
				end
				if effects then
					makeMarker(drop)
					if near(part.Position) and not State.settings().lowMode then
						burst(part.Position, Ui.Textures.Soft, CRUMB, 8, 9, 0.5)
					end
				end
			end
		end
		local marker = drop.marker
		if marker then
			local pulse = math.sin(clock * 4 + drop.phase)
			local size = 3.4 + pulse * 0.4
			marker.Size = Vector3.new(size, 0.05, size)
			marker.CFrame = CFrame.new(part.Position.X, part.Position.Y - part.Size.Y / 2 + 0.05, part.Position.Z)
			if drop.ring then
				drop.ring.Transparency = 0.25 + (pulse + 1) * 0.15
			end
		end
	end
end

function StormFxController.init()
	fxFolder = Instance.new("Folder")
	fxFolder.Name = "StormFx"
	fxFolder.Parent = workspace
	tint = Instance.new("ColorCorrectionEffect")
	tint.Name = "StormTint"
	tint.Parent = Lighting

	local function update()
		setStorm(EventState.is(STORM))
	end
	EventState.instance:GetAttributeChangedSignal("Active"):Connect(update)
	update()

	task.spawn(function()
		local folder = workspace:WaitForChild("PanirStorm")
		folder.ChildAdded:Connect(track)
		folder.ChildRemoved:Connect(untrack)
		for _, child in folder:GetChildren() do
			track(child)
		end
	end)
	RunService.RenderStepped:Connect(step)
end

return StormFxController
