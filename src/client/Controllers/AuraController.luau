-- Aura effektek (GDD 3.10, 10): minden játékos aktív aurája a karaktere körül. A szerver a "Aura" / "AuraLevel"
-- játékos-attribútumokba írja az aura id-t és a szintjét. Legendás / mitikus aura megszerzésekor chat bejelentés.
--
-- Common to every aura:
--   - the level (1-5) makes it denser (Lv5 = 2x), and at Lv5 a thin gold ring shines on the ground under you
--   - putting an aura on: a short burst in the rarity's colour (a ring spreading on the ground + stars)
--   - your own aura always; other players' only this close to the camera (FAR), with less of it
--   - Effects off: nobody's aura. Low Mode: your own aura only, its main layer only.
-- Per aura (GDD 10 VFX): BUILDERS below (an aura without a builder falls back to a simple particle placeholder).
--   Uncommon and up also get a soft glow in the rarity's colour on the ground under you.
--   Crumb Shower: little voxel breadcrumbs keep falling from your shoulders, bounce once on the ground and fade,
--   with a few golden glints; running, they stay behind you like a trail.
--   Oil Bubbles, Steam Cloud, Paprika Flame, Lemon Sparks, Ice Storm, Thunder Mallet, Grandma's Rainbow: see each
--   builder's comment.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Ui = require(ReplicatedStorage.Shared.Ui)
local Chat = require(script.Parent.Parent.Util.Chat)
local State = require(script.Parent.Parent.UI.State)

local AuraConfig = Config.Auras

local FAR = 80 -- other players' auras only this close to the camera
local GOLD = Color3.fromRGB(255, 205, 70)
local FLOOR_EVERY = 0.2 -- seconds between the floor raycasts

-- our own particle textures (Ui.Textures), not Roblox's default sparkles / fire / smoke
local TEXTURES = {
	sparkles = Ui.Textures.ParticleStar,
	fire = Ui.Textures.ParticleFlame,
	smoke = Ui.Textures.ParticleSmoke,
}

local RAINBOW = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 74, 90)),
	ColorSequenceKeypoint.new(0.2, Color3.fromRGB(255, 154, 42)),
	ColorSequenceKeypoint.new(0.4, Color3.fromRGB(255, 224, 74)),
	ColorSequenceKeypoint.new(0.6, Color3.fromRGB(90, 217, 74)),
	ColorSequenceKeypoint.new(0.8, Color3.fromRGB(74, 168, 255)),
	ColorSequenceKeypoint.new(1, Color3.fromRGB(180, 90, 255)),
})

-- What a builder gets: the character, where its feet touch the floor, how strong the aura is, and whether it is
-- the full version (your own, no Low Mode) or the light one.
export type Context = {
	player: Player,
	character: Model,
	root: BasePart,
	folder: Folder, -- loose parts (anchored, in workspace)
	level: number,
	strength: number, -- 1 at Lv1 … 2 at Lv5
	own: boolean,
	full: boolean,
	floorY: number, -- the floor under the character (updated every FLOOR_EVERY)
	near: boolean, -- close enough to the camera to show (always true for your own)
	speed: number, -- horizontal speed, studs / second
}

type Built = {
	step: ((ctx: Context, dt: number, clock: number) -> ())?,
	destroy: () -> (),
	floor: boolean?, -- false: no rarity glow on the ground (the aura has its own)
	hue: boolean?, -- the rarity glow runs through the colours (Mythic)
}

type Active = {
	id: string,
	level: number,
	character: Model,
	ctx: Context,
	built: Built,
	ring: Part?, -- Lv5
	glow: Decal?, -- Uncommon and up: a soft glow in the rarity's colour on the ground
	floorAt: number,
	lastPosition: Vector3,
}

local AuraController = {}

local active: { [Player]: Active } = {}
local lastId: { [Player]: string } = {} -- for the burst: only a change of aura ("" = none), not joining / respawning
local fxFolder: Folder
local camera = workspace.CurrentCamera

local function anchored(name: string, size: Vector3, parent: Instance): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Size = size
	part.Parent = parent
	return part
end

-- the old placeholder: one particle emitter around the character (the auras not done yet)
local function placeholder(ctx: Context, id: string): Built
	local particle = AuraConfig.List[id].Particle
	local falling = particle.Speed < 0
	local attachment = Instance.new("Attachment")
	attachment.Name = "AuraAttachment"
	attachment.Position = Vector3.new(0, if falling then 3 else -1, 0)

	local emitter = Instance.new("ParticleEmitter")
	emitter.Texture = TEXTURES[particle.Texture] or TEXTURES.sparkles
	emitter.Color = if particle.Rainbow then RAINBOW else ColorSequence.new(particle.Color)
	emitter.LightEmission = if particle.Light then 0.8 else 0.2
	emitter.Rate = particle.Rate * ctx.strength * (if ctx.full then 1 else 0.5)
	emitter.Lifetime = NumberRange.new(1, 1.8)
	emitter.Speed = NumberRange.new(particle.Spread * 0.4, particle.Spread)
	emitter.SpreadAngle = Vector2.new(180, 180)
	emitter.Acceleration = Vector3.new(0, particle.Speed, 0)
	emitter.Drag = 1.5
	emitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, particle.Size),
		NumberSequenceKeypoint.new(1, 0),
	})
	emitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.1),
		NumberSequenceKeypoint.new(1, 1),
	})
	emitter.RotSpeed = NumberRange.new(-90, 90)
	emitter.Parent = attachment

	if particle.Light then
		local light = Instance.new("PointLight")
		light.Color = if particle.Rainbow then Color3.fromRGB(255, 120, 220) else particle.Color
		light.Brightness = 1.5
		light.Range = 8
		light.Parent = attachment
	end
	attachment.Parent = ctx.root
	return {
		step = function(c)
			emitter.Enabled = c.near
		end,
		destroy = function()
			attachment:Destroy()
		end,
	}
end

----------------------------------------------------------------------------------------------------------------------
-- Crumb Shower (Common)

local CRUMB_COLORS = {
	Color3.fromRGB(214, 154, 72),
	Color3.fromRGB(190, 122, 52),
	Color3.fromRGB(236, 186, 104),
	Color3.fromRGB(170, 104, 44),
}
local CRUMB_EVERY = 0.11 -- seconds between two crumbs at Lv1 (full)
local CRUMB_GRAVITY = 38
local CRUMB_LIFE = 2.2

type Crumb = { part: Part, velocity: Vector3, spin: Vector3, bounced: boolean, settledAt: number?, born: number, size: number }

