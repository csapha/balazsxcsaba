-- GDD 3.3 / 10 "Merge": the merge animation authored in Blender (tools/anim/merge_anim.py, baked by
-- tools/anim/export_merge.py into Config.MergeAnim). Two copies of the old oven rise from their slots, a giant mallet
-- winds up and slams them, white flash + impact streaks + shockwave ring + breadcrumb burst + camera shake, the new
-- oven pops out, spins and drops into the slot with a dust ring. From Lv 10 up it is a rainbow merge: rainbow
-- streaks, the flash and the rings cycle through the rainbow, and rainbow stars burst out at the hit and the landing.
--
-- The server has already swapped the ovens when Remotes.OvensMerged arrives (the merge is instant on the server):
-- everything here is client-side copies (VoxelModel), and the real new oven is hidden locally
-- (LocalTransparencyModifier, its labels disabled) until the copy has landed. Its "Lv 7: ...!" pop shows at the
-- landing, like the label in the Blender preview.
--
-- Sizes: the Blender scene is a Lv6 → Lv7 merge between neighbouring slots. Everything (heights, mallet, effects)
-- scales with the old oven's height (g); the second oven's path is stretched to the real distance of its slot.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Formulas = require(Shared:WaitForChild("Formulas"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local Ui = require(Shared:WaitForChild("Ui"))
local VoxelModel = require(Shared:WaitForChild("VoxelModel"))
local UI = script.Parent.Parent:WaitForChild("UI")
local WorldSfx = require(UI:WaitForChild("WorldSfx"))
local Effects = require(UI:WaitForChild("Effects"))
local State = require(UI:WaitForChild("State"))

local Anim = Config.MergeAnim
local MALLET = "Prop_Mallet"
local MAX_AT_ONCE = 15 -- merges animated from one event (a full row; any more just appear)
local STAGGER = 0.1 -- seconds between the animations of one event
local MAX_DISTANCE = 220 -- farther from the camera: no animation
local SHAKE_DISTANCE = 45 -- the camera shakes only this close to the hit
local TURN = CFrame.Angles(0, math.pi, 0)
local RAINBOW_FROM = 10 -- merges into this level or higher are rainbow merges (GDD 10)
local GRAVITY = 38 -- breadcrumbs, studs / s² (the Blender scene's value)
local CRUMB_COLORS = {
	Color3.fromHex("C27F2C"),
	Color3.fromHex("D99A3D"),
	Color3.fromHex("ECB85A"),
	Color3.fromHex("F7D584"),
}

local player = Players.LocalPlayer
local camera = workspace.CurrentCamera

type Merge = { slot: number, from: number, level: number, isNew: boolean, target: CFrame, source: CFrame }
type Rig = { root: BasePart, parts: { { part: BasePart, offset: CFrame, size: Vector3 } } }

local MergeAnimController = {}

local fxFolder: Folder
-- running animations per plot and slot (target and source), so a merge from a LATER event on the same slot ends
-- the old one. The merges of one event (a cascade) share slots (slot 1 <- 2 and 2 <- 4): those all play.
local running: { [Instance]: { [number]: { stop: () -> (), event: number } } } = {}
local eventCount = 0

-- Studio only: workspace attribute "MergeAnimSpeed" (e.g. 0.2) plays the animation in slow motion for checking it.
local function speed(): number
	local value = if RunService:IsStudio() then workspace:GetAttribute("MergeAnimSpeed") else nil
	return if typeof(value) == "number" and value > 0 then value else 1
end

-- ---------------------------------------------------------------------------------------------------------
-- sampling

local function row(track: { { number } }, t: number): (Vector3, CFrame, Vector3, boolean)
	local f = math.clamp(t * Anim.Fps, 0, Anim.Frames - 1)
	local i = math.floor(f)
	local a = track[i + 1]
	local b = track[math.min(i + 2, Anim.Frames)]
	local k = f - i
	local pa = Vector3.new(a[1], a[2], a[3])
	local pb = Vector3.new(b[1], b[2], b[3])
	local ra = CFrame.new(0, 0, 0, a[4], a[5], a[6], a[7])
	local rb = CFrame.new(0, 0, 0, b[4], b[5], b[6], b[7])
	local sa = Vector3.new(a[8], a[9], a[10])
	local sb = Vector3.new(b[8], b[9], b[10])
	local shown = (if k < 0.5 then a[11] else b[11]) ~= 0
	return pa:Lerp(pb, k), ra:Lerp(rb, k), sa:Lerp(sb, k), shown
end

local function fxRow(track: { { number } }, t: number): (Vector3, number, number)
	local f = math.clamp(t * Anim.Fps, 0, Anim.Frames - 1)
	local i = math.floor(f)
	local a = track[i + 1]
	local b = track[math.min(i + 2, Anim.Frames)]
	local k = f - i
	local function lerp(n: number)
		return a[n] + (b[n] - a[n]) * k
	end
	return Vector3.new(lerp(1), lerp(2), lerp(3)), lerp(4), lerp(6)
end

local function frameTime(frame: number): number
	return frame / Anim.Fps
end

-- ---------------------------------------------------------------------------------------------------------
-- copies of voxel models that can be squashed: every part keeps its offset from the model's foot

local function rig(name: string, ground: CFrame): Rig?
	if not VoxelModel.isLoaded(name) then
		return nil
	end
	local root = VoxelModel.create(name, ground)
	local parts = {}
	for _, part in { root, table.unpack(root:GetDescendants()) } do
		if part:IsA("BasePart") then
			table.insert(parts, { part = part, offset = ground:ToObjectSpace(part.CFrame), size = part.Size })
		end
	end
	root.Parent = fxFolder
	return { root = root, parts = parts }
end

-- foot: where the model's foot is (with its rotation); scale: per axis of the model
local function pose(r: Rig, foot: CFrame, scale: Vector3, shown: boolean)
	for _, entry in r.parts do
		local o = entry.offset
		entry.part.CFrame = foot * CFrame.new(o.Position * scale) * o.Rotation
		entry.part.Size = entry.size * scale
		entry.part.LocalTransparencyModifier = if shown then 0 else 1
	end
end

-- ---------------------------------------------------------------------------------------------------------
-- the real new oven: hidden until the copy has landed

local function findOven(plot: Instance, slot: number, level: number): BasePart?
	local ovens = plot:FindFirstChild("Ovens")
	if not ovens then
		return nil
	end
	for _, child in ovens:GetChildren() do
		if child:IsA("BasePart") and child:GetAttribute("Slot") == slot and child:GetAttribute("Level") == level then
			return child
		end
	end
	return nil
end

local function hideOven(oven: BasePart): (() -> (), () -> ())
	local guis: { BillboardGui } = {}
	local function hide(d: Instance)
		if d:IsA("BasePart") then
			d.LocalTransparencyModifier = 1
		elseif d:IsA("BillboardGui") and d.Enabled then
			d.Enabled = false
			table.insert(guis, d)
		end
	end
	hide(oven)
	for _, d in oven:GetDescendants() do
		hide(d)
	end
	-- the voxel model / the "Lv 7" pop can arrive a little later
	local added = oven.DescendantAdded:Connect(hide)
	local labelsShown = false
	local function showLabels()
		if labelsShown then
			return
		end
		labelsShown = true
		for _, gui in guis do
			if gui.Parent then
				gui.Enabled = true
			end
		end
		table.clear(guis)
	end
	local function show()
		added:Disconnect()
		showLabels()
		for _, d in { oven, table.unpack(oven:GetDescendants()) } do
			if d:IsA("BasePart") then
				d.LocalTransparencyModifier = 0
			elseif d:IsA("BillboardGui") then
				d.Enabled = true
			end
		end
	end
	return showLabels, show
end

-- ---------------------------------------------------------------------------------------------------------
-- effects

local function fxPart(name: string): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Material = Enum.Material.Neon
	part.Parent = fxFolder
	return part
end

local function ringPart(name: string, color: Color3): (Part, { Decal })
	local part = fxPart(name)
	part.Transparency = 1
	part.Size = Vector3.new(1, 0.05, 1)
	local decals = {}
	for _, face in { Enum.NormalId.Top, Enum.NormalId.Bottom } do
		local decal = Instance.new("Decal")
		decal.Texture = Ui.Textures.Ring
		decal.Color3 = color
		decal.Face = face
		decal.Transparency = 1
		decal.Parent = part
		table.insert(decals, decal)
	end
	return part, decals
end

-- Breadcrumbs: little cubes thrown out from the hit, they bounce once on the floor and shrink away.
local function crumbs(origin: Vector3, floorY: number, up: Vector3, g: number, count: number)
	local rng = Random.new()
	local list = {}
	for _ = 1, count do
		local size = rng:NextNumber(0.22, 0.45) * g
		local part = fxPart("Crumb")
		part.Material = Enum.Material.SmoothPlastic
		part.Color = CRUMB_COLORS[rng:NextInteger(1, #CRUMB_COLORS)]
		part.Size = Vector3.one * size
		part.CFrame = CFrame.new(origin)
		local angle = rng:NextNumber(0, 2 * math.pi)
		local speed = rng:NextNumber(6, 13) * g
		table.insert(list, {
			part = part,
			size = size,
			pos = origin,
			vel = Vector3.new(math.cos(angle) * speed, rng:NextNumber(5, 13) * g, math.sin(angle) * speed),
			spin = Vector3.new(rng:NextNumber(-12, 12), rng:NextNumber(-12, 12), rng:NextNumber(-12, 12)),
			life = rng:NextNumber(0.65, 1.0),
			bounced = false,
		})
	end
	local age = 0
	local connection
	connection = RunService.RenderStepped:Connect(function(dt)
		age += dt
		local alive = false
		for _, c in list do
			if age >= c.life then
				if c.part.Parent then
					c.part:Destroy()
				end
				continue
			end
			alive = true
			c.vel -= up * GRAVITY * g * dt
			c.pos += c.vel * dt
			local height = (c.pos - Vector3.new(0, floorY, 0)):Dot(up)
			if height < c.size / 2 then
				c.pos += up * (c.size / 2 - height)
				if not c.bounced then
					c.vel = Vector3.new(c.vel.X * 0.5, -c.vel.Y * 0.4, c.vel.Z * 0.5)
					c.bounced = true
				else
					c.vel = Vector3.new(c.vel.X * 0.6, 0, c.vel.Z * 0.6)
				end
			end
			local shrink = math.clamp((c.life - age) / 0.2, 0, 1)
			c.part.Size = Vector3.one * c.size * shrink
			c.part.CFrame = CFrame.new(c.pos) * CFrame.Angles(c.spin.X * age, c.spin.Y * age, c.spin.Z * age)
		end
		if not alive then
			connection:Disconnect()
		end
	end)
end

-- Impact streaks: thin glowing bars shooting out around the hit, in the plane facing the camera.
local function streaks(center: Vector3, g: number, rainbow: boolean)
	local rng = Random.new()
	local right = camera.CFrame.RightVector
	local upv = camera.CFrame.UpVector
	local list = {}
	for i = 0, 9 do
		local angle = math.rad(i * 36 + rng:NextNumber(-8, 8))
		local dir = right * math.cos(angle) + upv * math.sin(angle)
		local part = fxPart("Streak")
		part.Color = if rainbow then Color3.fromHSV(i / 10, 0.8, 1) else Color3.fromRGB(255, 238, 160)
		table.insert(list, { part = part, dir = dir, length = rng:NextNumber(1.6, 2.6) * g })
	end
	local duration = frameTime(6)
	local started = os.clock()
	local connection
	connection = RunService.RenderStepped:Connect(function()
		local t = (os.clock() - started) / duration
		if t >= 1 then
			connection:Disconnect()
			for _, s in list do
				s.part:Destroy()
			end
			return
		end
		local ease = 1 - (1 - math.min(t * 2, 1)) ^ 2 -- fast out in the first half
		for _, s in list do
			local distance = (1.6 + (4.2 - 1.6) * ease + math.max(t - 0.5, 0) * 2) * g
			local length = s.length * (if t < 0.5 then 1 + 0.3 * ease else 1.3 * (1 - (t - 0.5) * 1.7))
			local thick = 0.18 * g * (1 - t * 0.7)
			local pos = center + s.dir * distance
			s.part.Size = Vector3.new(thick, thick, math.max(length, 0.05))
			s.part.CFrame = CFrame.lookAt(pos, pos + s.dir)
			s.part.Transparency = math.clamp((t - 0.35) / 0.65, 0, 1)
		end
	end)
end

-- Rainbow stars bursting out (rainbow merges): each star runs through the rainbow while it flies.
local RAINBOW = (function()
	local keys = {}
	for i = 0, 6 do
		table.insert(keys, ColorSequenceKeypoint.new(i / 6, Color3.fromHSV(i / 7, 0.75, 1)))
	end
	return ColorSequence.new(keys)
end)()

local function rainbowBurst(center: Vector3, g: number, count: number, upward: boolean)
	local holder = fxPart("RainbowBurst")
	holder.Transparency = 1
	holder.Size = Vector3.one * 0.2
	holder.CFrame = if upward then CFrame.lookAt(center, center + Vector3.yAxis) else CFrame.new(center)
	local emitter = Instance.new("ParticleEmitter")
	emitter.Texture = Ui.Textures.ParticleStar
	emitter.Color = RAINBOW
	emitter.LightEmission = 1
	emitter.LightInfluence = 0
	emitter.Rate = 0
	emitter.EmissionDirection = Enum.NormalId.Front
	emitter.SpreadAngle = if upward then Vector2.new(35, 35) else Vector2.new(180, 180)
	emitter.Speed = NumberRange.new(10 * g, 18 * g)
	emitter.Drag = 3
	emitter.Acceleration = Vector3.new(0, -6 * g, 0)
	emitter.Lifetime = NumberRange.new(0.6, 1.1)
	emitter.Rotation = NumberRange.new(0, 360)
	emitter.RotSpeed = NumberRange.new(-180, 180)
	emitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(0.15, 1.1 * g),
		NumberSequenceKeypoint.new(1, 0),
	})
	emitter.Transparency = NumberSequence.new(0, 0.3)
	emitter.Parent = holder
	emitter:Emit(count)
	task.delay(1.4, function()
		holder:Destroy()
	end)
end

local function shake(t: number, humanoid: Humanoid?)
	if not humanoid then
		return
	end
	local f = math.clamp(math.floor(t * Anim.Fps + 0.5), 0, Anim.Frames - 1)
	local d = Anim.Shake[f + 1]
	humanoid.CameraOffset = Vector3.new(d[1], d[2], 0) * 0.8
end

-- ---------------------------------------------------------------------------------------------------------
-- one merge

-- Returns false when the merge is not animated (models not loaded yet / too far away): the caller shows the
-- "NEW OVEN DISCOVERED!" banner then without waiting for a landing.
local function play(plot: Instance, merge: Merge, delay: number, event: number): boolean
	local oldName = Config.VoxelModels.Ovens[merge.level - 1]
	local newName = Config.VoxelModels.Ovens[merge.level]
	if not oldName or not newName or not VoxelModel.isLoaded(oldName) or not VoxelModel.isLoaded(newName) then
		return false
	end
	local targetPos = merge.target.Position
	if (camera.CFrame.Position - targetPos).Magnitude > MAX_DISTANCE then
		return false
	end

	-- a running animation on one of these slots ends now
	local byPlot = running[plot] or {}
	running[plot] = byPlot
	for _, slot in { merge.slot, merge.from } do
		local entry = byPlot[slot]
		if entry and entry.event ~= event then
			entry.stop()
		end
	end

	local up = merge.target.UpVector
	local toSource = merge.source.Position - targetPos
	toSource -= up * toSource:Dot(up)
	local distance = toSource.Magnitude
	local dir = if distance > 0.1 then toSource / distance else merge.target.RightVector
	local frame = CFrame.fromMatrix(targetPos, -dir, up) -- Blender +X (towards the second oven) = -frame X
	local frameRot = frame.Rotation

	local oldSize = VoxelModel.size(oldName) :: Vector3
	local g = math.clamp(oldSize.Y / Anim.OvenHeight, 0.55, 1.8)
	local meet = Anim.Meet * g

	-- positions in the merge frame: everything scales with g, the second oven's run to the meeting point is
	-- stretched to the real slot distance
	local function place(p: Vector3, stretch: boolean): Vector3
		local x = p.X * g
		if stretch and p.X < -Anim.Meet then
			local k = (-p.X - Anim.Meet) / (Anim.SlotGap - Anim.Meet)
			x = -(meet + k * (distance - meet))
		end
		return frame * Vector3.new(x, p.Y * g, p.Z * g)
	end

	local ovenA = rig(oldName, merge.target)
	local ovenB = rig(oldName, merge.source)
	local newOven = rig(newName, merge.target)
	local mallet = rig(MALLET, CFrame.identity)
	local flash = fxPart("Flash")
	flash.Shape = Enum.PartType.Ball
	flash.Color = Color3.fromRGB(255, 248, 222)
	flash.Transparency = 1
	local ring, ringDecals = ringPart("Shockwave", Color3.fromRGB(255, 222, 120))
	local dust, dustDecals = ringPart("LandDust", Color3.fromRGB(240, 226, 190))

	-- the real new oven may replicate a moment after the event: step() keeps looking for it until the landing
	local real: BasePart? = nil
	local showLabels, showOven = function() end, function() end
	local function findReal()
		real = findOven(plot, merge.slot, merge.level)
		if real then
			showLabels, showOven = hideOven(real)
		end
	end
	findReal()

	local own = plot:GetAttribute("OwnerId") == player.UserId
	local low = State.settings().lowMode
	local rainbow = merge.level >= RAINBOW_FROM
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local shakes = humanoid ~= nil and root ~= nil and (root.Position - targetPos).Magnitude < SHAKE_DISTANCE * g

	local hitTime = frameTime(Anim.Hit)
	local landTime = frameTime(Anim.Land)
	local endTime = frameTime(Anim.Frames - 1)
	local cues = {
		{ time = frameTime(Anim.Start), done = false, fn = function()
			if own then
				WorldSfx.play2D("MergeWhoosh")
			end
		end },
		{ time = frameTime(Anim.SlamStart), done = false, fn = function()
			if own then
				WorldSfx.play2D("MergeSlam")
			end
		end },
		{ time = hitTime, done = false, fn = function()
			-- GDD 11.1: the mallet THUD, from the oven (others' merges too, when close)
			if own or WorldSfx.near(targetPos, 60) then
				WorldSfx.play("MergeThud", targetPos)
			end
			local flashPos = fxRow(Anim.Fx.Flash, hitTime)
			local center = place(flashPos, false)
			if not low then
				streaks(center, g, rainbow)
			end
			crumbs(center - up * 0.6 * g, targetPos.Y, up, g, if low then 8 else 26)
			if rainbow then
				rainbowBurst(center, g, if low then 14 else 40, false)
			end
		end },
		{ time = landTime, done = false, fn = function()
			showLabels()
			if rainbow then
				rainbowBurst(targetPos + up * 0.3 * g, g, if low then 10 else 28, true)
			end
			if own then
				WorldSfx.arpeggio("MergeNote", merge.level, rainbow)
				if merge.isNew then
					Effects.newOven(player:WaitForChild("PlayerGui"), merge.level, Formulas.levelInfo(merge.level).Name)
				end
			end
		end },
	}

	local connection: RBXScriptConnection
	local finished = false
	local function finish()
		if finished then
			return
		end
		finished = true
		connection:Disconnect()
		for _, r in { ovenA, ovenB, newOven, mallet } do
			if r then
				r.root:Destroy()
			end
		end
		flash:Destroy()
		ring:Destroy()
		dust:Destroy()
		showOven()
		if shakes and humanoid and humanoid.Parent then
			humanoid.CameraOffset = Vector3.zero
		end
		for _, slot in { merge.slot, merge.from } do
			local entry = byPlot[slot]
			if entry and entry.stop == finish then
				byPlot[slot] = nil
			end
		end
	end
	byPlot[merge.slot] = { stop = finish, event = event }
	byPlot[merge.from] = { stop = finish, event = event }

	local function poseOven(r: Rig?, track, base: CFrame, stretch: boolean, t: number)
		if not r then
			return
		end
		local p, q, s, shown = row(track, t)
		local h = (s.X + s.Z) / 2 -- the squash is in the scene's axes: the same on both horizontal axes here
		local foot = CFrame.new(place(p, stretch)) * (frameRot * q * frameRot:Inverse()) * base.Rotation
		pose(r, foot, Vector3.new(h, s.Y, h), shown)
	end

	-- a staggered merge waits at its first frame (the copies stand in the slots, the real oven is already hidden)
	local t = -delay
	local function step(dt: number)
		t += dt * speed()
		if t >= endTime then
			finish()
			return
		end
		if not real and t < landTime then
			findReal()
		end
		for _, cue in cues do
			if not cue.done and t >= cue.time then
				cue.done = true
				cue.fn()
			end
		end
		poseOven(ovenA, Anim.Tracks.OvenA, merge.target, false, t)
		poseOven(ovenB, Anim.Tracks.OvenB, merge.source, true, t)
		poseOven(newOven, Anim.Tracks.NewOven, merge.target, false, t)
		if mallet then
			local p, q, s, shown = row(Anim.Tracks.Mallet, t)
			-- the imported model's axes are the Blender mesh's turned 180° around up (glTF vs. the merge frame)
			pose(mallet, CFrame.new(place(p, false)) * frameRot * q * TURN, s * g, shown and s.X > 0.01)
		end

		local fp, fs, fa = fxRow(Anim.Fx.Flash, t)
		flash.CFrame = CFrame.new(place(fp, false))
		flash.Size = Vector3.one * math.max(fs * 2 * g, 0.05)
		flash.Transparency = if fs < 0.01 then 1 else 1 - fa * 0.85
		if rainbow then
			-- the flash and the rings run through the rainbow
			local hue = (t * 1.6) % 1
			flash.Color = Color3.fromHSV(hue, 0.4, 1)
			for _, decal in ringDecals do
				decal.Color3 = Color3.fromHSV(hue, 0.75, 1)
			end
			for _, decal in dustDecals do
				decal.Color3 = Color3.fromHSV((hue + 0.5) % 1, 0.55, 1)
			end
		end

		local rp, rs, ra = fxRow(Anim.Fx.Ring, t)
		ring.CFrame = CFrame.new(place(rp, false)) * frameRot
		ring.Size = Vector3.new(math.max(rs * 2.24 * g, 0.05), 0.05, math.max(rs * 2.24 * g, 0.05))
		for _, decal in ringDecals do
			decal.Transparency = if rs < 0.01 then 1 else 1 - ra
		end

		local lp, ls, la = fxRow(Anim.Fx.LandRing, t)
		dust.CFrame = CFrame.new(place(lp, false)) * frameRot
		dust.Size = Vector3.new(math.max(ls * 2.5 * g, 0.05), 0.05, math.max(ls * 2.5 * g, 0.05))
		for _, decal in dustDecals do
			decal.Transparency = if ls < 0.01 then 1 else 1 - la
		end

		if shakes then
			shake(t, humanoid)
		end
	end
	connection = RunService.RenderStepped:Connect(step)
	step(0)
	return true
end

-- ---------------------------------------------------------------------------------------------------------

function MergeAnimController.init()
	fxFolder = Instance.new("Folder")
	fxFolder.Name = "MergeFx"
	fxFolder.Parent = workspace

	-- the ovens and the mallet load in the background, so the first merge already has its models
	local names = { MALLET }
	for _, name in Config.VoxelModels.Ovens do
		table.insert(names, name)
	end
	VoxelModel.preload(names)

	Remotes.OvensMerged.OnClientEvent:Connect(function(plot: Instance?, merges: { Merge })
		if not plot or typeof(merges) ~= "table" then
			return -- the plot is not streamed in here
		end
		eventCount += 1
		local own = plot:GetAttribute("OwnerId") == player.UserId
		for i, merge in merges do
			local played = i <= MAX_AT_ONCE and play(plot, merge, (i - 1) * STAGGER, eventCount)
			if not played and own and merge.isNew then
				-- (Effects.newOven queues the banners: one at a time)
				Effects.newOven(player:WaitForChild("PlayerGui"), merge.level, Formulas.levelInfo(merge.level).Name)
			end
		end
	end)
end

return MergeAnimController
