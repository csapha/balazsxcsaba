-- GDD 10 "Random event" / Food Critic (CustomerService: a VIP guest with a crown, the model's "Critic" attribute):
--   - a spotlight follows the critic: a soft light beam from above, a pulsing purple glow on the ground, sparkles
--     around the crown (your own plot; other plots: the ground glow only)
--   - served ("CriticResult" = "happy"): a ★★★★★ rating pops up over the critic, with confetti and stars
--   - left hungry ("CriticResult" = "angry"): a little rain cloud follows the critic out
-- The time left is in the bottom-right event chip (no label over the critic: the guests have their bubbles).
-- Effects off: none of this. Low Mode: your own plot only, no beam / sparkles.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Ui = require(Shared:WaitForChild("Ui"))
local State = require(script.Parent.Parent:WaitForChild("UI"):WaitForChild("State"))

local POLL = 0.25
local NEAR = 120 -- other plots' critics: results only this close to the camera
local BEAM_HEIGHT = 18
local PURPLE = Config.Events.List.Critic.Color
local SPOT = Color3.fromRGB(255, 244, 214)
local LEMON = Color3.fromRGB(255, 226, 70)
local ORANGE = Color3.fromRGB(255, 160, 40)
local OUTLINE = Color3.fromRGB(70, 35, 10)
local CONFETTI = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 92, 120)),
	ColorSequenceKeypoint.new(0.25, Color3.fromRGB(255, 200, 60)),
	ColorSequenceKeypoint.new(0.5, Color3.fromRGB(90, 220, 120)),
	ColorSequenceKeypoint.new(0.75, Color3.fromRGB(80, 170, 255)),
	ColorSequenceKeypoint.new(1, Color3.fromRGB(200, 110, 255)),
})

type Rig = {
	model: Model,
	own: boolean,
	glow: Part,
	glowDecal: Decal,
	top: Part?, -- the beam's top (and the spot light)
	sparkles: ParticleEmitter?,
	result: string?,
	cloud: Part?,
	cloudUntil: number,
}

local CriticController = {}

local player = Players.LocalPlayer
local camera = workspace.CurrentCamera
local fxFolder: Folder
local rigs: { [Model]: Rig } = {}
local pollAt = 0

local function anchored(name: string, size: Vector3): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Transparency = 1
	part.Size = size
	part.Parent = fxFolder
	return part
end

local function floorUnder(model: Model): Vector3?
	local root = model:FindFirstChild("HumanoidRootPart") :: BasePart?
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	if not root then
		return nil
	end
	local down = root.Size.Y / 2 + (if humanoid then humanoid.HipHeight else 2)
	return root.Position - Vector3.new(0, down - 0.06, 0)
end

local function dropSpot(rig: Rig)
	if rig.top then
		rig.top:Destroy()
		rig.top = nil
	end
	if rig.sparkles then
		rig.sparkles:Destroy()
		rig.sparkles = nil
	end
end

local function makeRig(model: Model, own: boolean, low: boolean): Rig
	local glow = anchored("CriticGlow", Vector3.new(6.5, 0.05, 6.5))
	local decal = Instance.new("Decal")
	decal.Face = Enum.NormalId.Top
	decal.Texture = Ui.Textures.Soft
	decal.Color3 = PURPLE
	decal.Parent = glow
	local rig: Rig = {
		model = model,
		own = own,
		glow = glow,
		glowDecal = decal,
		cloudUntil = 0,
	}
	if own and not low then
		-- the spotlight: a soft beam from above onto the critic, and a real light on it
		local top = anchored("CriticSpot", Vector3.one * 0.2)
		local a0 = Instance.new("Attachment")
		a0.Parent = top
		local a1 = Instance.new("Attachment")
		a1.Parent = glow
		local beam = Instance.new("Beam")
		beam.Attachment0 = a0
		beam.Attachment1 = a1
		beam.FaceCamera = true
		beam.Width0 = 1.6
		beam.Width1 = 5.5
		beam.Color = ColorSequence.new(SPOT)
		beam.Transparency = NumberSequence.new(0.92, 0.72)
		beam.LightEmission = 1
		beam.LightInfluence = 0
		beam.Texture = Ui.Textures.Soft
		beam.TextureMode = Enum.TextureMode.Stretch
		beam.Segments = 1
		beam.Parent = top
		local light = Instance.new("SpotLight")
		light.Face = Enum.NormalId.Bottom
		light.Angle = 28
		light.Range = BEAM_HEIGHT + 6
		light.Brightness = 3
		light.Color = SPOT
		light.Shadows = false
		light.Parent = top
		rig.top = top
		local crown = model:FindFirstChild("HatBand")
		if crown and crown:IsA("BasePart") then
			rig.sparkles = Ui.sparkles(crown, LEMON, 6)
		end
	end
	return rig
