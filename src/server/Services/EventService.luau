-- Random eventek (GDD 3.12): 5–7 percenként (Studióban 60–90 mp) egy szerver-szintű esemény.
-- Az állapot a ReplicatedStorage.EventState attribútumaiban van (Shared.EventState), ebből olvas
-- minden szolgáltatás és a kliens is:
--   Ebédcsúcs → SellService (eladás x2), CustomerService (több vendég)
--   Arany Olaj → OvenService (arany esély x5)
--   Nagyi Látogatás → OvenService (+1 sütő szint)
--   Áramszünet → OvenService (nem süt), ChefService (chef x3), kliens (sötétebb, áll a szalag)
--   Panírvihar → itt: event schnitzelek hullanak az utcára, aki elsőként felkapja, pénzt kap
--   Ételkritikus → CustomerService: VIP vendég minden telken
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local EventState = require(ReplicatedStorage.Shared.EventState)
local Formulas = require(ReplicatedStorage.Shared.Formulas)
local NumberFormat = require(ReplicatedStorage.Shared.NumberFormat)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Ui = require(ReplicatedStorage.Shared.Ui)
local SchnitzelModel = require(ReplicatedStorage.Shared.SchnitzelModel)
local Guard = require(script.Parent.Parent.Lib.Guard)
local AnalyticsService = require(script.Parent.AnalyticsService)
local DataService = require(script.Parent.DataService)
local CustomerService = require(script.Parent.CustomerService)

local Events = Config.Events
local Palette = Config.Palette

local STREET_HALF_WIDTH = 150 -- X irányban ennyin belül hullanak (az utca közepétől)
local STREET_HALF_DEPTH = 14 -- Z irányban (az utca két széle között)
local DROP_HEIGHT = 60
local DROP_LIFETIME = 20
local DROP_SIZE = Vector3.new(1.8, 0.4, 1.4)
local DROP_MAX_WIDTH = 2.2

-- A hulló darabok event schnitzelek (Voxel biblia 5.2). A Schnitzelsemmel (21) az Ételkritikusé, itt nem
-- hullik; a szezonális darab a hónapjában jóval gyakoribb (október: sörbundás, december: rántott ponty).
local SEMMEL = 21
local SEASONAL = { [10] = 26, [12] = 28 }
local SEASONAL_WEIGHT = 5

local EventService = {}

local rng = Random.new()
local isStudio = RunService:IsStudio()
local stormFolder: Folder
local forced: string? = nil -- Studio (DevService VFX panel): this event comes next, right now

local function interval(): number
	if isStudio then
		return rng:NextNumber(Events.StudioIntervalMin, Events.StudioIntervalMax)
	end
	return rng:NextNumber(Events.IntervalMin, Events.IntervalMax)
end

local function pickEvent(): string
	local total = 0
	for _, event in Events.List do
		total += event.Weight
	end
	local roll = rng:NextNumber() * total
	for id, event in Events.List do
		roll -= event.Weight
		if roll < 0 then
			return id
		end
	end
	return "LunchRush"
end

-- Panírvihar: egy hulló schnitzel az utcán; aki elsőként megérinti, a bevételéhez skálázott pénzt kap.
local function dropWeights(): { [number]: number }
	local weights = { [SEMMEL] = 0 }
	local seasonal = SEASONAL[DateTime.now():ToUniversalTime().Month]
	if seasonal then
		weights[seasonal] = SEASONAL_WEIGHT
	end
	return weights
end

