-- Vendégsor (GDD 3.5 vizuál): a telek tulajdonosának Roblox barátai a saját avatarjukkal.
--   1. az utcáról besétálnak a sor végére,
--   2. ha a pult elad, az első vendég kap egy schnitzelt, és az utca másik irányába elsétál,
--   3. a sor előrébb lép, a végére új vendég jön.
-- Ha nincs eladás (üres a pult), a vendégek a sorban várnak.
-- Tartalék: ha nincs elérhető barát, a tulajdonos saját avatarja, végső esetben egy alap avatar.
-- Csak vizuál: a pénz a SellService-ben számolódik, a vendégektől függetlenül.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local PhysicsService = game:GetService("PhysicsService")

local Config = require(ReplicatedStorage.Shared.Config)
local Formulas = require(ReplicatedStorage.Shared.Formulas)
local NumberFormat = require(ReplicatedStorage.Shared.NumberFormat)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local SchnitzelModel = require(ReplicatedStorage.Shared.SchnitzelModel)
local AnalyticsService = require(script.Parent.AnalyticsService)
local EventState = require(ReplicatedStorage.Shared.EventState)
local PlotService = require(script.Parent.PlotService)

local Layout = Config.Plot
local Settings = Layout.Customers
local Palette = Config.Palette
local Orders = Config.Play.Orders
local orderRng = Random.new()

local MAX_FRIEND_PAGES = 4 -- max ~200 barát
local LOOP_INTERVAL = 0.25
local MOVE_TIMEOUT = 4 -- ennyi mp után odaugrik, ha elakadt
-- A vendégek nem ütköznek egymással és a játékosokkal (egyszerre többen is indulhatnak a sorból,
-- Config.Play.Orders; korábban egymásba és a sorba érkezőkbe akadtak).
local CUSTOMER_GROUP = "Customers"
local PLAYER_GROUP = "Players"
local ANIMATIONS = {
	[Enum.HumanoidRigType.R15] = { idle = "rbxassetid://507766666", walk = "rbxassetid://507777826" },
	[Enum.HumanoidRigType.R6] = { idle = "rbxassetid://180435571", walk = "rbxassetid://180426354" },
}

type Guest = { userId: number, name: string }

type Customer = {
	model: Model,
	humanoid: Humanoid,
	root: BasePart,
	idle: AnimationTrack?,
	walk: AnimationTrack?,
	pathId: number,
	arrivedAt: number?, -- mikor ért a sorban a helyére (nil, ha még megy)
	vip: boolean?, -- Ételkritikus (GDD 3.12)
	order: number?, -- ennyi darab schnitzelt kér (Config.Play.Orders); a modell "Order" attribútuma
}

local CustomerService = {}

-- Avatar sablonok gyorsítótára (userId → Model), hogy ne kelljen minden vendéghez újra letölteni.
local templateFolder: Folder
local templates: { [number]: Model } = {}

local function fetchFriends(userId: number): { Guest }
	local friends = {}
	local ok, pages = pcall(function()
		return Players:GetFriendsAsync(userId)
	end)
	if not ok or not pages then
		return friends
	end

	for _ = 1, MAX_FRIEND_PAGES do
		for _, friend in pages:GetCurrentPage() do
			table.insert(friends, {
				userId = friend.Id,
				name = if friend.DisplayName and friend.DisplayName ~= "" then friend.DisplayName else friend.Username,
			})
		end
		if pages.IsFinished then
			break
		end
		if not pcall(function()
			pages:AdvanceToNextPageAsync()
		end) then
			break
		end
	end
	return friends
end

local function getTemplate(guest: Guest?): Model?
	local key = if guest then guest.userId else 0
	local cached = templates[key]
	if cached then
		return cached
	end

	local ok, model = pcall(function()
		if guest and guest.userId > 0 then
			return Players:CreateHumanoidModelFromUserId(guest.userId)
		end
		return Players:CreateHumanoidModelFromDescription(Instance.new("HumanoidDescription"), Enum.HumanoidRigType.R15)
	end)
	if not ok or not model then
		return if guest then getTemplate(nil) else nil
	end

	model.Parent = templateFolder
	templates[key] = model
	return model
end

