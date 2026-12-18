-- GDD 3.5: a játékosnál lévő schnitzelek a feje felett tornyosulnak (vicces vizuál), mindenki látja.
-- A szerver a játékos "Carried" attribútumába írja a darabszámot, a "CarriedMix"-be a sütőszint-összetételt
-- (minden darab a saját szintjének voxel modelljét mutatja, a magasabb szintek alul).
-- A torony magassága: 10 darabig darabonként nő, utána logaritmikusan (max MAX_PIECES), tetején a szám.
-- Leadáskor (Remotes.Deposited) a torony darabjai ívben átrepülnek a leadó asztalra, "+n" felirattal.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TextService = game:GetService("TextService")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage.Shared.Config)
local Ui = require(ReplicatedStorage.Shared.Ui)
local NumberFormat = require(ReplicatedStorage.Shared.NumberFormat)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local SchnitzelModel = require(ReplicatedStorage.Shared.SchnitzelModel)
local LevelMix = require(ReplicatedStorage.Shared.LevelMix)
local State = require(script.Parent.Parent.UI.State)
local WorldSfx = require(script.Parent.Parent.UI.WorldSfx)

local Palette = Config.Palette
local Layout = Config.Plot

local FLY_TIME = 0.45
local FLY_STAGGER = 0.035
local FLY_MAX = 16
local HIDE_AFTER_DEPOSIT = 0.6 -- ennyi ideig nem rajzoljuk a saját tornyot (amíg az attribútum frissül)

local MAX_PIECES = 24
local PIECE_SIZE = Vector3.new(1.6, 0.28, 1.2)
local PIECE_MAX_WIDTH = 2.1
local PIECE_MAX_HEIGHT = 0.8 -- a magas modellek (Torony, Cordon Bleu) ne nyújtsák meg nagyon a tornyot
local GAP = 0.04
local HEAD_OFFSET = 1.1
local LABEL_SIZE = Vector2.new(5, 1.1) -- a fej feletti számláló mérete studban

type Tower = {
	pieces: { BasePart },
	label: BillboardGui,
	count: number,
	mixKey: string, -- a darabok ehhez az összetételhez + darabszámhoz készültek
	-- Config.Play.Stack: dőlés (oldalra, előre) és ugrás-rugó, rugós csillapítással
	lean: Vector2,
	leanSpeed: Vector2,
	bounce: number,
	bounceSpeed: number,
	lastVelocity: Vector3?,
}

local StackController = {}

local towers: { [Player]: Tower } = {}
local folder: Folder
local hiddenUntil = 0

local function pieceCount(carried: number): number
	if carried <= 0 then
		return 0
	end
	if carried <= 10 then
		return carried
	end
	return math.min(MAX_PIECES, 10 + math.floor(math.log(carried / 10, 2) * 2))
end

local function newPiece(index: number, level: number): BasePart
	local part = SchnitzelModel.new(PIECE_SIZE, SchnitzelModel.nameForLevel(level))
	SchnitzelModel.resize(part, PIECE_SIZE, PIECE_MAX_WIDTH, PIECE_MAX_HEIGHT)
	part:SetAttribute("Level", level)
	part.Name = "StackSchnitzel"
	part.CastShadow = false
	-- placeholder: enyhe árnyalat-váltás, hogy rétegesnek tűnjön
	SchnitzelModel.tint(part, if index % 2 == 0 then Palette.Schnitzel else Palette.Gold)
	part.Parent = folder
	return part
end