end

local function removeRig(model: Model)
	local rig = rigs[model]
	if not rig then
		return
	end
	rigs[model] = nil
	dropSpot(rig)
	rig.glow:Destroy()
	if rig.cloud then
		rig.cloud:Destroy()
	end
end

-- served: the ★★★★★ rating + confetti
local function rating(model: Model)
	local head = model:FindFirstChild("Head") :: BasePart?
	if not head then
		return
	end
	local gui = Instance.new("BillboardGui")
	gui.Name = "CriticRating"
	gui.Adornee = head
	gui.Size = UDim2.fromOffset(200, 48)
	gui.StudsOffsetWorldSpace = Vector3.new(0, 3.2, 0)
	gui.MaxDistance = NEAR
	gui.LightInfluence = 0
	local scale = Instance.new("UIScale")
	scale.Scale = 0
	local text = Instance.new("TextLabel")
	text.AnchorPoint = Vector2.new(0.5, 0.5)
	text.Position = UDim2.fromScale(0.5, 0.5)
	text.Size = UDim2.fromScale(1, 1)
	text.BackgroundTransparency = 1
	text.Font = Enum.Font.FredokaOne
	text.Text = "★★★★★"
	text.TextScaled = true
	text.TextColor3 = Color3.new(1, 1, 1)
	scale.Parent = text
	local gradient = Instance.new("UIGradient")
	gradient.Color = ColorSequence.new(LEMON, ORANGE)
	gradient.Rotation = 90
	gradient.Parent = text
	local stroke = Instance.new("UIStroke")
	stroke.Color = OUTLINE
	stroke.Thickness = 3
	stroke.Parent = text
	text.Parent = gui
	gui.Parent = fxFolder
	TweenService:Create(scale, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
	TweenService:Create(gui, TweenInfo.new(1.9, Enum.EasingStyle.Sine), {
		StudsOffsetWorldSpace = Vector3.new(0, 4.6, 0),
	}):Play()
	task.delay(1.4, function()
		TweenService:Create(text, TweenInfo.new(0.5), { TextTransparency = 1 }):Play()
		TweenService:Create(stroke, TweenInfo.new(0.5), { Transparency = 1 }):Play()
	end)
	task.delay(2, function()
		gui:Destroy()
	end)

	local part = anchored("CriticConfetti", Vector3.one * 0.2)
	part.CFrame = CFrame.new(head.Position + Vector3.new(0, 1.5, 0))
	local confetti = Instance.new("ParticleEmitter")
	confetti.Texture = Ui.Textures.Soft
	confetti.Color = CONFETTI
	confetti.LightInfluence = 0
	confetti.LightEmission = 0.3
	confetti.Rate = 0
	confetti.SpreadAngle = Vector2.new(50, 50)
	confetti.EmissionDirection = Enum.NormalId.Top
	confetti.Speed = NumberRange.new(14, 22)
	confetti.Acceleration = Vector3.new(0, -26, 0)
	confetti.Drag = 1.5
	confetti.Lifetime = NumberRange.new(1, 1.5)
	confetti.Rotation = NumberRange.new(0, 360)
	confetti.RotSpeed = NumberRange.new(-300, 300)
	confetti.Size = NumberSequence.new(0.35)
	confetti.Squash = NumberSequence.new(-0.6)
	confetti.Parent = part
	confetti:Emit(36)
	local stars = Ui.sparkles(part, LEMON, 0)
	stars.Speed = NumberRange.new(6, 12)
	stars:Emit(12)
	task.delay(1.8, function()
		part:Destroy()
	end)
end

-- left hungry: a little rain cloud over the critic on the way out
local function rainCloud(rig: Rig)
	local cloud = anchored("CriticCloud", Vector3.new(2.6, 0.4, 1.6))
	local puffs = Instance.new("ParticleEmitter")
	puffs.Texture = Ui.Textures.Soft
	puffs.Color = ColorSequence.new(Color3.fromRGB(150, 150, 165), Color3.fromRGB(110, 110, 125))
	puffs.LightInfluence = 0.5
	puffs.Shape = Enum.ParticleEmitterShape.Box
	puffs.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	puffs.Rate = 14
	puffs.Lifetime = NumberRange.new(0.6, 0.9)
	puffs.Speed = NumberRange.new(0, 0.4)
	puffs.LockedToPart = true
	puffs.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.8),
		NumberSequenceKeypoint.new(0.5, 1.5),
		NumberSequenceKeypoint.new(1, 1.1),
	})
	puffs.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.3, 0.15),
		NumberSequenceKeypoint.new(1, 1),
	})
	puffs.Parent = cloud
	local drops = Instance.new("ParticleEmitter")
	drops.Texture = Ui.Textures.Soft
	drops.Color = ColorSequence.new(Color3.fromRGB(150, 200, 255))
	drops.LightInfluence = 0
	drops.Shape = Enum.ParticleEmitterShape.Box
	drops.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	drops.EmissionDirection = Enum.NormalId.Bottom
	drops.Orientation = Enum.ParticleOrientation.VelocityParallel
	drops.Rate = 18
	drops.Lifetime = NumberRange.new(0.25, 0.35)
	drops.Speed = NumberRange.new(9, 11)
	drops.Size = NumberSequence.new(0.12)
	drops.Squash = NumberSequence.new(2)
	drops.Transparency = NumberSequence.new(0.3, 0.6)
	drops.Parent = cloud
	rig.cloud = cloud
	rig.cloudUntil = os.clock() + 4
