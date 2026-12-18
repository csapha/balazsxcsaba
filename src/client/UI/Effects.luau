-- Full-screen reveal effects in the UI Kit style (GDD 10):
--   rebirth (white flash + big "x3 MONEY!"), egg reveal (shaking egg → burst → pet card), aura roll (a reel that stops on the result).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Vide = require(ReplicatedStorage.Packages.Vide)
local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local PetModel = require(Shared.PetModel)
local Ui = require(Shared.Ui)
local VoxelModel = require(Shared.VoxelModel)
local WorldSfx = require(script.Parent.WorldSfx)
local Kit = require(script.Parent.Kit)
local PetsWindow = require(script.Parent.PetsWindow)
local Theme = require(script.Parent.Theme)

local create = Vide.create
local C = Theme.Colors

local Effects = {}

-- Builds Kit elements inside a Vide root; the root is destroyed together with the overlay.
local roots: { [ScreenGui]: { () -> () } } = {}
local function build(gui: ScreenGui, fn: () -> ())
	table.insert(roots[gui], (Vide.root(fn)))
end

local function overlay(playerGui: Instance, name: string, dim: number?): (ScreenGui, Frame, () -> ())
	local gui = Instance.new("ScreenGui")
	gui.Name = name
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 40
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	roots[gui] = {}
	local stage: Frame
	build(gui, function()
		create "Frame" {
			Name = "Dim",
			Size = UDim2.fromScale(1, 1),
			BackgroundColor3 = Color3.new(0, 0, 0),
			BackgroundTransparency = dim or 1,
			BorderSizePixel = 0,
			Parent = gui,
		}
		-- a fixed 1000×700 stage in the middle, scaled with the screen like the HUD
		stage = create "Frame" {
			Name = "Stage",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(1000, 700),
			BackgroundTransparency = 1,
			Parent = gui,
			Kit.scale(),
		} :: Frame
	end)
	gui.Parent = playerGui
	return gui, stage, function()
		for _, destroy in roots[gui] do
			destroy()
		end
		roots[gui] = nil
		gui:Destroy()
	end
end

local function spin(instance: GuiObject, seconds: number)
	TweenService:Create(instance, TweenInfo.new(seconds, Enum.EasingStyle.Linear, Enum.EasingDirection.InOut, -1), {
		Rotation = 360,
	}):Play()
end

local function sunburst(parent: Instance, color: Color3, size: number): ImageLabel
	local rays = Instance.new("ImageLabel")
	rays.Name = "Sunburst"
	rays.AnchorPoint = Vector2.new(0.5, 0.5)
	rays.Position = UDim2.fromScale(0.5, 0.46)
	rays.Size = UDim2.fromOffset(size, size)
	rays.BackgroundTransparency = 1
	rays.Image = Ui.Textures.Sunburst
	rays.ImageColor3 = color
	rays.ImageTransparency = 0.45
	rays.Parent = parent
	spin(rays, 14)
	return rays
end

local function popIn(instance: GuiObject, from: number?, to: number?, time: number?): UIScale
	local scale = Instance.new("UIScale")
	scale.Scale = from or 0.3
	scale.Parent = instance
	TweenService:Create(scale, TweenInfo.new(time or 0.45, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = to or 1 }):Play()
	return scale
end

local function fadeOut(root: Instance, time: number)
	local info = TweenInfo.new(time)
	for _, d in root:GetDescendants() do
		if d:IsA("TextLabel") then
			TweenService:Create(d, info, { TextTransparency = 1 }):Play()
		elseif d:IsA("ImageLabel") or d:IsA("ViewportFrame") then
			TweenService:Create(d, info, { ImageTransparency = 1 }):Play()
		elseif d:IsA("UIStroke") then
			TweenService:Create(d, info, { Transparency = 1 }):Play()
		end
		if d:IsA("GuiObject") and d.BackgroundTransparency < 1 then
			TweenService:Create(d, info, { BackgroundTransparency = 1 }):Play()
		end
	end
end