local function getTower(player: Player): Tower
	local tower = towers[player]
	if tower then
		return tower
	end

	local anchor = Instance.new("Part")
	anchor.Name = `StackLabel_{player.UserId}`
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.Transparency = 1
	anchor.Size = Vector3.new(0.1, 0.1, 0.1)
	anchor.Parent = folder

	local label = Instance.new("BillboardGui")
	label.Size = UDim2.fromScale(LABEL_SIZE.X, LABEL_SIZE.Y)
	label.StudsOffsetWorldSpace = Vector3.new(0, 0.8, 0)
	label.LightInfluence = 0
	label.MaxDistance = 80
	label.Adornee = anchor
	-- schnitzel ikon + szám egy sorban, középre igazítva
	local row = Instance.new("Frame")
	row.Name = "Row"
	row.BackgroundTransparency = 1
	row.Size = UDim2.fromScale(1, 1)
	row.Parent = label
	local list = Instance.new("UIListLayout")
	list.FillDirection = Enum.FillDirection.Horizontal
	list.HorizontalAlignment = Enum.HorizontalAlignment.Center
	list.VerticalAlignment = Enum.VerticalAlignment.Center
	list.Padding = UDim.new(0.02, 0)
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Parent = row
	local icon = Ui.icon(Ui.Icons.Schnitzel, 0)
	icon.LayoutOrder = 1
	icon.Size = UDim2.fromScale(LABEL_SIZE.Y / LABEL_SIZE.X * 0.9, 0.9)
	icon.Parent = row
	local text = Instance.new("TextLabel")
	text.Name = "Count"
	text.LayoutOrder = 2
	text.BackgroundTransparency = 1
	text.Size = UDim2.fromScale(0.5, 1)
	text.Font = Enum.Font.FredokaOne
	text.TextScaled = true
	text.TextColor3 = Palette.Gold
	Ui.worldText(text)
	text:GetPropertyChangedSignal("Text"):Connect(function()
		-- a szöveg szélessége a hosszához igazodik, hogy az ikon mellette maradjon
		local bounds = TextService:GetTextSize(text.Text, 100, Enum.Font.FredokaOne, Vector2.new(100000, 1000))
		local width = LABEL_SIZE.Y * bounds.X / math.max(bounds.Y, 1)
		text.Size = UDim2.fromScale(math.min(width / LABEL_SIZE.X, 0.75), 1)
	end)
	text.Parent = row
	label.Parent = anchor

	tower = {
		pieces = {},
		label = label,
		count = 0,
		mixKey = "",
		lean = Vector2.zero,
		leanSpeed = Vector2.zero,
		bounce = 0,
		bounceSpeed = 0,
	}
	towers[player] = tower
	return tower
end

local function removeTower(player: Player)
	local tower = towers[player]
	if not tower then
		return
	end
	for _, piece in tower.pieces do
		piece:Destroy()
	end
	if tower.label.Adornee then
		tower.label.Adornee:Destroy()
	end
	towers[player] = nil
end

-- Config.Play.Stack: a torony a tehetetlensége miatt a gyorsulással szemben dől (elindulás → hátra,
-- megállás → előre, kanyar → kifelé), és ugráskor / landoláskor szétrugózik. Két csillapított rugó.
local function wobble(tower: Tower, upright: CFrame, root: BasePart?, dt: number)
	local settings = Config.Play.Stack
	if not settings.Wobble or not root then
		return
	end
	local velocity = root.AssemblyLinearVelocity
	local change = upright:VectorToObjectSpace(velocity - (tower.lastVelocity or velocity))
	tower.lastVelocity = velocity
	-- lökés: a sebesség-változással arányos (oldalra: Z körüli, előre-hátra: X körüli dőlés)
	tower.leanSpeed += Vector2.new(change.X, -change.Z) * settings.Lean
	tower.bounceSpeed += math.abs(change.Y) * settings.JumpBounce * 0.6

	dt = math.min(dt, 1 / 20)
	local leanAccel = -tower.lean * 45 - tower.leanSpeed * 4.5
	tower.leanSpeed += leanAccel * dt
	tower.lean += tower.leanSpeed * dt
	if tower.lean.Magnitude > settings.MaxLean then
		tower.lean = tower.lean.Unit * settings.MaxLean
		tower.leanSpeed *= 0.5
	end
	local bounceAccel = -tower.bounce * 60 - tower.bounceSpeed * 4
	tower.bounceSpeed += bounceAccel * dt
	tower.bounce = math.clamp(tower.bounce + tower.bounceSpeed * dt, -0.5, settings.JumpBounce * 8)
end