end

local function poll()
	local effects = State.settings().effects
	local low = State.settings().lowMode
	local plots = workspace:FindFirstChild("Plots")
	local seen = {}
	if effects and plots then
		for _, plot in plots:GetChildren() do
			local own = plot:GetAttribute("OwnerId") == player.UserId
			if low and not own then
				continue
			end
			local folder = plot:FindFirstChild("Customers")
			for _, model in if folder then folder:GetChildren() else {} do
				if not model:IsA("Model") or not model:GetAttribute("Critic") then
					continue
				end
				seen[model] = true
				local rig = rigs[model]
				if not rig then
					rig = makeRig(model, own, low)
					rigs[model] = rig
				end
				local result = model:GetAttribute("CriticResult")
				if type(result) == "string" and rig.result == nil then
					rig.result = result
					dropSpot(rig)
					local root = model:FindFirstChild("HumanoidRootPart") :: BasePart?
					local close = own or (root ~= nil and (root.Position - camera.CFrame.Position).Magnitude <= NEAR)
					if close then
						if result == "happy" then
							rating(model)
						else
							rainCloud(rig)
						end
					end
				end
			end
		end
	end
	for model in rigs do
		if not seen[model] then
			removeRig(model)
		end
	end
end

local function step()
	local clock = os.clock()
	if clock >= pollAt then
		pollAt = clock + POLL
		poll()
	end
	for model, rig in rigs do
		local floor = floorUnder(model)
		if not floor then
			continue
		end
		-- the glow fades out once the critic has had its say
		local pulse = math.sin(clock * 3.5)
		local size = 6.2 + pulse * 0.5
		rig.glow.Size = Vector3.new(size, 0.05, size)
		rig.glow.CFrame = CFrame.new(floor)
		rig.glowDecal.Transparency = if rig.result then 1 else 0.35 + 0.15 * pulse
		if rig.top then
			rig.top.CFrame = CFrame.new(floor + Vector3.new(0, BEAM_HEIGHT, 0))
		end
		if rig.cloud then
			if clock > rig.cloudUntil then
				rig.cloud:Destroy()
				rig.cloud = nil
			else
				local head = model:FindFirstChild("Head") :: BasePart?
				if head then
					rig.cloud.CFrame = CFrame.new(head.Position + Vector3.new(0, 2.6, 0))
				end
			end
		end
	end
end

function CriticController.init()
	fxFolder = Instance.new("Folder")
	fxFolder.Name = "CriticFx"
	fxFolder.Parent = workspace
	RunService.RenderStepped:Connect(step)
end

return CriticController