local function crumbShower(ctx: Context): Built
	local crumbs: { Crumb } = {}
	local spawnAt = 0
	local random = Random.new()

	-- a few golden glints falling with the crumbs (full version only)
	local glints: ParticleEmitter? = nil
	local attachment = Instance.new("Attachment")
	attachment.Position = Vector3.new(0, 1.6, 0)
	attachment.Parent = ctx.root
	if ctx.full then
		local emitter = Instance.new("ParticleEmitter")
		emitter.Name = "CrumbGlints"
		emitter.Texture = Ui.Textures.ParticleStar
		emitter.Color = ColorSequence.new(Color3.fromRGB(255, 236, 170), GOLD)
		emitter.LightEmission = 1
		emitter.LightInfluence = 0
		emitter.Rate = 3 * ctx.strength
		emitter.Lifetime = NumberRange.new(0.6, 1)
		emitter.Speed = NumberRange.new(0.5, 1.5)
		emitter.SpreadAngle = Vector2.new(180, 180)
		emitter.Acceleration = Vector3.new(0, -4, 0)
		emitter.Shape = Enum.ParticleEmitterShape.Cylinder
		emitter.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
		emitter.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0),
			NumberSequenceKeypoint.new(0.3, 0.32),
			NumberSequenceKeypoint.new(1, 0),
		})
		emitter.Rotation = NumberRange.new(0, 360)
		emitter.Parent = attachment
		glints = emitter
	end

	local function spawn(c: Context, clock: number)
		local size = random:NextNumber(0.16, 0.3)
		local part = anchored("Crumb", Vector3.one * size, c.folder)
		part.Color = CRUMB_COLORS[random:NextInteger(1, #CRUMB_COLORS)]
		part.Material = Enum.Material.SmoothPlastic
		local angle = random:NextNumber(0, math.pi * 2)
		local radius = random:NextNumber(0.6, 1.3)
		local start = c.root.Position + Vector3.new(math.cos(angle) * radius, random:NextNumber(0.9, 1.8), math.sin(angle) * radius)
		part.CFrame = CFrame.new(start) * CFrame.Angles(random:NextNumber(0, 6), random:NextNumber(0, 6), 0)
		local out = Vector3.new(math.cos(angle), 0, math.sin(angle)) * random:NextNumber(0.4, 1.4)
		table.insert(crumbs, {
			part = part,
			velocity = out + Vector3.new(0, random:NextNumber(0, 2), 0),
			spin = Vector3.new(random:NextNumber(-8, 8), random:NextNumber(-8, 8), random:NextNumber(-8, 8)),
			bounced = false,
			settledAt = nil,
			born = clock,
			size = size,
		})
	end

	return {
		step = function(c, dt, clock)
			if glints then
				glints.Enabled = c.near
			end
			-- new crumbs (your own always; others' fewer)
			local every = CRUMB_EVERY / c.strength * (if c.full then 1 else 2.2)
			if c.near and clock >= spawnAt then
				spawnAt = clock + every * random:NextNumber(0.6, 1.4)
				spawn(c, clock)
			end
			-- falling, one bounce, then they lie a moment and shrink away
			local i = 1
			while i <= #crumbs do
				local crumb = crumbs[i]
				local part = crumb.part
				local age = clock - crumb.born
				if crumb.settledAt then
					local t = (clock - crumb.settledAt) / 0.45
					if t >= 1 or age > CRUMB_LIFE then
						part:Destroy()
						table.remove(crumbs, i)
						continue
					end
					part.Size = Vector3.one * crumb.size * (1 - t)
				else
					crumb.velocity -= Vector3.new(0, CRUMB_GRAVITY * dt, 0)
					local position = part.Position + crumb.velocity * dt
					local floor = c.floorY + crumb.size / 2
					if position.Y <= floor then
						position = Vector3.new(position.X, floor, position.Z)
						if crumb.bounced then
							crumb.settledAt = clock
						else
							crumb.bounced = true
							crumb.velocity = Vector3.new(crumb.velocity.X * 0.5, -crumb.velocity.Y * 0.35, crumb.velocity.Z * 0.5)
							crumb.spin *= 0.5
						end
					end
					local spin = crumb.spin * dt
					part.CFrame = CFrame.new(position) * part.CFrame.Rotation * CFrame.Angles(spin.X, spin.Y, spin.Z)
					if age > CRUMB_LIFE then
						crumb.settledAt = clock
					end
				end
				i += 1
			end
		end,
		destroy = function()
			attachment:Destroy()
			for _, crumb in crumbs do
				crumb.part:Destroy()
			end
			table.clear(crumbs)
		end,
	}
end

----------------------------------------------------------------------------------------------------------------------
-- helpers for the auras below

local function emitter(parent: Instance, props: { [string]: any }): ParticleEmitter
	local e = Instance.new("ParticleEmitter")
	e.LightInfluence = 0
	for key, value in props do
		(e :: any)[key] = value
	end
	e.Parent = parent
	return e
end

-- size 0 → peak (at `at`) → 0
local function popSize(peak: number, at: number?): NumberSequence
	return NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(at or 0.25, peak),
		NumberSequenceKeypoint.new(1, 0),
	})
end

local function fadeIn(peak: number): NumberSequence
	return NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.2, peak),
		NumberSequenceKeypoint.new(1, 1),
	})
end

