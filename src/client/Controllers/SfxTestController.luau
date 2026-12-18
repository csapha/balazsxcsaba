-- Studio only: "SFX TEST" panel on the right edge to listen to the Creator Store candidates of every world sound
-- (UI/WorldSfx). ◀ / ▶ pick a candidate (and play it), PLAY plays the picked one again. The pick is used in the
-- game right away and printed to the output ("[SFX] Crunch = 2 ..."): the chosen one goes first in WorldSfx.Slots.
-- The B key hides / shows the panel. Not created in a live game.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local WorldSfx = require(script.Parent.Parent:WaitForChild("UI"):WaitForChild("WorldSfx"))

local ORDER = {
	"Sizzle", "Crunch", "Register", "Blip", "Snore", "Bonk", "Huh", "Step",
	"MergeWhoosh", "MergeSlam", "MergeThud", "MergeNote", "OvenDiscover", "OvenLand",
	"RareSilver", "RareGold", "RareDiamond", "RareNagyi",
	"SaleDing", "OfflineCollect", "EventBell", "EventReward",
	"EventLunchRush", "EventGoldenOil", "EventPanirStorm", "EventCritic", "EventGrandma", "EventBlackout",
	"RebirthWhoosh", "RebirthDrop", "RebirthChoir", "RebirthCollapse", "SkillBuy", "TreeRipple",
	"EggCrack", "EggPop", "EggRare",
	"ReelStart", "ReelTick", "Drumroll", "ReelStop", "Cymbal", "AuraRare", "AuraNew", "AuraLevel", "AuraEquip",
	"PetEquip", "PetGolden", "CatchSpawn", "CatchCaught", "ChefSlap",
	"Purchase", "Tenderize", "SeasonTier", "Toast", "TutorialStep", "TutorialFly",
}
-- a slot added to WorldSfx later still shows up (at the end)
do
	local listed = {}
	for _, slot in ORDER do
		listed[slot] = true
	end
	local extra = {}
	for slot in WorldSfx.Slots do
		if not listed[slot] then
			table.insert(extra, slot)
		end
	end
	table.sort(extra)
	for _, slot in extra do
		table.insert(ORDER, slot)
	end
end
local TOGGLE_KEY = Enum.KeyCode.B

local SfxTestController = {}

local function listen(slot: string)
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	-- right in front of the camera: full volume, like standing next to it
	local at = camera.CFrame.Position + camera.CFrame.LookVector * 3
	if slot == "Blip" then
		WorldSfx.babble(at, "happy")
	elseif slot == "MergeNote" then
		WorldSfx.arpeggio(slot, 5)
	elseif WorldSfx.Slots[slot].flat then
		WorldSfx.play2D(slot)
	else
		WorldSfx.play(slot, at)
	end
end

local function button(text: string, width: number, parent: Instance): TextButton
	local b = Instance.new("TextButton")
	b.Size = UDim2.new(0, width, 1, 0)
	b.BackgroundColor3 = Color3.fromRGB(60, 60, 80)
	b.AutoButtonColor = true
	b.Font = Enum.Font.GothamBold
	b.TextSize = 12
	b.TextColor3 = Color3.new(1, 1, 1)
	b.Text = text
	b.Parent = parent
	return b
end

function SfxTestController.init()
	if not RunService:IsStudio() then
		return
	end
	local gui = Instance.new("ScreenGui")
	gui.Name = "SfxTestPanel"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 100

	-- 25 rows do not fit on a small screen: it scrolls
	local frame = Instance.new("ScrollingFrame")
	frame.AnchorPoint = Vector2.new(1, 0.5)
	frame.Position = UDim2.new(1, -8, 0.5, 0)
	frame.Size = UDim2.new(0, 392, 0.86, 0)
	frame.CanvasSize = UDim2.new()
	frame.AutomaticCanvasSize = Enum.AutomaticSize.Y
	frame.ScrollBarThickness = 8
	frame.BorderSizePixel = 0
	frame.BackgroundColor3 = Color3.fromRGB(20, 20, 28)
	frame.BackgroundTransparency = 0.2
	frame.Parent = gui
	local list = Instance.new("UIListLayout")
	list.Padding = UDim.new(0, 3)
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Parent = frame
	local padding = Instance.new("UIPadding")
	padding.PaddingTop = UDim.new(0, 4)
	padding.PaddingBottom = UDim.new(0, 4)
	padding.PaddingLeft = UDim.new(0, 4)
	padding.PaddingRight = UDim.new(0, 4)
	padding.Parent = frame

	local header = Instance.new("TextLabel")
	header.Size = UDim2.new(1, 0, 0, 20)
	header.BackgroundTransparency = 1
	header.Font = Enum.Font.GothamBold
	header.TextSize = 13
	header.TextColor3 = Color3.fromRGB(255, 220, 90)
	header.Text = "SFX TEST (Studio)   [B] hide / show"
	header.Parent = frame

	for order, slot in ORDER do
		local entry = WorldSfx.Slots[slot]
		if not entry then
			continue
		end
		local row = Instance.new("Frame")
		row.LayoutOrder = order
		row.Size = UDim2.new(1, -10, 0, 26)
		row.BackgroundTransparency = 1
		row.Parent = frame
		local rowList = Instance.new("UIListLayout")
		rowList.FillDirection = Enum.FillDirection.Horizontal
		rowList.Padding = UDim.new(0, 3)
		rowList.Parent = row

		local prev = button("◀", 26, row)
		local label = Instance.new("TextLabel")
		label.Size = UDim2.new(1, -(26 * 2 + 46 + 9), 1, 0)
		label.BackgroundColor3 = Color3.fromRGB(36, 36, 50)
		label.Font = Enum.Font.GothamMedium
		label.TextSize = 11
		label.TextWrapped = true
		label.TextXAlignment = Enum.TextXAlignment.Left
		label.TextColor3 = Color3.new(1, 1, 1)
		label.Parent = row
		local labelPad = Instance.new("UIPadding")
		labelPad.PaddingLeft = UDim.new(0, 5)
		labelPad.Parent = label
		local nextButton = button("▶", 26, row)
		local play = button("PLAY", 46, row)
		play.BackgroundColor3 = Color3.fromRGB(70, 120, 70)

		local function refresh()
			local index = WorldSfx.picked(slot)
			local candidate = entry.candidates[index]
			label.Text = `{slot} {index}/{#entry.candidates}: {candidate.name}`
		end
		local function step(delta: number)
			local index = (WorldSfx.picked(slot) - 1 + delta) % #entry.candidates + 1
			WorldSfx.pick(slot, index)
			refresh()
			local candidate = entry.candidates[index]
			print(`[SFX] {slot} = {index} ({candidate.name}, {candidate.id})`)
			listen(slot)
		end
		prev.Activated:Connect(function()
			step(-1)
		end)
		nextButton.Activated:Connect(function()
			step(1)
		end)
		play.Activated:Connect(function()
			listen(slot)
		end)
		refresh()
	end

	local context = Instance.new("InputContext")
	context.Name = "SfxTestInput"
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
end

return SfxTestController
