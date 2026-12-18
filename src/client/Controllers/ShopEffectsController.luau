-- Shop effects in the world (GDD 6.2–6.3):
--   VIP: a gold "VIP" tag above VIP players' heads, a [VIP] prefix on their chat messages, and the VIP area's
--        invisible walls stop colliding for the local player when they are VIP (the character is simulated on the
--        client, so only VIPs walk in).
--   Fun products: "Tenderize the Server" shakes everyone's camera, "Schnitzel Rain" is announced in chat.
--   Egg prompts: "Open 3" / "Fast Open" text and visibility per player (Open 3 Eggs / Fast Open gamepasses).
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TextChatService = game:GetService("TextChatService")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local NumberFormat = require(ReplicatedStorage.Shared.NumberFormat)
local Ui = require(ReplicatedStorage.Shared.Ui)
local Chat = require(script.Parent.Parent.Util.Chat)
local WorldSfx = require(script.Parent.Parent:WaitForChild("UI"):WaitForChild("WorldSfx"))
local ShopWindow = require(script.Parent.Parent:WaitForChild("UI"):WaitForChild("ShopWindow"))
local State = require(script.Parent.Parent:WaitForChild("UI"):WaitForChild("State"))
local Formulas = require(ReplicatedStorage.Shared.Formulas)

local player = Players.LocalPlayer
local VIP_COLOR = Config.Shop.Vip.TagColor
local VIP_HEX = VIP_COLOR:ToHex()

local ShopEffectsController = {}

local function isVip(who: Player): boolean
	return who:GetAttribute("VIP") == true
end

-- the gold VIP tag above the head (built locally for every VIP player)
local function updateTag(who: Player)
	local character = who.Character
	local head = character and character:FindFirstChild("Head")
	if not head then
		return
	end
	local existing = head:FindFirstChild("VipTag")
	if not isVip(who) then
		if existing then
			existing:Destroy()
		end
		return
	end
	if existing then
		return
	end
	local gui = Instance.new("BillboardGui")
	gui.Name = "VipTag"
	gui.Size = UDim2.fromOffset(70, 26)
	gui.StudsOffset = Vector3.new(0, 3.2, 0)
	gui.AlwaysOnTop = false
	gui.MaxDistance = 80
	gui.LightInfluence = 0
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Text = "VIP"
	label.TextScaled = true
	label.TextColor3 = VIP_COLOR
	Ui.worldText(label, 2)
	label.Parent = gui
	gui.Parent = head
end

local function watchPlayer(who: Player)
	who:GetAttributeChangedSignal("VIP"):Connect(function()
		updateTag(who)
	end)
	who.CharacterAdded:Connect(function(character)
		character:WaitForChild("Head", 10)
		updateTag(who)
	end)
	updateTag(who)
end

-- the VIP area walls: no collision for the local VIP player
local function updateBarriers()
	local vip = isVip(player)
	for _, part in CollectionService:GetTagged("VipBarrier") do
		if part:IsA("BasePart") then
			part.CanCollide = not vip
		end
	end
end

-- "Tenderize the Server": a short camera shake (Humanoid.CameraOffset, so the camera script keeps control)
local function shake(seconds: number)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		return
	end
	local ends = os.clock() + seconds
	local connection
	connection = RunService.RenderStepped:Connect(function()
		local left = ends - os.clock()
		if left <= 0 or not humanoid.Parent then
			connection:Disconnect()
			if humanoid.Parent then
				humanoid.CameraOffset = Vector3.zero
			end
			return
		end
		local strength = 0.6 * math.min(1, left / seconds + 0.3)
		humanoid.CameraOffset = Vector3.new(
			(math.random() - 0.5) * strength,
			(math.random() - 0.5) * strength,
			(math.random() - 0.5) * strength
		)
	end)
end

-- Egg prompts (decision 2026-11-15): "Open 3" opens three with the Open 3 Eggs gamepass, otherwise it shows the
-- gamepass price (the server then starts the purchase); "Fast Open" is only shown until you own it.
-- While an egg is opening (the reveal animation), the server won't open another one: the prompts say so.
-- The server sets "EggCrackingUntil" (server time) on the player (PetService.openEgg, Config.Pets.OpenCooldown).
local CRACKING_TEXT = "Cracking..."

local function cracking(): boolean
	local untilAt = player:GetAttribute("EggCrackingUntil")
	return typeof(untilAt) == "number" and workspace:GetServerTimeNow() < untilAt
end