-- an invisible part that follows the character (the emitters' volume, the orbiting attachments)
local function follower(ctx: Context, name: string, size: Vector3): Part
	local part = anchored(name, size, ctx.folder)
	part.Transparency = 1
	part.CFrame = CFrame.new(ctx.root.Position)
	return part
end

local function feet(ctx: Context, lift: number?): CFrame
	local position = ctx.root.Position
	return CFrame.new(position.X, ctx.floorY + (lift or 0.1), position.Z)
end

local function setEnabled(list: { any }, on: boolean)
	for _, item in list do
		item.Enabled = on
	end
end

local function floorDecal(ctx: Context, name: string, size: number, texture: string, color: Color3): (Part, Decal)
	local part = anchored(name, Vector3.new(size, 0.05, size), ctx.folder)
	part.Transparency = 1
	local decal = Instance.new("Decal")
	decal.Face = Enum.NormalId.Top
	decal.Texture = texture
	decal.Color3 = color
	decal.Parent = part
	return part, decal
end

-- the pixel heart (Grandma's Rainbow), 1 = colour, 2 = the white shine
local HEART = {
	{ 0, 1, 1, 0, 1, 1, 0 },
	{ 1, 2, 1, 1, 1, 1, 1 },
	{ 1, 1, 1, 1, 1, 1, 1 },
	{ 0, 1, 1, 1, 1, 1, 0 },
	{ 0, 0, 1, 1, 1, 0, 0 },
	{ 0, 0, 0, 1, 0, 0, 0 },
}

local function pixelHeart(at: Vector3, color: Color3, parent: Instance)
	local anchor = anchored("AuraHeart", Vector3.one * 0.1, parent)
	anchor.Transparency = 1
	anchor.CFrame = CFrame.new(at)
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromScale(1, 0.86)
	gui.LightInfluence = 0
	gui.MaxDistance = FAR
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
				pixel.BackgroundColor3 = if cell == 2 then Color3.new(1, 1, 1) else color
				pixel.Position = UDim2.fromScale((x - 1) / columns, (y - 1) / rows)
				pixel.Size = UDim2.fromScale(1 / columns + 0.005, 1 / rows + 0.005)
				pixel.Parent = group
				table.insert(pixels, pixel)
			end
		end
	end
	gui.Parent = anchor
	local sway = (math.random() - 0.5) * 1.4
	TweenService:Create(scale, TweenInfo.new(0.3, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
	TweenService:Create(gui, TweenInfo.new(1.7, Enum.EasingStyle.Sine, Enum.EasingDirection.Out), {
		StudsOffsetWorldSpace = Vector3.new(sway, 3, 0),
	}):Play()
	-- (the pixels fade themselves: a fading CanvasGroup in a billboard turns dark)
	task.delay(1, function()
		local fade = TweenInfo.new(0.65)
		for _, pixel in pixels do
			TweenService:Create(pixel, fade, { BackgroundTransparency = 1 }):Play()
		end
	end)
	task.delay(1.7, function()
		anchor:Destroy()
	end)
end

-- a jagged electric line from a to b (thin neon segments), gone after `life`
local function bolt(parent: Instance, a: Vector3, b: Vector3, segments: number, jitter: number, width: number, color: Color3, life: number)
	local points = { a }
	local direction = b - a
	local side = direction:Cross(Vector3.yAxis)
	if side.Magnitude < 0.01 then
		side = Vector3.xAxis
	end
	side = side.Unit
	local up = side:Cross(direction).Unit
	for i = 1, segments - 1 do
		local t = i / segments
		local offset = side * (math.random() - 0.5) * 2 * jitter + up * (math.random() - 0.5) * 2 * jitter
		table.insert(points, a + direction * t + offset)
	end
	table.insert(points, b)
	local parts = {}
	for i = 1, #points - 1 do
		local p0, p1 = points[i], points[i + 1]
		local length = (p1 - p0).Magnitude
		local part = anchored("Bolt", Vector3.new(width, width, length + width * 0.5), parent)
		part.Material = Enum.Material.Neon
		part.Color = color
		part.CFrame = CFrame.lookAt((p0 + p1) / 2, p1)
		table.insert(parts, part)
	end
	task.delay(life, function()
		for _, part in parts do
			part:Destroy()
		end
	end)
end

local function randomOnSphere(random: Random): Vector3
	local y = random:NextNumber(-1, 1)
	local angle = random:NextNumber(0, math.pi * 2)
	local r = math.sqrt(1 - y * y)
	return Vector3.new(math.cos(angle) * r, y, math.sin(angle) * r)
end

----------------------------------------------------------------------------------------------------------------------
-- Oil Bubbles (Common): glossy golden oil bubbles wobble up from around your feet, swell and pop with a sparkle; a
-- glossy oil sheen shimmers on the ground under you.

local OIL = Color3.fromRGB(255, 205, 80)
local OIL_LIGHT = Color3.fromRGB(255, 238, 160)

type Bubble = { part: Part, born: number, life: number, size: number, phase: number, start: Vector3 }

local BUBBLE_EVERY = 0.16 -- seconds between two bubbles at Lv1 (full)
local BUBBLE_RISE = 1.7 -- studs / second

local function oilBubbles(ctx: Context): Built
	local base = follower(ctx, "OilBase", Vector3.new(2.6, 0.2, 2.6))
	local popper = follower(ctx, "OilPop", Vector3.one * 0.2)
	local random = Random.new()
	local list = {}
	local pops = emitter(popper, {
		Name = "OilPops",
		Texture = Ui.Textures.ParticleStar,
		Color = ColorSequence.new(Color3.new(1, 1, 1), OIL),
		LightEmission = 1,
		Rate = 0,
		Lifetime = NumberRange.new(0.2, 0.35),
		Speed = NumberRange.new(2, 4),
		SpreadAngle = Vector2.new(180, 180),
		Drag = 4,
		Rotation = NumberRange.new(0, 360),
		Size = popSize(0.35, 0.1),
	})
	-- the bubbles' warm glow: soft gold dots rising with them
	table.insert(
		list,
		emitter(base, {
			Name = "OilFill",
			Texture = Ui.Textures.Soft,
			Color = ColorSequence.new(OIL),
			LightEmission = 0.8,
			Rate = 3 * ctx.strength * (if ctx.full then 1 else 0.5),
			Lifetime = NumberRange.new(1, 1.6),
			Speed = NumberRange.new(1.3, 2.4),
			SpreadAngle = Vector2.new(12, 12),
			Shape = Enum.ParticleEmitterShape.Box,
			ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume,
			EmissionDirection = Enum.NormalId.Top,
			Size = popSize(0.35, 0.8),
			Transparency = NumberSequence.new(0.6, 0.9),
		})
	)
	local sheen, sheenDecal
	if ctx.full then
		table.insert(
			list,
			emitter(base, {
				Name = "OilGlints",
				Texture = Ui.Textures.ParticleStar,
				Color = ColorSequence.new(Color3.new(1, 1, 1), OIL),
				LightEmission = 1,
				Rate = 2 * ctx.strength,
				Lifetime = NumberRange.new(0.8, 1.3),
				Speed = NumberRange.new(2, 3.5),
				SpreadAngle = Vector2.new(20, 20),
				Shape = Enum.ParticleEmitterShape.Box,
				ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume,
				EmissionDirection = Enum.NormalId.Top,
				Size = popSize(0.3),
				Rotation = NumberRange.new(0, 360),
			})
		)
		sheen, sheenDecal = floorDecal(ctx, "OilSheen", 4.4, Ui.Textures.Soft, OIL)
	end

	-- the bubbles themselves: glossy golden balls that wobble up, swell and pop
	local bubbles: { Bubble } = {}
	local spawnAt = 0
	return {
		floor = sheen == nil,
		step = function(c, _dt, clock)
			setEnabled(list, c.near)
			base.CFrame = feet(c, 0.2)
			if sheen and sheenDecal then
				sheen.CFrame = feet(c, 0.04)
				sheenDecal.Transparency = 0.62 + 0.1 * math.sin(clock * 2.6)
			end
			if c.near and clock >= spawnAt then
				spawnAt = clock + BUBBLE_EVERY / c.strength * (if c.full then 1 else 2.2) * random:NextNumber(0.6, 1.4)
				local angle = random:NextNumber(0, math.pi * 2)
				local radius = random:NextNumber(0.5, 1.4)
				local part = anchored("Bubble", Vector3.one * 0.1, c.folder)
				part.Shape = Enum.PartType.Ball
				part.Material = Enum.Material.Glass
				part.Color = OIL
				part.Transparency = 0.35
				part.Reflectance = 0.25
				table.insert(bubbles, {
					part = part,
					born = clock,
					life = random:NextNumber(1.1, 1.7),
					size = random:NextNumber(0.45, 0.8),
					phase = random:NextNumber(0, math.pi * 2),
					start = Vector3.new(c.root.Position.X + math.cos(angle) * radius, c.floorY + 0.25, c.root.Position.Z + math.sin(angle) * radius),
				})
			end
			local i = 1
			while i <= #bubbles do
				local bubble = bubbles[i]
				local t = (clock - bubble.born) / bubble.life
				if t >= 1 then
					-- pop!
					popper.CFrame = bubble.part.CFrame
					if c.near then
						pops:Emit(if c.full then 5 else 2)
					end
					bubble.part:Destroy()
					table.remove(bubbles, i)
					continue
				end
				local age = clock - bubble.born
				local wobble = Vector3.new(math.sin(age * 4 + bubble.phase), 0, math.cos(age * 3.3 + bubble.phase)) * 0.18
				-- swells as it rises, and puffs up a little right before it pops
				local size = bubble.size * (0.35 + 0.65 * math.min(1, t * 1.4)) * (if t > 0.9 then 1 + (t - 0.9) * 3 else 1)
				bubble.part.Size = Vector3.one * size
				bubble.part.CFrame = CFrame.new(bubble.start + Vector3.new(0, age * BUBBLE_RISE, 0) + wobble)
				i += 1
			end
		end,
		destroy = function()
			for _, bubble in bubbles do
				bubble.part:Destroy()
			end
			table.clear(bubbles)
		end,
	}
end

----------------------------------------------------------------------------------------------------------------------
-- Steam Cloud (Uncommon): warm steam swirls around your feet and curls off your shoulders; running, you leave puffs
-- of steam behind you.

local function steamCloud(ctx: Context): Built
	local base = follower(ctx, "SteamBase", Vector3.new(2.6, 0.2, 2.6))
	local list = {}
	table.insert(
		list,
		emitter(base, {
			Name = "Steam",
			Texture = Ui.Textures.Soft,
			Color = ColorSequence.new(Color3.fromRGB(255, 255, 255), Color3.fromRGB(235, 238, 245)),
			LightInfluence = 0.3,
			Rate = 6 * ctx.strength * (if ctx.full then 1 else 0.5),
			Lifetime = NumberRange.new(1.6, 2.4),
			Speed = NumberRange.new(0.4, 1.1),
			SpreadAngle = Vector2.new(70, 70),
			Acceleration = Vector3.new(0, 0.9, 0),
			Shape = Enum.ParticleEmitterShape.Box,
			ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume,
			EmissionDirection = Enum.NormalId.Top,
			Rotation = NumberRange.new(0, 360),
			RotSpeed = NumberRange.new(-40, 40),
			Size = NumberSequence.new(1.1, 3.2),
			Transparency = fadeIn(0.5),
		})
	)
	local puffs = emitter(base, {
		Name = "SteamPuff",
		Texture = Ui.Textures.Soft,
		Color = ColorSequence.new(Color3.new(1, 1, 1)),
		LightInfluence = 0.3,
		Rate = 0,
		Lifetime = NumberRange.new(0.8, 1.2),
		Speed = NumberRange.new(0.3, 0.8),
		SpreadAngle = Vector2.new(90, 90),
		Acceleration = Vector3.new(0, 1.2, 0),
		Rotation = NumberRange.new(0, 360),
		RotSpeed = NumberRange.new(-60, 60),
		Size = NumberSequence.new(1, 2.6),
		Transparency = NumberSequence.new(0.35, 1),
	})
	local shoulders = {}
	if ctx.full then
		for _, x in { -0.85, 0.85 } do
			local attachment = Instance.new("Attachment")
			attachment.Position = Vector3.new(x, 1.3, 0)
			attachment.Parent = ctx.root
			table.insert(shoulders, attachment)
			table.insert(
				list,
				emitter(attachment, {
					Name = "ShoulderSteam",
					Texture = Ui.Textures.Soft,
					Color = ColorSequence.new(Color3.new(1, 1, 1)),
					LightInfluence = 0.3,
					Rate = 2 * ctx.strength,
					Lifetime = NumberRange.new(1, 1.5),
					Speed = NumberRange.new(1.2, 2.2),
					SpreadAngle = Vector2.new(20, 20),
					Acceleration = Vector3.new(0.4, 0.6, 0),
					Rotation = NumberRange.new(0, 360),
					RotSpeed = NumberRange.new(-50, 50),
					Size = NumberSequence.new(0.35, 1.5),
					Transparency = fadeIn(0.55),
				})
			)
		end
	end
	local puffAt = 0
	return {
		step = function(c, _dt, clock)
			setEnabled(list, c.near)
			base.CFrame = feet(c, 0.3)
			if c.near and c.speed > 6 and clock >= puffAt then
				puffAt = clock + (if c.full then 0.09 else 0.2)
				puffs:Emit(1)
			end
		end,
		destroy = function()
			for _, attachment in shoulders do
				attachment:Destroy()
			end
		end,
	}
end

----------------------------------------------------------------------------------------------------------------------
-- Paprika Flame (Rare): red-orange flames lick up around your feet, paprika flakes spiral up around you with glowing
-- embers, and a warm flickering light.

local FLAME = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 214, 90)),
	ColorSequenceKeypoint.new(0.35, Color3.fromRGB(255, 120, 30)),
	ColorSequenceKeypoint.new(1, Color3.fromRGB(200, 30, 20)),
})
local PAPRIKA = Color3.fromRGB(205, 38, 24)

