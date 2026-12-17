-- GDD 10 "Random event" / Blackout (the ovens are off, chefs 3x faster): the world part of the event (the steady
-- darkening is in EventController, the chefs' speed lines and lamps in ChefController).
--   - the power cuts out with a flicker (and comes back with one at the end)
--   - your own ovens: a crackle of electric sparks and a puff of smoke when the power goes, then a thin grey wisp
--     rising from each cold oven while it lasts
-- Effects off: none of this. Low Mode: the flicker only.
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local EventState = require(Shared:WaitForChild("EventState"))
local Ui = require(Shared:WaitForChild("Ui"))
local State = require(script.Parent.Parent:WaitForChild("UI"):WaitForChild("State"))

local BLACKOUT = "Blackout"
-- the flicker: (seconds, extra brightness) steps; the last one holds until the next flicker
local POWER_OFF = { { 0, -0.35 }, { 0.07, 0 }, { 0.16, -0.35 }, { 0.22, -0.05 }, { 0.38, -0.45 }, { 0.75, 0 } }
local POWER_ON = { { 0, 0.25 }, { 0.06, -0.1 }, { 0.15, 0.3 }, { 0.22, 0 }, { 0.36, 0.2 }, { 0.6, 0 } }
local SPARK = Color3.fromRGB(150, 220, 255)
local SMOKE = Color3.fromRGB(120, 120, 130)

local BlackoutController = {}

local player = Players.LocalPlayer
local fxFolder: Folder
local flicker: ColorCorrectionEffect
local flickerId = 0
local active = false
local wisps: { [BasePart]: Part } = {} -- oven → its smoke
local syncAt = 0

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

local function ownOvens(): { BasePart }
	local list = {}
	local plot = ownPlot()
	local ovens = plot and plot:FindFirstChild("Ovens")
	for _, oven in if ovens then ovens:GetChildren() else {} do
		if oven:IsA("BasePart") then
			table.insert(list, oven)
		end
	end
	return list
end

local function play(steps: { { number } })
	flickerId += 1
	local id = flickerId
	task.spawn(function()
		local start = os.clock()
		for _, step in steps do
			local wait = step[1] - (os.clock() - start)
			if wait > 0 then
				task.wait(wait)
			end
			if id ~= flickerId then
				return
			end
			flicker.Brightness = step[2]
		end
	end)
end

local function anchored(name: string, cframe: CFrame, size: Vector3): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Transparency = 1
	part.Size = size
	part.CFrame = cframe
	part.Parent = fxFolder
	return part
end

local function smoke(rate: number): ParticleEmitter
	local emitter = Instance.new("ParticleEmitter")
	emitter.Texture = Ui.Textures.Soft
	emitter.Color = ColorSequence.new(Color3.fromRGB(160, 160, 170), SMOKE)
	emitter.LightInfluence = 0.6
	emitter.Shape = Enum.ParticleEmitterShape.Box
	emitter.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	emitter.EmissionDirection = Enum.NormalId.Top
	emitter.Rate = rate
	emitter.Lifetime = NumberRange.new(1.6, 2.4)
	emitter.Speed = NumberRange.new(1, 2)
	emitter.SpreadAngle = Vector2.new(12, 12)
	emitter.Acceleration = Vector3.new(0.4, 0.5, 0)
	emitter.Rotation = NumberRange.new(0, 360)
	emitter.RotSpeed = NumberRange.new(-30, 30)
	emitter.Size = NumberSequence.new(0.6, 2.2)
	emitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.2, 0.55),
		NumberSequenceKeypoint.new(1, 1),
	})
	return emitter
end

-- the power goes: sparks crackle out of the oven, a puff of smoke, then the cold wisp (crackle = false: an oven that
-- turned up during the blackout, just the wisp)
local function powerCut(oven: BasePart, crackle: boolean)
	local top = oven.CFrame * CFrame.new(0, oven.Size.Y / 2, 0)
	local part = anchored("BlackoutOven", top, Vector3.new(oven.Size.X * 0.5, 0.1, oven.Size.Z * 0.5))
	wisps[oven] = part
	local wisp = smoke(if crackle then 0 else 1.2)
	wisp.Parent = part
	if not crackle then
		return
	end
	local sparks = Instance.new("ParticleEmitter")
	sparks.Texture = Ui.Textures.ParticleStar
	sparks.Color = ColorSequence.new(Color3.new(1, 1, 1), SPARK)
	sparks.LightEmission = 1
	sparks.LightInfluence = 0
	sparks.Rate = 0
	sparks.SpreadAngle = Vector2.new(70, 70)
	sparks.EmissionDirection = Enum.NormalId.Top
	sparks.Speed = NumberRange.new(6, 11)
	sparks.Acceleration = Vector3.new(0, -30, 0)
	sparks.Lifetime = NumberRange.new(0.25, 0.5)
	sparks.Rotation = NumberRange.new(0, 360)
	sparks.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.6),
		NumberSequenceKeypoint.new(1, 0),
	})
	sparks.Parent = part
	-- two crackles with the flicker, then the puff
	sparks:Emit(10)
	task.delay(0.16, function()
		sparks:Emit(6)
	end)
	task.delay(0.4, function()
		wisp:Emit(5)
		wisp.Rate = 1.2
	end)
end

local function fadeWisp(part: Part)
	for _, emitter in part:GetChildren() do
		if emitter:IsA("ParticleEmitter") then
			emitter.Enabled = false
		end
	end
	task.delay(2.5, function()
		part:Destroy()
	end)
end

local function clearWisps()
	for _, part in wisps do
		fadeWisp(part)
	end
	table.clear(wisps)
end

-- the ovens change during the blackout (bought, merged, moved): the wisps follow
local function syncWisps()
	local current = {}
	for _, oven in ownOvens() do
		current[oven] = true
		local part = wisps[oven]
		if not part then
			powerCut(oven, false)
		else
			part.CFrame = oven.CFrame * CFrame.new(0, oven.Size.Y / 2, 0)
		end
	end
	for oven, part in wisps do
		if not current[oven] then
			wisps[oven] = nil
			fadeWisp(part)
		end
	end
end

local function setBlackout(on: boolean)
	if on == active then
		return
	end
	active = on
	local effects = State.settings().effects
	if not effects then
		clearWisps()
		return
	end
	play(if on then POWER_OFF else POWER_ON)
	if on then
		if not State.settings().lowMode then
			for _, oven in ownOvens() do
				powerCut(oven, true)
			end
		end
	else
		clearWisps()
	end
end

function BlackoutController.init()
	fxFolder = Instance.new("Folder")
	fxFolder.Name = "BlackoutFx"
	fxFolder.Parent = workspace
	flicker = Instance.new("ColorCorrectionEffect")
	flicker.Name = "BlackoutFlicker"
	flicker.Parent = Lighting

	local function update()
		setBlackout(EventState.is(BLACKOUT))
	end
	EventState.instance:GetAttributeChangedSignal("Active"):Connect(update)
	update()
	RunService.Heartbeat:Connect(function()
		local clock = os.clock()
		if active and clock >= syncAt and State.settings().effects and not State.settings().lowMode then
			syncAt = clock + 0.5
			syncWisps()
		end
	end)
end

return BlackoutController
