-- Full-screen reveal effects in the UI Kit style (GDD 10):
--   rebirth (white flash + big "x3 MONEY!"), egg reveal (shaking egg → burst → pet card), aura roll (spinning names).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Vide = require(ReplicatedStorage.Packages.Vide)
local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local PetModel = require(Shared.PetModel)
local Ui = require(Shared.Ui)
local VoxelModel = require(Shared.VoxelModel)
local Audio = require(script.Parent.Audio)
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
	Audio.play("Victory")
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
		Audio.play("Coins")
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
	Audio.play("Victory")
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
		Audio.play("Coins")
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
	Audio.play("Discover")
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
			Text = `Lv {level} · {name}`,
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
			Audio.play("Tick")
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
		Audio.play(if rarity.Announce then "Golden" else "Chime")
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

-- Aura roll: names flicker faster → slower, then the result pops in its rarity colour with "NEW!" / "Lv n!".
function Effects.auraRoll(playerGui: Instance, id: string, level: number, isNew: boolean, onDone: (() -> ())?)
	local aura = Config.Auras.List[id]
	if not aura then
		if onDone then
			onDone()
		end
		return
	end
	local rarity = Config.Auras.Rarities[aura.Rarity]
	local gui, stage, destroy = overlay(playerGui, "AuraRoll")
	local label, sub
	build(gui, function()
		label = Kit.text {
			Text = "",
			TextSize = 64,
			StrokeThickness = 5,
			Gradient = false,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.44),
			Size = UDim2.fromOffset(800, 76),
			ZIndex = 3,
			Parent = stage,
		}
		sub = Kit.text {
			Text = "",
			TextSize = 32,
			Gradient = false,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.55),
			Size = UDim2.fromOffset(600, 40),
			ZIndex = 3,
			Parent = stage,
		}
	end)
	task.spawn(function()
		for i = 1, 14 do
			local other = Config.Auras.List[Config.Auras.Order[math.random(1, #Config.Auras.Order)]]
			label.Text = other.Name
			label.TextColor3 = Config.Auras.Rarities[other.Rarity].Color
			Audio.play("Tick")
			task.wait(0.04 + i * 0.012)
		end
		label.Text = aura.Name
		label.TextColor3 = rarity.Color
		sub.Text = if isNew then `NEW! ({rarity.Name})` else `Lv {level}! ({rarity.Name})`
		sub.TextColor3 = if isNew then C.Lemon else C.Good
		Audio.play(if rarity.Announce then "Golden" else "Ding")
		sunburst(stage, rarity.Color, 480)
		Kit.burst(stage, UDim2.fromScale(0.5, 0.46), rarity.Color, 16, 2)
		popIn(label, 0.6, 1.1, 0.4)
		popIn(sub, 0.4, 1, 0.4)
		task.wait(1.8)
		fadeOut(gui, 0.35)
		if onDone then
			onDone() -- the Auras window comes back while the reveal fades
		end
		task.wait(0.4)
		destroy()
	end)
end

return Effects