local function paprikaFlame(ctx: Context): Built
	local base = follower(ctx, "FlameBase", Vector3.new(2.2, 0.2, 2.2))
	local centre = follower(ctx, "FlameCentre", Vector3.one * 0.2)
	local list = {}
	table.insert(
		list,
		emitter(base, {
			Name = "Flames",
			Texture = Ui.Textures.ParticleFlame,
			Color = FLAME,
			LightEmission = 0.45, -- (1 washed the colours out to white on the bright floor)
			Rate = 22 * ctx.strength * (if ctx.full then 1 else 0.45),
			Lifetime = NumberRange.new(0.45, 0.8),
			Speed = NumberRange.new(2.5, 4.5),
			SpreadAngle = Vector2.new(8, 8),
			Acceleration = Vector3.new(0, 3, 0),
			Shape = Enum.ParticleEmitterShape.Box,
			ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume,
			EmissionDirection = Enum.NormalId.Top,
			Rotation = NumberRange.new(-20, 20),
			Size = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0.7),
				NumberSequenceKeypoint.new(0.3, 1.6),
				NumberSequenceKeypoint.new(1, 0.2),
			}),
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0.5),
				NumberSequenceKeypoint.new(0.2, 0.05),
				NumberSequenceKeypoint.new(1, 1),
			}),
		})
	)
	-- two points circling you, each leaving a spiral of paprika flakes
	local orbits = {}
	for i = 1, 2 do
		local attachment = Instance.new("Attachment")
		attachment.Parent = centre
		orbits[i] = attachment
		table.insert(
			list,
			emitter(attachment, {
				Name = "Paprika",
				Texture = Ui.Textures.Soft,
				Color = ColorSequence.new(Color3.fromRGB(235, 70, 40), PAPRIKA),
				LightEmission = 0.3,
				Rate = (if ctx.full then 12 else 5) * ctx.strength,
				Lifetime = NumberRange.new(0.9, 1.4),
				Speed = NumberRange.new(1.5, 2.5),
				SpreadAngle = Vector2.new(25, 25),
				EmissionDirection = Enum.NormalId.Top,
				Acceleration = Vector3.new(0, 1, 0),
				Drag = 0.6,
				Rotation = NumberRange.new(0, 360),
				RotSpeed = NumberRange.new(-200, 200),
				Size = popSize(0.22, 0.2),
				Squash = NumberSequence.new(0.5),
			})
		)
	end
	if ctx.full then
		table.insert(
			list,
			emitter(base, {
				Name = "Embers",
				Texture = Ui.Textures.ParticleStar,
				Color = ColorSequence.new(Color3.fromRGB(255, 220, 120), Color3.fromRGB(255, 110, 30)),
				LightEmission = 1,
				Rate = 5 * ctx.strength,
				Lifetime = NumberRange.new(0.8, 1.3),
				Speed = NumberRange.new(3, 6),
				SpreadAngle = Vector2.new(20, 20),
				Shape = Enum.ParticleEmitterShape.Box,
				ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume,
				EmissionDirection = Enum.NormalId.Top,
				Drag = 1,
				Size = popSize(0.25),
			})
		)
	end
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 120, 40)
	light.Range = 10
	light.Shadows = false
	light.Parent = centre
	table.insert(list, light)
	return {
		step = function(c, _dt, clock)
			setEnabled(list, c.near)
			base.CFrame = feet(c, 0.2)
			centre.CFrame = CFrame.new(c.root.Position)
			for i, attachment in orbits do
				local angle = clock * 3 + i * math.pi
				attachment.Position = Vector3.new(math.cos(angle) * 1.5, -1.6 + ((clock * 0.8 + i * 0.5) % 1) * 1.2, math.sin(angle) * 1.5)
			end
			-- a lively fire: two waves and a little noise
			light.Brightness = 1.3 + 0.35 * math.sin(clock * 11) + 0.25 * math.sin(clock * 17.3) + math.random() * 0.15
		end,
		destroy = function() end,
	}
