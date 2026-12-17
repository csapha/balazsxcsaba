-- GDD 10 "Rare schnitzel": the moment a rare schnitzel is fried, at its oven (Remotes.RareBake, everyone gets it).
--   Silver: a big turning star glint at the oven door.
--   Gold: a gold glint and a shower of golden stars falling on the oven (bigger during Golden Oil).
--   Diamond: a blue light beam shooting into the sky, crystal sparkles rising in it, a light ring at its foot.
--   Grandma's Secret Recipe: a turning rainbow pillar + confetti at the oven, and screen confetti for the whole server.
-- The schnitzel's own look on the belt (metal, light, sparkles) stays in Shared.SchnitzelModel; the label and the
-- chat message stay in ConveyorController.
-- Silver / Gold: your own plot, or near the camera. Diamond / Grandma: always (rare and seen from afar).
-- Effects off in the Settings: nothing. Low Mode: no Silver / Gold on other plots, less confetti.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local EventState = require(Shared:WaitForChild("EventState"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local Ui = require(Shared:WaitForChild("Ui"))
local State = require(script.Parent.Parent:WaitForChild("UI"):WaitForChild("State"))

local Palette = Config.Palette
local NEAR = 120 -- Silver / Gold on other plots: only this close to the camera

local player = Players.LocalPlayer
local camera = workspace.CurrentCamera

local RareBakeController = {}

local fxFolder: Folder

local function anchor(name: string, cframe: CFrame, size: Vector3?): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Transparency = 1
	part.Size = size or Vector3.one * 0.2
	part.CFrame = cframe
	part.Parent = fxFolder
	return part
end

local function stars(parent: Instance, color: Color3): ParticleEmitter
	local emitter = Ui.sparkles(parent, color, 0)
	emitter.Enabled = false
	return emitter
end

-- a big four-point star that pops up at the door, turns and fades
local function glint(position: Vector3, color: Color3, size: number)
	local part = anchor("RareGlint", CFrame.new(position))
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromScale(size, size)
	gui.LightInfluence = 0
	gui.AlwaysOnTop = true
	gui.Parent = part
	local image = Instance.new("ImageLabel")
	image.BackgroundTransparency = 1
	image.AnchorPoint = Vector2.new(0.5, 0.5)
	image.Position = UDim2.fromScale(0.5, 0.5)
	image.Size = UDim2.fromScale(0, 0)
	image.Image = Ui.Textures.ParticleStar
	image.ImageColor3 = color
	image.Parent = gui
	local soft = image:Clone()
	soft.Image = Ui.Textures.Soft
	soft.ImageTransparency = 0.3
	soft.ZIndex = 0
	soft.Parent = gui

	local grow = TweenInfo.new(0.18, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
	TweenService:Create(image, grow, { Size = UDim2.fromScale(1, 1), Rotation = 45 }):Play()
	TweenService:Create(soft, grow, { Size = UDim2.fromScale(0.8, 0.8) }):Play()
	task.delay(0.22, function()
		local fade = TweenInfo.new(0.4, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		TweenService:Create(image, fade, { Size = UDim2.fromScale(0.2, 0.2), Rotation = 120, ImageTransparency = 1 }):Play()
		TweenService:Create(soft, fade, { ImageTransparency = 1 }):Play()
	end)
	local burst = stars(part, color)
	burst.Speed = NumberRange.new(3, 6)
	burst:Emit(8)
	task.delay(1.4, part.Destroy, part)
end

local function goldShower(oven: BasePart)
	local size = oven.Size
	-- Golden Oil (GDD 10): a bigger shower
	local golden = EventState.is("GoldenOil")
	local spread = if golden then 2.4 else 1.6
	local top = oven.CFrame * CFrame.new(0, size.Y / 2 + 4, 0)
	local part = anchor("GoldShower", CFrame.new(top.Position), Vector3.new(size.X * spread, 0.2, size.Z * spread))
	local emitter = stars(part, Palette.RarityGold)
	emitter.Shape = Enum.ParticleEmitterShape.Box
	emitter.EmissionDirection = Enum.NormalId.Bottom
	emitter.Speed = NumberRange.new(2, 4)
	emitter.Acceleration = Vector3.new(0, -6, 0)
	emitter.Lifetime = NumberRange.new(0.9, 1.3)
	emitter.SpreadAngle = Vector2.new(15, 15)
	emitter.Rate = if golden then 75 else 45
	emitter.Enabled = true
	task.delay(1.6, function()
		emitter.Enabled = false
	end)
	task.delay(3.2, part.Destroy, part)
end

-- A beam from the oven into the sky: grows wide fast, holds, then thins out. colors: along the beam (bottom → top).
local function pillar(oven: BasePart, colors: ColorSequence, height: number, width: number, duration: number)
	local size = oven.Size
	local base = oven.CFrame * CFrame.new(0, -size.Y / 2 + 0.2, 0)
	local part = anchor("RarePillar", CFrame.new(base.Position))
	local bottom = Instance.new("Attachment")
	bottom.Parent = part
	local top = Instance.new("Attachment")
	top.Position = Vector3.new(0, height, 0)
	top.Parent = part

	local beams = {}
	for i, spec in { { width = 1, transparency = 0.15 }, { width = 2.4, transparency = 0.6 } } do
		local beam = Instance.new("Beam")
		beam.Attachment0 = bottom
		beam.Attachment1 = top
		beam.Color = colors
		beam.LightEmission = 1
		beam.LightInfluence = 0
		beam.FaceCamera = true
		beam.Segments = 1
		beam.Texture = if i == 2 then Ui.Textures.Soft else ""
		beam.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, spec.transparency),
			NumberSequenceKeypoint.new(0.7, spec.transparency + (1 - spec.transparency) * 0.3),
			NumberSequenceKeypoint.new(1, 1),
		})
		beam.Width0 = 0
		beam.Width1 = 0
		beam.Parent = part
		table.insert(beams, { beam = beam, width = width * spec.width })
	end

	-- light ring on the floor around the oven
	local ring = Instance.new("Part")
	ring.Name = "PillarRing"
	ring.Anchored = true
	ring.CanCollide = false
	ring.CanQuery = false
	ring.CanTouch = false
	ring.Transparency = 1
	ring.Size = Vector3.new(1, 0.05, 1)
	ring.CFrame = CFrame.new(base.Position)
	ring.Parent = part
	local decals = {}
	for _, face in { Enum.NormalId.Top, Enum.NormalId.Bottom } do
		local decal = Instance.new("Decal")
		decal.Texture = Ui.Textures.Ring
		decal.Color3 = colors.Keypoints[1].Value
		decal.Face = face
		decal.Parent = ring
		table.insert(decals, decal)
	end

	-- sparkles rising inside the beam
	local riser = stars(part, colors.Keypoints[1].Value)
	riser.EmissionDirection = Enum.NormalId.Top
	riser.SpreadAngle = Vector2.new(8, 8)
	riser.Speed = NumberRange.new(10, 18)
	riser.Lifetime = NumberRange.new(1.2, 2)
	riser.Rate = 18
	riser.Enabled = true

	local started = os.clock()
	local connection
	connection = RunService.RenderStepped:Connect(function()
		local t = (os.clock() - started) / duration
		if t >= 1 then
			connection:Disconnect()
			part:Destroy()
			return
		end
		-- 0 → full in the first 10%, holds, thins out in the last 35%
		local open = if t < 0.1 then 1 - (1 - t / 0.1) ^ 3 elseif t < 0.65 then 1 else 1 - (t - 0.65) / 0.35
		local pulse = 1 + math.sin(os.clock() * 9) * 0.06
		for _, b in beams do
			b.beam.Width0 = b.width * open * pulse
			b.beam.Width1 = b.width * open * 0.6 * pulse
		end
		local ringSize = math.max(size.X, size.Z) * (1.2 + t * 1.6)
		ring.Size = Vector3.new(ringSize, 0.05, ringSize)
		for _, decal in decals do
			decal.Transparency = 0.1 + t * 0.9
		end
		if t > 0.7 then
			riser.Enabled = false
		end
	end)
	return part, beams
end

local function rainbowColors(offset: number): ColorSequence
	local points = {}
	for i = 0, 6 do
		local k = i / 6
		table.insert(points, ColorSequenceKeypoint.new(k, Color3.fromHSV((offset + k * 0.85) % 1, 0.9, 1)))
	end
	return ColorSequence.new(points)
end

-- 3D confetti at the oven: little flat cards that shoot up, flutter and fall
local function worldConfetti(origin: Vector3, count: number)
	local rng = Random.new()
	local list = {}
	for _ = 1, count do
		local card = Instance.new("Part")
		card.Name = "Confetti"
		card.Anchored = true
		card.CanCollide = false
		card.CanQuery = false
		card.CanTouch = false
		card.CastShadow = false
		card.Material = Enum.Material.SmoothPlastic
		card.Color = Color3.fromHSV(rng:NextNumber(), 0.7, 1)
		card.Size = Vector3.new(rng:NextNumber(0.3, 0.5), 0.04, rng:NextNumber(0.18, 0.28))
		card.Parent = fxFolder
		local angle = rng:NextNumber(0, 2 * math.pi)
		local speed = rng:NextNumber(4, 10)
		table.insert(list, {
			part = card,
			pos = origin,
			vel = Vector3.new(math.cos(angle) * speed, rng:NextNumber(16, 26), math.sin(angle) * speed),
			spin = Vector3.new(rng:NextNumber(-8, 8), rng:NextNumber(-8, 8), rng:NextNumber(-8, 8)),
			phase = rng:NextNumber(0, 6),
		})
	end
	local age = 0
	local connection
	connection = RunService.RenderStepped:Connect(function(dt)
		age += dt
		if age > 3.5 then
			connection:Disconnect()
			for _, c in list do
				c.part:Destroy()
			end
			return
		end
		for _, c in list do
			-- falls slowly (air drag) and sways
			c.vel -= Vector3.new(0, 30 * dt, 0)
			c.vel = Vector3.new(c.vel.X * (1 - 1.5 * dt), math.max(c.vel.Y, -4), c.vel.Z * (1 - 1.5 * dt))
			c.pos += c.vel * dt + Vector3.new(math.sin(age * 5 + c.phase) * 0.03, 0, math.cos(age * 4 + c.phase) * 0.03)
			c.part.CFrame = CFrame.new(c.pos) * CFrame.Angles(c.spin.X * age, c.spin.Y * age, c.spin.Z * age)
			c.part.Transparency = math.clamp((age - 2.8) / 0.7, 0, 1)
		end
	end)
end

-- screen confetti for everyone on the server (Grandma's Secret Recipe)
local function screenConfetti(count: number)
	local gui = Instance.new("ScreenGui")
	gui.Name = "RareConfetti"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 40
	gui.Parent = player:WaitForChild("PlayerGui")
	local rng = Random.new()
	local list = {}
	for _ = 1, count do
		local card = Instance.new("Frame")
		card.BorderSizePixel = 0
		card.AnchorPoint = Vector2.new(0.5, 0.5)
		card.BackgroundColor3 = Color3.fromHSV(rng:NextNumber(), 0.7, 1)
		card.Size = UDim2.fromOffset(rng:NextInteger(9, 15), rng:NextInteger(5, 8))
		card.Parent = gui
		table.insert(list, {
			card = card,
			x = rng:NextNumber(0, 1),
			y = rng:NextNumber(-0.45, -0.02),
			fall = rng:NextNumber(0.22, 0.38),
			sway = rng:NextNumber(0.01, 0.03),
			phase = rng:NextNumber(0, 6),
			spin = rng:NextNumber(-360, 360),
		})
	end
	local age = 0
	local connection
	connection = RunService.RenderStepped:Connect(function(dt)
		age += dt
		if age > 4.2 then
			connection:Disconnect()
			gui:Destroy()
			return
		end
		for _, c in list do
			c.y += c.fall * dt
			c.card.Position = UDim2.fromScale(c.x + math.sin(age * 3 + c.phase) * c.sway, c.y)
			c.card.Rotation = c.spin * age
			-- the flutter: the card turns its face (looks thinner and back)
			c.card.Size = UDim2.fromOffset(c.card.Size.X.Offset, 3 + math.abs(math.sin(age * 6 + c.phase)) * 5)
			c.card.BackgroundTransparency = math.clamp((age - 3.4) / 0.8, 0, 1)
		end
	end)
end

local function onRareBake(plotIndex: number, slot: number, rarityIndex: number)
	local settings = State.settings()
	if not settings.effects then
		return
	end
	local rarity = Config.Rarities.List[rarityIndex]
	local plots = workspace:FindFirstChild("Plots")
	local plot = plots and plots:FindFirstChild(`Plot{plotIndex}`)
	local ovens = plot and plot:FindFirstChild("Ovens")
	local oven = ovens and ovens:FindFirstChild(`Oven{slot}`)
	if not rarity or not oven or not oven:IsA("BasePart") then
		return -- not streamed in here
	end

	local own = plot:GetAttribute("OwnerId") == player.UserId
	local near = (oven.Position - camera.CFrame.Position).Magnitude < NEAR
	local size = oven.Size
	local door = (oven.CFrame * CFrame.new(0, -size.Y / 2 + math.min(1.4, size.Y * 0.4), -size.Z / 2 - 0.3)).Position
	local id = rarity.Id

	if id == "Silver" or id == "Gold" then
		if not own and (settings.lowMode or not near) then
			return
		end
		glint(door, if id == "Gold" then Palette.RarityGold else Color3.new(1, 1, 1), if id == "Gold" then 6 else 4.5)
		if id == "Gold" then
			goldShower(oven)
		end
	elseif id == "Diamond" then
		glint(door, Palette.RarityDiamond, 6)
		pillar(oven, ColorSequence.new(Color3.fromHex("6FE3FF"), Color3.fromHex("2FA8FF")), 70, 2.2, 2.8)
	elseif id == "Nagyi" then
		glint(door, Palette.RarityNagyi, 7)
		local _, beams = pillar(oven, rainbowColors(0), 140, 3.2, 4.5)
		-- the rainbow runs up the pillar
		local started = os.clock()
		local connection
		connection = RunService.RenderStepped:Connect(function()
			local t = os.clock() - started
			if t > 4.5 or not beams[1].beam.Parent then
				connection:Disconnect()
				return
			end
			local colors = rainbowColors(-t * 0.6)
			for _, b in beams do
				b.beam.Color = colors
			end
		end)
		if near or own then
			worldConfetti(door + Vector3.new(0, 1, 0), if settings.lowMode then 20 else 50)
		end
		screenConfetti(if settings.lowMode then 40 else 90)
	end
end

function RareBakeController.init()
	fxFolder = Instance.new("Folder")
	fxFolder.Name = "RareBakeFx"
	fxFolder.Parent = workspace
	Remotes.RareBake.OnClientEvent:Connect(onRareBake)
end

return RareBakeController
