-- GDD 10 "Rebirth": the plot "collapses" and builds itself again (the white flash and the "REBIRTH #n! / xN MONEY!"
-- text are Effects.rebirth). With Remotes.Rebirthed (reset = true) the server leaves copies of the old ovens in
-- plot.RebirthGhosts for a moment: they fold into the floor with everything else, in a wave from the edges in, with dust; a
-- moment later the pads, slots, conveyor and boards rise again from the middle out with a little overshoot and
-- sparkles (the old ovens are gone for good). The plot's own parts are only moved locally and put back exactly at
-- the end. Rebirth Skip (no reset) has no collapse.
-- Effects off: nothing here. Low Mode: no dust / sparkles.
-- Studio only: workspace attribute "RebirthFxSpeed" (e.g. 0.2) plays it in slow motion.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Remotes = require(Shared:WaitForChild("Remotes"))
local Ui = require(Shared:WaitForChild("Ui"))
local UI = script.Parent.Parent:WaitForChild("UI")
local WorldSfx = require(UI:WaitForChild("WorldSfx"))
local State = require(UI:WaitForChild("State"))

local COLLAPSE_START = 0.3 -- (the white flash fades first)
local COLLAPSE_SPREAD = 0.4 -- the outermost pieces go first, the middle this much later
local COLLAPSE_TIME = 0.45
local REBUILD_START = 1.35
local REBUILD_SPREAD = 0.6 -- the middle comes up first
local REBUILD_TIME = 0.5
local TILT = math.rad(32) -- falling over towards the middle while sinking
local SHAKE_TIME = 0.45
local SHAKE_STRENGTH = 0.4

-- plot children that stay (the ground, the walking customers, the chefs) / folders split into their children
local SKIP = { Floor = true, Platform = true, Customers = true, Chefs = true, Ovens = true, RebirthGhosts = true }
local SPLIT = { Slots = true, ConveyorModel = true }

local player = Players.LocalPlayer

type Group = {
	parts: { BasePart },
	originals: { CFrame },
	pivot: Vector3, -- bottom middle
	axis: Vector3, -- tilt axis (horizontal, across the way to the plot's middle)
	depth: number, -- how far it sinks
	order: number, -- 0 = middle of the plot, 1 = edge
	copy: Instance?, -- an old oven's copy: destroyed after the collapse
	dusted: boolean,
	sparkled: boolean,
}

local RebirthController = {}

local fxFolder: Folder
local playing: (() -> ())? = nil

local function speed(): number
	local value = if RunService:IsStudio() then workspace:GetAttribute("RebirthFxSpeed") else nil
	return if typeof(value) == "number" and value > 0 then value else 1
end

local function smooth(x: number): number
	x = math.clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end

local function backOut(x: number): number
	local c = 1.9
	x -= 1
	return 1 + (c + 1) * x * x * x + c * x * x
end

local function makeGroup(root: Instance, center: Vector3, radius: number, copy: Instance?): Group?
	local parts = {}
	if root:IsA("BasePart") then
		table.insert(parts, root)
	end
	for _, d in root:GetDescendants() do
		if d:IsA("BasePart") then
			table.insert(parts, d)
		end
	end
	if #parts == 0 then
		return nil
	end
	local minY, maxY = math.huge, -math.huge
	local sum = Vector3.zero
	local originals = {}
	for i, part in parts do
		originals[i] = part.CFrame
		local half = part.Size.Y / 2
		minY = math.min(minY, part.Position.Y - half)
		maxY = math.max(maxY, part.Position.Y + half)
		sum += part.Position
	end
	local middle = if root:IsA("BasePart") then root.Position else sum / #parts
	local pivot = Vector3.new(middle.X, minY, middle.Z)
	local toCenter = (center - pivot) * Vector3.new(1, 0, 1)
	local axis = if toCenter.Magnitude > 0.1 then toCenter.Unit:Cross(Vector3.yAxis) else Vector3.xAxis
	return {
		parts = parts,
		originals = originals,
		pivot = pivot,
		axis = -axis,
		depth = (maxY - minY) + 0.8,
		order = math.clamp(toCenter.Magnitude / radius, 0, 1),
		copy = copy,
		dusted = false,
		sparkled = false,
	}
end

local function puff(position: Vector3, texture: string, color: Color3, count: number, up: number)
	local holder = Instance.new("Part")
	holder.Name = "RebirthPuff"
	holder.Anchored = true
	holder.CanCollide = false
	holder.CanQuery = false
	holder.CanTouch = false
	holder.Transparency = 1
	holder.Size = Vector3.one * 0.2
	holder.CFrame = CFrame.lookAt(position, position + Vector3.yAxis)
	holder.Parent = fxFolder
	local emitter = Instance.new("ParticleEmitter")
	emitter.Texture = texture
	emitter.Color = ColorSequence.new(color)
	emitter.LightInfluence = if texture == Ui.Textures.ParticleStar then 0 else 1
	emitter.LightEmission = if texture == Ui.Textures.ParticleStar then 1 else 0
	emitter.Rate = 0
	emitter.EmissionDirection = Enum.NormalId.Front
	emitter.SpreadAngle = Vector2.new(70, 70)
	emitter.Speed = NumberRange.new(up * 0.5, up)
	emitter.Drag = 3
	emitter.Lifetime = NumberRange.new(0.5, 0.9)
	emitter.Rotation = NumberRange.new(0, 360)
	emitter.RotSpeed = NumberRange.new(-60, 60)
	emitter.Size = if texture == Ui.Textures.ParticleStar
		then NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0),
			NumberSequenceKeypoint.new(0.2, 1.2),
			NumberSequenceKeypoint.new(1, 0),
		})
		else NumberSequence.new(1.4, 3.2)
	emitter.Transparency = NumberSequence.new(0.25, 1)
	emitter.Parent = holder
	emitter:Emit(count)
	task.delay(1.2, function()
		holder:Destroy()
	end)
