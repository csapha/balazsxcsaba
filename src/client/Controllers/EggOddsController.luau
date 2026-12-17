-- Egg panel (playtest 2026-12-17): while you stand at an egg, ONE card next to the egg shows everything: the
-- egg's pets with their chances on top, and the egg's prompts (Open | Open 3 | Fast Open) as a row of buttons
-- at the bottom. The egg's prompts have the "Panel" attribute, so PromptController does not draw them; the
-- panel opens with the egg's main prompt (the one with the "EggOdds" attribute = egg index).
-- The panel has a fixed size in the world (studs), not on the screen: the camera zoom does not change its size
-- next to the egg. The egg's own name / price label stays above the egg.
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Vide = require(ReplicatedStorage:WaitForChild("Packages"):WaitForChild("Vide"))
local Config = require(ReplicatedStorage.Shared.Config)
local UI = script.Parent.Parent.UI
local Audio = require(UI.Audio)
local Kit = require(UI.Kit)
local Theme = require(UI.Theme)

local create = Vide.create
local source = Vide.source
local spring = Vide.spring
local C = Theme.Colors

local EggOddsController = {}

local player = Players.LocalPlayer

local PAD = 10
local ROW = 24 -- one pet
local CELL_W = 108 -- one button
local CELL_H = 40
local CELL_GAP = 6
local KEY = 26
local DIVIDER = 11 -- the line between the pets and the buttons (with its margins)
local INNER_W = CELL_W * 3 + CELL_GAP * 2
local WIDTH = INNER_W + PAD * 2
-- canvas px from the egg's centre to the panel's left edge (the egg is ~4 studs wide)
local GAP_FROM_EGG = 104
local CANVAS_W = (GAP_FROM_EGG + WIDTH) * 2
local PX_PER_STUD = 40
local CENTRE_Y = 0.3 -- studs from the egg's centre

type Entry = { unmount: () -> (), gui: BillboardGui?, connections: { RBXScriptConnection } }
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

-- "Open 3 (◎ 79)" → "Open 3", "◎ 79"; a text without brackets (e.g. "Cracking...") is the title alone
local function splitAction(text: string): (string, string)
	local title, detail = string.match(text, "^(.-)%s*%((.*)%)%s*$")
	if title and title ~= "" then
		return title, detail
	end
	return text, ""
end

local function hide(prompt: ProximityPrompt)
	local entry = shown[prompt]
	if not entry then
		return
	end
	shown[prompt] = nil
	for _, connection in entry.connections do
		connection:Disconnect()
	end
	entry.unmount()
	if entry.gui then
		entry.gui:Destroy()
	end
end

-- the egg's prompts, left to right: the main one, then the extras by their "Row"
local function eggPrompts(adornee: Instance): { ProximityPrompt }
	local list = {}
	for _, child in adornee:GetChildren() do
		if child:IsA("ProximityPrompt") and child:GetAttribute("Panel") == true then
			table.insert(list, child)
		end
	end
	table.sort(list, function(a, b)
		return (a:GetAttribute("Row") or 0) < (b:GetAttribute("Row") or 0)
	end)
	return list
end