local function loadTrack(humanoid: Humanoid, id: string): AnimationTrack?
	local ok, track = pcall(function()
		local animator = humanoid:FindFirstChildOfClass("Animator") or Instance.new("Animator", humanoid)
		local animation = Instance.new("Animation")
		animation.AnimationId = id
		local loaded = animator:LoadAnimation(animation)
		loaded.Looped = true
		return loaded
	end)
	return if ok then track else nil
end

local function setWalking(customer: Customer, walking: boolean)
	if walking then
		if customer.idle then
			customer.idle:Stop(0.2)
		end
		if customer.walk and not customer.walk.IsPlaying then
			customer.walk:Play(0.2)
		end
	else
		if customer.walk then
			customer.walk:Stop(0.2)
		end
		if customer.idle and not customer.idle.IsPlaying then
			customer.idle:Play(0.2)
		end
	end
end

-- Telek-lokális (X, Z) → világ pozíció a padló szintjén.
local function worldPoint(state: PlotService.PlotState, x: number, z: number): Vector3
	return (state.plot.origin * CFrame.new(x, Layout.FloorTop, z)).Position
end

-- A sorban az index-edik hely (1 = a pultnál). LineLength után balra fordul (L alak), hogy ne lógjon ki az utcára.
local function queuePosition(index: number): (number, number)
	local counter = Layout.Counter
	local line = math.min(index, Settings.LineLength)
	local z = counter.Position.Y + Settings.FirstOffset + (line - 1) * Settings.Spacing
	local x = counter.Position.X - math.max(0, index - Settings.LineLength) * Settings.Spacing
	return x, z
end

-- Végigsétáltatja a vendéget a pontokon. Egy újabb walk() megszakítja az előzőt.
local function walk(customer: Customer, points: { Vector3 }, onArrive: (() -> ())?)
	customer.pathId += 1
	local pathId = customer.pathId
	customer.arrivedAt = nil

	task.spawn(function()
		setWalking(customer, true)
		for _, point in points do
			if customer.pathId ~= pathId or not customer.model.Parent then
				return
			end
			customer.humanoid:MoveTo(point)
			local reached = false
			local connection = customer.humanoid.MoveToFinished:Connect(function(success)
				reached = success
			end)
			local started = os.clock()
			while not reached and os.clock() - started < MOVE_TIMEOUT do
				if customer.pathId ~= pathId or not customer.model.Parent then
					connection:Disconnect()
					return
				end
				task.wait(0.1)
			end
			connection:Disconnect()
			if not reached and customer.model.Parent then
				-- elakadt (pl. meglökték): odaugrik
				customer.model:PivotTo(CFrame.new(point + Vector3.new(0, customer.root.Size.Y / 2 + customer.humanoid.HipHeight, 0)))
			end
		end
		if customer.pathId == pathId and customer.model.Parent then
			setWalking(customer, false)
			if onArrive then
				onArrive()
			end
		end
	end)
end

local function spawnCustomer(state: PlotService.PlotState, guest: Guest?, look: Model?): Customer?
	local template = look or getTemplate(guest)
	if not template or not PlotService.isActive(state) then
		return nil
	end

	local model = template:Clone()
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	local root = model:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not humanoid or not root then
		model:Destroy()
		return nil
	end

	model.Name = "Customer"
	root.Anchored = false
	humanoid.WalkSpeed = Settings.WalkSpeed
	humanoid.DisplayName = if guest then guest.name else "Guest"
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.Subject
	humanoid.NameDisplayDistance = 60
	humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	humanoid:SetStateEnabled(Enum.HumanoidStateType.Dead, false)

	local entry = worldPoint(state, Settings.EntryX, Settings.StreetZ)
	local height = humanoid.HipHeight + root.Size.Y / 2
	model:PivotTo(CFrame.lookAt(entry + Vector3.new(0, height, 0), worldPoint(state, 0, Settings.StreetZ) + Vector3.new(0, height, 0)))
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			part.CollisionGroup = CUSTOMER_GROUP
		end
	end
	model.Parent = state.plot.customers
	pcall(function()
		root:SetNetworkOwner(nil) -- a szerver mozgatja
	end)

	-- Config.Play.Orders: ennyi schnitzelt kér (a kliens gondolatbuborékban mutatja, CustomerMoodController)
	local order = if Orders.Enabled then orderRng:NextInteger(Orders.MinPieces, Orders.MaxPieces) else nil
	model:SetAttribute("Order", order)
	model:SetAttribute("OrderSince", workspace:GetServerTimeNow())
	model:SetAttribute("Patience", Orders.PatienceSeconds)

	local animations = ANIMATIONS[humanoid.RigType] or ANIMATIONS[Enum.HumanoidRigType.R15]
	return {
		model = model,
		humanoid = humanoid,
		root = root,
		idle = loadTrack(humanoid, animations.idle),
		walk = loadTrack(humanoid, animations.walk),
		pathId = 0,
		order = order,
	}