end

local function play(plot: Instance)
	if playing then
		playing()
	end
	local origin = plot:GetAttribute("Origin")
	local floor = plot:FindFirstChild("Floor") :: BasePart?
	if typeof(origin) ~= "CFrame" or not floor then
		return
	end
	local center = floor.Position
	local radius = math.max(floor.Size.X, floor.Size.Z) / 2
	local low = State.settings().lowMode

	local groups: { Group } = {}
	local function add(root: Instance, copy: Instance?)
		local group = makeGroup(root, center, radius, copy)
		if group then
			table.insert(groups, group)
		end
	end
	-- the old ovens: the server's copies (RebirthService), moved into our own fx folder
	local ghosts = plot:FindFirstChild("RebirthGhosts")
	if ghosts then
		for _, oven in ghosts:GetChildren() do
			if oven:IsA("BasePart") then
				local copy = oven:Clone()
				for _, d in copy:GetDescendants() do
					if d:IsA("BasePart") then
						d.LocalTransparencyModifier = 0 -- (the watcher below may have hidden the ghost already)
					end
				end
				copy.LocalTransparencyModifier = 0
				copy.Parent = fxFolder
				add(copy, copy)
			end
		end
		ghosts:Destroy() -- (locally)
	end
	for _, child in plot:GetChildren() do
		if SKIP[child.Name] then
			continue
		end
		if SPLIT[child.Name] then
			for _, piece in child:GetChildren() do
				add(piece)
			end
		else
			add(child)
		end
	end

	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local t = 0
	local connection: RBXScriptConnection
	local shook = false

	local function restore()
		connection:Disconnect()
		playing = nil
		for _, group in groups do
			if group.copy then
				group.copy:Destroy()
				continue
			end
			for i, part in group.parts do
				if part.Parent then
					part.CFrame = group.originals[i]
				end
			end
		end
		if humanoid and humanoid.Parent then
			humanoid.CameraOffset = Vector3.zero
		end
	end
	playing = restore

	local function place(group: Group, sink: number, tilt: number)
		local m = CFrame.new(group.pivot - Vector3.new(0, sink, 0))
			* CFrame.fromAxisAngle(group.axis, tilt)
			* CFrame.new(-group.pivot)
		for i, part in group.parts do
			if part.Parent then
				part.CFrame = m * group.originals[i]
			end
		end
	end

	connection = RunService.RenderStepped:Connect(function(dt)
		t += dt * speed()
		local endTime = REBUILD_START + REBUILD_SPREAD + REBUILD_TIME
		if t >= endTime then
			restore()
			return
		end
		for _, group in groups do
			if t < REBUILD_START or group.copy then
				-- collapse: edges first, falls over towards the middle while sinking (faster and faster)
				local start = COLLAPSE_START + (1 - group.order) * COLLAPSE_SPREAD
				local x = math.clamp((t - start) / COLLAPSE_TIME, 0, 1)
				if x > 0 and not group.dusted then
					group.dusted = true
					if not low then
						puff(group.pivot + Vector3.new(0, 0.3, 0), Ui.Textures.Soft, Color3.fromRGB(235, 225, 205), 4, 7)
					end
				end
				local e = x * x
				if group.copy and x >= 1 then
					group.copy:Destroy()
					group.copy = nil
					group.parts = {}
				else
					place(group, e * group.depth, e * TILT)
				end
			else
				-- rebuild: the middle first, rises from below with a little overshoot
				local start = REBUILD_START + group.order * REBUILD_SPREAD
				local x = math.clamp((t - start) / REBUILD_TIME, 0, 1)
				if x > 0.55 and not group.sparkled then
					group.sparkled = true
					if not low then
						puff(group.pivot + Vector3.new(0, 0.3, 0), Ui.Textures.ParticleStar, Color3.fromRGB(255, 226, 110), 3, 9)
					end
				end
				local rise = if x <= 0 then 0 else backOut(x)
				local wobble = math.sin(smooth(x) * math.pi) * math.rad(-8)
				place(group, (1 - rise) * group.depth, wobble)
			end
		end

		-- a thump when the last pieces are down
		local downAt = COLLAPSE_START + COLLAPSE_SPREAD + COLLAPSE_TIME
		if not shook and t >= downAt then
			shook = true
			WorldSfx.play2D("RebirthCollapse")
		end
		if humanoid then
			local s = (t - downAt) / SHAKE_TIME
			if s >= 0 and s < 1 then
				local strength = SHAKE_STRENGTH * (1 - s) ^ 2
				local w = t * 50
				humanoid.CameraOffset = Vector3.new(math.sin(w * 1.3) * 0.5, -math.abs(math.cos(w)), 0) * strength
			elseif s >= 1 and s < 1.2 then
				humanoid.CameraOffset = Vector3.zero
			end
		end
	end)
