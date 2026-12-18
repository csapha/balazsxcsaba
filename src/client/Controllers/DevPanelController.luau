-- Studio only: a small "VFX TEST" panel on the left edge, one button per effect scene (DevService scenes: the
-- player is put where the effect is seen and the event is triggered). Not created in a live game.
-- The V key hides / shows the whole panel (Input Action System).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local BUTTONS = {
	{ "chef", "Sleeping chef (then press E)" },
	{ "oven", "Buy oven (camera shake)" },
	{ "rainbow", "Rainbow merge (Lvl 10+)" },
	{ "discover", "3 discoveries (queued)" },
	{ "rebirth", "Rebirth (plot collapse)" },
	{ "event", "Event: Breadcrumb Storm", "PanirStorm" },
	{ "event", "Event: Golden Oil", "GoldenOil" },
	{ "event", "Event: Lunch Rush", "LunchRush" },
	{ "event", "Event: Food Critic", "Critic" },
	{ "event", "Event: Grandma's Visit", "Grandma" },
	{ "event", "Event: Blackout", "Blackout" },
	{ "slow", "Slow motion: OFF" },
	{ "aura", "Aura: Crumb Shower", "Morzsa:0" },
	{ "aura", "Aura: Oil Bubbles", "Buborek:0" },
	{ "aura", "Aura: Steam Cloud", "Goz:0" },
	{ "aura", "Aura: Paprika Flame", "Lang:0" },
	{ "aura", "Aura: Lemon Sparks", "Citrom:0" },
	{ "aura", "Aura: Ice Storm", "Jeg:0" },
	{ "aura", "Aura: Thunder Mallet", "Villam:0" },
	{ "aura", "Aura: Grandma's Rainbow", "Szivarvany:0" },
	{ "aura", "Aura level 1", "_:1" },
	{ "aura", "Aura level 5", "_:5" },
}

local TOGGLE_KEY = Enum.KeyCode.V

local DevPanelController = {}

function DevPanelController.init()
	if not RunService:IsStudio() then
		return
	end
	task.spawn(function()
		local remote = ReplicatedStorage:WaitForChild("DevVfx", 15) :: RemoteEvent?
		if not remote then
			return
		end
		local gui = Instance.new("ScreenGui")
		gui.Name = "DevVfxPanel"
		gui.ResetOnSpawn = false
		gui.DisplayOrder = 100

		local frame = Instance.new("Frame")
		frame.AnchorPoint = Vector2.new(0, 0.5)
		frame.Position = UDim2.new(0, 8, 0.5, 0)
		frame.Size = UDim2.fromOffset(330, 0)
		frame.AutomaticSize = Enum.AutomaticSize.Y
		frame.BackgroundColor3 = Color3.fromRGB(20, 20, 28)
		frame.BackgroundTransparency = 0.2
		frame.Parent = gui
		-- two columns (the header takes a whole row: it is as wide as two cells)
		local layout = Instance.new("UIGridLayout")
		layout.CellSize = UDim2.fromOffset(156, 26)
		layout.CellPadding = UDim2.fromOffset(6, 4)
		layout.SortOrder = Enum.SortOrder.LayoutOrder
		layout.Parent = frame
		local padding = Instance.new("UIPadding")
		for _, side in { "PaddingTop", "PaddingBottom", "PaddingLeft", "PaddingRight" } do
			(padding :: any)[side] = UDim.new(0, 6)
		end
		padding.Parent = frame

		local open = true
		local buttons: { TextButton } = {}
		local header = Instance.new("TextButton")
		header.Size = UDim2.new(1, 0, 0, 22)
		header.BackgroundTransparency = 1
		header.Font = Enum.Font.GothamBold
		header.TextSize = 14
		header.TextColor3 = Color3.fromRGB(255, 220, 90)
		header.Text = "VFX TEST (Studio) [-]"
		header.LayoutOrder = 0
		header.Parent = frame
		local spacer = Instance.new("TextLabel") -- the header's row: the second cell is the key hint
		spacer.BackgroundTransparency = 1
		spacer.Font = Enum.Font.GothamMedium
		spacer.TextSize = 12
		spacer.TextColor3 = Color3.fromRGB(190, 190, 205)
		spacer.Text = `[{TOGGLE_KEY.Name}] hide / show`
		spacer.LayoutOrder = 0
		spacer.Parent = frame
		header.Activated:Connect(function()
			open = not open
			header.Text = if open then "VFX TEST (Studio) [-]" else "VFX TEST [+]"
			for _, button in buttons do
				button.Visible = open
			end
			spacer.Visible = open
		end)

		local slow = false
		for i, entry in BUTTONS do
			local button = Instance.new("TextButton")
			button.Size = UDim2.new(1, 0, 0, 30)
			button.BackgroundColor3 = Color3.fromRGB(60, 60, 80)
			button.AutoButtonColor = true
			button.Font = Enum.Font.GothamMedium
			button.TextSize = 12
			button.TextColor3 = Color3.new(1, 1, 1)
			button.Text = entry[2]
			button.LayoutOrder = i
			button.Parent = frame
			table.insert(buttons, button)
			button.Activated:Connect(function()
				remote:FireServer(entry[1], entry[3])
				if entry[1] == "slow" then
					slow = not slow
					button.Text = if slow then "Slow motion: ON (0.3x)" else "Slow motion: OFF"
				end
			end)
		end

		-- V: hide / show the whole panel (not while typing: a focused TextBox sinks the key)
		local context = Instance.new("InputContext")
		context.Name = "DevVfxInput"
		local toggle = Instance.new("InputAction")
		toggle.Name = "Toggle"
		toggle.Type = Enum.InputActionType.Bool
		local binding = Instance.new("InputBinding")
		binding.KeyCode = TOGGLE_KEY
		binding.Parent = toggle
		toggle.Parent = context
		toggle.Pressed:Connect(function()
			gui.Enabled = not gui.Enabled
		end)
		context.Parent = gui

		gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	end)
end

return DevPanelController