local function updateEggPrompt(prompt: Instance)
	if not prompt:IsA("ProximityPrompt") then
		return
	end
	local kind = prompt:GetAttribute("EggPrompt")
	if kind == "Open3" then
		if player:GetAttribute("PassTripleEgg") and cracking() then
			prompt.ActionText = CRACKING_TEXT
		elseif player:GetAttribute("PassTripleEgg") then
			local egg = prompt.Parent
			local index = egg and egg:GetAttribute("EggIndex")
			local single = if index and State.data then Formulas.eggPrice(index, State.data()) else nil
			local price = (single or prompt:GetAttribute("EggPrice") or 0) * Config.Pets.MultiOpenCount
			prompt.ActionText = `Open 3 ({NumberFormat.money(price)})`
		else
			prompt.ActionText = `Open 3 (\u{E002} {ShopWindow.passPrice("TripleEgg", os.time())})`
		end
	elseif kind == "FastOpen" then
		prompt.Enabled = not player:GetAttribute("PassFastEgg")
		prompt.ActionText = `Fast Open (\u{E002} {ShopWindow.passPrice("FastEgg", os.time())})`
	end
end

local function updateEggPrompts()
	local plaza = workspace:FindFirstChild("EggPlaza")
	if plaza then
		for _, d in plaza:GetDescendants() do
			updateEggPrompt(d)
		end
	end
end

-- The egg price follows the player's income (Formulas.eggPrice), so the price line above each egg and the
-- "Open ($…)" prompt are rewritten locally. The tutorial's "Open (FREE)" keeps priority (UI/Tutorial reads
-- the "NormalText" attribute when the free step ends).
local function updateEggPrices()
	local plaza = workspace:FindFirstChild("EggPlaza")
	if not plaza or not State.data then
		return
	end
	local data = State.data()
	for _, egg in plaza:GetChildren() do
		local index = egg:GetAttribute("EggIndex")
		if not index then
			continue
		end
		local text = NumberFormat.money(Formulas.eggPrice(index, data))
		local info = egg:FindFirstChild("EggInfo")
		local priceLabel = info and info:FindFirstChild("Price")
		if priceLabel and priceLabel:IsA("TextLabel") then
			priceLabel.Text = text
		end
		for _, prompt in egg:GetChildren() do
			if prompt:IsA("ProximityPrompt") and prompt:GetAttribute("EggPrompt") == nil then
				local normal = `Open ({text})`
				prompt:SetAttribute("NormalText", normal)
				if cracking() then
					prompt.ActionText = CRACKING_TEXT
				elseif prompt.ActionText ~= "Open (FREE)" then
					prompt.ActionText = normal
				end
			end
		end
	end
	updateEggPrompts()
end

function ShopEffectsController.init()
	task.spawn(function()
		local plaza = workspace:WaitForChild("EggPlaza")
		plaza.DescendantAdded:Connect(updateEggPrompt)
		updateEggPrompts()
		while true do
			pcall(updateEggPrices)
			task.wait(1)
		end
	end)
	player:GetAttributeChangedSignal("PassTripleEgg"):Connect(updateEggPrompts)
	player:GetAttributeChangedSignal("PassFastEgg"):Connect(updateEggPrompts)
	-- "Cracking..." right when an egg opens, and the price back right when it's over
	player:GetAttributeChangedSignal("EggCrackingUntil"):Connect(function()
		pcall(updateEggPrices)
		local untilAt = player:GetAttribute("EggCrackingUntil")
		if typeof(untilAt) == "number" then
			task.delay(math.max(0, untilAt - workspace:GetServerTimeNow()) + 0.05, function()
				pcall(updateEggPrices)
			end)
		end
	end)

	Players.PlayerAdded:Connect(watchPlayer)
	for _, who in Players:GetPlayers() do
		task.spawn(watchPlayer, who)
	end

	player:GetAttributeChangedSignal("VIP"):Connect(updateBarriers)
	CollectionService:GetInstanceAddedSignal("VipBarrier"):Connect(updateBarriers)
	updateBarriers()

	-- [VIP] before a VIP player's name in the chat
	TextChatService.OnIncomingMessage = function(message: TextChatMessage)
		local source = message.TextSource
		local who = source and Players:GetPlayerByUserId(source.UserId)
		if who and isVip(who) then
			local properties = Instance.new("TextChatMessageProperties")
			properties.PrefixText = `<font color="#{VIP_HEX}">[VIP]</font> {message.PrefixText}`
			return properties
		end
		return nil
	end

	local tenderize = Config.Shop.Products.Tenderize
	Remotes.FunEffect.OnClientEvent:Connect(function(kind: string, name: string)
		if kind == "Tenderize" then
			shake(tenderize.Duration)
			WorldSfx.play2D("Tenderize") -- the mallet hit
			Chat.announce(`{name} tenderized the server!`, Config.Palette.Gold)
		elseif kind == "SchnitzelRain" then
			Chat.announce(`{name} made it rain schnitzels on the street! Grab them!`, Config.Palette.Gold)
		end
	end)
end

return ShopEffectsController
