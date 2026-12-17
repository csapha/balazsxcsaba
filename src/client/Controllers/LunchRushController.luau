-- GDD 10 "Random event" / Lunch Rush (twice the customers, double selling speed): the world part of the event (the
-- banner, the coloured screen edges and the bottom-right chip are elsewhere). No extra labels: the counter already
-- has its own and the guests their order bubbles.
--   - your own plot: steam rising from the counter, a soft pulsing orange glow on the ground under it, and a little
--     burst of gold stars when the counter serves a guest
-- Effects off / Low Mode: none of this.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local EventState = require(Shared:WaitForChild("EventState"))
local Ui = require(Shared:WaitForChild("Ui"))
local State = require(script.Parent.Parent:WaitForChild("UI"):WaitForChild("State"))

local RUSH = "LunchRush"
local POLL = 0.2 -- seconds between looking at the guests
local GLOW = Color3.fromRGB(255, 150, 50)
local COIN = Color3.fromRGB(255, 210, 60)

local LunchRushController = {}

local player = Players.LocalPlayer
local fxFolder: Folder
local active = false
local steam: Part?
local glow: Part?
local glowDecal: Decal?
local served: { [Model]: unknown } = {}
local pollAt = 0

local function ownPlot(): Instance?
	local plots = workspace:FindFirstChild("Plots")
	if not plots then
		return nil
	end
	for _, plot in plots:GetChildren() do
		if plot:GetAttribute("OwnerId") == player.UserId then
			return plot
		end
	end
	return nil
end

local function anchored(name: string): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Transparency = 1
	part.Parent = fxFolder
	return part
end

local function makeSteam(counter: BasePart): Part
	local part = anchored("RushSteam")
	part.Size = Vector3.new(counter.Size.X * 0.7, 0.2, counter.Size.Z * 0.5)
	part.CFrame = counter.CFrame * CFrame.new(0, counter.Size.Y / 2 + 0.2, 0)
	local emitter = Instance.new("ParticleEmitter")
	emitter.Texture = Ui.Textures.Soft
	emitter.Color = ColorSequence.new(Color3.fromRGB(255, 250, 242))
	emitter.LightInfluence = 0.4
	emitter.Shape = Enum.ParticleEmitterShape.Box
	emitter.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	emitter.EmissionDirection = Enum.NormalId.Top
	emitter.Rate = 5
	emitter.Lifetime = NumberRange.new(1.4, 2.2)
	emitter.Speed = NumberRange.new(1.5, 3)
	emitter.SpreadAngle = Vector2.new(15, 15)
	emitter.Acceleration = Vector3.new(0.3, 0.6, 0)
	emitter.Rotation = NumberRange.new(0, 360)
	emitter.RotSpeed = NumberRange.new(-25, 25)
	emitter.Size = NumberSequence.new(0.8, 3)
	emitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.15, 0.45),
		NumberSequenceKeypoint.new(1, 1),
	})
	emitter.Parent = part
	return part
end

local function makeGlow(counter: BasePart): (Part, Decal)
	local part = anchored("RushGlow")
	local size = math.max(counter.Size.X, counter.Size.Z) * 1.5
	part.Size = Vector3.new(size, 0.05, size)
	part.CFrame = CFrame.new(counter.Position.X, counter.Position.Y - counter.Size.Y / 2 + 0.06, counter.Position.Z)
	local decal = Instance.new("Decal")
	decal.Face = Enum.NormalId.Top
	decal.Texture = Ui.Textures.Soft
	decal.Color3 = GLOW
	decal.Transparency = 1
	decal.Parent = part
	return part, decal
end

local function coins(position: Vector3)
	local part = anchored("RushCoins")
	part.Size = Vector3.one * 0.2
	part.CFrame = CFrame.new(position)
	local emitter = Instance.new("ParticleEmitter")
	emitter.Texture = Ui.Textures.ParticleStar
	emitter.Color = ColorSequence.new(Color3.fromRGB(255, 245, 190), COIN)
	emitter.LightEmission = 1
	emitter.LightInfluence = 0
	emitter.Rate = 0
	emitter.SpreadAngle = Vector2.new(60, 60)
	emitter.EmissionDirection = Enum.NormalId.Top
	emitter.Speed = NumberRange.new(5, 9)
	emitter.Acceleration = Vector3.new(0, -20, 0)
	emitter.Lifetime = NumberRange.new(0.5, 0.8)
	emitter.Rotation = NumberRange.new(0, 360)
	emitter.RotSpeed = NumberRange.new(-120, 120)
	emitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(0.2, 0.9),
		NumberSequenceKeypoint.new(1, 0),
	})
	emitter.Parent = part
	emitter:Emit(8)
	task.delay(1, function()
		part:Destroy()
	end)
end

local function clear()
	if steam then
		steam:Destroy()
		steam = nil
	end
	if glow then
		glow:Destroy()
		glow, glowDecal = nil, nil
	end
	table.clear(served)
end

local function setRush(on: boolean)
	on = on and State.settings().effects and not State.settings().lowMode
	if on == active then
		return
	end
	active = on
	clear()
end

local function poll()
	local own = ownPlot()
	local counter = own and own:FindFirstChild("Counter")
	if counter and counter:IsA("BasePart") and not steam then
		steam = makeSteam(counter)
		glow, glowDecal = makeGlow(counter)
	end
	-- gold stars when the counter serves a guest
	local folder = own and own:FindFirstChild("Customers")
	local seen = {}
	for _, model in if folder then folder:GetChildren() else {} do
		local head = model:IsA("Model") and model:FindFirstChild("Head") :: BasePart?
		if not head then
			continue
		end
		seen[model] = true
		local how = model:GetAttribute("Served")
		if served[model] ~= nil or how ~= nil then
			if how == "counter" and served[model] ~= "counter" then
				coins(head.Position + Vector3.new(0, 1, 0))
			end
		end
		served[model] = if how == nil then false else how
	end
	for model in served do
		if not seen[model] then
			served[model] = nil
		end
	end
end

local function step()
	if not active then
		return
	end
	local clock = os.clock()
	if clock >= pollAt then
		pollAt = clock + POLL
		poll()
	end
	if glowDecal then
		glowDecal.Transparency = 0.55 + 0.2 * math.sin(clock * 3)
	end
end

function LunchRushController.init()
	fxFolder = Instance.new("Folder")
	fxFolder.Name = "LunchRushFx"
	fxFolder.Parent = workspace

	local function update()
		setRush(EventState.is(RUSH))
	end
	EventState.instance:GetAttributeChangedSignal("Active"):Connect(update)
	update()
	RunService.RenderStepped:Connect(step)
end

return LunchRushController
