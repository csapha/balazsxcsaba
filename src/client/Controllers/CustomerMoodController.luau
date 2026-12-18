-- Config.Play.Orders: the guests at the front of the line (the ones you serve by hand, Config.Plot.Customers
-- LineLength) show what they want: a small thought bubble "schnitzel ×N" and a face that gets sadder the longer
-- they wait; the guests further back wait without one. When the player hands them the food (Served = "hand")
-- they cheer: happy face, hearts, a "Yum!" pop and a sound. Served by the seller (Served = "counter") the bubble
-- just goes.
-- The guests are Models in workspace.Plots.PlotN.Customers (CustomerService); their "Order", "OrderSince",
-- "Patience" and "Served" attributes come from the server.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage.Shared.Config)
local Ui = require(ReplicatedStorage.Shared.Ui)
local WorldSfx = require(script.Parent.Parent:WaitForChild("UI"):WaitForChild("WorldSfx"))

local CustomerMoodController = {}

local FACES = { "😀", "🙂", "😐", "😟", "😢" }
local HEART_COLOR = Color3.fromRGB(255, 92, 140)
-- studs + pixels: grows when you come close, but stays readable from the other side of the counter
local BUBBLE_STUDS = Vector2.new(3, 1.1) -- width / height
local BUBBLE_PIXELS = Vector2.new(66, 26)
local VISIBLE = Config.Plot.Customers.LineLength -- only the front of the line shows a bubble (the ones you serve)
local STAIR_STEP = 1.4 -- studs: the guests further back in the line have their bubble higher up (no overlap)

type Entry = {
	model: Model,
	gui: BillboardGui,
	face: TextLabel,
	owned: boolean,
	base: Vector3,
	step: number,
	shown: boolean,
}
local entries: { [Model]: Entry } = {}

local function isMine(model: Model): boolean
	local plot = model.Parent and model.Parent.Parent
	return plot ~= nil and plot:GetAttribute("OwnerId") == Players.LocalPlayer.UserId
end