-- Rebirth: white flash + "REBIRTH #n!" + "xN MONEY!".
function Effects.rebirth(playerGui: Instance, rebirths: number, multiplier: number)
	local gui, stage, destroy = overlay(playerGui, "RebirthEffect")
	-- GDD 11.1: a big whoosh, then the bass drop and the choir "aaah" together
	WorldSfx.play2D("RebirthWhoosh")
	task.delay(0.12, function()
		WorldSfx.play2D("RebirthDrop")
		WorldSfx.play2D("RebirthChoir")
	end)
	local flash = Instance.new("Frame")
	flash.Size = UDim2.fromScale(1, 1)
	flash.BackgroundColor3 = C.White
	flash.BorderSizePixel = 0
	flash.ZIndex = 10
	flash.Parent = gui
	TweenService:Create(flash, TweenInfo.new(0.8), { BackgroundTransparency = 1 }):Play()

	sunburst(stage, Theme.Palettes.Green.top, 620)
	local title, subtitle
	build(gui, function()
		title = Kit.text {
			Text = `REBIRTH #{rebirths}!`,
			TextSize = 72,
			StrokeThickness = 5,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.4),
			Size = UDim2.fromOffset(800, 84),
			ZIndex = 3,
			Parent = stage,
		}
		subtitle = Kit.text {
			Text = `x{multiplier} MONEY!`,
			TextSize = 60,
			StrokeThickness = 5,
			StrokeColor = C.MoneyStroke,
			Gradient = ColorSequence.new(C.MoneyTop, C.MoneyBottom),
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.53),
			Size = UDim2.fromOffset(800, 70),
			ZIndex = 3,
			Parent = stage,
		}
	end)
	popIn(title, 0.3, 1, 0.5)
	task.delay(0.15, function()
		popIn(subtitle, 0.3, 1, 0.5)
		Kit.burst(stage, UDim2.fromScale(0.5, 0.5), C.Lemon, 16, 2.2)
	end)
	task.delay(2.4, function()
		fadeOut(gui, 0.5)
		task.delay(0.55, destroy)
	end)
end

-- Shop purchase (GDD 5): sunburst in the item's colour, the icon pops in, "THANK YOU!" + what you got, sparkles.
function Effects.purchase(playerGui: Instance, icon: string, title: string, message: string, color: string?)
	local gui, stage, destroy = overlay(playerGui, "PurchaseEffect", 0.55)
	local palette = Theme.Palettes[color or "Yellow"] or Theme.Palettes.Yellow
	WorldSfx.play2D("Purchase")
	sunburst(stage, palette.top, 560)

	local image = Instance.new("ImageLabel")
	image.Name = "Item"
	image.AnchorPoint = Vector2.new(0.5, 0.5)
	image.Position = UDim2.fromScale(0.5, 0.4)
	image.Size = UDim2.fromOffset(190, 190)
	image.BackgroundTransparency = 1
	image.Image = icon
	image.ScaleType = Enum.ScaleType.Fit
	image.Rotation = -8
	image.ZIndex = 3
	image.Parent = stage
	popIn(image, 0.2, 1, 0.55)
	TweenService:Create(image, TweenInfo.new(1.2, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), {
		Rotation = 8,
	}):Play()

	local heading, line
	build(gui, function()
		heading = Kit.text {
			Text = title,
			TextSize = 56,
			StrokeThickness = 5,
			Gradient = ColorSequence.new(palette.light, palette.top),
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.62),
			Size = UDim2.fromOffset(900, 64),
			ZIndex = 3,
			Parent = stage,
		}
		line = Kit.text {
			Text = message,
			TextSize = 36,
			StrokeThickness = 4,
			StrokeColor = C.MoneyStroke,
			Gradient = ColorSequence.new(C.MoneyTop, C.MoneyBottom),
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.72),
			Size = UDim2.fromOffset(900, 44),
			ZIndex = 3,
			Parent = stage,
		}
	end)
	popIn(heading, 0.3, 1, 0.5)
	task.delay(0.15, function()
		popIn(line, 0.3, 1, 0.45)
		Kit.burst(stage, UDim2.fromScale(0.5, 0.4), palette.light, 16, 2)
	end)
	task.delay(2.1, function()
		fadeOut(gui, 0.45)
		task.delay(0.5, destroy)
	end)
end

-- GDD 3.3: the first time an oven level is reached by a merge, "NEW OVEN DISCOVERED!" + its name, in the upper
-- part of the screen (no dim: the merge animation keeps playing in the world below it).
-- Several discoveries at once (e.g. Merge All) queue up: each banner waits until the one before it is gone.
local newOvenQueue: { { playerGui: Instance, level: number, name: string } } = {}
local newOvenShowing = false

local function showNewOven(playerGui: Instance, level: number, name: string, finished: () -> ())
	local gui, stage, destroy = overlay(playerGui, "NewOvenEffect")
	WorldSfx.play2D("OvenDiscover")
	local rays = sunburst(stage, C.Lemon, 420)
	rays.Position = UDim2.fromScale(0.5, 0.2)
	rays.ImageTransparency = 0.6
	popIn(rays, 0.2, 1, 0.5)

	local heading, line
	build(gui, function()
		heading = Kit.text {
			Text = "NEW OVEN DISCOVERED!",
			TextSize = 58,
			StrokeThickness = 5,
			Gradient = ColorSequence.new(Theme.Palettes.Yellow.light, Theme.Palettes.Yellow.bottom),
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.17),
			Size = UDim2.fromOffset(900, 66),
			ZIndex = 3,
			Parent = stage,
		}
		line = Kit.text {
			Text = `Lvl {level} · {name}`,
			TextSize = 36,
			StrokeThickness = 4,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.26),
			Size = UDim2.fromOffset(900, 44),
			ZIndex = 3,
			Parent = stage,
		}
	end)
	popIn(heading, 0.3, 1, 0.5)
	task.delay(0.12, function()
		popIn(line, 0.3, 1, 0.45)
		Kit.burst(stage, UDim2.fromScale(0.5, 0.2), C.Lemon, 14, 1.8)
	end)
	task.delay(2.3, function()
		fadeOut(gui, 0.45)
		task.delay(0.5, function()
			destroy()
			finished()
		end)
	end)