end

----------------------------------------------------------------------------------------------------------------------
-- Lemon Sparks (Rare): yellow sparks crackle all over you and three voxel lemon slices circle your waist, spinning and
-- leaving a little zest of glitter.

local LEMON_RIND = Color3.fromRGB(255, 212, 40)
local LEMON_FLESH = Color3.fromRGB(255, 240, 150)

type Slice = { parts: { { part: BasePart, offset: CFrame } }, rind: BasePart }

local function lemonSlice(ctx: Context): Slice
	local slice: Slice = { parts = {}, rind = nil :: any }
	local function add(size: Vector3, color: Color3, offset: CFrame, shape: Enum.PartType?)
		local part = anchored("Lemon", size, ctx.folder)
		part.Shape = shape or Enum.PartType.Block
		part.Color = color
		part.Material = Enum.Material.SmoothPlastic
		table.insert(slice.parts, { part = part, offset = offset })
		return part
	end
	-- cylinders lie along X: the slice's face looks along X
	slice.rind = add(Vector3.new(0.16, 1.05, 1.05), LEMON_RIND, CFrame.identity, Enum.PartType.Cylinder)
	add(Vector3.new(0.18, 0.86, 0.86), LEMON_FLESH, CFrame.identity, Enum.PartType.Cylinder)
	for k = 0, 2 do
		add(Vector3.new(0.2, 0.06, 0.8), Color3.new(1, 1, 1), CFrame.Angles(k * math.pi / 3, 0, 0))
	end
	add(Vector3.new(0.21, 0.16, 0.16), Color3.new(1, 1, 1), CFrame.identity, Enum.PartType.Cylinder)
	return slice
end

local function lemonSparks(ctx: Context): Built
	local body = follower(ctx, "LemonBody", Vector3.new(2.6, 4.4, 2.6))
	local list = {}
	table.insert(
		list,
		emitter(body, {
			Name = "LemonSparks",
			Texture = Ui.Textures.ParticleStar,
			Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(255, 232, 60)),
			LightEmission = 1,
			Rate = (if ctx.full then 12 else 5) * ctx.strength,
			Lifetime = NumberRange.new(0.2, 0.4),
			Speed = NumberRange.new(3, 6),
			SpreadAngle = Vector2.new(180, 180),
			Drag = 4,
			Shape = Enum.ParticleEmitterShape.Box,
			ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume,
			Rotation = NumberRange.new(0, 360),
			Size = popSize(0.45, 0.15),
		})
	)
	local slices = {}
	for i = 1, 3 do
		local slice = lemonSlice(ctx)
		slices[i] = slice
		if ctx.full then
			table.insert(
				list,
				emitter(slice.rind, {
					Name = "Zest",
					Texture = Ui.Textures.ParticleStar,
					Color = ColorSequence.new(LEMON_FLESH, LEMON_RIND),
					LightEmission = 1,
					Rate = 5,
					Lifetime = NumberRange.new(0.4, 0.7),
					Speed = NumberRange.new(0, 0.4),
					Rotation = NumberRange.new(0, 360),
					Size = popSize(0.22),
				})
			)
		end
	end
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 230, 90)
	light.Brightness = 1.2
	light.Range = 9
	light.Shadows = false
	light.Parent = body
	table.insert(list, light)
	return {
		step = function(c, _dt, clock)
			setEnabled(list, c.near)
			local position = c.root.Position
			body.CFrame = CFrame.new(position - Vector3.new(0, 0.3, 0))
			for i, slice in slices do
				local angle = clock * 1.6 + (i - 1) * math.pi * 2 / 3
				local at = position + Vector3.new(math.cos(angle) * 2.3, 0.2 + 0.25 * math.sin(clock * 2 + i), math.sin(angle) * 2.3)
				-- the face looks out from you, tilted up a little, and the slice rolls
				local cframe = CFrame.new(at) * CFrame.Angles(0, -angle, 0) * CFrame.Angles(0, 0, 0.45) * CFrame.Angles(clock * 2.5 + i, 0, 0)
				for _, entry in slice.parts do
					entry.part.CFrame = cframe * entry.offset
				end
			end
		end,
		destroy = function() end,
	}
end

----------------------------------------------------------------------------------------------------------------------
-- Ice Storm (Epic): snowflakes whirl around you in three rising spirals with frosty glitter, a frost patch on the
-- ground under you, icy footprints behind you while you walk, and a cold blue light.

local ICE = Color3.fromRGB(170, 225, 255)
local ICE_DEEP = Color3.fromRGB(110, 190, 255)
local FOOTPRINT_EVERY = 0.3
local FOOTPRINT_MAX = 14