end

-- A vendég a sorban a helyére megy (az utcáról érkezve az utcán át, egyébként egyenesen előre).
local function goToQueue(state: PlotService.PlotState, customer: Customer, index: number, fromStreet: boolean)
	local x, z = queuePosition(index)
	local points = {}
	if fromStreet then
		table.insert(points, worldPoint(state, x, Settings.StreetZ))
	end
	table.insert(points, worldPoint(state, x, z))
	walk(customer, points, function()
		customer.arrivedAt = os.clock()
		-- a pult felé fordul
		local counter = Layout.Counter
		local look = worldPoint(state, counter.Position.X, counter.Position.Y)
		local position = customer.root.Position
		customer.root.CFrame = CFrame.lookAt(position, Vector3.new(look.X, position.Y, look.Z))
	end)
end

-- Schnitzel a kiszolgált vendég kezébe (a legutóbb eladott sütőszint modellje; az Ételkritikus
-- Schnitzelsemmelt kap, a pult bónusz termékét, Voxel biblia 5.2 / 21).
local CRITIC_SCHNITZEL = 21

local function giveSchnitzel(state: PlotService.PlotState, customer: Customer)
	local hand = customer.model:FindFirstChild("RightHand") or customer.model:FindFirstChild("Right Arm")
	if not hand or not hand:IsA("BasePart") then
		return
	end
	local size = Vector3.new(1.6, 0.25, 1.2)
	local name = if customer.vip
		then SchnitzelModel.nameForEvent(CRITIC_SCHNITZEL)
		else SchnitzelModel.nameForLevel(state.lastSoldLevel or 1)
	local schnitzel = SchnitzelModel.new(size, name)
	SchnitzelModel.resize(schnitzel, size, 2)
	schnitzel.Name = "Schnitzel"
	schnitzel.Anchored = false -- a kézhez hegesztve mozog
	schnitzel.Massless = true
	schnitzel.CollisionGroup = CUSTOMER_GROUP
	schnitzel.CFrame = hand.CFrame * CFrame.new(0, -hand.Size.Y / 2, -0.4)
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = hand
	weld.Part1 = schnitzel
	weld.Parent = schnitzel
	schnitzel.Parent = customer.model
end

-- Kiszolgálva: a kijárati sávon át az utca másik irányába, majd eltűnik.
-- how: "hand" (a játékos adta a kezébe, Config.Play.Orders) vagy "counter" (az eladó) – a kliens ujjong.
local function leave(state: PlotService.PlotState, customer: Customer, how: string?)
	giveSchnitzel(state, customer)
	customer.model:SetAttribute("Served", how or "counter")
	if how == "hand" then
		customer.humanoid.Jump = true -- örömugrás
	end
	-- kézből kiszolgálva előbb egy pillanatig ott ujjong, csak utána indul el
	task.delay(if how == "hand" then 0.7 else 0, function()
		if not customer.model.Parent then
			return
		end
		-- A sor egyenes részéből (a pult mögött, a többiek előtt) oldalra lép a kijárati sávra, a pulttól
		-- kicsit hátrébb (a nagy avatarok különben beleakadnak); a sor balra kanyarodó végéről egyenesen
		-- hátra, az utcára megy (nem vág át a soron).
		local here = state.plot.origin:PointToObjectSpace(customer.root.Position)
		local points = {}
		if math.abs(here.X - Layout.Counter.Position.X) < Settings.Spacing / 2 then
			table.insert(points, worldPoint(state, Settings.ExitLaneX, here.Z + Settings.ExitBackoff))
			table.insert(points, worldPoint(state, Settings.ExitLaneX, Settings.StreetZ))
		else
			table.insert(points, worldPoint(state, here.X, Settings.StreetZ))
		end
		table.insert(points, worldPoint(state, Settings.ExitX, Settings.StreetZ))
		walk(customer, points, function()
			customer.model:Destroy()
		end)
	end)