end

function RebirthController.init()
	fxFolder = Instance.new("Folder")
	fxFolder.Name = "RebirthFx"
	fxFolder.Parent = workspace

	local plots = workspace:WaitForChild("Plots")
	-- the old ovens' copies: only the owner's collapse uses them (Rebirthed comes right after them)
	local function watch(plot: Instance)
		plot.ChildAdded:Connect(function(child)
			if child.Name ~= "RebirthGhosts" then
				return
			end
			if plot:GetAttribute("OwnerId") ~= player.UserId or not State.settings().effects then
				child:Destroy() -- (locally)
				return
			end
			-- the owner's: hidden until the collapse takes them (or they stay hidden if it never comes)
			for _, d in child:GetDescendants() do
				if d:IsA("BasePart") then
					d.LocalTransparencyModifier = 1
				end
			end
		end)
	end
	for _, plot in plots:GetChildren() do
		watch(plot)
	end
	plots.ChildAdded:Connect(watch)

	Remotes.Rebirthed.OnClientEvent:Connect(function(_rebirths: number, _multiplier: number, reset: boolean?)
		if not reset or not State.settings().effects then
			return
		end
		for _, plot in plots:GetChildren() do
			if plot:GetAttribute("OwnerId") == player.UserId then
				play(plot)
				return
			end
		end
	end)
end

return RebirthController
