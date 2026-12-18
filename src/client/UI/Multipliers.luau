-- GDD 9.3: active multipliers, bottom right. One chip per kind (money, bake speed, luck, chef speed, event);
-- hover / tap shows where the value comes from. Money is always shown, the others only while they are active.
-- The money total is the same product the server uses when the counter sells (SellService.sellTick):
-- counter level × rebirth × (1 + pets & aura) × (1 + rebirth tree) × Shop (passes, boosts, group) × Index × Friend Boost.
-- Bake speed and luck: (1 + pets & aura) × gamepass × timed boost (Formulas.bakeInterval / Formulas.luck).
-- On touch the row sits above Roblox's jump button.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Vide = require(ReplicatedStorage.Packages.Vide)
local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local EventState = require(Shared.EventState)
local Formulas = require(Shared.Formulas)
local NumberFormat = require(Shared.NumberFormat)
local Ui = require(Shared.Ui)

local Kit = require(script.Parent.Kit)
local State = require(script.Parent.State)
local Theme = require(script.Parent.Theme)

local create = Vide.create
local source = Vide.source

local C = Theme.Colors

local CHIP = 60
local GAP = 10

local Multipliers = {}

-- How far the top of the row is from the bottom of the screen (px), so other bottom-right UI can sit above it
-- (UI/OfferToast).
Multipliers.top = source(14 + CHIP)

-- x1.25, x12.5, x150, x1.2K
local function times(value: number): string
	if value >= 1000 then
		return "x" .. NumberFormat.short(value)
	end
	local decimals = if value >= 100 then 0 elseif value >= 10 then 1 else 2
	local text = string.format(`%.{decimals}f`, math.floor(value * 10 ^ decimals + 1e-6) / 10 ^ decimals)
	if decimals > 0 then
		text = (text:gsub("0+$", ""):gsub("%.$", ""))
	end
	return "x" .. text
end

local function percent(value: number): string
	return `+{math.round(value * 100)}%`
end