end

function Effects.newOven(playerGui: Instance, level: number, name: string)
	for _, queued in newOvenQueue do
		if queued.level == level then
			return
		end
	end
	table.insert(newOvenQueue, { playerGui = playerGui, level = level, name = name })
	if newOvenShowing then
		return
	end
	newOvenShowing = true
	local function nextOne()
		local item = table.remove(newOvenQueue, 1)
		if not item then
			newOvenShowing = false
			return
		end
		showNewOven(item.playerGui, item.level, item.name, function()
			task.delay(0.15, nextOne)
		end)
	end
	nextOne()
end

-- The reveal's egg is the egg's own 3D model from the plaza, openable: Config.VoxelModels "<egg>_Open" has the same
-- voxels, hollow, with the top half a separate part ("Top") cut along a zigzag break line. It sits in a ViewportFrame
-- over the whole stage, so the top half can fly anywhere. While that model has not loaded: an outlined oval in the
-- egg's colour. The models start loading as soon as this module is required.
local EGG_HEIGHT = 380 -- the egg's height on the 1000 × 700 stage
local STAGE_HEIGHT = 700
local EGG_VIEW = Vector3.new(0.3, 0.22, -1).Unit -- front-right, a little from above (a model's front is -Z)
local EGG_FOV = 20

local openEggs = {}
for _, info in Config.Pets.Eggs do
	table.insert(openEggs, info.Model .. "_Open")
end
table.insert(openEggs, Config.Pets.RobuxEgg.Model .. "_Open")
VoxelModel.preload(openEggs)

local function round(instance: GuiObject)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.5, 0)
	corner.Parent = instance
end

-- The openable egg in a stage-sized viewport, its foot at the origin; returns the viewport, the bottom half (the
-- model's root) and the top half.
local function eggView(name: string): (ViewportFrame, BasePart, BasePart?)
	local viewport = Instance.new("ViewportFrame")
	viewport.Name = "EggView"
	viewport.Size = UDim2.fromScale(1, 1)
	viewport.BackgroundTransparency = 1
	viewport.Ambient = Color3.fromRGB(200, 200, 200)
	viewport.LightColor = Color3.new(1, 1, 1)
	viewport.LightDirection = Vector3.new(-0.4, -1, 0.6)
	viewport.ZIndex = 1
	local size = VoxelModel.size(name) :: Vector3
	-- create() puts the model's foot centre on the given CFrame
	local root = VoxelModel.create(name, CFrame.identity)
	root.Parent = viewport
	local camera = Instance.new("Camera")
	camera.FieldOfView = EGG_FOV -- vertical
	local centre = Vector3.new(0, size.Y / 2, 0)
	local distance = size.Y * STAGE_HEIGHT / EGG_HEIGHT / 2 / math.tan(math.rad(EGG_FOV / 2))
	camera.CFrame = CFrame.lookAt(centre + EGG_VIEW * distance, centre)
	camera.Parent = viewport
	viewport.CurrentCamera = camera
	return viewport, root, root:FindFirstChild("Top") :: BasePart?
end

-- The fallback: an outlined oval with two shine spots.
local function eggOval(color: Color3): Frame
	local oval = Instance.new("Frame")
	oval.Name = "EggOval"
	oval.AnchorPoint = Vector2.new(0.5, 0.5)
	oval.Position = UDim2.fromScale(0.5, 0.5)
	oval.Size = UDim2.fromOffset(EGG_HEIGHT * 0.78, EGG_HEIGHT)
	oval.BackgroundColor3 = color
	oval.ZIndex = 1
	round(oval)
	local stroke = Instance.new("UIStroke")
	stroke.Color = C.Ink
	stroke.Thickness = 6
	stroke.Parent = oval
	local shade = Instance.new("UIGradient")
	shade.Rotation = 90
	shade.Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(150, 150, 150))
	shade.Parent = oval
	for _, spot in { { 0.3, 0.26, 44 }, { 0.68, 0.64, 30 } } do
		local shine = Instance.new("Frame")
		shine.AnchorPoint = Vector2.new(0.5, 0.5)
		shine.Position = UDim2.fromScale(spot[1], spot[2])
		shine.Size = UDim2.fromOffset(spot[3], spot[3])
		shine.BackgroundColor3 = Color3.new(1, 1, 1)
		shine.BackgroundTransparency = 0.55
		round(shine)
		shine.Parent = oval
	end
	return oval