local function iceStorm(ctx: Context): Built
	local centre = follower(ctx, "IceCentre", Vector3.one * 0.2)
	local body = follower(ctx, "IceBody", Vector3.new(3.2, 4.6, 3.2))
	local list = {}
	local spirals = {}
	for i = 1, 3 do
		local attachment = Instance.new("Attachment")
		attachment.Parent = centre
		spirals[i] = attachment
		table.insert(
			list,
			emitter(attachment, {
				Name = "Snow",
				-- (Ui.Textures.SnowFlake / SnowCrystal / Sparkle did not load on 2026-12-17: the star texture instead)
				Texture = Ui.Textures.ParticleStar,
				Color = ColorSequence.new(ICE, ICE_DEEP),
				LightEmission = 1,
				Rate = (if ctx.full then 18 else 7) * ctx.strength,
				Lifetime = NumberRange.new(0.9, 1.3),
				Speed = NumberRange.new(0.2, 0.6),
				SpreadAngle = Vector2.new(180, 180),
				Drag = 2,
				Rotation = NumberRange.new(0, 360),
				RotSpeed = NumberRange.new(-120, 120),
				Size = NumberSequence.new({
					NumberSequenceKeypoint.new(0, 0.85),
					NumberSequenceKeypoint.new(1, 0),
				}),
			})
		)
		-- a pale icy mist along each spiral, so the whirl reads on a bright floor too
		table.insert(
			list,
			emitter(attachment, {
				Name = "IceMist",
				Texture = Ui.Textures.Soft,
				Color = ColorSequence.new(ICE_DEEP),
				LightEmission = 0.6,
				Rate = (if ctx.full then 10 else 4) * ctx.strength,
				Lifetime = NumberRange.new(0.6, 0.9),
				Speed = NumberRange.new(0, 0.2),
				Size = NumberSequence.new(0.9, 0.2),
				Transparency = NumberSequence.new(0.45, 1),
			})
		)
	end
	if ctx.full then
		table.insert(
			list,
			emitter(body, {
				Name = "Frost",
				Texture = Ui.Textures.ParticleStar,
				Color = ColorSequence.new(Color3.new(1, 1, 1), ICE),
				LightEmission = 0.8,
				Rate = 5 * ctx.strength,
				Lifetime = NumberRange.new(1, 1.6),
				Speed = NumberRange.new(0, 0.5),
				Acceleration = Vector3.new(0, -1.5, 0),
				Shape = Enum.ParticleEmitterShape.Box,
				ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume,
				Rotation = NumberRange.new(0, 360),
				RotSpeed = NumberRange.new(-60, 60),
				Size = popSize(0.35),
			})
		)
	end
	local patch, patchDecal = floorDecal(ctx, "IcePatch", 5.6, Ui.Textures.Soft, ICE)
	local rim, rimDecal = floorDecal(ctx, "IceRim", 4.6, Ui.Textures.Ring, ICE_DEEP)
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(140, 200, 255)
	light.Brightness = 1.3
	light.Range = 10
	light.Shadows = false
	light.Parent = centre
	table.insert(list, light)

	local prints: { Part } = {}
	local printAt = 0
	local left = false
	return {
		floor = false, -- (its own frost patch instead of the rarity glow)
		step = function(c, _dt, clock)
			setEnabled(list, c.near)
			local position = c.root.Position
			centre.CFrame = CFrame.new(position)
			body.CFrame = CFrame.new(position - Vector3.new(0, 0.3, 0))
			for i, attachment in spirals do
				local angle = clock * 2.4 + (i - 1) * math.pi * 2 / 3
				local rise = ((clock * 0.7 + (i - 1) / 3) % 1)
				attachment.Position = Vector3.new(math.cos(angle) * 2.1, -1.9 + rise * 3.8, math.sin(angle) * 2.1)
			end
			patch.CFrame = feet(c, 0.04)
			patchDecal.Transparency = 0.6 + 0.06 * math.sin(clock * 1.7)
			rim.CFrame = feet(c, 0.05) * CFrame.Angles(0, clock * 0.4, 0)
			rimDecal.Transparency = 0.55
			-- icy footprints, left and right, along the way you walk
			if c.near and c.speed > 3 and clock >= printAt and #prints < FOOTPRINT_MAX then
				printAt = clock + FOOTPRINT_EVERY
				left = not left
				local look = c.root.CFrame.LookVector
				local flat = Vector3.new(look.X, 0, look.Z)
				if flat.Magnitude > 0.01 then
					flat = flat.Unit
					local side = flat:Cross(Vector3.yAxis) * (if left then -0.4 else 0.4)
					local at = Vector3.new(position.X, c.floorY + 0.03, position.Z) + side
					local mark = anchored("Footprint", Vector3.new(0.55, 0.04, 0.95), c.folder)
					mark.Material = Enum.Material.Ice
					mark.Color = Color3.fromRGB(215, 240, 255)
					mark.Transparency = 0.25
					mark.CFrame = CFrame.lookAt(at, at + flat)
					table.insert(prints, mark)
					TweenService:Create(mark, TweenInfo.new(2.4, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
						Transparency = 1,
					}):Play()
					task.delay(2.4, function()
						local index = table.find(prints, mark)
						if index then
							table.remove(prints, index)
						end
						mark:Destroy()
					end)
				end
			end
		end,
		destroy = function() end,
	}
end

----------------------------------------------------------------------------------------------------------------------
-- Thunder Mallet (Legendary): little purple electric arcs keep jumping across you with crackling sparks and a
-- flickering light; every few seconds a small lightning bolt strikes you, with a flash ring on the ground (no
-- screen flash: just you).

local VOLT = Color3.fromRGB(190, 150, 255)
local VOLT_CORE = Color3.fromRGB(235, 225, 255)

local function thunderMallet(ctx: Context): Built
	local centre = follower(ctx, "VoltCentre", Vector3.one * 0.2)
	local body = follower(ctx, "VoltBody", Vector3.new(2.6, 4.4, 2.6))
	local random = Random.new()
	local list = {}
	table.insert(
		list,
		emitter(body, {
			Name = "VoltSparks",
			Texture = Ui.Textures.ParticleStar,
			Color = ColorSequence.new(VOLT_CORE, VOLT),
			LightEmission = 1,
			Rate = (if ctx.full then 8 else 3) * ctx.strength,
			Lifetime = NumberRange.new(0.2, 0.45),
			Speed = NumberRange.new(4, 8),
			SpreadAngle = Vector2.new(180, 180),
			Drag = 5,
			Shape = Enum.ParticleEmitterShape.Box,
			ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume,
			Rotation = NumberRange.new(0, 360),
			Size = popSize(0.4, 0.1),
		})
	)
	local strikeBurst = emitter(centre, {
		Name = "StrikeStars",
		Texture = Ui.Textures.ParticleStar,
		Color = ColorSequence.new(VOLT_CORE, VOLT),
		LightEmission = 1,
		Rate = 0,
		Lifetime = NumberRange.new(0.4, 0.7),
		Speed = NumberRange.new(8, 14),
		SpreadAngle = Vector2.new(80, 80),
		EmissionDirection = Enum.NormalId.Top,
		Acceleration = Vector3.new(0, -20, 0),
		Rotation = NumberRange.new(0, 360),
		Size = popSize(0.6, 0.15),
	})
	local light = Instance.new("PointLight")
	light.Color = VOLT
	light.Range = 11
	light.Shadows = false
	light.Parent = centre
	table.insert(list, light)

	local arcAt = 0
	local strikeAt = os.clock() + random:NextNumber(2, 4)
	local flash = 0 -- the light's extra brightness, fading
	return {
		step = function(c, dt, clock)
			setEnabled(list, c.near)
			local position = c.root.Position
			centre.CFrame = CFrame.new(position)
			body.CFrame = CFrame.new(position - Vector3.new(0, 0.3, 0))
			flash = math.max(0, flash - dt * 9)
			light.Brightness = 0.9 + flash
			if not c.near then
				return
			end
			-- an arc jumps across you
			if clock >= arcAt then
				arcAt = clock + (if c.full then random:NextNumber(0.07, 0.18) else random:NextNumber(0.25, 0.45))
				local middle = position + Vector3.new(0, 0.2, 0)
				local a = randomOnSphere(random)
				local b = (a + randomOnSphere(random) * 1.1).Unit
				local radius = random:NextNumber(1.3, 1.9)
				local color = if random:NextNumber() < 0.5 then VOLT else VOLT_CORE
				bolt(c.folder, middle + a * radius, middle + b * radius * random:NextNumber(0.9, 1.15), 5, 0.3, 0.08, color, 0.09)
				flash = math.max(flash, 1)
			end
			-- now and then a small lightning strikes you
			if clock >= strikeAt then
				strikeAt = clock + (if c.full then random:NextNumber(7, 11) else random:NextNumber(12, 18))
				local ground = Vector3.new(position.X, c.floorY + 0.1, position.Z)
				local sky = ground + Vector3.new(random:NextNumber(-3, 3), 14, random:NextNumber(-3, 3))
				bolt(c.folder, sky, ground, 9, 0.9, 0.22, VOLT_CORE, 0.12)
				bolt(c.folder, sky, ground, 7, 1.1, 0.12, VOLT, 0.18)
				task.delay(0.13, function()
					if c.folder.Parent then
						bolt(c.folder, sky, ground, 9, 0.9, 0.2, VOLT_CORE, 0.08) -- the second flicker
					end
				end)
				flash = 5
				strikeBurst:Emit(if c.full then 18 else 8)
				local ring, ringDecal = floorDecal(c, "StrikeRing", 1.5, Ui.Textures.Ring, VOLT)
				ring.CFrame = feet(c, 0.06)
				local info = TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
				TweenService:Create(ring, info, { Size = Vector3.new(8, 0.05, 8) }):Play()
				TweenService:Create(ringDecal, info, { Transparency = 1 }):Play()
				task.delay(0.5, function()
					ring:Destroy()
				end)
			end
		end,
		destroy = function() end,
	}
