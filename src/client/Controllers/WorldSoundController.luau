-- GDD 11.1 world sounds that need no event of their own (UI/WorldSfx has the sounds):
--   * the ovens sizzle: one quiet loop per plot, from the middle of its ovens, a bit louder with more ovens;
--     only for the plots nearest the camera (at most MAX_SIZZLE), and not in a Blackout (the ovens are off);
--   * stepping on a pad of your own plot (Buy, Merge, Collector, counter, chef upgrades ...) gives a click.
-- Client only, no network: the ovens are in workspace.Plots, the pads in Config.Plot.Pads (like PlotService.isOnPad).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local EventState = require(Shared:WaitForChild("EventState"))
local WorldSfx = require(script.Parent.Parent:WaitForChild("UI"):WaitForChild("WorldSfx"))

local player = Players.LocalPlayer
local Layout = Config.Plot

local SIZZLE_DISTANCE = 90 -- studs from the camera to the middle of the ovens
local MAX_SIZZLE = 3
local FULL_SIZZLE_OVENS = 8 -- this many ovens sizzle at full volume, fewer quieter
local TICK = 0.25

local WorldSoundController = {}

type Loop = { holder: BasePart, sound: Sound, slot: string }
local loops: { [Instance]: Loop } = {}

local function ovenCentre(plot: Instance): (Vector3?, number)
	local ovens = plot:FindFirstChild("Ovens")
	if not ovens then
		return nil, 0
	end
	local sum, count = Vector3.zero, 0
	for _, oven in ovens:GetChildren() do
		if oven:IsA("BasePart") then
			sum += oven.Position
			count += 1
		end
	end
	if count == 0 then
		return nil, 0
	end
	return sum / count, count
end

local function stopLoop(plot: Instance)
	local loop = loops[plot]
	if loop then
		loop.holder:Destroy()
		loops[plot] = nil
	end
end

local function updateSizzle()
	local camera = workspace.CurrentCamera
	local plots = workspace:FindFirstChild("Plots")
	if not camera or not plots then
		return
	end
	local blackout = EventState.is("Blackout")
	local candidates = {}
	if not blackout then
		for _, plot in plots:GetChildren() do
			local centre, count = ovenCentre(plot)
			if centre then
				local distance = (centre - camera.CFrame.Position).Magnitude
				if distance < SIZZLE_DISTANCE then
					table.insert(candidates, { plot = plot, centre = centre, count = count, distance = distance })
				end
			end
		end
		table.sort(candidates, function(a, b)
			return a.distance < b.distance
		end)
	end
	local keep = {}
	for i = 1, math.min(#candidates, MAX_SIZZLE) do
		local entry = candidates[i]
		keep[entry.plot] = true
		local loop = loops[entry.plot]
		local slot = WorldSfx.candidate("Sizzle")
		if loop and slot and loop.sound.SoundId ~= "rbxassetid://" .. slot.id then
			stopLoop(entry.plot) -- a new candidate picked in the SFX TEST panel
			loop = nil
		end
		if not loop then
			local holder = Instance.new("Part")
			holder.Name = "Sizzle"
			holder.Anchored = true
			holder.CanCollide = false
			holder.CanQuery = false
			holder.CanTouch = false
			holder.Transparency = 1
			holder.Size = Vector3.one * 0.2
			holder.Parent = workspace:FindFirstChild("WorldSfx") or workspace
			local sound = WorldSfx.loop("Sizzle", holder)
			if not sound then
				holder:Destroy()
				continue
			end
			loop = { holder = holder, sound = sound, slot = "Sizzle" }
			loops[entry.plot] = loop
		end
		local l = loop :: Loop
		l.holder.CFrame = CFrame.new(entry.centre + Vector3.new(0, 2, 0))
		local base = if slot then slot.volume else 0.3
		l.sound.Volume = base * math.clamp(entry.count / FULL_SIZZLE_OVENS, 0.35, 1)
	end
	for plot in loops do
		if not keep[plot] then
			stopLoop(plot)
		end
	end
end

-- the pad the local player stands on (own plot only), the same test as the server's PlotService.isOnPad
local function padUnder(): (string?, Vector3?)
	local index = player:GetAttribute("PlotIndex")
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local plots = workspace:FindFirstChild("Plots")
	local plot = plots and index and plots:FindFirstChild(`Plot{index}`)
	local origin = plot and plot:GetAttribute("Origin")
	if not root or typeof(origin) ~= "CFrame" then
		return nil
	end
	local relative = origin:PointToObjectSpace(root.Position)
	for key, pad in Layout.Pads do
		local top = Layout.FloorTop + (pad.Height or 0.3)
		if
			math.abs(relative.X - pad.Position.X) <= pad.Size.X / 2
			and math.abs(relative.Z - pad.Position.Y) <= pad.Size.Y / 2
			and relative.Y > Layout.FloorTop - 1
			and relative.Y < top + 7
		then
			return key, origin * Vector3.new(pad.Position.X, top, pad.Position.Y)
		end
	end
	return nil
end

local lastPad: string? = nil
local function updatePads()
	local key, at = padUnder()
	if key and key ~= lastPad and at then
		WorldSfx.play("Step", at)
	end
	lastPad = key
end

function WorldSoundController.init()
	task.spawn(function()
		while true do
			local ok, err = pcall(updateSizzle)
			if not ok then
				warn(`[WorldSound] {err}`)
			end
			updatePads()
			task.wait(TICK)
		end
	end)
end

return WorldSoundController