end

-- A soft round light (Ui.Textures.Soft) at the egg's centre.
local function eggLight(name: string, color: Color3, size: number, zIndex: number): ImageLabel
	local light = Instance.new("ImageLabel")
	light.Name = name
	light.AnchorPoint = Vector2.new(0.5, 0.5)
	light.Position = UDim2.fromScale(0.5, 0.5)
	light.Size = UDim2.fromOffset(size, size)
	light.BackgroundTransparency = 1
	light.Image = Ui.Textures.Soft
	light.ImageColor3 = color
	light.ImageTransparency = 1
	light.ZIndex = zIndex
	return light
end

-- The shiver of a trembling egg at time t: three fast sines that never line up, so it looks irregular (-1..1 each).
local function shiver(t: number): (number, number, number)
	return math.sin(t * 71), math.sin(t * 83 + 1.3), math.sin(t * 59 + 2.1)
end

-- Egg reveal: the background dims, the egg trembles in pulses (a little stronger each time, the light inside it
-- growing), its top pops off and flies away, light bursts out and the pet card rises from the bottom half.
-- Several reveals (Fast Egg x3, Golden Egg x3 / x10) play one after another, not on top of each other.
local revealQueue: { () -> () } = {}
local revealing = false
local function nextReveal()
	local run = table.remove(revealQueue, 1)
	if not run then
		revealing = false
		return
	end
	revealing = true
	run()
end

-- eggIndex 0 = the Golden Egg (Robux). fast: shorter shake and card (Fast Egg gamepass, multi-open).
function Effects.eggReveal(playerGui: Instance, eggIndex: number, petId: string, fast: boolean?)
	table.insert(revealQueue, function()
		Effects.eggRevealNow(playerGui, eggIndex, petId, fast, nextReveal)
	end)
	if not revealing then
		nextReveal()
	end
end

-- true while egg reveals are playing or queued (PetFollowController holds back the new pet until they end)
function Effects.isRevealing(): boolean
	return revealing
end