end

-- GDD 3.12 Ételkritikus: az aktuális kritikus-event (id, határidő, beállítások)
local critic: { id: number, active: boolean, deadline: number, config: any } = {
	id = 0,
	active = false,
	deadline = 0,
	config = nil,
}

function CustomerService.startCritic(config: any)
	critic.id += 1
	critic.active = true
	critic.deadline = os.clock() + config.Duration
	critic.config = config
end

function CustomerService.endCritic()
	critic.active = false
end

-- The Food Critic's look (built once, then cloned): a navy suit, grey trousers, white gloves, a white shirt front with
-- a purple bow tie, and a black top hat with a purple band (no catalog items: the parts are welded on).
local SUIT = Color3.fromRGB(34, 46, 92)
local TROUSERS = Color3.fromRGB(58, 60, 74)
local SKIN = Color3.fromRGB(234, 184, 146)
local WHITE = Color3.fromRGB(245, 245, 240)
local HAT = Color3.fromRGB(28, 26, 32)
local criticLook: Model?

local function weldPart(model: Model, to: BasePart, name: string, size: Vector3, offset: CFrame, color: Color3, shape: Enum.PartType?)
	local part = Instance.new("Part")
	part.Name = name
	part.Shape = shape or Enum.PartType.Block
	part.Size = size
	part.Color = color
	part.Material = Enum.Material.SmoothPlastic
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Massless = true
	part.CFrame = to.CFrame * offset
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = to
	weld.Part1 = part
	weld.Parent = part
	part.Parent = model
	return part
end