end

----------------------------------------------------------------------------------------------------------------------
-- Grandma's Rainbow (Mythic): a voxel rainbow ring circles you and a little golden halo floats over your head;
-- rainbow sparkles all around, a striped rainbow trail behind you when you walk, and every so often a pixel heart
-- floats up. The light slowly runs through the colours.

local RING_CUBES = 18
local HALO_CUBES = 12
local STRIPES = {
	Color3.fromRGB(255, 74, 90),
	Color3.fromRGB(255, 154, 42),
	Color3.fromRGB(255, 224, 74),
	Color3.fromRGB(90, 217, 74),
	Color3.fromRGB(74, 168, 255),
	Color3.fromRGB(180, 90, 255),
}

local function grandmasRainbow(ctx: Context): Built
	local body = follower(ctx, "RainbowBody", Vector3.new(3, 4.6, 3))
	local list = {}
	table.insert(
		list,
		emitter(body, {
			Name = "RainbowSparkles",
			Texture = Ui.Textures.ParticleStar,
			Color = RAINBOW,
			LightEmission = 1,
			Rate = (if ctx.full then 9 else 4) * ctx.strength,
			Lifetime = NumberRange.new(0.6, 1.1),
			Speed = NumberRange.new(0.5, 1.5),
			SpreadAngle = Vector2.new(180, 180),
			Acceleration = Vector3.new(0, 1.5, 0),
			Shape = Enum.ParticleEmitterShape.Box,
			ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume,
			Rotation = NumberRange.new(0, 360),
			RotSpeed = NumberRange.new(-90, 90),
			Size = popSize(0.4),
		})
	)
	local function cube(size: number): Part
		local part = anchored("RainbowCube", Vector3.one * size, ctx.folder)
		part.Material = Enum.Material.Neon
		return part
	end
	local ring = {}
	for i = 1, RING_CUBES do
		ring[i] = cube(0.3)
	end
	local halo = {}
	for i = 1, HALO_CUBES do
		local part = cube(0.17)
		part.Color = Color3.fromRGB(255, 236, 160)
		halo[i] = part
	end
	-- the trail: six stripes, one colour each, stacked behind your back
	local trails = {}
	for i, color in STRIPES do
		local y = -0.2 - (i - 1) * 0.24
		local a0 = Instance.new("Attachment")
		a0.Position = Vector3.new(0, y, 0.4)
		a0.Parent = ctx.root
		local a1 = Instance.new("Attachment")
		a1.Position = Vector3.new(0, y - 0.24, 0.4)
		a1.Parent = ctx.root
		local trail = Instance.new("Trail")
		trail.Attachment0 = a0
		trail.Attachment1 = a1
		trail.Color = ColorSequence.new(color)
		trail.Transparency = NumberSequence.new(0.15, 1)
		trail.Lifetime = 0.55
		trail.MinLength = 0.05
		trail.LightEmission = 0.5
		trail.LightInfluence = 0
		trail.Enabled = false
		trail.Parent = a0
		table.insert(trails, { trail = trail, a0 = a0, a1 = a1 })
	end
	local light = Instance.new("PointLight")
	light.Brightness = 1.4
	light.Range = 10
	light.Shadows = false
	light.Parent = body
	table.insert(list, light)

	local heartAt = os.clock() + 1
	return {
		hue = true, -- the rarity glow on the ground runs through the colours too
		step = function(c, _dt, clock)
			setEnabled(list, c.near)
			local position = c.root.Position
			body.CFrame = CFrame.new(position - Vector3.new(0, 0.3, 0))
			light.Color = Color3.fromHSV((clock * 0.12) % 1, 0.6, 1)
			-- the ring: tilted, turning, its colours running round
			local tilt = CFrame.new(position + Vector3.new(0, -0.2 + 0.15 * math.sin(clock * 1.8), 0))
				* CFrame.Angles(0.28, clock * 1.1, 0)
			for i, part in ring do
				local angle = (i - 1) / RING_CUBES * math.pi * 2
				part.CFrame = tilt * CFrame.new(math.cos(angle) * 2.2, 0, math.sin(angle) * 2.2) * CFrame.Angles(clock, clock * 1.3, 0)
				part.Color = Color3.fromHSV(((i - 1) / RING_CUBES + clock * 0.15) % 1, 0.7, 1)
			end
			local head = c.character:FindFirstChild("Head") :: BasePart?
			local top = if head then head.Position + Vector3.new(0, head.Size.Y / 2 + 0.45, 0) else position + Vector3.new(0, 2.6, 0)
			local spin = CFrame.new(top + Vector3.new(0, 0.06 * math.sin(clock * 2.5), 0)) * CFrame.Angles(0, clock * 0.8, 0)
			for i, part in halo do
				local angle = (i - 1) / HALO_CUBES * math.pi * 2
				part.CFrame = spin * CFrame.new(math.cos(angle) * 0.7, 0, math.sin(angle) * 0.7)
			end
			local walking = c.near and c.speed > 2
			for _, entry in trails do
				entry.trail.Enabled = walking
			end
			if c.near and clock >= heartAt then
				heartAt = clock + (if c.full then 1.4 else 3)
				local side = if math.random() < 0.5 then -1 else 1
				pixelHeart(position + Vector3.new(side * 1.1, 1.4, 0), Color3.fromHSV(math.random(), 0.55, 1), c.folder)
			end
		end,
		destroy = function()
			for _, entry in trails do
				entry.a0:Destroy()
				entry.a1:Destroy()
			end
		end,
	}
end

local BUILDERS: { [string]: (ctx: Context) -> Built } = {
	Morzsa = crumbShower,
	Buborek = oilBubbles,
	Goz = steamCloud,
	Lang = paprikaFlame,
	Citrom = lemonSparks,
	Jeg = iceStorm,
	Villam = thunderMallet,
	Szivarvany = grandmasRainbow,
}

----------------------------------------------------------------------------------------------------------------------
-- common layers