function Effects.eggRevealNow(playerGui: Instance, eggIndex: number, petId: string, fast: boolean?, onDone: () -> ())
	local egg = if eggIndex == 0 then Config.Pets.RobuxEgg else Config.Pets.Eggs[eggIndex]
	local pet = Config.Pets.List[petId]
	if not egg or not pet then
		onDone()
		return
	end
	-- { seconds, strength }: short pauses between them; the last one does not calm down, the egg opens after it
	local pulses = if fast then { { 0.3, 0.8 } } else { { 0.3, 0.45 }, { 0.3, 0.7 }, { 0.5, 1 } }
	local hold = if fast then 0.9 else 2.2
	local rarity = Config.Pets.Rarities[pet.Rarity]
	local gui, stage, destroy = overlay(playerGui, "EggReveal")
	local dim = gui:FindFirstChild("Dim") :: Frame
	TweenService:Create(dim, TweenInfo.new(0.25), { BackgroundTransparency = 0.45 }):Play()

	local light = eggLight("Light", rarity.Color:Lerp(Color3.new(1, 1, 1), 0.4), EGG_HEIGHT * 1.5, 0)
	light.Parent = stage
	local openName = egg.Model .. "_Open"
	local view: GuiObject, root: BasePart?, top: BasePart?
	if VoxelModel.isLoaded(openName) then
		local viewport
		viewport, root, top = eggView(openName)
		view = viewport
	else
		view = eggOval(egg.Color)
	end
	view.Parent = stage
	popIn(view, 0.4, 1, if fast then 0.2 else 0.35)
	local flash = eggLight("Flash", Color3.new(1, 1, 1), EGG_HEIGHT * 1.8, 4)
	flash.Parent = stage

	-- every frame: the egg shivers about its foot by `shake` (0..1); the top half rides on it, `lift` studs higher
	local foot = if root then root.CFrame else CFrame.identity -- the root's place with the foot at the origin
	local topOnRoot = if root and top then root.CFrame:ToObjectSpace(top.CFrame) else CFrame.identity
	local shake, lift, clock = 0, 0, 0
	local connection = RunService.RenderStepped:Connect(function(dt)
		clock += dt
		local a, b, c = shiver(clock)
		if root then
			root.CFrame = CFrame.new(a * 0.06 * shake, 0, c * 0.06 * shake)
				* CFrame.Angles(math.rad(b * 3 * shake), 0, math.rad(a * 3 * shake))
				* foot
			if top then
				top.CFrame = root.CFrame * topOnRoot * CFrame.new(0, lift, 0)
			end
		else
			view.Rotation = b * 5 * shake
			view.Position = UDim2.new(0.5, a * 6 * shake, 0.5, c * 4 * shake)
		end
	end)

	task.spawn(function()
		task.wait(if fast then 0.15 else 0.35)
		for i, pulse in pulses do
			local seconds, strength = pulse[1], pulse[2]
			local last = i == #pulses
			WorldSfx.play2D("EggCrack", 0.9 + 0.08 * i)
			TweenService:Create(light, TweenInfo.new(seconds), { ImageTransparency = 1 - 0.75 * strength }):Play()
			local start = os.clock()
			while os.clock() - start < seconds do
				local p = (os.clock() - start) / seconds
				-- swells and calms within a pulse; the last one keeps shaking and lifts the lid a little
				shake = strength * (if last then math.min(1, p * 3) else math.sin(math.pi * p))
				lift = if last then 0.12 * p else 0
				task.wait()
			end
			if not last then
				shake = 0
				TweenService:Create(light, TweenInfo.new(0.16), { ImageTransparency = 1 - 0.4 * strength }):Play()
				task.wait(0.16)
			end
		end
		connection:Disconnect()
		if root then
			root.CFrame = foot -- upright again, so it sinks straight
		end

		-- it opens: a flash, the top half pops off spinning and falls away, the bottom half sinks
		WorldSfx.play2D("EggPop")
		if rarity.Announce then
			WorldSfx.play2D("EggRare")
		end
		flash.ImageTransparency = 0.1
		TweenService:Create(flash, TweenInfo.new(0.6), { ImageTransparency = 1 }):Play()
		TweenService:Create(light, TweenInfo.new(0.6), { ImageTransparency = 1 }):Play()
		if root then
			local bottom = root :: BasePart
			if top then
				local lid = top :: BasePart
				local from = lid.CFrame
				task.spawn(function()
					local t = 0
					while t < 0.8 and lid.Parent do
						t += task.wait()
						-- studs: up 14/s, sideways 3/s, gravity 22; a turn and a half per second
						local offset = Vector3.new(3 * t, 14 * t - 11 * t * t, 0)
						lid.CFrame = CFrame.new(offset) * from * CFrame.Angles(0, 0, -9 * t)
						lid.Transparency = math.clamp((t - 0.35) / 0.4, 0, 1)
					end
				end)
			end
			TweenService:Create(bottom, TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
				CFrame = CFrame.new(0, -1.2, 0) * bottom.CFrame,
				Transparency = 1,
			}):Play()
		else
			view:Destroy() -- the oval just bursts in the flash
		end

		sunburst(stage, rarity.Color, 620)
		Kit.burst(stage, UDim2.fromScale(0.5, 0.46), rarity.Color, 22, 2)
		local card
		local hasModel = PetModel.has(petId)
		build(gui, function()
			card = create "Frame" {
				Name = "PetCard",
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.6), -- rises out of the bottom half to 0.48
				Size = UDim2.fromOffset(300, 300),
				BackgroundTransparency = 1,
				ZIndex = 2,
				Parent = stage,
				-- the pet's 3D model when it has one (Shared.PetModel), otherwise the drawn avatar
				PetsWindow.portrait(petId, pet.Color, {
					AnchorPoint = Vector2.new(0.5, 0),
					Position = UDim2.new(0.5, 0, 0, if hasModel then 0 else 22),
					Size = if hasModel then UDim2.fromOffset(170, 170) else UDim2.fromOffset(140, 140),
					ZIndex = 3,
				}),
				Kit.text {
					Text = pet.Name,
					TextSize = 32,
					Position = UDim2.fromOffset(10, 172),
					Size = UDim2.new(1, -20, 0, 36),
					ZIndex = 3,
				},
				Kit.text {
					Text = string.upper(rarity.Name),
					TextSize = 22,
					TextColor3 = rarity.Color,
					Gradient = false,
					Position = UDim2.fromOffset(10, 210),
					Size = UDim2.new(1, -20, 0, 26),
					ZIndex = 3,
				},
				Kit.text {
					Text = PetsWindow.bonusText(petId, false),
					TextSize = 24,
					TextColor3 = C.Good,
					Gradient = false,
					Position = UDim2.fromOffset(10, 244),
					Size = UDim2.new(1, -20, 0, 28),
					ZIndex = 3,
				},
			}
		end)
		popIn(card, 0.3, 1, 0.45)
		TweenService:Create(card, TweenInfo.new(0.45, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
			Position = UDim2.fromScale(0.5, 0.48),
		}):Play()
		task.wait(hold)
		fadeOut(gui, 0.35)
		task.wait(0.4)
		destroy()
		onDone()
	end)
end