local function update(dt: number)
	local now = os.clock()
	for _, player in Players:GetPlayers() do
		local carried = player:GetAttribute("Carried") or 0
		local character = player.Character
		local head = character and character:FindFirstChild("Head") :: BasePart?
		local wanted = if head then pieceCount(carried) else 0
		if player == Players.LocalPlayer and now < hiddenUntil then
			wanted = 0
		end
		-- Settings: Other Players' Stacks off
		if player ~= Players.LocalPlayer and not State.settings().otherStacks then
			wanted = 0
		end

		if wanted == 0 then
			removeTower(player)
			continue
		end

		local tower = getTower(player)
		local mixText = player:GetAttribute("CarriedMix") or ""
		local mixKey = `{mixText}|{wanted}`
		if tower.mixKey ~= mixKey then
			-- csak az a darab cserélődik, amelyiknek más lett a modellje
			tower.mixKey = mixKey
			local levels = LevelMix.distribute(LevelMix.decode(mixText), wanted)
			for i, level in levels do
				local piece = tower.pieces[i]
				if piece and piece:GetAttribute("Level") ~= level then
					piece:Destroy()
					piece = nil
				end
				if not piece then
					tower.pieces[i] = newPiece(i, level)
				end
			end
			while #tower.pieces > wanted do
				(table.remove(tower.pieces) :: BasePart):Destroy()
			end
		end

		-- a torony a fej felett, kicsit imbolyogva (a felső darabok jobban)
		local base = (head :: BasePart).CFrame * CFrame.new(0, (head :: BasePart).Size.Y / 2 + HEAD_OFFSET, 0)
		local upright = CFrame.new(base.Position) * CFrame.fromOrientation(0, select(2, base:ToOrientation()), 0)
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		wobble(tower, upright, root, dt)

		-- Config.Play.Stack: a torony meghajlik (minden darab egy kicsit tovább dől), ugrás után szétrugózik
		local count = #tower.pieces
		local bendForward, bendSide = tower.lean.Y / count, tower.lean.X / count
		local gap = GAP + math.max(0, tower.bounce) / count
		local cursor = upright * CFrame.new(0, -PIECE_SIZE.Y / 2, 0) -- a darabok magassága modellenként más
		local top = upright
		for index, piece in tower.pieces do
			cursor *= CFrame.Angles(bendForward, 0, bendSide)
			local sway = math.sin(now * 3 + index * 0.4) * 0.02 * index
			top = cursor * CFrame.new(sway, piece.Size.Y / 2, 0) * CFrame.Angles(0, index * 0.35, sway * 0.3)
			piece.CFrame = top
			cursor *= CFrame.new(0, piece.Size.Y + gap, 0)
		end

		local anchor = tower.label.Adornee :: BasePart
		anchor.CFrame = top
		local countLabel = tower.label:FindFirstChild("Count", true) :: TextLabel
		countLabel.Text = NumberFormat.short(carried)
		-- a saját számunkat a HUD mutatja, a fej felett csak másoknak írjuk ki
		tower.label.Enabled = player ~= Players.LocalPlayer
	end

	for player in towers do
		if player.Parent ~= Players then
			removeTower(player)
		end
	end
end

-- Egy darab ívben átrepül start → target, majd eltűnik.
local function fly(start: CFrame, target: CFrame, delay: number, level: number)
	local part = newPiece(math.random(1, 2), level)
	part.CFrame = start
	local alpha = Instance.new("NumberValue")
	alpha.Changed:Connect(function(a)
		local position = start.Position:Lerp(target.Position, a) + Vector3.new(0, math.sin(a * math.pi) * 3, 0)
		part.CFrame = CFrame.new(position) * start.Rotation:Lerp(target.Rotation, a)
	end)
	task.delay(delay, function()
		local tween = TweenService:Create(alpha, TweenInfo.new(FLY_TIME, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
			Value = 1,
		})
		tween.Completed:Once(function()
			part:Destroy()
			alpha:Destroy()
		end)
		tween:Play()
	end)
end