-- putting an aura on: a ring spreading on the ground in the rarity's colour + a puff of stars
local function burst(ctx: Context, id: string)
	local color = AuraConfig.Rarities[AuraConfig.List[id].Rarity].Color
	local floor = Vector3.new(ctx.root.Position.X, ctx.floorY + 0.06, ctx.root.Position.Z)
	local ring = anchored("AuraBurst", Vector3.new(2, 0.05, 2), fxFolder)
	ring.Transparency = 1
	ring.CFrame = CFrame.new(floor)
	local decal = Instance.new("Decal")
	decal.Face = Enum.NormalId.Top
	decal.Texture = Ui.Textures.Ring
	decal.Color3 = color
	decal.Parent = ring
	local info = TweenInfo.new(0.6, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	TweenService:Create(ring, info, { Size = Vector3.new(11, 0.05, 11) }):Play()
	TweenService:Create(decal, info, { Transparency = 1 }):Play()
	local stars = Instance.new("ParticleEmitter")
	stars.Texture = Ui.Textures.ParticleStar
	stars.Color = ColorSequence.new(Color3.new(1, 1, 1), color)
	stars.LightEmission = 1
	stars.LightInfluence = 0
	stars.Rate = 0
	stars.SpreadAngle = Vector2.new(70, 70)
	stars.EmissionDirection = Enum.NormalId.Top
	stars.Speed = NumberRange.new(6, 12)
	stars.Acceleration = Vector3.new(0, -14, 0)
	stars.Lifetime = NumberRange.new(0.5, 0.9)
	stars.Rotation = NumberRange.new(0, 360)
	stars.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(0.2, 0.7),
		NumberSequenceKeypoint.new(1, 0),
	})
	stars.Parent = ring
	stars:Emit(if ctx.full then 20 else 8)
	task.delay(1, function()
		ring:Destroy()
	end)
end

-- Lv5: a thin gold ring on the ground under you, slowly breathing
local function makeRing(): Part
	local ring = anchored("AuraMaxRing", Vector3.new(5, 0.05, 5), fxFolder)
	ring.Transparency = 1
	local decal = Instance.new("Decal")
	decal.Name = "Ring"
	decal.Face = Enum.NormalId.Top
	decal.Texture = Ui.Textures.Ring
	decal.Color3 = GOLD
	decal.Parent = ring
	return ring
end

local function floorUnder(ctx: Context): number
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { ctx.character, fxFolder }
	params.RespectCanCollide = true
	local hit = workspace:Raycast(ctx.root.Position, Vector3.new(0, -12, 0), params)
	if hit then
		return hit.Position.Y
	end
	local humanoid = ctx.character:FindFirstChildOfClass("Humanoid")
	return ctx.root.Position.Y - ctx.root.Size.Y / 2 - (if humanoid then humanoid.HipHeight else 2)
end

local function clear(player: Player)
	local current = active[player]
	if current then
		current.built.destroy()
		current.ctx.folder:Destroy()
		if current.ring then
			current.ring:Destroy()
		end
		active[player] = nil
	end
end

local function start(player: Player, character: Model, root: BasePart, id: string, level: number): Active
	local own = player == Players.LocalPlayer
	local folder = Instance.new("Folder")
	folder.Name = `Aura_{player.UserId}`
	folder.Parent = fxFolder
	local ctx: Context = {
		player = player,
		character = character,
		root = root,
		folder = folder,
		level = level,
		strength = 1 + (level - 1) * 0.25,
		own = own,
		full = own and not State.settings().lowMode,
		floorY = 0,
		near = true,
		speed = 0,
	}
	ctx.floorY = floorUnder(ctx)
	local builder = BUILDERS[id]
	local built = if builder then builder(ctx) else placeholder(ctx, id)
	local rarity = AuraConfig.Rarities[AuraConfig.List[id].Rarity]
	local glow: Decal? = nil
	if rarity.Order >= 2 and built.floor ~= false then
		local part = anchored("AuraGlow", Vector3.new(5, 0.05, 5), folder)
		part.Transparency = 1
		local decal = Instance.new("Decal")
		decal.Face = Enum.NormalId.Top
		decal.Texture = Ui.Textures.Soft
		decal.Color3 = rarity.Color
		decal.Transparency = 0.7
		decal.Parent = part
		glow = decal
	end
	return {
		glow = glow,
		id = id,
		level = level,
		character = character,
		ctx = ctx,
		built = built,
		ring = if level >= AuraConfig.MaxLevel and ctx.full then makeRing() else nil,
		floorAt = os.clock(),
		lastPosition = root.Position,
	}
end

local function update(dt: number)
	local settings = State.settings()
	local clock = os.clock()
	local cameraPosition = camera.CFrame.Position
	for _, player in Players:GetPlayers() do
		local own = player == Players.LocalPlayer
		-- Settings: Visual Effects off → nobody's aura; Low Mode → only your own
		local id = player:GetAttribute("Aura")
		local wear = settings.effects and (own or not settings.lowMode)
		local level = player:GetAttribute("AuraLevel")
		level = if typeof(level) == "number" then math.clamp(level, 1, AuraConfig.MaxLevel) else 1
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		local current = active[player]

		if type(id) ~= "string" or not AuraConfig.List[id] or not wear or not root then
			if current then
				clear(player)
			end
			lastId[player] = if type(id) == "string" then id else ""
			continue
		end
		if not current or current.id ~= id or current.level ~= level or current.character ~= character or not root.Parent then
			local changed = lastId[player] ~= nil and lastId[player] ~= id
			clear(player)
			current = start(player, character :: Model, root :: BasePart, id, level)
			active[player] = current
			if changed and current.ctx.near then
				burst(current.ctx, id)
			end
		end
		lastId[player] = id

		local ctx = current.ctx
		local position = root.Position
		local moved = position - current.lastPosition
		current.lastPosition = position
		ctx.speed = if dt > 0 then Vector3.new(moved.X, 0, moved.Z).Magnitude / dt else 0
		ctx.near = own or (position - cameraPosition).Magnitude <= FAR
		if clock - current.floorAt >= FLOOR_EVERY then
			current.floorAt = clock
			ctx.floorY = floorUnder(ctx)
		end
		-- far away: the loose parts are hidden (the builders switch their emitters off)
		local folderParent = if ctx.near then fxFolder else nil
		if ctx.folder.Parent ~= folderParent then
			ctx.folder.Parent = folderParent
		end
		if current.built.step then
			current.built.step(ctx, dt, clock)
		end
		if current.glow and ctx.near then
			local part = current.glow.Parent :: Part
			part.CFrame = CFrame.new(position.X, ctx.floorY + 0.04, position.Z)
			current.glow.Transparency = 0.68 + 0.06 * math.sin(clock * 2)
			if current.built.hue then
				current.glow.Color3 = Color3.fromHSV((clock * 0.12) % 1, 0.6, 1)
			end
		end
		if current.ring then
			local pulse = math.sin(clock * 2.2)
			current.ring.CFrame = CFrame.new(position.X, ctx.floorY + 0.05, position.Z)
			current.ring.Size = Vector3.new(4.8 + pulse * 0.2, 0.05, 4.8 + pulse * 0.2)
			local decal = current.ring:FindFirstChild("Ring") :: Decal
			decal.Transparency = 0.35 + pulse * 0.1
		end
	end
end

local function onAnnounce(playerName: string, id: string)
	local aura = AuraConfig.List[id]
	if not aura then
		return
	end
	local rarity = AuraConfig.Rarities[aura.Rarity]
	Chat.announce(`✨ {playerName} got {aura.Name} ({rarity.Name} aura)!`, rarity.Color)
end

function AuraController.init()
	fxFolder = Instance.new("Folder")
	fxFolder.Name = "AuraFx"
	fxFolder.Parent = workspace
	RunService.Heartbeat:Connect(update)
	Players.PlayerRemoving:Connect(function(player)
		clear(player)
		lastId[player] = nil
	end)
	Remotes.AuraAnnounce.OnClientEvent:Connect(onAnnounce)
end

return AuraController