-- Aura roll: a reel of aura tiles races past a pointer, slows down and stops on the result (a rarer result spins
-- longer, darkens the screen and shakes); then the result pops in big in its rarity colour with "NEW!" / "Lv n!".
-- Tap anywhere to skip the spin (and again to close the reveal early).
local REEL_W, REEL_H = 860, 176
local TILE, GAP = 128, 14
local STEP = TILE + GAP
local REEL_TILES = 44
local REEL_WINNER = 38
local LOCKED_TINT = Color3.fromRGB(28, 26, 36)

local function pickAura(): string
	local total = 0
	for _, id in Config.Auras.Order do
		total += Config.Auras.List[id].Chance
	end
	local roll = math.random() * total
	for _, id in Config.Auras.Order do
		roll -= Config.Auras.List[id].Chance
		if roll <= 0 then
			return id
		end
	end
	return Config.Auras.Order[1]
end

-- one of the three rarest auras: the "almost!" tile right after the result
local function teaseAura(): string
	local order = Config.Auras.Order
	return order[#order - math.random(0, 2)]
end

local function auraImage(label: ImageLabel, id: string, color: Color3)
	local icon = Config.Auras.Icons[id]
	label.Image = icon or Ui.Textures.Sparkle
	label.ImageColor3 = if icon then C.White else color
	label.ScaleType = Enum.ScaleType.Fit
	label.BackgroundTransparency = 1
end

local function reelTile(id: string, index: number): Frame
	local aura = Config.Auras.List[id]
	local color = Config.Auras.Rarities[aura.Rarity].Color
	local tile = Instance.new("Frame")
	tile.Name = `Tile{index}`
	tile.Position = UDim2.fromOffset((index - 1) * STEP, (REEL_H - TILE) / 2)
	tile.Size = UDim2.fromOffset(TILE, TILE)
	tile.BackgroundColor3 = color:Lerp(Color3.new(0, 0, 0), 0.62)
	tile.BorderSizePixel = 0
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 14)
	corner.Parent = tile
	local stroke = Instance.new("UIStroke")
	stroke.Color = color
	stroke.Thickness = 3
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = tile
	local glow = Instance.new("ImageLabel")
	glow.Name = "Glow"
	glow.AnchorPoint = Vector2.new(0.5, 0.5)
	glow.Position = UDim2.fromScale(0.5, 0.42)
	glow.Size = UDim2.fromScale(1.1, 1.1)
	glow.BackgroundTransparency = 1
	glow.Image = Ui.Textures.Soft
	glow.ImageColor3 = color
	glow.ImageTransparency = 0.55
	glow.Parent = tile
	local image = Instance.new("ImageLabel")
	image.Name = "Icon"
	image.AnchorPoint = Vector2.new(0.5, 0.5)
	image.Position = UDim2.fromScale(0.5, 0.42)
	image.Size = UDim2.fromScale(0.62, 0.62)
	image.ZIndex = 2
	auraImage(image, id, color)
	image.Parent = tile
	return tile
end