local function dropSchnitzel(config: any)
	local part = SchnitzelModel.new(DROP_SIZE, SchnitzelModel.randomEvent(rng, dropWeights()))
	SchnitzelModel.resize(part, DROP_SIZE, DROP_MAX_WIDTH)
	part.Name = "StormSchnitzel"
	-- leesik és felvehető: fizika, ütközés, érintés kell
	part.Anchored = false
	part.CanCollide = true
	part.CanTouch = true
	part.CanQuery = true
	part.CFrame = CFrame.new(
		rng:NextNumber(-STREET_HALF_WIDTH, STREET_HALF_WIDTH),
		DROP_HEIGHT,
		rng:NextNumber(-STREET_HALF_DEPTH, STREET_HALF_DEPTH)
	) * CFrame.Angles(rng:NextNumber(0, 6), rng:NextNumber(0, 6), 0)
	Ui.sparkles(part, Palette.Gold, 6) -- glowing star sparkles (not Roblox's default Sparkles)

	local taken = false
	part.Touched:Connect(function(hit)
		if taken then
			return
		end
		local character = hit:FindFirstAncestorOfClass("Model")
		local player = character and Players:GetPlayerFromCharacter(character)
		local data = player and DataService.get(player)
		-- GDD 12.2: a karakter tényleg ott van-e (a Touched-ot a kliens fizikája adja)
		if not player or not data or not Guard.near(player, part.Position, Config.Security.StormPickupDistance) then
			return
		end
		taken = true
		local raw = data()
		local value = math.max(config.DropMinValue, math.floor(Formulas.incomePerSecond(raw) * config.DropIncomeSeconds))
		data.money(raw.money + value)
		AnalyticsService.source(player, value, "Gameplay", "BreadcrumbStorm")
		Remotes.EventReward:FireClient(player, `+{NumberFormat.money(value)}`, Palette.Money)
		part:Destroy()
	end)

	part.Parent = stormFolder
	task.delay(DROP_LIFETIME, function()
		if part.Parent then
			part:Destroy()
		end
	end)
end

local function runStorm(config: any)
	local gap = config.Duration / config.DropCount
	for _ = 1, config.DropCount do
		if not EventState.is("PanirStorm") then
			return
		end
		dropSchnitzel(config)
		task.wait(gap)
	end
end

-- GDD 6.3 Schnitzel Rain (Robux troll termék): ugyanaz a hullás, mint a Panírviharnál, event nélkül.
-- config: DropCount, Duration, DropIncomeSeconds, DropMinValue.
function EventService.rain(config: any)
	task.spawn(function()
		local gap = config.Duration / config.DropCount
		for _ = 1, config.DropCount do
			dropSchnitzel(config)
			task.wait(gap)
		end
	end)
end

local function startEvent(id: string, now: number)
	local config = Events.List[id]
	EventState.instance:SetAttribute("Active", id)
	EventState.instance:SetAttribute("EndsAt", now + config.Duration)

	if id == "PanirStorm" then
		task.spawn(runStorm, config)
	elseif id == "Critic" then
		CustomerService.startCritic(config)
	end
end

local function endEvent(id: string)
	EventState.instance:SetAttribute("Active", "")
	if id == "PanirStorm" then
		-- a földön maradt darabok még pár mp-ig felkaphatók (DROP_LIFETIME), utána eltűnnek
	elseif id == "Critic" then
		CustomerService.endCritic()
	end
end

-- Studio only (DevService VFX panel): starts the given event now (or right after the running one).
function EventService.debugStart(id: string)
	if isStudio and Events.List[id] then
		forced = id
		EventState.instance:SetAttribute("NextAt", workspace:GetServerTimeNow())
	end
end

function EventService.init()
	stormFolder = Instance.new("Folder")
	stormFolder.Name = "PanirStorm"
	stormFolder.Parent = workspace
end

function EventService.start()
	task.spawn(function()
		local first = if isStudio then Events.StudioFirstEventDelay else Events.FirstEventDelay
		EventState.instance:SetAttribute("NextAt", workspace:GetServerTimeNow() + first)
		local firstEvent = true

		while true do
			-- várakozás a következő eventig
			while workspace:GetServerTimeNow() < EventState.nextAt() do
				task.wait(0.5)
			end

			-- GDD 7.3: az első event fixen a Panírvihar (5 percnél, FirstEventDelay)
			local id = forced or (if firstEvent then "PanirStorm" else pickEvent())
			forced = nil
			firstEvent = false
			local now = workspace:GetServerTimeNow()
			startEvent(id, now)
			task.wait(Events.List[id].Duration)
			endEvent(id)

			EventState.instance:SetAttribute("NextAt", workspace:GetServerTimeNow() + interval())
		end
	end)
end

return EventService
