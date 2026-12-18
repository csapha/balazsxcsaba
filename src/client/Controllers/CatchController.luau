-- Config.Play.Catch: the hopping shiny schnitzel (CatchService) gets a glow and a bouncing "Catch it!" marker on
-- your own plot, with a sound when it pops out. Catching it (Remotes.Caught) bursts into sparkles with a
-- "CAUGHT!" pop above your head.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Debris = game:GetService("Debris")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Ui = require(ReplicatedStorage.Shared.Ui)
local WorldSfx = require(script.Parent.Parent:WaitForChild("UI"):WaitForChild("WorldSfx"))

local CatchController = {}

local player = Players.LocalPlayer

local function rarityColor(index: number): Color3
	local rarity = Config.Rarities.List[index]
	return if rarity then rarity.Color else Color3.new(1, 1, 1)
end

local function marker(part: BasePart, color: Color3)
	local highlight = Instance.new("Highlight")
	highlight.FillColor = color
	highlight.FillTransparency = 0.55
	highlight.OutlineColor = Color3.new(1, 1, 1)
	highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
	highlight.Parent = part

	local gui = Instance.new("BillboardGui")
	gui.Name = "CatchIt"
	gui.Size = UDim2.new(3.5, 90, 1.2, 30) -- studs + pixels: readable from across the yard
	gui.StudsOffsetWorldSpace = Vector3.new(0, 2.6, 0)
	gui.AlwaysOnTop = true
	gui.LightInfluence = 0
	gui.MaxDistance = 140
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Enum.Font.FredokaOne
	label.TextScaled = true
	label.Text = "Catch it! ⬇"
	label.TextColor3 = color:Lerp(Color3.new(1, 1, 1), 0.35)
	Ui.worldText(label)
	label.Parent = gui
	gui.Adornee = part
	gui.Parent = part
	-- bobs up and down so it catches the eye
	TweenService:Create(
		gui,
		TweenInfo.new(0.45, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
		{ StudsOffsetWorldSpace = Vector3.new(0, 3.4, 0) }
	):Play()
end

local function onLoose(part: BasePart)
	local rarity = part:GetAttribute("Loose")
	if typeof(rarity) ~= "number" then
		return
	end
	if part:GetAttribute("Owner") ~= player.UserId then
		return
	end
	marker(part, rarityColor(rarity))
	WorldSfx.play2D("CatchSpawn")
end

local function onCaught(rarity: number, position: Vector3)
	local color = rarityColor(rarity)
	WorldSfx.play2D("CatchCaught")

	local burst = Instance.new("Part")
	burst.Anchored = true
	burst.CanCollide = false
	burst.CanQuery = false
	burst.CanTouch = false
	burst.Transparency = 1
	burst.Size = Vector3.new(0.2, 0.2, 0.2)
	burst.Position = position
	burst.Parent = workspace
	Ui.sparkles(burst, color, 0):Emit(30)
	Debris:AddItem(burst, 2)

	local character = player.Character
	local head = character and character:FindFirstChild("Head") :: BasePart?
	if not head or not Config.Play.Catch.Enabled then
		return
	end
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromScale(8, 2)
	gui.StudsOffsetWorldSpace = Vector3.new(0, 4, 0)
	gui.AlwaysOnTop = true
	gui.LightInfluence = 0
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Enum.Font.FredokaOne
	label.TextScaled = true
	label.Text = "CAUGHT!"
	label.TextColor3 = color:Lerp(Color3.new(1, 1, 1), 0.25)
	Ui.worldText(label)
	label.Parent = gui
	gui.Adornee = head
	gui.Parent = head
	local info = TweenInfo.new(1.4, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	TweenService:Create(gui, info, { StudsOffsetWorldSpace = Vector3.new(0, 7, 0) }):Play()
	Ui.fadeText(label, info)
	Debris:AddItem(gui, 1.5)
end

function CatchController.init()
	if not Config.Play.Catch.Enabled then
		return
	end
	local plots = workspace:WaitForChild("Plots")
	plots.DescendantAdded:Connect(function(instance)
		if instance.Name == "LooseSchnitzel" and instance:IsA("BasePart") then
			-- the attributes come with the part, but give them a frame to be safe
			task.defer(onLoose, instance)
		end
	end)
	Remotes.Caught.OnClientEvent:Connect(onCaught)
end

return CatchController
