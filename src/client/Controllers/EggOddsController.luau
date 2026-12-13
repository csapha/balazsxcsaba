-- Egg odds card (playtest 2026-12-13): the pets and chances of an egg are shown on a 2D card next to the
-- egg's prompt cards while you stand at the egg (its main prompt has the "EggOdds" attribute = egg index).
-- It replaces the old floating odds list above the eggs, which covered half the screen and the top HUD.
-- While the card is up, the egg's own name / price label is hidden (the prompt cards already say both).
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Vide = require(ReplicatedStorage:WaitForChild("Packages"):WaitForChild("Vide"))
local Config = require(ReplicatedStorage.Shared.Config)
local UI = script.Parent.Parent.UI
local Kit = require(UI.Kit)
local Theme = require(UI.Theme)

local create = Vide.create
local source = Vide.source
local spring = Vide.spring
local C = Theme.Colors

local EggOddsController = {}

local player = Players.LocalPlayer

local WIDTH = 280
local ROW = 34
local HEADER = 30
local PAD = 12
local GAP_FROM_PROMPTS = 175 -- px from the egg's centre to the card's left edge (the prompt cards are centred)

type Entry = { unmount: () -> (), gui: BillboardGui?, label: BillboardGui? }
local shown: { [ProximityPrompt]: Entry } = {}

local function percentText(value: number): string
	local percent = value * 100
	return if percent == math.floor(percent) then `{percent}%` else string.format("%.1f%%", percent)
end

local function bonusText(id: string): string
	local pet = Config.Pets.List[id]
	if not pet then
		return ""
	end
	return `+{percentText(pet.Value)} {Config.Pets.Bonuses[pet.Bonus] or pet.Bonus}`
end

local function hide(prompt: ProximityPrompt)
	local entry = shown[prompt]
	if not entry then
		return
	end
	shown[prompt] = nil
	entry.unmount()
	if entry.gui then
		entry.gui:Destroy()
	end
	if entry.label and entry.label.Parent then
		entry.label.Enabled = true
	end
end

local function show(prompt: ProximityPrompt)
	hide(prompt)
	local index = prompt:GetAttribute("EggOdds")
	local egg = type(index) == "number" and Config.Pets.Eggs[index] or nil
	local adornee = prompt.Parent
	if not egg or not adornee or not adornee:IsA("BasePart") then
		return
	end

	local rows = {}
	for order, entry in egg.Pets do
		local id, chance = entry[1], entry[2]
		local pet = Config.Pets.List[id]
		local rarity = pet and Config.Pets.Rarities[pet.Rarity]
		local color = if rarity then rarity.Color else C.White
		table.insert(
			rows,
			create "Frame" {
				Name = id,
				LayoutOrder = order + 1,
				Size = UDim2.new(1, 0, 0, ROW),
				BackgroundTransparency = 1,
				create "Frame" {
					Name = "Dot",
					AnchorPoint = Vector2.new(0, 0.5),
					Position = UDim2.new(0, 0, 0.5, 0),
					Size = UDim2.fromOffset(12, 12),
					BackgroundColor3 = color,
					create "UICorner" { CornerRadius = UDim.new(1, 0) },
				},
				Kit.text {
					Name = "Pet",
					Text = if pet then pet.Name else id,
					TextSize = 17,
					TextColor3 = color,
					TextXAlignment = Enum.TextXAlignment.Left,
					TextTruncate = Enum.TextTruncate.AtEnd,
					Position = UDim2.fromOffset(20, 0),
					Size = UDim2.new(1, -78, 0, 19),
					Gradient = false,
				},
				Kit.text {
					Name = "Bonus",
					Text = bonusText(id),
					TextSize = 13,
					TextColor3 = C.Muted,
					TextXAlignment = Enum.TextXAlignment.Left,
					Position = UDim2.fromOffset(20, 18),
					Size = UDim2.new(1, -78, 0, 15),
					Gradient = false,
				},
				Kit.text {
					Name = "Chance",
					Text = `{chance}%`,
					TextSize = 20,
					TextXAlignment = Enum.TextXAlignment.Right,
					AnchorPoint = Vector2.new(1, 0.5),
					Position = UDim2.new(1, 0, 0.5, 0),
					Size = UDim2.new(0, 56, 1, 0),
				},
			}
		)
	end

	local height = HEADER + ROW * #egg.Pets + PAD * 2
	local appear = source(0.6)
	local gui: BillboardGui? = nil
	local unmount = Vide.mount(function()
		local pop = spring(appear, 0.22, 0.6)
		local card = create "Frame" {
			Name = "Card",
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.fromScale(0, 0.5),
			Size = UDim2.fromOffset(WIDTH, height),
			BackgroundColor3 = C.White,
			BackgroundTransparency = 0.12,
			create "UICorner" { CornerRadius = UDim.new(0, 12) },
			Kit.outline(),
			create "UIGradient" {
				Rotation = 90,
				Color = ColorSequence.new(Color3.fromHex("2A3042"), C.Panel),
			},
			create "UIScale" {
				Scale = function()
					return 0.95 * Kit.screenScale() * math.max(pop(), 0)
				end,
			},
			create "UIPadding" {
				PaddingLeft = UDim.new(0, PAD),
				PaddingRight = UDim.new(0, PAD),
				PaddingTop = UDim.new(0, PAD),
				PaddingBottom = UDim.new(0, PAD),
			},
			create "UIListLayout" {
				SortOrder = Enum.SortOrder.LayoutOrder,
			},
			Kit.text {
				Name = "Title",
				LayoutOrder = 1,
				Text = "Chances",
				TextSize = 18,
				TextColor3 = C.Muted,
				TextXAlignment = Enum.TextXAlignment.Left,
				Size = UDim2.new(1, 0, 0, HEADER),
				Gradient = false,
			},
			rows,
		}
		local billboard = create "BillboardGui" {
			Name = "EggOdds",
			Adornee = adornee :: any,
			-- fixed pixels; the left edge sits GAP_FROM_PROMPTS px right of the egg, next to the prompt cards
			Size = UDim2.fromOffset(WIDTH * 2 + GAP_FROM_PROMPTS * 2, height),
			SizeOffset = Vector2.new(0, 0),
			StudsOffsetWorldSpace = Vector3.new(0, -0.5, 0),
			AlwaysOnTop = true,
			LightInfluence = 0,
			ResetOnSpawn = false,
			create "Frame" {
				Name = "Right",
				AnchorPoint = Vector2.new(0, 0.5),
				Position = UDim2.new(0.5, GAP_FROM_PROMPTS, 0.5, 0),
				Size = UDim2.fromOffset(WIDTH, height),
				BackgroundTransparency = 1,
				card,
			},
		} :: BillboardGui
		gui = billboard
		return billboard
	end, player:WaitForChild("PlayerGui"))

	-- the egg's own name / price label is redundant next to the prompt cards
	local label = adornee:FindFirstChild("EggInfo")
	if label and label:IsA("BillboardGui") then
		label.Enabled = false
	else
		label = nil
	end

	shown[prompt] = { unmount = unmount, gui = gui, label = label :: BillboardGui? }
	task.defer(appear, 1)
end

function EggOddsController.init()
	ProximityPromptService.PromptShown:Connect(function(prompt)
		if prompt:GetAttribute("EggOdds") ~= nil then
			show(prompt)
		end
	end)
	ProximityPromptService.PromptHidden:Connect(function(prompt)
		hide(prompt)
	end)
end

return EggOddsController