local function getCriticLook(): Model?
	if criticLook then
		return criticLook
	end
	local template = getTemplate(nil)
	if not template then
		return nil
	end
	local model = template:Clone()
	local colors = model:FindFirstChildOfClass("BodyColors")
	if colors then
		colors:Destroy()
	end
	local paint = {
		Head = SKIN,
		UpperTorso = SUIT,
		LowerTorso = SUIT,
		LeftUpperArm = SUIT,
		LeftLowerArm = SUIT,
		RightUpperArm = SUIT,
		RightLowerArm = SUIT,
		LeftHand = WHITE,
		RightHand = WHITE,
		LeftUpperLeg = TROUSERS,
		LeftLowerLeg = TROUSERS,
		RightUpperLeg = TROUSERS,
		RightLowerLeg = TROUSERS,
		LeftFoot = HAT,
		RightFoot = HAT,
	}
	for name, color in paint do
		local part = model:FindFirstChild(name)
		if part and part:IsA("BasePart") then
			part.Color = color
		end
	end
	local head = model:FindFirstChild("Head") :: BasePart?
	local torso = model:FindFirstChild("UpperTorso") :: BasePart?
	if head and torso then
		-- top hat (cylinders lie along X: turned upright)
		local up = CFrame.Angles(0, 0, math.pi / 2)
		local top = head.Size.Y / 2
		weldPart(model, head, "HatBrim", Vector3.new(0.12, 2, 2), CFrame.new(0, top + 0.02, 0) * up, HAT, Enum.PartType.Cylinder)
		weldPart(model, head, "TopHat", Vector3.new(1.25, 1.3, 1.3), CFrame.new(0, top + 0.66, 0) * up, HAT, Enum.PartType.Cylinder)
		weldPart(model, head, "HatBand", Vector3.new(0.24, 1.34, 1.34), CFrame.new(0, top + 0.2, 0) * up, Color3.fromRGB(190, 100, 255), Enum.PartType.Cylinder)
		-- white shirt front and the bow tie (the torso's front is -Z)
		local front = -torso.Size.Z / 2
		local high = torso.Size.Y / 2
		weldPart(model, torso, "ShirtFront", Vector3.new(0.62, 0.9, 0.06), CFrame.new(0, high - 0.45, front - 0.01), WHITE)
		local bow = Color3.fromRGB(150, 60, 220)
		weldPart(model, torso, "BowLeft", Vector3.new(0.34, 0.28, 0.12), CFrame.new(-0.2, high - 0.16, front - 0.06) * CFrame.Angles(0, 0, math.rad(12)), bow)
		weldPart(model, torso, "BowRight", Vector3.new(0.34, 0.28, 0.12), CFrame.new(0.2, high - 0.16, front - 0.06) * CFrame.Angles(0, 0, math.rad(-12)), bow)
		weldPart(model, torso, "BowKnot", Vector3.new(0.13, 0.15, 0.16), CFrame.new(0, high - 0.16, front - 0.08), bow)
	end
	model.Parent = templateFolder
	criticLook = model
	return model
end

local function spawnCritic(state: PlotService.PlotState): Customer?
	local customer = spawnCustomer(state, nil, getCriticLook())
	if not customer then
		return nil
	end
	customer.vip = true
	customer.humanoid.DisplayName = "⭐ Food Critic"
	customer.model:SetAttribute("Critic", true) -- the client's spotlight / rating (CriticController)
	return customer
end

local function rewardCritic(state: PlotService.PlotState, customer: Customer)
	customer.model:SetAttribute("CriticResult", "happy")
	local config = critic.config
	local data = state.data
	local raw = data()
	local reward = math.max(config.RewardMin, math.floor(Formulas.incomePerSecond(raw) * config.RewardIncomeSeconds))
	data.money(raw.money + reward)
	AnalyticsService.source(state.player, reward, "Gameplay", "FoodCritic")
	Remotes.EventReward:FireClient(state.player, `🎩 The Food Critic loved it! +{NumberFormat.money(reward)}`, config.Color)
end

-- A VIP kiszolgálás nélkül, dühösen távozik (nincs schnitzel a kezében).
local function criticLeavesAngry(state: PlotService.PlotState, customer: Customer)
	customer.model:SetAttribute("CriticResult", "angry")
	Remotes.EventReward:FireClient(state.player, "😠 The Food Critic left hungry…", Palette.Danger)
	local x, z = queuePosition(1)
	walk(customer, {
		worldPoint(state, x, Settings.StreetZ),
		worldPoint(state, Settings.EntryX, Settings.StreetZ),
	}, function()
		customer.model:Destroy()
	end)
end

local function runQueue(state: PlotService.PlotState)
	local owner = state.player
	local pool = fetchFriends(owner.UserId)
	if #pool == 0 and owner.UserId > 0 then
		pool = { { userId = owner.UserId, name = owner.DisplayName } }
	end

	local rng = Random.new()
	local order = {}
	local function nextGuest(): Guest?
		if #pool == 0 then
			return nil
		end
		if #order == 0 then
			order = table.clone(pool)
			rng:Shuffle(order)
		end
		return table.remove(order)
	end

	local queue: { Customer } = {}
	local lastServed = 0
	local criticId = 0 -- melyik kritikus-eventhez spawnoltunk már VIP-et

	local function reposition()
		for index, customer in queue do
			goToQueue(state, customer, index, false)
		end
	end
	-- CustomerService.handServe (a leadó asztalnál álló játékos a kezükbe adja a rendelést)
	state.customerQueue = queue
	state.customerReposition = reposition

	while PlotService.isActive(state) do
		local event = EventState.config()
		local now = os.clock()

		-- 1. a sor feltöltése (egyszerre egy új vendég); a hossz a pult szintjétől függ (GDD 3.5),
		--    Ebédcsúcs alatt több vendég (GDD 3.12)
		local wanted = Formulas.customerCount(state.data().counter.level)
		if event and event.CustomerMultiplier then
			wanted = math.min(wanted * event.CustomerMultiplier, event.MaxCustomers or wanted)
		end
		if #queue < wanted then
			local customer = spawnCustomer(state, nextGuest())
			if customer then
				table.insert(queue, customer)
				goToQueue(state, customer, #queue, true)
			end
		end

		-- 2. Ételkritikus: VIP a sor elejére (eventenként egyszer)
		if critic.active and criticId ~= critic.id then
			criticId = critic.id
			local vip = spawnCritic(state)
			if vip then
				table.insert(queue, 1, vip)
				goToQueue(state, vip, 1, true)
				for index = 2, #queue do
					goToQueue(state, queue[index], index, false)
				end
			end
		end
		-- ha lejárt az idő, a ki nem szolgált VIP dühösen elmegy
		local vipIndex
		for index, customer in queue do
			if customer.vip then
				vipIndex = index
				break
			end
		end
		if vipIndex and (not critic.active or now > critic.deadline) then
			local vip = table.remove(queue, vipIndex)
			criticLeavesAngry(state, vip)
			reposition()
		end

		-- 3. kiszolgálás, ha a pult nemrég adott el (a VIP-et azonnal, a többieket ServeInterval-onként)
		local front = queue[1]
		local selling = state.lastSaleAt ~= nil and now - state.lastSaleAt <= Settings.SaleWindow
		local serveInterval = Settings.ServeInterval / (if event then event.SellMultiplier or 1 else 1)
		if
			front
			and front.arrivedAt
			and selling
			and now - front.arrivedAt >= Settings.ServeTime
			and (front.vip or now - lastServed >= serveInterval)
		then
			lastServed = now
			table.remove(queue, 1)
			if front.vip then
				rewardCritic(state, front)
			end
			leave(state, front)
			reposition()
		end

		task.wait(LOOP_INTERVAL)
	end
end

-- Config.Play.Orders: a leadó asztalnál álló játékos a sorban váró vendégek kezébe adja a rendelésüket
-- (elölről, amíg a nála lévő darab kitart). Visszaad: a kiadott darabszám (units) és a kiszolgált vendégek
-- (modell + darab) a kliens vizuálhoz. A pénzt a SellService könyveli.
function CustomerService.handServe(
	state: PlotService.PlotState,
	pieceUnits: number,
	available: number
): (number, { { customer: Model, pieces: number } })
	local queue = state.customerQueue :: { Customer }?
	if not Orders.Enabled or not queue or available <= 0 then
		return 0, {}
	end

	local used = 0
	local served: { Customer } = {}
	for _, customer in queue do
		-- csak a sorban már a helyén álló vendég (az épp besétálót még nem éri el a kéz)
		if not customer.arrivedAt or not customer.order then
			break
		end
		local need = customer.order * pieceUnits
		if used + need > available then
			-- az utolsó vendég a maradékot is megkapja, ha legalább egy darab jut neki
			if available - used >= pieceUnits then
				need = available - used
			else
				break
			end
		end
		used += need
		table.insert(served, customer)
		if used >= available then
			break
		end
	end
	if #served == 0 then
		return 0, {}
	end

	local visuals = {}
	for index, customer in served do
		table.remove(queue, table.find(queue, customer) :: number)
		customer.arrivedAt = nil -- ne szolgálja ki közben az eladó is
		table.insert(visuals, { customer = customer.model, pieces = customer.order or 1 })
		-- a schnitzelek átrepülnek (kliens), utána ujjong és elmegy; egymás után, ServeGap-enként
		task.delay(0.45 + (index - 1) * Orders.ServeGap, function()
			if customer.vip then
				rewardCritic(state, customer)
			end
			leave(state, customer, "hand")
		end)
	end
	task.delay(0.45 + #served * Orders.ServeGap + 0.4, function()
		if state.customerReposition then
			state.customerReposition()
		end
	end)
	return used, visuals
end

function CustomerService.init()
	templateFolder = Instance.new("Folder")
	templateFolder.Name = "CustomerTemplates"
	templateFolder.Parent = ServerStorage

	-- a vendégek átmennek egymáson és a játékosokon (a padlón, pulton, falakon nem)
	for _, group in { CUSTOMER_GROUP, PLAYER_GROUP } do
		if not PhysicsService:IsCollisionGroupRegistered(group) then
			PhysicsService:RegisterCollisionGroup(group)
		end
	end
	PhysicsService:CollisionGroupSetCollidable(CUSTOMER_GROUP, CUSTOMER_GROUP, false)
	PhysicsService:CollisionGroupSetCollidable(CUSTOMER_GROUP, PLAYER_GROUP, false)
	local function setPlayerGroup(part: Instance)
		if part:IsA("BasePart") then
			part.CollisionGroup = PLAYER_GROUP
		end
	end
	local function onCharacter(character: Model)
		for _, part in character:GetDescendants() do
			setPlayerGroup(part)
		end
		character.DescendantAdded:Connect(setPlayerGroup)
	end
	local function onPlayer(player: Player)
		player.CharacterAdded:Connect(onCharacter)
		if player.Character then
			onCharacter(player.Character)
		end
	end
	Players.PlayerAdded:Connect(onPlayer)
	for _, player in Players:GetPlayers() do
		onPlayer(player)
	end

	PlotService.onAssigned(runQueue)
end

return CustomerService