local function show(prompt: ProximityPrompt, inputType: Enum.ProximityPromptInputType)
	hide(prompt)
	local index = prompt:GetAttribute("EggOdds")
	local egg = type(index) == "number" and Config.Pets.Eggs[index] or nil
	local adornee = prompt.Parent
	if not egg or not adornee or not adornee:IsA("BasePart") then
		return
	end
	local touch = inputType == Enum.ProximityPromptInputType.Touch
	local gamepad = inputType == Enum.ProximityPromptInputType.Gamepad
	local connections: { RBXScriptConnection } = {}

	local rows = {}
	for order, entry in egg.Pets do
		local id, chance = entry[1], entry[2]
		local pet = Config.Pets.List[id]
		local rarity = pet and Config.Pets.Rarities[pet.Rarity]
		local color = if rarity then rarity.Color else C.White
		table.insert(
			rows,
			create("Frame")({
				Name = id,
				LayoutOrder = order,
				Size = UDim2.new(1, 0, 0, ROW),
				BackgroundTransparency = 1,
				create("Frame")({
					Name = "Dot",
					AnchorPoint = Vector2.new(0, 0.5),
					Position = UDim2.fromScale(0, 0.5),
					Size = UDim2.fromOffset(9, 9),
					BackgroundColor3 = color,
					create("UICorner")({ CornerRadius = UDim.new(1, 0) }),
				}),
				Kit.text({
					Name = "Pet",
					Text = if pet then pet.Name else id,
					TextSize = 15,
					TextColor3 = color,
					TextXAlignment = Enum.TextXAlignment.Left,
					TextTruncate = Enum.TextTruncate.AtEnd,
					Position = UDim2.fromOffset(16, 0),
					Size = UDim2.new(0, 150, 1, 0),
					Gradient = false,
				}),
				Kit.text({
					Name = "Bonus",
					Text = bonusText(id),
					TextSize = 11,
					TextColor3 = C.Muted,
					TextXAlignment = Enum.TextXAlignment.Right,
					TextTruncate = Enum.TextTruncate.AtEnd,
					AnchorPoint = Vector2.new(1, 0),
					Position = UDim2.new(1, -50, 0, 0),
					Size = UDim2.new(0, 112, 1, 0),
					Gradient = false,
				}),
				Kit.text({
					Name = "Chance",
					Text = `{chance}%`,
					TextSize = 16,
					TextXAlignment = Enum.TextXAlignment.Right,
					AnchorPoint = Vector2.new(1, 0),
					Position = UDim2.fromScale(1, 0),
					Size = UDim2.new(0, 46, 1, 0),
				}),
			})
		)
	end

	-- built inside the mount (the buttons have reactive texts and a spring: they need Vide's scope)
	local function buildCells()
		local cells = {}
		for order, eggPrompt in eggPrompts(adornee) do
			local action = source(eggPrompt.ActionText)
			local enabled = source(eggPrompt.Enabled)
			local bump = source(1)
			table.insert(
				connections,
				eggPrompt:GetPropertyChangedSignal("ActionText"):Connect(function()
					action(eggPrompt.ActionText)
				end)
			)
			table.insert(
				connections,
				eggPrompt:GetPropertyChangedSignal("Enabled"):Connect(function()
					enabled(eggPrompt.Enabled)
				end)
			)
			table.insert(
				connections,
				eggPrompt.Triggered:Connect(function()
					Audio.play("Click")
					bump(1.1)
					task.delay(0.12, bump, 1)
				end)
			)
			local palette = eggPrompt:GetAttribute("Color")
			if type(palette) ~= "string" or not Theme.Palettes[palette] then
				palette = "Yellow"
			end
			local textLeft = if touch then 0 else KEY + 7

			local click = create("TextButton")({
				Name = "Click",
				Size = UDim2.fromScale(1, 1),
				BackgroundTransparency = 1,
				Text = "",
				ZIndex = 10,
			}) :: TextButton
			table.insert(
				connections,
				click.InputBegan:Connect(function(input)
					if
						input.UserInputType == Enum.UserInputType.Touch
						or input.UserInputType == Enum.UserInputType.MouseButton1
					then
						eggPrompt:InputHoldBegin()
					end
				end)
			)
			table.insert(
				connections,
				click.InputEnded:Connect(function(input)
					if
						input.UserInputType == Enum.UserInputType.Touch
						or input.UserInputType == Enum.UserInputType.MouseButton1
					then
						eggPrompt:InputHoldEnd()
					end
				end)
			)

			table.insert(
				cells,
				create("Frame")({
					Name = eggPrompt.Name,
					LayoutOrder = order,
					Size = UDim2.fromOffset(CELL_W, CELL_H),
					BackgroundColor3 = C.Ink,
					BackgroundTransparency = 0.55,
					Visible = enabled,
					create("UICorner")({ CornerRadius = UDim.new(0, 8) }),
					create("UIScale")({ Scale = spring(bump, 0.14, 0.6) }),
					if touch
						then nil
						else Kit.plate({
							Name = "Key",
							Color = palette,
							Text = if gamepad
								then ""
								else UserInputService:GetStringForKeyCode(eggPrompt.KeyboardKeyCode),
							TextSize = 15,
							AnchorPoint = Vector2.new(0, 0.5),
							Position = UDim2.new(0, 6, 0.5, 0),
							Size = UDim2.fromOffset(KEY, KEY),
							if gamepad
								then create("ImageLabel")({
									Name = "Glyph",
									AnchorPoint = Vector2.new(0.5, 0.5),
									Position = UDim2.fromScale(0.5, 0.45),
									Size = UDim2.fromScale(0.72, 0.72),
									BackgroundTransparency = 1,
									ScaleType = Enum.ScaleType.Fit,
									Image = UserInputService:GetImageForKeyCode(eggPrompt.GamepadKeyCode),
									ZIndex = 7,
								})
								else nil,
						}),
					Kit.text({
						Name = "Title",
						Text = function()
							return (splitAction(action()))
						end,
						TextSize = 14,
						TextXAlignment = if touch then Enum.TextXAlignment.Center else Enum.TextXAlignment.Left,
						Position = UDim2.fromOffset(6 + textLeft, 4),
						Size = UDim2.new(1, -(10 + textLeft), 0, 17),
					}),
					Kit.text({
						Name = "Detail",
						Text = function()
							return select(2, splitAction(action()))
						end,
						TextSize = 12,
						TextColor3 = C.Muted,
						TextXAlignment = if touch then Enum.TextXAlignment.Center else Enum.TextXAlignment.Left,
						Position = UDim2.fromOffset(6 + textLeft, 20),
						Size = UDim2.new(1, -(10 + textLeft), 0, 15),
						Gradient = false,
					}),
					click,
				})
			)
		end
		return cells
	end

	local height = PAD * 2 + ROW * #egg.Pets + DIVIDER + CELL_H
	local appear = source(0.6)
	-- canvas px → current screen px (the stud-sized billboard's AbsoluteSize follows the camera)
	local worldScale = source(0)
	local gui: BillboardGui? = nil
	local unmount = Vide.mount(function()
		local pop = spring(appear, 0.22, 0.6)
		local card = create("Frame")({
			Name = "Card",
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.new(0.5, GAP_FROM_EGG, 0.5, 0),
			Size = UDim2.fromOffset(WIDTH, height),
			BackgroundColor3 = C.White,
			BackgroundTransparency = 0.1,
			create("UICorner")({ CornerRadius = UDim.new(0, 12) }),
			Kit.outline(),
			create("UIGradient")({
				Rotation = 90,
				Color = ColorSequence.new(Color3.fromHex("2A3042"), C.Panel),
			}),
			create("UIScale")({
				Scale = function()
					return math.max(pop(), 0)
				end,
			}),
			create("UIPadding")({
				PaddingLeft = UDim.new(0, PAD),
				PaddingRight = UDim.new(0, PAD),
				PaddingTop = UDim.new(0, PAD),
				PaddingBottom = UDim.new(0, PAD),
			}),
			create("UIListLayout")({
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
			create("Frame")({
				Name = "Pets",
				LayoutOrder = 1,
				Size = UDim2.new(1, 0, 0, ROW * #egg.Pets),
				BackgroundTransparency = 1,
				create("UIListLayout")({ SortOrder = Enum.SortOrder.LayoutOrder }),
				rows,
			}),
			create("Frame")({
				Name = "Divider",
				LayoutOrder = 2,
				Size = UDim2.new(1, 0, 0, DIVIDER),
				BackgroundTransparency = 1,
				create("Frame")({
					AnchorPoint = Vector2.new(0, 0.5),
					Position = UDim2.fromScale(0, 0.45),
					Size = UDim2.new(1, 0, 0, 2),
					BackgroundColor3 = C.Ink,
					BackgroundTransparency = 0.5,
					BorderSizePixel = 0,
				}),
			}),
			create("Frame")({
				Name = "Buttons",
				LayoutOrder = 3,
				Size = UDim2.new(1, 0, 0, CELL_H),
				BackgroundTransparency = 1,
				create("UIListLayout")({
					FillDirection = Enum.FillDirection.Horizontal,
					HorizontalAlignment = Enum.HorizontalAlignment.Center,
					Padding = UDim.new(0, CELL_GAP),
					SortOrder = Enum.SortOrder.LayoutOrder,
				}),
				buildCells(),
			}),
		})
		local billboard = create("BillboardGui")({
			Name = "EggPanel",
			Adornee = adornee :: any,
			-- studs (Scale); the canvas inside is laid out in pixels and scaled to it. The card's left edge
			-- sits GAP_FROM_EGG canvas px right of the egg's centre, so it does not cover the egg
			Size = UDim2.fromScale(CANVAS_W / PX_PER_STUD, height / PX_PER_STUD),
			StudsOffsetWorldSpace = Vector3.new(0, CENTRE_Y, 0),
			AlwaysOnTop = true,
			LightInfluence = 0,
			Active = true,
			ResetOnSpawn = false,
			ClipsDescendants = false,
			ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
			create("Frame")({
				Name = "Canvas",
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.5),
				Size = UDim2.fromOffset(CANVAS_W, height),
				BackgroundTransparency = 1,
				create("UIScale")({ Scale = worldScale }),
				card,
			}),
		}) :: BillboardGui
		gui = billboard
		return billboard
	end, player:WaitForChild("PlayerGui"))

	table.insert(
		connections,
		RunService.RenderStepped:Connect(function()
			if gui then
				local s = gui.AbsoluteSize.X / CANVAS_W
				if math.abs(s - worldScale()) > 0.002 then
					worldScale(s)
				end
			end
		end)
	)

	shown[prompt] = { unmount = unmount, gui = gui, connections = connections }
	task.defer(appear, 1)
end

function EggOddsController.init()
	ProximityPromptService.PromptShown:Connect(function(prompt, inputType)
		if prompt:GetAttribute("EggOdds") ~= nil then
			show(prompt, inputType)
		end
	end)
	ProximityPromptService.PromptHidden:Connect(function(prompt)
		hide(prompt)
	end)
end

return EggOddsController
