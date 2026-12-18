-- A Rebirth fa (GDD 3.8), méhsejt nézetben: a közepén a Rebirth hatszög, onnan hat ág (Config.Rebirth.Tree.Branches),
-- egy perk minden szintje külön hatszög az ágán. Teljes képernyős, saját ScreenGui a HUD fölött; a
-- State.window() == "RebirthTree" nyitja (a Rebirth ablak "Tree" füléről), a CLOSE a Rebirth ablakra lép vissza.
-- A mentés és a szerver nem változott: a perk szintje a State.perks()[perk], a vásárlás Remotes.BuyPerk(perk), ami a
-- következő szintet veszi meg – ezért mindig csak az ág következő hatszöge vehető meg.
--
-- A hatszögek állapota:
--   Owned  = megvan (a szint <= a perk szintje): lila hatszög
--   Open   = a következő szint: sötét hatszög az árral (piros, ha nincs elég token); ha van rá token, a neve billeg
--   Locked = későbbi szint: halvány szürke hatszög
--
-- Kezelés: egérrel / kontrollerrel a hover (kijelölés) kártyát mutat, a kattintás megveszi a megvehető szintet.
-- Érintéssel az első koppintás kijelöli (kártya, rajta UNLOCK gomb), a második megveszi. Húzással a fa mozgatható,
-- görgővel / két ujjal nagyítható.
-- Amíg nyitva van, csak a fa látszik: a PlayerGui többi ScreenGui-ja (HUD, topbar ikonok, dev panel) kikapcsol,
-- záráskor azok kapcsolnak vissza, amiket a fa kapcsolt ki.
local ContextActionService = game:GetService("ContextActionService")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TextService = game:GetService("TextService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Vide = require(ReplicatedStorage.Packages.Vide)
local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local NumberFormat = require(Shared.NumberFormat)
local Remotes = require(Shared.Remotes)
local Ui = require(Shared.Ui)
local Audio = require(script.Parent.Audio)
local WorldSfx = require(script.Parent.WorldSfx)
local Gamepad = require(script.Parent.Gamepad)
local Kit = require(script.Parent.Kit)
local State = require(script.Parent.State)
local Theme = require(script.Parent.Theme)

local create = Vide.create
local source = Vide.source
local C = Theme.Colors
local P = Theme.Palettes
local Tree = Config.Rebirth.Tree

local WINDOW = "RebirthTree"
local SQRT3 = math.sqrt(3)
local R = 58 -- a hatszög sugara (csúcs a középtől): 2R széles, √3·R magas
local K = R / 48 -- a hatszögön belüli elemek 48-as sugárra vannak méretezve
local GAP = 6 -- a hézag két szomszédos hatszög éle között
local STEP = R + GAP / SQRT3 -- a rács sugara: két szomszéd középpontja √3·STEP-re van
local MARGIN = 24
local CONTENT_W, CONTENT_H = 1000, 660
local VIEW_W, VIEW_H = CONTENT_W - 20, CONTENT_H - 150 -- a fának jutó hely a fejléc és a CLOSE között
local CARD_W, CARD_H = 250, 190
local DRAG_START = 10 -- ennyi px mozgás után húzás a kattintásból

local DARK = {
	top = Color3.fromHex("363A4E"),
	bottom = Color3.fromHex("15171F"),
	lip = Color3.fromHex("06070B"),
	light = Color3.fromHex("7A8099"),
}
local LOCKED = {
	top = Color3.fromHex("4C5064"),
	bottom = Color3.fromHex("2A2D3A"),
	lip = Color3.fromHex("14151C"),
	light = Color3.fromHex("8A90A8"),
}

type Status = "Owned" | "Open" | "Locked"
type Spec = { id: string, perk: string?, level: number, q: number, r: number }

local function tween(
	instance: Instance,
	time: number,
	props: { [string]: any },
	style: Enum.EasingStyle?,
	direction: Enum.EasingDirection?,
	delay: number?
): Tween
	local t = TweenService:Create(
		instance,
		TweenInfo.new(time, style or Enum.EasingStyle.Quad, direction or Enum.EasingDirection.Out, 0, false, delay or 0),
		props
	)
	t:Play()
	return t
end

----------------------------------------------------------------------------------------------------------------------
-- A rács: lapos tetejű hatszögek axiális koordinátákkal.

local SPECS: { Spec } = { { id = "Root", perk = nil, level = 0, q = 0, r = 0 } }
for _, perk in Tree.Order do
	local steps = Tree.Branches[perk]
	local q, r = 0, 0
	for level = 1, Tree.Perks[perk].Max do
		local step = steps[math.min(level, #steps)]
		q += step[1]
		r += step[2]
		table.insert(SPECS, { id = perk .. level, perk = perk, level = level, q = q, r = r })
	end
end

local function axial(spec: Spec): Vector2
	return Vector2.new(STEP * 1.5 * spec.q, STEP * SQRT3 * (spec.r + spec.q / 2))
end

local HEX = Vector2.new(2 * R, SQRT3 * R)
local LOW, BOARD
do
	local low, high = Vector2.zero, Vector2.zero
	for _, spec in SPECS do
		low, high = low:Min(axial(spec)), high:Max(axial(spec))
	end
	LOW = low
	BOARD = high - low + HEX + Vector2.one * MARGIN * 2
end
-- az egész fa beleférjen a képernyőbe: ez az alap nagyítás
local FIT = math.min(1, VIEW_W / BOARD.X, VIEW_H / BOARD.Y)
local ZOOM_MIN, ZOOM_MAX = FIT * 0.85, 1.8

local function center(spec: Spec): Vector2
	return axial(spec) - LOW + HEX / 2 + Vector2.one * MARGIN
end

local function statusOf(spec: Spec, perks: { [string]: number }): Status
	if not spec.perk then
		return "Owned"
	end
	local level = perks[spec.perk] or 0
	return if level >= spec.level then "Owned" elseif level == spec.level - 1 then "Open" else "Locked"
end

-- Egy perk teljes hatása az adott szinten (pl. "+30%").
local function valueText(perk: string, level: number): string
	local definition = Tree.Perks[perk]
	if perk == "StartMoney" then
		return `x{NumberFormat.short(definition.Step ^ level)}`
	elseif perk == "Money" or perk == "OfflineRate" then
		return `+{math.floor(definition.Step * level * 100 + 0.5)}%`
	elseif perk == "OfflineTime" then
		return `+{math.floor(definition.Step * level / 3600)}h`
	end
	return `+{definition.Step * level}`
end

local function hexImage(name: string, image: string, radius: number, color: Color3, z: number): ImageLabel
	local label = Instance.new("ImageLabel")
	label.Name = name
	label.AnchorPoint = Vector2.new(0.5, 0.5)
	label.Position = UDim2.fromScale(0.5, 0.5)
	label.Size = UDim2.fromOffset(radius * 2, radius * SQRT3)
	label.BackgroundTransparency = 1
	label.Image = image
	label.ImageColor3 = color
	label.ZIndex = z
	return label
end

-- A legnagyobb betűméret, amivel a szöveg tördelve belefér a dobozba úgy, hogy egyik szó se törjön ketté.
local function fitTextSize(text: string, box: Vector2, max: number, min: number): number
	for size = max, min + 1, -1 do
		local fits = TextService:GetTextSize(text, size, Enum.Font.FredokaOne, Vector2.new(box.X, math.huge)).Y <= box.Y
		for word in string.gmatch(text, "%S+") do
			if
				TextService:GetTextSize(word, size, Enum.Font.FredokaOne, Vector2.new(math.huge, math.huge)).X > box.X
			then
				fits = false
			end
		end
		if fits then
			return size
		end
	end
	return min
end

type Node = {
	spec: Spec,
	button: ImageButton,
	scale: UIScale,
	highlight: ImageLabel,
	lip: ImageLabel,
	face: ImageLabel,
	gradient: UIGradient,
	ring: ImageLabel,
	name: TextLabel,
	cost: Frame?,
	costText: TextLabel?,
	tier: TextLabel?,
	status: Status,
	affordable: boolean,
	phase: number,
}

return function()
	local hovered = source(nil :: string?)
	local pinned = source(nil :: string?)
	local message = source("")
	local nodes: { [string]: Node } = {}
	local isOpen = false
	local transition = 0
	local messageId = 0
	local pending: { [string]: number } = {} -- perk → eddig várunk a szerver válaszára (dupla kattintás ellen)

	local function focus(): string?
		return hovered() or pinned()
	end

	local function flash(text: string)
		messageId += 1
		local id = messageId
		message(text)
		task.delay(2, function()
			if id == messageId then
				message("")
			end
		end)
	end

	-- a nézet: húzás (pan) és nagyítás
	local pan = Vector2.zero
	local zoom = FIT
	local dragged = false

	local nodeLayer = create("Frame")({
		Name = "Nodes",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		ZIndex = 2,
	}) :: Frame
	local fxLayer =
		create("Frame")({ Name = "Fx", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = 5 }) :: Frame
	local noSelection = create("ImageLabel")({ BackgroundTransparency = 1, ImageTransparency = 1 }) :: ImageLabel

	------------------------------------------------------------------------------------------------------------------
	-- vásárlás

	local function shake(node: Node)
		local c = center(node.spec)
		task.spawn(function()
			for _, dx in { -9, 8, -6, 4, -2, 0 } do
				node.button.Position = UDim2.fromOffset(c.X + dx, c.Y)
				task.wait(0.035)
			end
		end)
	end

	local function buy(node: Node)
		local perk = node.spec.perk
		if not perk or node.status == "Owned" then
			return
		end
		if node.status ~= "Open" then
			Audio.play("Error")
			shake(node)
			flash("Unlock the level before it first!")
			return
		end
		if Vide.untrack(State.tokens) < Tree.TokenCost then
			Audio.play("Error")
			shake(node)
			flash("Not enough Rebirth Tokens!")
			return
		end
		if (pending[perk] or 0) > os.clock() then
			return
		end
		pending[perk] = os.clock() + 1.5
		Remotes.BuyPerk:FireServer(perk)
	end

	local function press(node: Node)
		if not isOpen or dragged then
			return
		end
		local id = node.spec.id
		if node.status == "Open" and (Gamepad.mode() ~= "Touch" or Vide.untrack(pinned) == id) then
			pinned(id)
			buy(node)
			return
		end
		Audio.play("Click")
		pinned(if Vide.untrack(pinned) == id then nil else id)
		node.scale.Scale = 0.85
		tween(node.scale, 0.35, { Scale = 1.1 }, Enum.EasingStyle.Back)
	end

	------------------------------------------------------------------------------------------------------------------
	-- a hatszögek

	for index, spec in SPECS do
		local definition = if spec.perk then Tree.Perks[spec.perk] else nil
		local c = center(spec)
		local button = Instance.new("ImageButton")
		button.Name = spec.id
		button.AnchorPoint = Vector2.new(0.5, 0.5)
		button.Position = UDim2.fromOffset(c.X, c.Y)
		button.Size = UDim2.fromOffset(HEX.X, HEX.Y)
		button.BackgroundTransparency = 1
		button.AutoButtonColor = false
		button.SelectionImageObject = noSelection
		button.ZIndex = 2
		local scale = Instance.new("UIScale")
		scale.Parent = button

		local highlight = hexImage("Highlight", Ui.Textures.HexFill, R + 8, C.White, 2)
		highlight.Position = UDim2.new(0.5, 0, 0.5, 2)
		highlight.ImageTransparency = 1
		highlight.Parent = button

		local border = hexImage("Border", Ui.Textures.HexFill, R + 3, C.Ink, 3)
		border.Position = UDim2.new(0.5, 0, 0.5, 2)
		local lip = hexImage("Lip", Ui.Textures.HexFill, R, DARK.lip, 4)
		lip.Position = UDim2.new(0.5, 0, 0.5, 4)
		local face = hexImage("Face", Ui.Textures.HexFill, R - 1, C.White, 5)
		face.Position = UDim2.new(0.5, 0, 0.5, -1)
		local gradient = Instance.new("UIGradient")
		gradient.Rotation = 90
		gradient.Parent = face
		local ringLine = hexImage("Ring", Ui.Textures.HexRing, R - 1, DARK.light, 6)
		ringLine.Position = face.Position
		for _, part in { border, lip, face, ringLine } do
			part.Parent = button
		end

		local nameText = if definition then definition.Name else "Rebirth"
		local nameSize = Vector2.new(HEX.X * 0.74, 40 * K)
		local name = Ui.text({
			Name = "Label",
			Text = nameText,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Size = UDim2.fromOffset(nameSize.X, nameSize.Y),
			TextSize = fitTextSize(nameText, nameSize, math.round(19 * K), 9),
			TextWrapped = true,
			ZIndex = 8,
		})
		name.Parent = button

		local cost: Frame? = nil
		local costText: TextLabel? = nil
		local tierLabel: TextLabel? = nil
		if definition then
			-- az ár: token + összeg, középre
			local holder = Instance.new("Frame")
			holder.Name = "Cost"
			holder.AnchorPoint = Vector2.new(0.5, 0.5)
			holder.Position = UDim2.new(0.5, 0, 0.5, 26 * K)
			holder.Size = UDim2.fromOffset(HEX.X * 0.8, 18 * K)
			holder.BackgroundTransparency = 1
			holder.ZIndex = 8
			Ui.list(holder, 2, true)
			local token = Ui.icon(Ui.Icons.RebirthToken, 17 * K)
			token.ZIndex = 8
			token.LayoutOrder = 1
			token.Parent = holder
			local amount = Ui.text({
				Name = "Amount",
				Text = tostring(Tree.TokenCost),
				Size = UDim2.fromOffset(0, 18 * K),
				AutomaticSize = Enum.AutomaticSize.X,
				TextSize = math.round(16 * K),
				LayoutOrder = 2,
				ZIndex = 8,
			})
			amount.Parent = holder
			holder.Parent = button
			cost, costText = holder, amount

			-- a szint száma a felső élen, a név fölött
			local label = Ui.text({
				Name = "Tier",
				Text = tostring(spec.level),
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.new(0.5, 0, 0.5, -33 * K),
				Size = UDim2.fromOffset(18 * K, 16 * K),
				TextSize = math.round(17 * K),
				TextColor3 = P.Yellow.light,
				ZIndex = 9,
			})
			label.Parent = button
			tierLabel = label
		else
			-- a közép: a Rebirth ikon a név fölött
			local icon = Ui.icon(Ui.Icons.Rebirth, 44 * K)
			icon.AnchorPoint = Vector2.new(0.5, 0.5)
			icon.Position = UDim2.new(0.5, 0, 0.5, -12 * K)
			icon.ZIndex = 8
			icon.Parent = button
			name.Position = UDim2.new(0.5, 0, 0.5, 26 * K)
			name.Size = UDim2.fromOffset(nameSize.X, 20 * K)
			name.TextSize = math.round(16 * K)
		end

		button.Parent = nodeLayer
		local node: Node = {
			spec = spec,
			button = button,
			scale = scale,
			highlight = highlight,
			lip = lip,
			face = face,
			gradient = gradient,
			ring = ringLine,
			name = name,
			cost = cost,
			costText = costText,
			tier = tierLabel,
			status = "Locked",
			affordable = false,
			phase = index * 0.7,
		}
		nodes[spec.id] = node

		local function enter()
			if isOpen and Gamepad.mode() ~= "Touch" then
				hovered(spec.id)
				Audio.play("Hover")
				tween(scale, 0.18, { Scale = 1.1 }, Enum.EasingStyle.Back)
			end
		end
		local function leave()
			if Vide.untrack(hovered) == spec.id then
				hovered(nil)
			end
			if isOpen then
				tween(scale, 0.18, { Scale = 1 }, Enum.EasingStyle.Back)
			end
		end
		button.MouseEnter:Connect(enter)
		button.MouseLeave:Connect(leave)
		button.SelectionGained:Connect(enter)
		button.SelectionLost:Connect(leave)
		button.Activated:Connect(function()
			press(node)
		end)
	end

	local function restyle(node: Node, perks: { [string]: number }, tokens: number)
		local status = statusOf(node.spec, perks)
		node.status = status
		node.affordable = status == "Open" and tokens >= Tree.TokenCost
		local look = if status == "Owned" then P.Purple elseif status == "Open" then DARK else LOCKED
		node.gradient.Color = ColorSequence.new(look.top, look.bottom)
		node.lip.ImageColor3 = look.lip
		node.ring.ImageColor3 = look.light
		node.ring.ImageTransparency = if status == "Owned" then 0.2 else 0.55
		local faded = if status == "Locked" then 0.45 else 0
		node.face.ImageTransparency = faded * 0.6
		node.name.TextTransparency = faded
		if node.tier then
			node.tier.TextTransparency = faded
		end
		if node.cost and node.costText then
			node.cost.Visible = status == "Open"
			node.costText.TextColor3 = if node.affordable then C.White else C.Bad
			-- megvehetőn alatta az ár is kell, ezért a név feljebb csúszik
			node.name.Position = UDim2.new(0.5, 0, 0.5, (if status == "Open" then -6 else 2) * K)
		end
	end

	-- vásárlás: villanás, pörgés, lökéshullám, szikrák
	local function celebrate(node: Node)
		local light = P.Purple.light
		local c = center(node.spec)
		WorldSfx.play2D("SkillBuy")
		local white = hexImage("Flash", Ui.Textures.HexFill, R, C.White, 10)
		white.Parent = node.button
		tween(white, 0.35, { ImageTransparency = 1 }, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, 0.08)
		task.delay(0.5, white.Destroy, white)
		node.button.Rotation = -200
		node.scale.Scale = 1.6
		tween(node.button, 0.6, { Rotation = 0 }, Enum.EasingStyle.Back)
		tween(node.scale, 0.6, { Scale = 1 }, Enum.EasingStyle.Elastic)
		for i = 1, 2 do
			local wave = hexImage("Wave", Ui.Textures.HexRing, R, light, 1)
			wave.Position = UDim2.fromOffset(c.X, c.Y)
			wave.Parent = fxLayer
			local s = Instance.new("UIScale")
			s.Parent = wave
			local delay = (i - 1) * 0.1
			tween(s, 0.6, { Scale = 2.6 + i }, Enum.EasingStyle.Quart, Enum.EasingDirection.Out, delay)
			tween(wave, 0.6, { ImageTransparency = 1 }, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, delay)
			task.delay(0.8, wave.Destroy, wave)
		end
		Kit.burst(fxLayer, UDim2.fromOffset(c.X, c.Y), light, 16, 1.6)
	end

	-- a megvehetővé vált következő szint átfordul
	local function reveal(node: Node, delay: number)
		node.scale.Scale = 0
		node.button.Rotation = 90
		tween(node.scale, 0.45, { Scale = 1 }, Enum.EasingStyle.Back, Enum.EasingDirection.Out, delay)
		tween(node.button, 0.45, { Rotation = 0 }, Enum.EasingStyle.Back, Enum.EasingDirection.Out, delay)
	end

	local previous: { [string]: Status }? = nil
	Vide.effect(function()
		local perks, tokens = State.perks(), State.tokens()
		for _, node in nodes do
			restyle(node, perks, tokens)
		end
		table.clear(pending)
		if previous and isOpen then
			for id, node in nodes do
				local before = previous[id]
				if node.status == "Owned" and before ~= "Owned" then
					celebrate(node)
				elseif node.status == "Open" and before == "Locked" then
					reveal(node, 0.3)
				end
			end
		end
		local now = {}
		for id, node in nodes do
			now[id] = node.status
		end
		previous = now
	end)

	-- a kijelölt hatszög a szomszédai fölé kerül (a fehér pereme ne csússzon alájuk)
	Vide.effect(function()
		local id = focus()
		for other, node in nodes do
			node.button.ZIndex = if other == id then 3 else 2
			if other ~= id then
				node.highlight.ImageTransparency = 1
			end
		end
	end)

	-- amíg nyitva van: a kijelölt perem lüktet; a megvehető szintek neve megnyitáskor billeg egy kicsit
	local WOBBLE_TIME = 1.2
	local clock = 0
	local wobbleFrom = 0
	RunService.Heartbeat:Connect(function(dt)
		if not isOpen then
			return
		end
		clock += dt
		local fade = math.max(0, 1 - (clock - wobbleFrom) / WOBBLE_TIME)
		fade *= fade
		local focused = Vide.untrack(focus)
		for id, node in nodes do
			if id == focused then
				node.highlight.ImageTransparency = 0.2 - 0.2 * math.sin(clock * 6)
			end
			node.name.Rotation = if node.affordable then math.sin(clock * 9 + node.phase) * 7 * fade else 0
		end
	end)

	------------------------------------------------------------------------------------------------------------------
	-- az infó-kártya a kijelölt hatszög mellett (a fa szélei felé nyílik, hogy ne takarja a fát)

	type Focus = { node: Node, spec: Spec, status: Status, affordable: boolean }
	local function focusNode(): Focus?
		local id = focus()
		local node = id and nodes[id]
		if not node then
			return nil
		end
		local status = statusOf(node.spec, State.perks())
		return {
			node = node,
			spec = node.spec,
			status = status,
			affordable = status == "Open" and State.tokens() >= Tree.TokenCost,
		}
	end

	local cardScale = create("UIScale")({}) :: UIScale
	local card = Kit.darkBox({
		Name = "Card",
		Fill = C.Panel,
		Transparency = 0.08,
		ZIndex = 20,
		Size = UDim2.fromOffset(CARD_W, CARD_H),
		Visible = function()
			return focusNode() ~= nil
		end,
		AnchorPoint = function()
			local f = focusNode()
			return if f and axial(f.spec).X < 0 then Vector2.new(1, 0.5) else Vector2.new(0, 0.5)
		end,
		Position = function()
			local f = focusNode()
			if not f then
				return UDim2.new()
			end
			local c = center(f.spec)
			local side = if axial(f.spec).X < 0 then -1 else 1
			local y = math.clamp(c.Y, CARD_H / 2 - MARGIN, BOARD.Y - CARD_H / 2 + MARGIN)
			return UDim2.fromOffset(c.X + side * (R + 14), y)
		end,
		cardScale,
		Kit.text({
			Name = "Title",
			Text = function()
				local f = focusNode()
				if not f then
					return ""
				elseif not f.spec.perk then
					return "Rebirth Tree"
				end
				return `{Tree.Perks[f.spec.perk].Name} {f.spec.level}/{Tree.Perks[f.spec.perk].Max}`
			end,
			TextSize = 26,
			Position = UDim2.fromOffset(10, 10),
			Size = UDim2.new(1, -20, 0, 30),
			ZIndex = 21,
		}),
		Kit.text({
			Name = "Effect",
			RichText = true,
			Text = function()
				local f = focusNode()
				if not f then
					return ""
				elseif not f.spec.perk then
					return "Permanent perks that stay after every rebirth."
				end
				local total = valueText(f.spec.perk, f.spec.level)
				return `{Tree.Perks[f.spec.perk].Description}\n<font color="#FFFFFF">Total here: {total}</font>`
			end,
			TextSize = 18,
			TextColor3 = P.Green.light,
			Gradient = false,
			TextWrapped = true,
			Position = UDim2.fromOffset(10, 42),
			Size = UDim2.new(1, -20, 0, 62),
			ZIndex = 21,
		}),
		Kit.text({
			Name = "Info",
			Text = function()
				local f = focusNode()
				if not f then
					return ""
				elseif not f.spec.perk then
					local tokens = State.tokens()
					return `Every rebirth gives {Config.Rebirth.TokensPerRebirth} token. You have {tokens}.`
				elseif f.status == "Owned" then
					return "UNLOCKED"
				elseif f.status == "Open" then
					return `Cost: {Tree.TokenCost} Rebirth Token{if Tree.TokenCost == 1 then "" else "s"}`
				end
				return `Needs: {Tree.Perks[f.spec.perk].Name} {f.spec.level - 1}`
			end,
			TextSize = 16,
			TextColor3 = function()
				local f = focusNode()
				return if f and f.status == "Owned" and f.spec.perk then C.Good else C.Muted
			end,
			Gradient = false,
			TextWrapped = true,
			Position = UDim2.fromOffset(10, 106),
			Size = UDim2.new(1, -20, 0, 30),
			ZIndex = 21,
		}),
		-- érintéssel gomb, egérrel / kontrollerrel csak tipp (ott a kattintás vesz)
		Kit.button({
			Name = "Unlock",
			Text = "UNLOCK",
			TextSize = 24,
			Color = function()
				local f = focusNode()
				return if f and f.affordable then "Green" else "Gray"
			end,
			Visible = function()
				local f = focusNode()
				return f ~= nil and f.status == "Open" and Gamepad.mode() == "Touch"
			end,
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.new(0.5, 0, 1, -10),
			Size = UDim2.fromOffset(CARD_W - 30, 44),
			ZIndex = 21,
			Activated = function()
				local f = Vide.untrack(focusNode)
				if f and not dragged then
					buy(f.node)
				end
			end,
		}),
		Kit.text({
			Name = "Hint",
			Text = function()
				local f = focusNode()
				if not f or f.status ~= "Open" or Gamepad.mode() == "Touch" then
					return ""
				elseif not f.affordable then
					return "Not enough tokens"
				end
				return if Gamepad.mode() == "Gamepad" then "Press A to unlock!" else "Click to unlock!"
			end,
			TextSize = 22,
			TextColor3 = function()
				local f = focusNode()
				return if f and f.affordable then P.Yellow.light else C.Bad
			end,
			Gradient = false,
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.new(0.5, 0, 1, -14),
			Size = UDim2.new(1, -20, 0, 28),
			ZIndex = 21,
		}),
	}) :: Frame

	local lastFocus: string? = nil
	Vide.effect(function()
		local f = focusNode()
		local id = f and f.spec.id
		if id and id ~= lastFocus then
			-- a kártya a nagyítástól függetlenül ugyanakkora marad
			cardScale.Scale = 0.85 / zoom
			tween(cardScale, 0.25, { Scale = 1 / zoom }, Enum.EasingStyle.Back)
		end
		lastFocus = id
	end)

	local cardLayer = create("Frame")({
		Name = "Cards",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		ZIndex = 10,
		card,
	}) :: Frame

	------------------------------------------------------------------------------------------------------------------
	-- a képernyő

	local backdrop = create("TextButton")({
		Name = "Backdrop",
		Text = "",
		AutoButtonColor = false,
		-- túllóg a biztonsági sávon: telefonon oldalt és alul is sötétít
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.new(1, 400, 1, 400),
		BackgroundColor3 = Color3.fromHex("070912"),
		BackgroundTransparency = 1,
		Selectable = false,
		Activated = function()
			if not dragged then
				pinned(nil)
			end
		end,
	}) :: TextButton

	local stageScale = Kit.fitScale(CONTENT_W, CONTENT_H - 140)
	local zoomScale = create("UIScale")({ Scale = zoom }) :: UIScale
	local appearScale = create("UIScale")({}) :: UIScale
	local boardHolder = create("Frame")({
		Name = "BoardHolder",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0.5, 6),
		Size = UDim2.fromOffset(BOARD.X, BOARD.Y),
		BackgroundTransparency = 1,
		zoomScale,
		create("Frame")({
			Name = "Board",
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			appearScale,
			nodeLayer,
			fxLayer,
			cardLayer,
		}),
	}) :: Frame

	local function applyView(smooth: boolean?)
		local limit = BOARD * zoom / 2
		pan = Vector2.new(math.clamp(pan.X, -limit.X, limit.X), math.clamp(pan.Y, -limit.Y, limit.Y))
		local position = UDim2.new(0.5, pan.X, 0.5, 6 + pan.Y)
		cardScale.Scale = 1 / zoom
		if smooth then
			tween(boardHolder, 0.12, { Position = position })
			tween(zoomScale, 0.12, { Scale = zoom })
		else
			boardHolder.Position = position
			zoomScale.Scale = zoom
		end
	end

	-- felül középen a cím és a tokenek
	local header = create("Frame")({
		Name = "Header",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0),
		Size = UDim2.fromOffset(760, 64),
		BackgroundTransparency = 1,
		ZIndex = 3,
		create("UIListLayout")({
			FillDirection = Enum.FillDirection.Horizontal,
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			SortOrder = Enum.SortOrder.LayoutOrder,
			Padding = UDim.new(0, 8),
		}),
		Kit.text({
			Name = "Title",
			LayoutOrder = 1,
			Text = "Rebirth Tree",
			TextSize = 40,
			StrokeThickness = 4,
			Size = UDim2.fromOffset(0, 56),
			AutomaticSize = Enum.AutomaticSize.X,
		}),
		create("Frame")({ Name = "Gap", LayoutOrder = 2, Size = UDim2.fromOffset(28, 1), BackgroundTransparency = 1 }),
		create("ImageLabel")({
			Name = "TokenIcon",
			LayoutOrder = 3,
			Size = UDim2.fromOffset(50, 50),
			BackgroundTransparency = 1,
			Image = Ui.Icons.RebirthToken,
			ScaleType = Enum.ScaleType.Fit,
		}),
		Kit.text({
			Name = "Tokens",
			LayoutOrder = 4,
			Text = function()
				local tokens = State.tokens()
				return `{tokens} Token{if tokens == 1 then "" else "s"}`
			end,
			TextSize = 40,
			StrokeThickness = 4,
			Gradient = ColorSequence.new(P.Yellow.light, P.Yellow.bottom),
			Size = UDim2.fromOffset(0, 56),
			AutomaticSize = Enum.AutomaticSize.X,
		}),
	}) :: Frame

	local function leaveTree()
		State.window("Rebirth")
	end

	local closeHolder = create("Frame")({
		Name = "CloseHolder",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.fromScale(0.5, 1),
		Size = UDim2.fromOffset(240, 72),
		BackgroundTransparency = 1,
		ZIndex = 3,
		Kit.button({
			Name = "Close",
			Color = "Red",
			Text = "CLOSE",
			TextSize = 36,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(230, 62),
			Glyph = Gamepad.Keys.Close,
			Activated = leaveTree,
		}),
	}) :: Frame

	local root = create("Frame")({
		Name = "Root",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Visible = false,
		backdrop,
		create("Frame")({
			Name = "Stage",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(CONTENT_W, CONTENT_H),
			BackgroundTransparency = 1,
			ZIndex = 2,
			stageScale,
			header,
			boardHolder,
			Kit.text({
				Name = "Message",
				Text = message,
				TextSize = 26,
				TextColor3 = C.Bad,
				Gradient = false,
				AnchorPoint = Vector2.new(0.5, 1),
				Position = UDim2.new(0.5, 0, 1, -76),
				Size = UDim2.fromOffset(600, 30),
				ZIndex = 4,
			}),
			closeHolder,
		}),
	}) :: Frame

	------------------------------------------------------------------------------------------------------------------
	-- húzás és nagyítás

	local held: InputObject? = nil
	local pressStart = Vector2.zero
	local panStart = Vector2.zero
	local pinching = false
	local pinchStart = 1

	local function isPress(input: InputObject): boolean
		return input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch
	end

	UserInputService.InputBegan:Connect(function(input)
		if not isOpen then
			return
		end
		if input.KeyCode == Gamepad.Keys.Close then
			leaveTree()
		elseif isPress(input) and not held then
			held = input
			pressStart = Vector2.new(input.Position.X, input.Position.Y)
			panStart = pan
			dragged = false
		end
	end)
	UserInputService.InputChanged:Connect(function(input)
		local current = held
		if not (isOpen and current) or pinching then
			return
		end
		local moved = if current.UserInputType == Enum.UserInputType.MouseButton1
			then input.UserInputType == Enum.UserInputType.MouseMovement
			else input == current
		if not moved then
			return
		end
		local delta = Vector2.new(input.Position.X, input.Position.Y) - pressStart
		if not dragged and delta.Magnitude < DRAG_START then
			return
		end
		dragged = true
		pan = panStart + delta / math.max(stageScale.Scale, 0.1)
		applyView()
	end)
	UserInputService.InputEnded:Connect(function(input)
		local current = held
		if current and (input == current or input.UserInputType == current.UserInputType and isPress(input)) then
			held = nil
		end
	end)
	UserInputService.TouchPinch:Connect(function(_, pinchScale, _, state)
		if not isOpen then
			return
		end
		if state == Enum.UserInputState.Begin then
			pinching = true
			dragged = true
			pinchStart = zoom
		elseif state == Enum.UserInputState.Change then
			zoom = math.clamp(pinchStart * pinchScale, ZOOM_MIN, ZOOM_MAX)
			applyView()
		else
			pinching = false
		end
	end)

	-- a görgő a fát nagyítja, nem a kamerát
	local function onWheel(_: string, state: Enum.UserInputState, input: InputObject): Enum.ContextActionResult
		if state == Enum.UserInputState.Change then
			zoom = math.clamp(zoom * (1 + 0.12 * input.Position.Z), ZOOM_MIN, ZOOM_MAX)
			applyView(true)
		end
		return Enum.ContextActionResult.Sink
	end

	------------------------------------------------------------------------------------------------------------------
	-- nyitás / zárás

	local function ring(spec: Spec): number
		return spec.level
	end

	-- a többi ScreenGui elrejtése, amíg a fa nyitva van (ami közben jelenik meg, az is)
	local screen: ScreenGui
	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
	local hiddenGuis: { [ScreenGui]: boolean } = {}
	local function hideGui(gui: Instance)
		if isOpen and gui:IsA("ScreenGui") and gui ~= screen and gui.Enabled then
			hiddenGuis[gui] = true
			gui.Enabled = false
		end
	end
	local function hideOthers()
		for _, gui in playerGui:GetChildren() do
			hideGui(gui)
		end
	end
	local function showOthers()
		for gui in hiddenGuis do
			if gui.Parent then
				gui.Enabled = true
			end
		end
		table.clear(hiddenGuis)
	end
	playerGui.ChildAdded:Connect(hideGui)

	local function open()
		transition += 1
		isOpen = true
		root.Visible = true
		hideOthers()
		hovered(nil)
		pinned(nil)
		pan, zoom = Vector2.zero, FIT
		applyView()
		ContextActionService:BindActionAtPriority(
			"RebirthTreeZoom",
			onWheel,
			false,
			Enum.ContextActionPriority.High.Value,
			Enum.UserInputType.MouseWheel
		)

		backdrop.BackgroundTransparency = 1
		tween(backdrop, 0.3, { BackgroundTransparency = 0.12 })
		appearScale.Scale = 0.9
		tween(appearScale, 0.45, { Scale = 1 }, Enum.EasingStyle.Back)
		header.Position = UDim2.new(0.5, 0, 0, -100)
		tween(
			header,
			0.45,
			{ Position = UDim2.fromScale(0.5, 0) },
			Enum.EasingStyle.Back,
			Enum.EasingDirection.Out,
			0.05
		)
		closeHolder.Position = UDim2.new(0.5, 0, 1, 120)
		tween(
			closeHolder,
			0.45,
			{ Position = UDim2.fromScale(0.5, 1) },
			Enum.EasingStyle.Back,
			Enum.EasingDirection.Out,
			0.2
		)

		-- a hatszögek a középtől hullámban pörögve ugranak be
		local farthest = 0
		for _, node in nodes do
			local step = ring(node.spec)
			farthest = math.max(farthest, step)
			local delay = 0.1 + step * 0.07
			node.scale.Scale = 0
			node.button.Rotation = -120
			node.button.ZIndex = 2
			tween(node.scale, 0.45, { Scale = 1 }, Enum.EasingStyle.Back, Enum.EasingDirection.Out, delay)
			tween(node.button, 0.5, { Rotation = 0 }, Enum.EasingStyle.Back, Enum.EasingDirection.Out, delay)
		end
		for step = 0, farthest do
			task.delay(0.1 + step * 0.07, function()
				if isOpen then
					WorldSfx.play2D("TreeRipple", 0.9 + step * 0.08)
				end
			end)
		end
		wobbleFrom = clock

		-- kontrollerrel az első megvehető szint (vagy a közép) lesz kijelölve
		if Gamepad.mode() == "Gamepad" then
			local first = nodes.Root
			for _, spec in SPECS do
				if nodes[spec.id].status == "Open" then
					first = nodes[spec.id]
					break
				end
			end
			GuiService.SelectedObject = first.button
		end
	end

	local function close()
		transition += 1
		local current = transition
		isOpen = false
		showOthers()
		held = nil
		hovered(nil)
		pinned(nil)
		ContextActionService:UnbindAction("RebirthTreeZoom")
		local selectedObject = GuiService.SelectedObject
		if selectedObject and selectedObject:IsDescendantOf(root) then
			GuiService.SelectedObject = nil
		end
		tween(backdrop, 0.25, { BackgroundTransparency = 1 })
		tween(appearScale, 0.22, { Scale = 0.85 }, Enum.EasingStyle.Back, Enum.EasingDirection.In)
		for _, node in nodes do
			tween(
				node.scale,
				0.18,
				{ Scale = 0 },
				Enum.EasingStyle.Back,
				Enum.EasingDirection.In,
				(5 - ring(node.spec)) * 0.015
			)
		end
		tween(header, 0.2, { Position = UDim2.new(0.5, 0, 0, -100) }, Enum.EasingStyle.Back, Enum.EasingDirection.In)
		tween(
			closeHolder,
			0.2,
			{ Position = UDim2.new(0.5, 0, 1, 120) },
			Enum.EasingStyle.Back,
			Enum.EasingDirection.In
		)
		task.delay(0.3, function()
			if current == transition then
				root.Visible = false
			end
		end)
	end

	Vide.effect(function()
		local want = State.window() == WINDOW
		if want and not isOpen then
			Vide.untrack(open)
		elseif not want and isOpen then
			Vide.untrack(close)
		end
	end)

	screen = create("ScreenGui")({
		Name = "RebirthTree",
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets,
		DisplayOrder = 5,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		root,
	})
	return screen
end