local function faceFor(model: Model): string
	local since = model:GetAttribute("OrderSince")
	local patience = model:GetAttribute("Patience")
	if typeof(since) ~= "number" or typeof(patience) ~= "number" or patience <= 0 then
		return FACES[2]
	end
	local waited = workspace:GetServerTimeNow() - since
	local index = math.clamp(1 + math.floor(waited / patience * 4), 1, #FACES)
	return FACES[index]
end

local function buildBubble(model: Model, head: BasePart, order: number): Entry
	local gui = Instance.new("BillboardGui")
	gui.Name = "OrderBubble"
	gui.Size = UDim2.new(BUBBLE_STUDS.X, BUBBLE_PIXELS.X, BUBBLE_STUDS.Y, BUBBLE_PIXELS.Y)
	gui.Enabled = false -- the line ranking below turns it on for the front of the line
	gui.StudsOffsetWorldSpace = Vector3.new(0, head.Size.Y / 2 + 1.6, 0)
	gui.LightInfluence = 0
	gui.MaxDistance = 75
	gui.AlwaysOnTop = true
	gui.Adornee = head

	local bubble = Instance.new("Frame")
	bubble.Name = "Bubble"
	bubble.Size = UDim2.fromScale(1, 0.82)
	bubble.BackgroundColor3 = Color3.new(1, 1, 1)
	bubble.BorderSizePixel = 0
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.5, 0)
	corner.Parent = bubble
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 2
	stroke.Color = Color3.fromRGB(60, 40, 30)
	stroke.Transparency = 0.4
	stroke.Parent = bubble
	bubble.Parent = gui

	-- the little thought dots under the bubble
	for i, size in { 0.16, 0.1 } do
		local dot = Instance.new("Frame")
		dot.Name = "Dot"
		dot.AnchorPoint = Vector2.new(0.5, 0.5)
		dot.SizeConstraint = Enum.SizeConstraint.RelativeYY
		dot.Size = UDim2.fromScale(size, size)
		dot.Position = UDim2.fromScale(0.5 - i * 0.05, 0.82 + i * 0.07)
		dot.BackgroundColor3 = Color3.new(1, 1, 1)
		dot.BorderSizePixel = 0
		local round = Instance.new("UICorner")
		round.CornerRadius = UDim.new(1, 0)
		round.Parent = dot
		dot.Parent = gui
	end

	local row = Instance.new("Frame")
	row.Name = "Row"
	row.BackgroundTransparency = 1
	row.Size = UDim2.fromScale(1, 1)
	row.Parent = bubble
	local list = Instance.new("UIListLayout")
	list.FillDirection = Enum.FillDirection.Horizontal
	list.HorizontalAlignment = Enum.HorizontalAlignment.Center
	list.VerticalAlignment = Enum.VerticalAlignment.Center
	list.Padding = UDim.new(0.01, 0)
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Parent = row

	-- compact: one schnitzel icon, "×N", the face
	local icon = Ui.icon(Ui.Icons.Schnitzel, 0)
	icon.LayoutOrder = 1
	icon.SizeConstraint = Enum.SizeConstraint.RelativeYY
	icon.Size = UDim2.fromScale(0.85, 0.85)
	icon.Parent = row
	local count = Instance.new("TextLabel")
	count.Name = "Count"
	count.LayoutOrder = 2
	count.BackgroundTransparency = 1
	count.SizeConstraint = Enum.SizeConstraint.RelativeYY
	count.Size = UDim2.fromScale(0.95, 0.7)
	count.TextScaled = true
	count.Font = Enum.Font.FredokaOne
	count.TextColor3 = Color3.fromRGB(90, 55, 30)
	count.Text = `×{order}`
	count.Parent = row
	local face = Instance.new("TextLabel")
	face.Name = "Face"
	face.LayoutOrder = 10
	face.BackgroundTransparency = 1
	face.SizeConstraint = Enum.SizeConstraint.RelativeYY
	face.Size = UDim2.fromScale(0.9, 0.9)
	face.TextScaled = true
	face.Font = Enum.Font.FredokaOne
	face.Text = faceFor(model)
	face.Parent = row

	gui.Parent = head
	local scale = Instance.new("UIScale") -- pops in when the guest reaches the front of the line (show)
	scale.Name = "Pop"
	scale.Parent = bubble

	return {
		model = model,
		gui = gui,
		face = face,
		owned = isMine(model),
		base = gui.StudsOffsetWorldSpace,
		step = 0,
		shown = false,
	}
end

-- "Yum!" with hearts: the guest got the food from the player's hands.
local function cheer(entry: Entry, head: BasePart)
	local gui = entry.gui
	gui.Enabled = true -- also when a guest further back got served by hand
	for _, child in gui:GetChildren() do
		if child.Name == "Dot" then
			child:Destroy()
		end
	end
	local bubble = gui:FindFirstChild("Bubble") :: Frame?
	local row = bubble and bubble:FindFirstChild("Row")
	if row then
		for _, child in row:GetChildren() do
			if child:IsA("GuiObject") and child ~= entry.face then
				child:Destroy()
			end
		end
	end
	entry.face.Text = "😋"
	if bubble then
		bubble.BackgroundColor3 = Color3.fromRGB(255, 236, 244)
		local yum = Instance.new("TextLabel")
		yum.Name = "Yum"
		yum.LayoutOrder = 11
		yum.BackgroundTransparency = 1
		yum.Size = UDim2.fromScale(0.55, 0.85)
		yum.TextScaled = true
		yum.Font = Enum.Font.FredokaOne
		yum.Text = "Yum!"
		yum.TextColor3 = HEART_COLOR
		yum.Parent = row
	end

	local hearts = Instance.new("ParticleEmitter")
	hearts.Name = "Hearts"
	hearts.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	hearts.Color = ColorSequence.new(HEART_COLOR)
	hearts.LightEmission = 0.6
	hearts.Size = NumberSequence.new(0.5, 0)
	hearts.Lifetime = NumberRange.new(0.6, 0.9)
	hearts.Speed = NumberRange.new(4, 7)
	hearts.SpreadAngle = Vector2.new(50, 50)
	hearts.EmissionDirection = Enum.NormalId.Top
	hearts.Rate = 0
	hearts.Parent = head
	hearts:Emit(18)
	Ui.sparkles(head, HEART_COLOR, 0):Emit(8)

	-- the money ding when your own guest pays (no gibberish voice: it was annoying)
	if entry.owned then
		WorldSfx.play2D("SaleDing")
	end
	-- the bubble floats up and goes
	TweenService:Create(gui, TweenInfo.new(1.6, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		StudsOffsetWorldSpace = gui.StudsOffsetWorldSpace + Vector3.new(0, 1.5, 0),
	}):Play()
	task.delay(1.6, function()
		gui:Destroy()
	end)
