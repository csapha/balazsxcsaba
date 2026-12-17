-- Csak Studióban: fejlesztői parancsok a teszteléshez (pl. MCP / command bar).
-- A command bar külön module cache-t használ, ezért a játék szolgáltatásait egy BindableFunction-ön
-- (ServerStorage.DevCommand) keresztül éri el. Élesben (nem Studio) nem jön létre.
--
-- Használat (szerver oldali command bar):
--   local dev = game.ServerStorage.DevCommand
--   dev:Invoke("get")                                  -- az első játékos adatai (másolat)
--   dev:Invoke("set", { "ovens" }, { 15, 15, ... })     -- adat írása útvonalon (data.ovens(...))
--   dev:Invoke("set", { "ovenStars", 3 }, 2)            -- data.ovenStars[3](2)
--   dev:Invoke("call", "OvenService", "buy", "$state", 100, true)  -- "$state" = a játékos PlotState-je
--   dev:Invoke("poke", { "chefList", 1, "stamina" }, 0)  -- a PlotState egy mezőjének írása (pl. chef elaltatása)
-- VFX teszt panel (DevPanelController): a ReplicatedStorage.DevVfx RemoteEvent-tel a kliens elindít egy jelenetet
-- (a játékost odateszi, beállítja az adatot, kiváltja az eseményt). Szintén csak Studióban.
-- Minden parancs utolsó, opcionális paramétere nélkül az első játékosra vonatkozik.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

local PlotService = require(script.Parent.PlotService)

local DevService = {}

local function firstState(): PlotService.PlotState?
	for _, state in PlotService.all() do
		return state
	end
	return nil
end

local function copy(value: any): any
	if type(value) ~= "table" then
		return value
	end
	local result = {}
	for key, item in value do
		result[key] = copy(item)
	end
	return result
end

local commands = {}

function commands.get(state: PlotService.PlotState)
	return copy(state.data())
end

function commands.set(state: PlotService.PlotState, path: { string | number }, value: any)
	local node = state.data
	for _, key in path do
		node = node[key]
	end
	node(value)
	return copy(state.data())
end

function commands.call(state: PlotService.PlotState, serviceName: string, fnName: string, ...: any)
	local service = require(script.Parent:FindFirstChild(serviceName) :: ModuleScript) :: any
	local args = table.pack(...)
	for i = 1, args.n do
		if args[i] == "$state" then
			args[i] = state
		end
	end
	return service[fnName](table.unpack(args, 1, args.n))
end

function commands.poke(state: PlotService.PlotState, path: { string | number }, value: any)
	local node: any = state
	for i = 1, #path - 1 do
		node = node[path[i]]
	end
	node[path[#path]] = value
	return true
end

-- VFX test scenes: the player is put where the effect is seen, the data is set up, the event is triggered.
local SLOW_ATTRIBUTES = { "MergeAnimSpeed", "RebirthFxSpeed", "SlapSpeed", "MoneyFlySpeed" }

local function standAt(state: PlotService.PlotState, offset: Vector3, lookOffset: Vector3)
	local origin = state.plot.model:GetAttribute("Origin")
	local character = state.player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if typeof(origin) == "CFrame" and root then
		root.CFrame = CFrame.lookAt(origin * offset, origin * lookOffset)
	end
end

local function ovens(state: PlotService.PlotState, levels: { number })
	local list = table.create(math.max(#state.data().ovens, #levels), 0)
	for i, level in levels do
		list[i] = level
	end
	state.data.ovens(list)
end

local scenes = {}

function scenes.chef(state: PlotService.PlotState)
	local data = state.data
	if data().chefs.count < 1 then
		data.chefs.count(1)
	end
	local rest = state.plot.model:FindFirstChild("ChefRest") :: BasePart?
	local root = state.player.Character and state.player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if rest and root then
		local floor = state.plot.model:FindFirstChild("Floor") :: BasePart?
		local toward = if floor then (floor.Position - rest.Position) * Vector3.new(1, 0, 1) else Vector3.zAxis
		local at = rest.Position + toward.Unit * 8 + Vector3.new(0, 3, 0)
		root.CFrame = CFrame.lookAt(at, rest.Position + Vector3.new(0, 3, 0))
	end
	for _ = 1, 50 do
		local chef = state.chefList and state.chefList[1]
		if chef then
			chef.stamina = 0 -- falls asleep at the end of its current trip
			return
		end
		task.wait(0.1)
	end
end

function scenes.oven(state: PlotService.PlotState)
	state.data.money(math.max(state.data().money, 1e15))
	standAt(state, Vector3.new(0, 4, -12), Vector3.new(0, 4, -29))
	task.wait(0.3)
	require(script.Parent.OvenService).buy(state, 1, false)
end

function scenes.rainbow(state: PlotService.PlotState)
	standAt(state, Vector3.new(0, 4, -12), Vector3.new(0, 4, -29))
	ovens(state, { 9, 9, 11, 11 })
	task.wait(1.5)
	require(script.Parent.OvenService).mergeAll(state)
end

function scenes.discover(state: PlotService.PlotState)
	standAt(state, Vector3.new(0, 4, -12), Vector3.new(0, 4, -29))
	ovens(state, { 4, 4, 6, 6, 8, 8 })
	task.wait(1.5)
	-- Lv 5, 7, 9 "not found yet" (the mask is the player attribute IndexService reads)
	local mask = state.player:GetAttribute("IndexOvens") or 0
	state.player:SetAttribute("IndexOvens", bit32.band(mask, bit32.bnot(16 + 64 + 256)))
	require(script.Parent.OvenService).mergeAll(state)
end

function scenes.rebirth(state: PlotService.PlotState)
	standAt(state, Vector3.new(0, 4, 8), Vector3.new(0, 2, -20))
	ovens(state, { 3, 5, 7, 9, 11, 13 })
	task.wait(1.5)
	state.data.cycleEarned(1e30)
	require(script.Parent.RebirthService).rebirth(state)
end

function scenes.event(_state: PlotService.PlotState, id: unknown)
	if type(id) == "string" then
		require(script.Parent.EventService).debugStart(id)
	end
end

-- arg = "<auraId>:<level>"
function scenes.aura(state: PlotService.PlotState, arg: unknown)
	if type(arg) ~= "string" then
		return
	end
	local id, level = string.match(arg, "^([%w_]+):(%d)$")
	if id then
		require(script.Parent.AuraService).debugEquip(state.player, id, tonumber(level) :: number)
	end
end

function scenes.slow()
	local on = workspace:GetAttribute("MergeAnimSpeed") == nil
	for _, name in SLOW_ATTRIBUTES do
		workspace:SetAttribute(name, if on then 0.3 else nil)
	end
end

function DevService.init()
	if not RunService:IsStudio() then
		return
	end
	local remote = Instance.new("RemoteEvent")
	remote.Name = "DevVfx"
	remote.OnServerEvent:Connect(function(player: Player, name: unknown, arg: unknown)
		local scene = type(name) == "string" and scenes[name]
		local state = PlotService.get(player)
		if scene and state then
			scene(state, arg)
		end
	end)
	remote.Parent = ReplicatedStorage

	local bindable = Instance.new("BindableFunction")
	bindable.Name = "DevCommand"
	bindable.OnInvoke = function(command: string, ...: any)
		local handler = commands[command]
		assert(handler, `Unknown dev command: {command}`)
		local state = firstState()
		assert(state, "No player with a plot yet")
		return handler(state, ...)
	end
	bindable.Parent = ServerStorage
end

return DevService
