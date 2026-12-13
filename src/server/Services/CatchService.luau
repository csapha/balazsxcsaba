-- Config.Play.Catch: "catch the shiny one". A Silver or better bake sometimes pops out of the oven as a glowing
-- schnitzel that hops around the yard. The plot owner catches it by touching it: it goes straight onto their
-- stack, worth CatchBonus ×. If nobody catches it within Lifetime seconds it hops back onto the belt and arrives
-- at the collector like a normal bake (nothing is lost). At most one loose schnitzel per plot, every Cooldown s.
-- The client adds the catch effect (CatchController, Remotes.Caught).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local SchnitzelModel = require(ReplicatedStorage.Shared.SchnitzelModel)
local LevelMix = require(ReplicatedStorage.Shared.LevelMix)
local PlotService = require(script.Parent.PlotService)

local Settings = Config.Play.Catch
local Layout = Config.Plot

local SIZE = Vector3.new(2.6, 0.45, 1.95)
local rng = Random.new()

export type Bake = { units: number, value: number, rarity: number, level: number }

local CatchService = {}

-- A plot-local point of the hopping area, at floor height.
local function areaPoint(state: PlotService.PlotState): Vector3
	local area = Settings.Area
	local x = rng:NextNumber(area.MinX, area.MaxX)
	local z = rng:NextNumber(area.MinZ, area.MaxZ)
	return (state.plot.origin * CFrame.new(x, Layout.FloorTop, z)).Position
end

local function insideArea(state: PlotService.PlotState, position: Vector3): boolean
	local area = Settings.Area
	local localPos = state.plot.origin:PointToObjectSpace(position)
	return localPos.X >= area.MinX and localPos.X <= area.MaxX and localPos.Z >= area.MinZ and localPos.Z <= area.MaxZ
end

-- Fell off the plot (or got stuck somewhere it can never be caught).
local function lost(state: PlotService.PlotState, position: Vector3): boolean
	local localPos = state.plot.origin:PointToObjectSpace(position)
	local size = Layout.Size
	return localPos.Y < Layout.FloorTop - 6 or math.abs(localPos.X) > size.X / 2 + 10 or math.abs(localPos.Z) > size.Y / 2 + 10
end

-- The velocity that throws the part from `from` to land on `to` in `time` seconds (ballistic arc).
local function throwVelocity(from: Vector3, to: Vector3, time: number): Vector3
	local gravity = workspace.Gravity
	local delta = to - from
	return Vector3.new(delta.X / time, (delta.Y + 0.5 * gravity * time * time) / time, delta.Z / time)
end

-- Back onto the belt: it arrives at the collector right away, like any other bake (OvenService.deliverArrived).
local function returnToBelt(state: PlotService.PlotState, bake: Bake)
	state.pending = state.pending or {}
	table.insert(state.pending, {
		arriveAt = workspace:GetServerTimeNow(),
		units = bake.units,
		value = bake.value,
		rarity = bake.rarity,
		level = bake.level,
		bakes = 1,
	})
end

local function catch(state: PlotService.PlotState, bake: Bake, part: BasePart)
	local data = state.data
	local raw = data()
	data.carried(raw.carried + bake.units)
	data.carriedValue(raw.carriedValue + bake.value * Settings.CatchBonus)
	LevelMix.add(LevelMix.stages(state).carried, { [bake.level] = bake.units })
	Remotes.Caught:FireClient(state.player, bake.rarity, part.Position)
end

-- OvenService calls this for every rare bake. Returns true if this bake became the loose, hopping schnitzel
-- (then it must not go onto the belt as well).
function CatchService.tryRelease(state: PlotService.PlotState, slot: number, bake: Bake): boolean
	if not Settings.Enabled or bake.rarity < Settings.MinRarity or not PlotService.isActive(state) then
		return false
	end
	local now = os.clock()
	if state.looseSchnitzel or (state.lastLoose and now - state.lastLoose < Settings.Cooldown) then
		return false
	end
	local oven = state.ovenParts and state.ovenParts[slot]
	if not oven then
		return false
	end
	state.lastLoose = now

	local part = SchnitzelModel.new(SIZE, SchnitzelModel.nameForLevel(bake.level))
	SchnitzelModel.resize(part, SIZE, 2.8, 1)
	SchnitzelModel.setRarity(part, bake.rarity, true)
	part.Name = "LooseSchnitzel"
	part.Anchored = false
	part.CanCollide = true
	part.CanTouch = true
	part.CanQuery = false
	part.CustomPhysicalProperties = PhysicalProperties.new(0.4, 0.3, 0.55, 1, 1)
	part:SetAttribute("Owner", state.player.UserId)
	part:SetAttribute("Loose", bake.rarity)
	local light = Instance.new("PointLight")
	light.Brightness = 2
	light.Range = 10
	light.Color = Config.Rarities.List[bake.rarity].Color
	light.Parent = part
	part.CFrame = CFrame.new(oven.Position + Vector3.new(0, oven.Size.Y / 2 + 2, 0))
	part.Parent = state.plot.model
	pcall(function()
		part:SetNetworkOwner(nil) -- the server moves it (hops), so every client sees the same thing
	end)
	-- the first hop: a big arc out of the oven, landing in the yard (over the belt and the platform edge)
	local first = areaPoint(state)
	part.AssemblyLinearVelocity = throwVelocity(part.Position, first + Vector3.new(0, SIZE.Y, 0), 1.1)
	part.AssemblyAngularVelocity = Vector3.new(rng:NextNumber(-5, 5), rng:NextNumber(-8, 8), rng:NextNumber(-5, 5))

	local done = false
	state.looseSchnitzel = part
	local function finish(caught: boolean)
		if done then
			return
		end
		done = true
		state.looseSchnitzel = nil
		if caught then
			catch(state, bake, part)
		else
			returnToBelt(state, bake)
		end
		part:Destroy()
	end

	part.Touched:Connect(function(hit)
		local character = hit:FindFirstAncestorOfClass("Model")
		local player = character and Players:GetPlayerFromCharacter(character)
		if player == state.player then
			finish(true)
		end
	end)

	task.spawn(function()
		local started = os.clock()
		local target = first
		while not done do
			task.wait(Settings.HopInterval)
			if done then
				return
			end
			if
				os.clock() - started >= Settings.Lifetime
				or not part.Parent
				or not PlotService.isActive(state)
				or lost(state, part.Position)
			then
				finish(false)
				return
			end
			-- a new target now and then, otherwise keep hopping the same way (a little zig-zag);
			-- outside the yard (e.g. bounced onto the oven platform) it heads back in
			local outside = not insideArea(state, part.Position)
			if outside or rng:NextNumber() < 0.45 or (target - part.Position).Magnitude < 4 then
				target = areaPoint(state)
			end
			if outside then
				part.AssemblyLinearVelocity = throwVelocity(part.Position, target, 1)
				continue
			end
			local flat = (target - part.Position) * Vector3.new(1, 0, 1)
			local dir = if flat.Magnitude > 0 then flat.Unit else Vector3.new(1, 0, 0)
			local side = Vector3.new(-dir.Z, 0, dir.X) * rng:NextNumber(-0.4, 0.4)
			part.AssemblyLinearVelocity = (dir + side).Unit * Settings.HopSpeed + Vector3.new(0, Settings.HopUp, 0)
			part.AssemblyAngularVelocity = Vector3.new(rng:NextNumber(-6, 6), rng:NextNumber(-8, 8), rng:NextNumber(-6, 6))
		end
	end)
	return true
end

return CatchService