-- "+n" felirat az asztal felett, felfelé úszva.
local function popup(at: CFrame, text: string)
	if not State.settings().popups then -- Settings: Popup Texts off
		return
	end
	local anchor = Instance.new("Part")
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.Transparency = 1
	anchor.Size = Vector3.new(0.1, 0.1, 0.1)
	anchor.CFrame = at
	anchor.Parent = folder

	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromScale(7, 1.6)
	gui.StudsOffsetWorldSpace = Vector3.new(0, 1.5, 0)
	gui.AlwaysOnTop = true
	gui.LightInfluence = 0
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Enum.Font.FredokaOne
	label.TextScaled = true
	label.Text = text
	label.TextColor3 = Palette.Money
	Ui.worldText(label)
	label.Parent = gui
	gui.Parent = anchor

	local info = TweenInfo.new(1.3, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	TweenService:Create(gui, info, { StudsOffsetWorldSpace = Vector3.new(0, 4, 0) }):Play()
	Ui.fadeText(label, info)
	task.delay(1.3 + FLY_TIME, function()
		anchor:Destroy()
	end)
end

-- Config.Play.Orders: a torony tetejéről a rendelt darabok átrepülnek a vendégek kezébe
-- (a vendég ujjongását a CustomerMoodController rajzolja).
local function onOrdersServed(_plotIndex: number, served: { { customer: Model?, pieces: number } }, mixText: string?)
	local tower = towers[Players.LocalPlayer]
	local character = Players.LocalPlayer.Character
	local head = character and character:FindFirstChild("Head") :: BasePart?
	local levels = LevelMix.distribute(LevelMix.decode(mixText), FLY_MAX)
	local used = 0
	for order, entry in served do
		local customer = entry.customer
		local hand = customer
			and (customer:FindFirstChild("RightHand") or customer:FindFirstChild("Right Arm") or customer:FindFirstChild("Head"))
		if not hand or not hand:IsA("BasePart") then
			continue
		end
		for i = 1, math.clamp(entry.pieces, 1, 3) do
			used += 1
			local piece = tower and tower.pieces[#tower.pieces - used + 1]
			local start = if piece then piece.CFrame elseif head then head.CFrame * CFrame.new(0, 1.5 + used * 0.3, 0) else nil
			if start then
				local target = hand.CFrame * CFrame.new(0, -0.2 + i * 0.3, -0.3)
				fly(start, target, (order - 1) * Config.Play.Orders.ServeGap + (i - 1) * 0.08, levels[used] or 1)
			end
		end
	end
end

local function onDeposited(plotIndex: number, units: number, mixText: string?)
	local plots = workspace:FindFirstChild("Plots")
	local plot = plots and plots:FindFirstChild(`Plot{plotIndex}`)
	local origin = plot and plot:GetAttribute("Origin")
	if typeof(origin) ~= "CFrame" then
		return
	end

	local pad = Layout.Pads.Deposit
	local tableTop = origin * CFrame.new(pad.Position.X, Layout.FloorTop + (pad.Height or 0.3) + 0.3, pad.Position.Y)

	-- kiinduló pontok: a saját torony darabjai (ha épp nincs torony, a fej felett)
	-- kiinduló pontok és szintek (melyik modell repül)
	local starts, levels = {}, {}
	local tower = towers[Players.LocalPlayer]
	if tower then
		for _, piece in tower.pieces do
			table.insert(starts, piece.CFrame)
			table.insert(levels, piece:GetAttribute("Level") or 1)
		end
	end
	if #starts == 0 then
		local character = Players.LocalPlayer.Character
		local head = character and character:FindFirstChild("Head") :: BasePart?
		if head then
			local count = math.min(pieceCount(units), FLY_MAX)
			levels = LevelMix.distribute(LevelMix.decode(mixText), count)
			for i = 1, count do
				table.insert(starts, head.CFrame * CFrame.new(0, 1.2 + i * 0.3, 0))
			end
		end
	end

	hiddenUntil = os.clock() + HIDE_AFTER_DEPOSIT
	removeTower(Players.LocalPlayer)

	for i = 1, math.min(#starts, FLY_MAX) do
		local offset = CFrame.new((math.random() - 0.5) * pad.Size.X * 0.6, 0, (math.random() - 0.5) * pad.Size.Y * 0.6)
		local index = #starts - i + 1
		fly(starts[index], tableTop * offset, (i - 1) * FLY_STAGGER, levels[index] or 1)
	end
	popup(tableTop, `+{NumberFormat.grouped(units)}`)
	-- GDD 11.1: the till rings when the pieces land on the counter
	task.delay(math.min(#starts, FLY_MAX) * FLY_STAGGER * 0.5 + 0.3, function()
		WorldSfx.play("Register", tableTop.Position)
	end)
end

function StackController.init()
	folder = Instance.new("Folder")
	folder.Name = "SchnitzelStacks"
	folder.Parent = workspace

	RunService.RenderStepped:Connect(update)
	Players.PlayerRemoving:Connect(removeTower)
	Remotes.Deposited.OnClientEvent:Connect(onDeposited)
	Remotes.OrdersServed.OnClientEvent:Connect(onOrdersServed)
end

return StackController