local function countdown(seconds: number): string
	seconds = math.max(0, math.ceil(seconds))
	if seconds >= 3600 then
		return string.format("%d:%02d:%02d", seconds // 3600, seconds % 3600 // 60, seconds % 60)
	end
	return string.format("%d:%02d", seconds // 60, seconds % 60)
end

-- The Shop part of a multiplier: a gamepass and / or a timed boost (Config.Shop), as tooltip lines.
-- now: server time (the boosts' expiry is os.time() on the server).
local function shopFactor(lines: { any }, now: number, passKey: string?, boostKey: string?): number
	local shop = Config.Shop
	local data = { passes = State.passes(), timedBoosts = State.timedBoosts() }
	local factor = 1
	if passKey and Formulas.hasPass(data, passKey) then
		local value = shop.PassEffects[passKey]
		factor *= value
		table.insert(lines, { label = `{shop.Passes[passKey].Name} pass`, value = times(value) })
	end
	if boostKey then
		local remaining = Formulas.boostRemaining(data, boostKey, now)
		if remaining > 0 then
			local value = shop.BoostEffects[boostKey]
			factor *= value
			table.insert(
				lines,
				{ label = `{shop.BoostNames[boostKey]} boost ({countdown(remaining)})`, value = times(value) }
			)
		end
	end
	return factor
end

-- A Vide source that follows a player attribute.
local function attribute(name: string): () -> number
	local player = Players.LocalPlayer
	local value = source((player:GetAttribute(name) or 0) :: number)
	local connection = player:GetAttributeChangedSignal(name):Connect(function()
		value(player:GetAttribute(name) or 0)
	end)
	Vide.cleanup(function()
		connection:Disconnect()
	end)
	return value
end

-- The pet and aura bonuses separately (Formulas.boosts adds them up).
local function petAndAura(): ({ [string]: number }, { [string]: number }, string?)
	local pets = Formulas.petBonuses({ pets = State.pets() })
	local aura = { Money = 0, BakeSpeed = 0, Luck = 0, ChefSpeed = 0 }
	local auras = State.auras()
	local definition = auras.equipped ~= "" and Config.Auras.List[auras.equipped]
	local level = auras.owned[auras.equipped]
	if definition and level then
		aura[definition.Bonus] = Formulas.auraBonusValue(auras.equipped, level)
	end
	return pets, aura, if definition then definition.Name else nil
end

type Line = { label: string, value: string }

local function joinLines(lines: { Line }, empty: string): string
	if #lines == 0 then
		return empty
	end
	local out = {}
	for _, line in lines do
		table.insert(out, `{line.label}: {line.value}`)
	end
	return table.concat(out, "\n")
end

type ChipProps = {
	Order: number,
	Name: string,
	Icon: string | () -> string,
	Value: () -> string,
	Color: Color3 | () -> Color3,
	Shown: (() -> boolean)?,
	Title: () -> string,
	Text: () -> string,
	Timer: (() -> string)?, -- a small countdown over the icon ("" = none)
}

local function chip(props: ChipProps): Frame
	local events, bubble = Kit.tooltip({
		Title = props.Title,
		Color = props.Color,
		Text = props.Text,
		AlignX = 1, -- the row is at the right edge: the bubble opens to the left
	})
	-- no box behind it: just the icon with the value under it
	return create("Frame")({
		Name = props.Name,
		LayoutOrder = props.Order,
		Size = UDim2.fromOffset(CHIP, CHIP),
		BackgroundTransparency = 1,
		Active = true,
		Visible = props.Shown,
		events,
		bubble,
		create("ImageLabel")({
			Name = "Icon",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.4),
			Size = UDim2.fromOffset(52, 52),
			BackgroundTransparency = 1,
			Image = props.Icon,
			ScaleType = Enum.ScaleType.Fit,
			ZIndex = 3,
		}),
		Kit.text({
			Name = "Value",
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.new(0.5, 0, 1, 4),
			Size = UDim2.new(1, 16, 0, 24),
			Text = props.Value,
			TextSize = 21,
			TextColor3 = props.Color,
			Gradient = false,
			ZIndex = 4,
		}),
		if props.Timer
			then Kit.text({
				Name = "Timer",
				AnchorPoint = Vector2.new(0.5, 1),
				Position = UDim2.new(0.5, 0, 0, 0),
				Size = UDim2.new(1, 16, 0, 20),
				Text = props.Timer,
				TextSize = 18,
				Gradient = false,
				ZIndex = 4,
			})
			else nil,
	}) :: Frame
end

-- How high the row has to sit to clear the touch jump button (0 with mouse / gamepad).
-- A PreferredInput szerint (érintés / egér / gamepad, váltáskor frissül): a TouchEnabled + LastInputType becslés
-- hibrid eszközön és a Device Simulatorban sem váltott érintésre, és a sor az ugrás gomb alá csúszott.
local function touchLift(): () -> number
	local function isTouch(): boolean
		return UserInputService.PreferredInput == Enum.PreferredInput.Touch
	end
	local touch = source(isTouch())
	local connection = UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(function()
		touch(isTouch())
	end)
	Vide.cleanup(function()
		connection:Disconnect()
	end)
	return function()
		if not touch() then
			return 0
		end
		-- Roblox's jump button: 120 px on larger screens (bottom 140 px), 70 px on small ones (bottom 90 px)
		local viewport = Kit.viewportSize()
		return if math.min(viewport.X, viewport.Y) > 500 then 150 else 100
	end
end

-- The short effect of the running event, or nil when it has no multiplier (Food Critic, Breadcrumb Storm).
local function eventBadge(config: any): string?
	if config.SellMultiplier then
		return times(config.SellMultiplier)
	elseif config.RarityChanceMultipliers then
		local best = 1
		for _, value in config.RarityChanceMultipliers do
			best = math.max(best, value)
		end
		return times(best)
	elseif config.OvenLevelBonus then
		return `+{config.OvenLevelBonus} LvL`
	elseif config.ChefSpeedMultiplier then
		return times(config.ChefSpeedMultiplier)
	end
	return nil
end

function Multipliers.render(clock: () -> number): Frame
	local indexOvens = attribute("IndexOvens")
	local indexRarities = attribute("IndexRarities")
	local indexPets = attribute("IndexPets")
	local indexAuras = attribute("IndexAuras")
	local lift = touchLift()
	Vide.effect(function()
		Multipliers.top(14 + lift() + CHIP * Kit.screenScale())
	end)

	-- money: every factor of the sale, as lines for the tooltip and their product
	local function money(): (number, { Line })
		local lines = {}
		local total = 1

		local rebirth = Formulas.rebirthMultiplier(State.rebirths())
		total *= rebirth
		if rebirth > 1 then
			table.insert(lines, { label = "Rebirth", value = times(rebirth) })
		end

		local level = State.counterLevel()
		local counter = Formulas.counterPriceMultiplier(level)
		total *= counter
		if counter > 1 then
			table.insert(lines, { label = `Counter Lvl {level}`, value = percent(counter - 1) })
		end

		local pets, aura, auraName = petAndAura()
		total *= 1 + pets.Money + aura.Money
		if pets.Money > 0 then
			table.insert(lines, { label = "Pets", value = percent(pets.Money) })
		end
		if aura.Money > 0 then
			table.insert(lines, { label = auraName or "Aura", value = percent(aura.Money) })
		end

		local tree = Formulas.perkValue({ rebirthPerks = State.perks() }, "Money")
		total *= 1 + tree
		if tree > 0 then
			table.insert(lines, { label = "Rebirth tree", value = percent(tree) })
		end

		-- Shop (Formulas.shopMoneyMultiplier): x2 Money pass, VIP, x2 Money boost, group
		local now = clock()
		total *= shopFactor(lines, now, "DoubleMoney", "Money")
		total *= shopFactor(lines, now, "VIP", nil)
		if State.shop().inGroup then
			local bonus = Config.Shop.Group.MoneyBonus
			total *= 1 + bonus
			table.insert(lines, { label = "Group", value = percent(bonus) })
		end

		local index = Formulas.indexMoneyBonus({
			Ovens = indexOvens(),
			Rarities = indexRarities(),
			Pets = indexPets(),
			Auras = indexAuras(),
		})
		total *= index
		if index > 1 then
			table.insert(lines, { label = "Index", value = percent(index - 1) })
		end

		local friends = Formulas.friendMoneyBonus(State.friends())
		total *= friends
		if friends > 1 then
			table.insert(lines, { label = "Friend Boost", value = percent(friends - 1) })
		end
		return total, lines
	end

	-- bake speed / luck / chef speed: pets + aura, then the Shop's gamepass and timed boost
	local SHOP_KEYS = {
		BakeSpeed = { pass = "DoubleBake", boost = "Bake" },
		Luck = { pass = "Lucky", boost = "Luck" },
	}
	local function boost(kind: string): (number, { Line })
		local pets, aura, auraName = petAndAura()
		local lines = {}
		if pets[kind] > 0 then
			table.insert(lines, { label = "Pets", value = percent(pets[kind]) })
		end
		if aura[kind] > 0 then
			table.insert(lines, { label = auraName or "Aura", value = percent(aura[kind]) })
		end
		local total = 1 + pets[kind] + aura[kind]
		local keys = SHOP_KEYS[kind]
		if keys then
			total *= shopFactor(lines, clock(), keys.pass, keys.boost)
		end
		return total, lines
	end

	-- every running event has its chip (also the ones without a multiplier: they show the time left)
	local function event(): any?
		clock()
		return EventState.config()
	end

	-- the running event's time left, or the time until the next one
	local function timeLeft(): string
		local target = if EventState.config() then EventState.endsAt() else EventState.nextAt()
		local seconds = math.max(0, math.ceil(target - clock()))
		return string.format("%d:%02d", seconds // 60, seconds % 60)
	end

	local function boostChip(order: number, kind: string, name: string, title: string, icon: string, color: Color3)
		return chip({
			Order = order,
			Name = name,
			Icon = icon,
			Color = color,
			Shown = function()
				return (boost(kind)) > 1
			end,
			Value = function()
				return times((boost(kind)))
			end,
			Title = function()
				return `{title} {times((boost(kind)))}`
			end,
			Text = function()
				local _, lines = boost(kind)
				return joinLines(lines, "")
			end,
		})
	end

	return create("Frame")({
		Name = "Multipliers",
		AnchorPoint = Vector2.new(1, 1),
		Position = function()
			return UDim2.new(1, -(16 - Kit.sideSlack("Right")), 1, -14 - lift())
		end,
		Size = UDim2.fromOffset(0, CHIP),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundTransparency = 1,
		Kit.scale(),
		create("UIListLayout")({
			FillDirection = Enum.FillDirection.Horizontal,
			HorizontalAlignment = Enum.HorizontalAlignment.Right,
			VerticalAlignment = Enum.VerticalAlignment.Bottom,
			Padding = UDim.new(0, GAP),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
		-- the running event first: it is the one that changes (between events: the time until the next one, GDD 3.12)
		chip({
			Order = 1,
			Name = "Event",
			Icon = function()
				local config = event()
				return if config then config.Icon else Ui.Icons.Clock
			end,
			Color = function()
				local config = event()
				return if config then config.Color else C.White
			end,
			Shown = function()
				return event() ~= nil or EventState.nextAt() > 0
			end,
			Value = function()
				local config = event()
				return if config then eventBadge(config) or timeLeft() else timeLeft()
			end,
			-- the time left: as the value when the event has no multiplier, else over the icon
			Timer = function()
				local config = event()
				return if config and eventBadge(config) then timeLeft() else ""
			end,
			Title = function()
				local config = event()
				return if config then config.Name else "Next event"
			end,
			Text = function()
				local config = event()
				if not config then
					return `A random event starts in {timeLeft()}!`
				end
				return `{config.Description}\nEnds in {timeLeft()}`
			end,
		}),
		boostChip(2, "ChefSpeed", "ChefSpeed", "Chef Speed", Ui.Icons.Chefs, C.Mint),
		boostChip(3, "Luck", "Luck", "Luck", Ui.Icons.Clover, C.Good),
		boostChip(4, "BakeSpeed", "BakeSpeed", "Bake Speed", Ui.Icons.Baking, C.Lemon),
		chip({
			Order = 5,
			Name = "Money",
			Icon = Ui.Icons.CoinBag,
			Color = C.Money,
			Value = function()
				return times((money()))
			end,
			Title = function()
				return `Money {times((money()))}`
			end,
			Text = function()
				local _, lines = money()
				return joinLines(lines, "Rebirth, pets, auras, the Index\nand friends raise it.")
			end,
		}),
	}) :: Frame
end

return Multipliers