end

local track: (model: Model) -> ()
function track(model: Model)
	if entries[model] then
		return
	end
	local order = model:GetAttribute("Order")
	if order == nil then
		-- the attribute may arrive a moment after the model
		model:GetAttributeChangedSignal("Order"):Once(function()
			track(model)
		end)
		return
	end
	if typeof(order) ~= "number" or order <= 0 then
		return
	end
	local head = model:WaitForChild("Head", 5) :: BasePart?
	if not head or not model.Parent then
		return
	end
	local entry = buildBubble(model, head, order)
	entries[model] = entry

	model:GetAttributeChangedSignal("Served"):Connect(function()
		local how = model:GetAttribute("Served")
		if how == "hand" then
			cheer(entry, head)
		elseif how ~= nil then
			entry.gui:Destroy()
		end
	end)
	model.AncestryChanged:Connect(function()
		if not model:IsDescendantOf(workspace) then
			entries[model] = nil
		end
	end)
end

function CustomerMoodController.init()
	if not Config.Play.Orders.Enabled then
		return
	end
	local plots = workspace:WaitForChild("Plots")
	local function consider(instance: Instance)
		if instance:IsA("Model") and instance.Parent and instance.Parent.Name == "Customers" then
			task.spawn(track, instance)
		end
	end
	plots.DescendantAdded:Connect(consider)
	for _, instance in plots:GetDescendants() do
		consider(instance)
	end

	-- the faces get sadder while they wait; the bubbles stand like stairs (front of the line lowest)
	task.spawn(function()
		while true do
			task.wait(0.5)
			local lines: { [Instance]: { Entry } } = {}
			for model, entry in entries do
				if model:GetAttribute("Served") == nil and entry.face.Parent then
					entry.face.Text = faceFor(model)
					local plot = model.Parent and model.Parent.Parent
					if plot then
						lines[plot] = lines[plot] or {}
						table.insert(lines[plot], entry)
					end
				end
			end
			for plot, line in lines do
				local counter = plot:FindFirstChild("Counter")
				if not counter or not counter:IsA("BasePart") then
					continue
				end
				local at = counter.Position
				table.sort(line, function(a, b)
					return (a.model:GetPivot().Position - at).Magnitude < (b.model:GetPivot().Position - at).Magnitude
				end)
				for rank, entry in line do
					-- only the front of the line (the ones you serve) shows a bubble; the rest wait without one
					local show = rank <= VISIBLE
					if show ~= entry.shown then
						entry.shown = show
						entry.gui.Enabled = show
						local pop = entry.gui:FindFirstChild("Pop", true) :: UIScale?
						if show and pop then
							pop.Scale = 0.2
							TweenService:Create(pop, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
								Scale = 1,
							}):Play()
						end
					end
					if show and entry.step ~= rank - 1 then
						entry.step = rank - 1
						TweenService:Create(entry.gui, TweenInfo.new(0.3, Enum.EasingStyle.Quad), {
							StudsOffsetWorldSpace = entry.base + Vector3.new(0, entry.step * STAIR_STEP, 0),
						}):Play()
					end
				end
			end
		end
	end)
end

return CustomerMoodController