function Effects.auraRoll(playerGui: Instance, id: string, level: number, isNew: boolean, onDone: (() -> ())?)
	local aura = Config.Auras.List[id]
	if not aura then
		if onDone then
			onDone()
		end
		return
	end
	local rarity = Config.Auras.Rarities[aura.Rarity]
	local rare = rarity.Order >= 4 -- Epic and up: longer, darker, shakier
	local gui, stage, destroy = overlay(playerGui, "AuraRoll", 0.45)
	local dim = gui:FindFirstChild("Dim") :: Frame

	local skipped = false
	local skip = Instance.new("TextButton")
	skip.Name = "Skip"
	skip.Size = UDim2.fromScale(1, 1)
	skip.BackgroundTransparency = 1
	skip.Text = ""
	skip.ZIndex = 50
	skip.Parent = gui
	skip.Activated:Connect(function()
		skipped = true
	end)

	-- the reel
	local reel = Instance.new("Frame")
	reel.Name = "Reel"
	reel.AnchorPoint = Vector2.new(0.5, 0.5)
	reel.Position = UDim2.fromScale(0.5, 0.46)
	reel.Size = UDim2.fromOffset(REEL_W, REEL_H)
	reel.BackgroundColor3 = C.Card
	reel.BackgroundTransparency = 0.15
	reel.ClipsDescendants = true
	reel.ZIndex = 2
	reel.Parent = stage
	local reelCorner = Instance.new("UICorner")
	reelCorner.CornerRadius = UDim.new(0, 18)
	reelCorner.Parent = reel
	local reelStroke = Instance.new("UIStroke")
	reelStroke.Color = C.CardLine
	reelStroke.Thickness = 4
	reelStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	reelStroke.Parent = reel
	local strip = Instance.new("Frame")
	strip.Name = "Strip"
	strip.BackgroundTransparency = 1
	strip.Size = UDim2.fromOffset(REEL_TILES * STEP, REEL_H)
	strip.ZIndex = 3
	strip.Parent = reel
	local tiles: { Frame } = {}
	for i = 1, REEL_TILES do
		local tileId = if i == REEL_WINNER
			then id
			elseif i == REEL_WINNER + 1 and math.random() < 0.6 then teaseAura()
			else pickAura()
		local tile = reelTile(tileId, i)
		tile.ZIndex = 3
		tile.Parent = strip
		tiles[i] = tile
	end

	-- the pointer: a line with a diamond at the top and the bottom
	local pointer = Instance.new("Frame")
	pointer.Name = "Pointer"
	pointer.AnchorPoint = Vector2.new(0.5, 0.5)
	pointer.Position = UDim2.fromScale(0.5, 0.46)
	pointer.Size = UDim2.fromOffset(6, REEL_H + 26)
	pointer.BackgroundColor3 = C.Lemon
	pointer.BackgroundTransparency = 0.2
	pointer.BorderSizePixel = 0
	pointer.ZIndex = 8
	pointer.Parent = stage
	local pointerScale = Instance.new("UIScale")
	pointerScale.Parent = pointer
	for _, y in { 0, 1 } do
		local diamond = Instance.new("Frame")
		diamond.AnchorPoint = Vector2.new(0.5, 0.5)
		diamond.Position = UDim2.fromScale(0.5, y)
		diamond.Size = UDim2.fromOffset(24, 24)
		diamond.Rotation = 45
		diamond.BackgroundColor3 = C.Lemon
		diamond.BorderSizePixel = 0
		diamond.ZIndex = 9
		diamond.Parent = pointer
		local outline = Instance.new("UIStroke")
		outline.Color = Color3.new(0, 0, 0)
		outline.Thickness = 3
		outline.Parent = diamond
	end

	local hint
	build(gui, function()
		hint = Kit.text {
			Text = "Tap to skip",
			TextSize = 20,
			TextColor3 = C.Muted,
			Gradient = false,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.68),
			Size = UDim2.fromOffset(300, 26),
			ZIndex = 3,
			Parent = stage,
		}
	end)

	task.spawn(function()
		local center = REEL_W / 2
		local startX = center - (2 * STEP + TILE / 2)
		local jitter = (math.random() - 0.5) * TILE * 0.7
		local endX = center - ((REEL_WINNER - 1) * STEP + TILE / 2) + jitter
		local duration = if rare then 5.6 else 4.2
		local power = if rare then 5 else 4 -- a higher power: a longer, more teasing slow end
		local elapsed = 0
		local lastTile = 0
		local tensed = false
		local drum: Sound? = nil
		WorldSfx.play2D("ReelStart")
		while true do
			local dt = RunService.Heartbeat:Wait()
			elapsed += dt
			local t = if skipped then 1 else math.min(1, elapsed / duration)
			local x = startX + (endX - startX) * (1 - (1 - t) ^ power)
			local shake = 0
			if rare and t > 0.62 and t < 1 then
				shake = (math.random() - 0.5) * 4 * (t - 0.62) / 0.38
				if not tensed then
					tensed = true
					drum = WorldSfx.play2D("Drumroll")
					TweenService:Create(dim, TweenInfo.new(0.8), { BackgroundTransparency = 0.15 }):Play()
					TweenService:Create(reelStroke, TweenInfo.new(0.8), { Color = rarity.Color }):Play()
				end
			end
			strip.Position = UDim2.fromOffset(math.round(x + shake), 0)
			local under = math.floor((center - x) / STEP) + 1
			if under ~= lastTile then
				lastTile = under
				if not skipped then
					WorldSfx.play2D("ReelTick")
				end
				pointerScale.Scale = 1.15
				TweenService:Create(pointerScale, TweenInfo.new(0.12), { Scale = 1 }):Play()
			end
			if t >= 1 then
				break
			end
		end
		skipped = false
		hint.Visible = false
		if drum then
			drum:Stop()
		end

		-- the stop: the winner tile grows, the rest dims
		local winner = tiles[REEL_WINNER]
		WorldSfx.play2D("ReelStop")
		if rare then
			WorldSfx.play2D("Cymbal")
		end
		for i, tile in tiles do
			if i ~= REEL_WINNER then
				TweenService:Create(tile, TweenInfo.new(0.25), { BackgroundTransparency = 0.7 }):Play()
			end
		end
		popIn(winner, 1, 1.12, 0.3)
		Kit.burst(reel, UDim2.fromOffset(winner.AbsolutePosition.X - reel.AbsolutePosition.X + TILE / 2, REEL_H / 2), rarity.Color, 10, 1)
		task.wait(if rare then 0.7 else 0.4)

		-- the reveal
		TweenService:Create(reel, TweenInfo.new(0.2), { Size = UDim2.fromOffset(REEL_W, 0), BackgroundTransparency = 1 }):Play()
		TweenService:Create(reelStroke, TweenInfo.new(0.2), { Transparency = 1 }):Play()
		pointer.Visible = false
		task.wait(0.15)
		reel.Visible = false

		local flash = Instance.new("Frame")
		flash.Size = UDim2.fromScale(1, 1)
		flash.BackgroundColor3 = rarity.Color:Lerp(C.White, 0.6)
		flash.BackgroundTransparency = if rare then 0.15 else 0.5
		flash.BorderSizePixel = 0
		flash.ZIndex = 20
		flash.Parent = gui
		TweenService:Create(flash, TweenInfo.new(0.5), { BackgroundTransparency = 1 }):Play()
		TweenService:Create(dim, TweenInfo.new(0.4), { BackgroundTransparency = 0.35 }):Play()

		local rays = sunburst(stage, rarity.Color, 560)
		rays.Position = UDim2.fromScale(0.5, 0.4)
		if rarity.Announce then
			local back = sunburst(stage, C.Lemon, 720)
			back.Position = UDim2.fromScale(0.5, 0.4)
			back.ImageTransparency = 0.7
			back.ZIndex = 0
			TweenService:Create(back, TweenInfo.new(20, Enum.EasingStyle.Linear, Enum.EasingDirection.InOut, -1), {
				Rotation = -360,
			}):Play()
		end
		local glow = Instance.new("ImageLabel")
		glow.AnchorPoint = Vector2.new(0.5, 0.5)
		glow.Position = UDim2.fromScale(0.5, 0.4)
		glow.Size = UDim2.fromOffset(340, 340)
		glow.BackgroundTransparency = 1
		glow.Image = Ui.Textures.Soft
		glow.ImageColor3 = rarity.Color
		glow.ImageTransparency = 0.35
		glow.ZIndex = 2
		glow.Parent = stage
		local big = Instance.new("ImageLabel")
		big.Name = "Aura"
		big.AnchorPoint = Vector2.new(0.5, 0.5)
		big.Position = UDim2.fromScale(0.5, 0.4)
		big.Size = UDim2.fromOffset(210, 210)
		big.ZIndex = 3
		auraImage(big, id, rarity.Color)
		big.Parent = stage
		popIn(big, 0.2, 1, 0.5)
		-- the big image floats gently while the reveal is up
		TweenService:Create(big, TweenInfo.new(1.1, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), {
			Position = UDim2.fromScale(0.5, 0.385),
		}):Play()

		build(gui, function()
			local name = Kit.text {
				Text = aura.Name,
				TextSize = 58,
				StrokeThickness = 5,
				TextColor3 = rarity.Color,
				Gradient = false,
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.63),
				Size = UDim2.fromOffset(800, 68),
				ZIndex = 4,
				Parent = stage,
			}
			local sub = Kit.text {
				Text = if isNew then `NEW! {string.upper(rarity.Name)}` else `Lvl {level}! {string.upper(rarity.Name)}`,
				TextSize = 30,
				TextColor3 = if isNew then C.Lemon else C.Good,
				Gradient = false,
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.715),
				Size = UDim2.fromOffset(600, 38),
				ZIndex = 4,
				Parent = stage,
			}
			popIn(name, 0.5, 1, 0.45)
			popIn(sub, 0.4, 1, 0.5)
		end)
		WorldSfx.play2D(if rarity.Announce then "AuraRare" elseif isNew then "AuraNew" else "AuraLevel")
		Kit.burst(stage, UDim2.fromScale(0.5, 0.4), rarity.Color, if rare then 24 else 16, if rare then 2.6 else 2)
		if rarity.Announce then
			-- a second wave and a short shake for Legendary / Mythic
			task.delay(0.35, function()
				Kit.burst(stage, UDim2.fromScale(0.5, 0.4), C.Lemon, 20, 3.2)
			end)
			task.spawn(function()
				for _ = 1, 10 do
					stage.Position = UDim2.new(0.5, math.random(-6, 6), 0.5, math.random(-6, 6))
					task.wait(0.03)
				end
				stage.Position = UDim2.fromScale(0.5, 0.5)
			end)
		end

		-- hold (a tap closes it after a short minimum)
		local hold = if rarity.Announce then 3 else 2.2
		local shown = 0
		while shown < hold and not (skipped and shown > 0.6) do
			shown += task.wait()
		end
		skip.Visible = false
		fadeOut(gui, 0.35)
		if onDone then
			onDone() -- the Auras window comes back while the reveal fades
		end
		task.wait(0.4)
		destroy()
	end)
end

return Effects
