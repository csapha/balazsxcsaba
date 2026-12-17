-- GDD 10 "Money pickup": when you take the money from the Cash pallet (Remotes.MoneyCollected), banknotes burst
-- out where you stand and fly in an arc into the HUD money counter. The counter is capped (State.moneyCap) at the
-- money before the pickup and the cap rises note by note as they land, so it counts up with them and jumps a
-- little each time (State.moneyBump), with a coin sound. The server sends the new total too: the remote and the
-- data update can arrive in either order.
-- Standing on the pallet collects every second (the counter's sales): a new burst only after a short pause, the
-- trickle in between sends one or two notes. Effects off in the Settings: no notes, the counter just counts up.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Remotes = require(Shared:WaitForChild("Remotes"))
local UI = script.Parent.Parent:WaitForChild("UI")
local Audio = require(UI:WaitForChild("Audio"))
local State = require(UI:WaitForChild("State"))

local BURST_PAUSE = 1.5 -- seconds without a pickup before the next one is a full burst again
local SCATTER_TIME = 0.16 -- the notes first burst outwards...
local FLY_TIME = 0.55 -- ...then fly to the counter
local STAGGER = 0.045
local NOTE_SIZE = Vector2.new(46, 24)
local GREEN = Color3.fromRGB(88, 196, 92)
local DARK_GREEN = Color3.fromRGB(38, 120, 52)
local LIGHT_GREEN = Color3.fromRGB(176, 238, 150)

local player = Players.LocalPlayer
local camera = workspace.CurrentCamera

local MoneyFlyController = {}

local gui: ScreenGui
local lastPickup = -math.huge
local flying = 0 -- notes in the air
local released = 0 -- the cap: the money before the pickups in the air + what has landed so far
local pending = 0 -- money still in the air
local soundCount = 0

-- Studio only: workspace attribute "MoneyFlySpeed" (e.g. 0.2) plays the notes in slow motion for checking them.
local function speed(): number
	local value = if RunService:IsStudio() then workspace:GetAttribute("MoneyFlySpeed") else nil
	return if typeof(value) == "number" and value > 0 then value else 1
end

local function moneyIcon(): GuiObject?
	local playerGui = player:FindFirstChildOfClass("PlayerGui")
	local icon = playerGui and playerGui:FindFirstChild("MoneyIcon", true)
	if icon and icon:IsA("GuiObject") and icon.Visible then
		return icon
	end
	return nil
end

local function note(): Frame
	local frame = Instance.new("Frame")
	frame.Name = "Banknote"
	frame.AnchorPoint = Vector2.new(0.5, 0.5)
	frame.Size = UDim2.fromOffset(NOTE_SIZE.X, NOTE_SIZE.Y)
	frame.BackgroundColor3 = GREEN
	frame.BorderSizePixel = 0
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 4)
	corner.Parent = frame
	local stroke = Instance.new("UIStroke")
	stroke.Color = DARK_GREEN
	stroke.Thickness = 2
	stroke.Parent = frame
	local inner = Instance.new("Frame")
	inner.AnchorPoint = Vector2.new(0.5, 0.5)
	inner.Position = UDim2.fromScale(0.5, 0.5)
	inner.Size = UDim2.new(1, -8, 1, -8)
	inner.BackgroundTransparency = 1
	inner.Parent = frame
	local innerStroke = Instance.new("UIStroke")
	innerStroke.Color = LIGHT_GREEN
	innerStroke.Thickness = 1
	innerStroke.Parent = inner
	local innerCorner = Instance.new("UICorner")
	innerCorner.CornerRadius = UDim.new(0, 2)
	innerCorner.Parent = inner
	local circle = Instance.new("Frame")
	circle.AnchorPoint = Vector2.new(0.5, 0.5)
	circle.Position = UDim2.fromScale(0.5, 0.5)
	circle.Size = UDim2.fromOffset(16, 16)
	circle.BackgroundColor3 = LIGHT_GREEN
	circle.BorderSizePixel = 0
	circle.Parent = frame
	local round = Instance.new("UICorner")
	round.CornerRadius = UDim.new(0.5, 0)
	round.Parent = circle
	local dollar = Instance.new("TextLabel")
	dollar.BackgroundTransparency = 1
	dollar.Size = UDim2.fromScale(1, 1)
	dollar.Font = Enum.Font.FredokaOne
	dollar.Text = "$"
	dollar.TextScaled = true
	dollar.TextColor3 = DARK_GREEN
	dollar.Parent = circle
	return frame
end

local function landed(share: number)
	pending = math.max(0, pending - share)
	released += share
	if flying == 0 or pending <= 0 then
		pending = 0
		State.moneyCap(nil)
	else
		State.moneyCap(released)
	end
	State.moneyBump(State.moneyBump() + 1)
	soundCount += 1
	if soundCount % 2 == 1 then
		Audio.play("Coins")
	end
end

-- one note: bursts out from `from`, then flies on a curve into `icon` (followed every frame: the HUD can move)
local function fly(from: Vector2, icon: GuiObject, delay: number, share: number)
	local rng = Random.new()
	local frame = note()
	frame.Position = UDim2.fromOffset(from.X, from.Y)
	frame.Rotation = rng:NextNumber(-30, 30)
	local scale = Instance.new("UIScale")
	scale.Scale = 0
	scale.Parent = frame
	frame.Parent = gui

	local angle = rng:NextNumber(0, 2 * math.pi)
	local scatter = from + Vector2.new(math.cos(angle), math.sin(angle) * 0.7 - 0.4) * rng:NextNumber(50, 110)
	local spin = rng:NextNumber(-540, 540)
	local bend = Vector2.new(rng:NextNumber(-140, 140), rng:NextNumber(-160, -60))
	local t = -delay
	flying += 1
	local connection
	connection = RunService.RenderStepped:Connect(function(dt)
		dt *= speed()
		t += dt
		if t < 0 then
			return
		end
		if not icon.Parent then
			t = SCATTER_TIME + FLY_TIME -- the HUD is gone: land now
		end
		local target = icon.AbsolutePosition + icon.AbsoluteSize / 2
		if t < SCATTER_TIME then
			local k = t / SCATTER_TIME
			local ease = 1 - (1 - k) ^ 3
			local p = from:Lerp(scatter, ease)
			frame.Position = UDim2.fromOffset(p.X, p.Y)
			scale.Scale = 0.4 + 0.75 * ease
			frame.Rotation += spin * 0.3 * dt
		elseif t < SCATTER_TIME + FLY_TIME then
			local k = (t - SCATTER_TIME) / FLY_TIME
			local ease = k * k * (3 - 2 * k)
			ease = ease * 0.4 + k * k * 0.6 -- speeds up into the counter
			-- quadratic curve: scatter point → control point → the counter
			local control = (scatter + target) / 2 + bend
			local a = scatter:Lerp(control, ease)
			local b = control:Lerp(target, ease)
			local p = a:Lerp(b, ease)
			frame.Position = UDim2.fromOffset(p.X, p.Y)
			scale.Scale = 1.15 - 0.6 * ease
			frame.Rotation += spin * dt
		else
			connection:Disconnect()
			frame:Destroy()
			flying -= 1
			landed(share)
		end
	end)
end

local function onCollected(amount: number, newMoney: number)
	if typeof(amount) ~= "number" or amount <= 0 or typeof(newMoney) ~= "number" then
		return
	end
	local now = os.clock()
	local burst = now - lastPickup > BURST_PAUSE
	lastPickup = now

	local icon = moneyIcon()
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not State.settings().effects or not icon or not root then
		return
	end
	local point, onScreen = camera:WorldToViewportPoint(root.Position - Vector3.new(0, 2, 0))
	local from = if onScreen
		then Vector2.new(point.X, point.Y)
		else camera.ViewportSize / 2
	-- (viewport points and the overlay both ignore the top bar inset, like the HUD)

	local count = if burst then math.clamp(math.floor(math.log10(amount + 1) * 2.2), 5, 16) else (if flying > 6 then 0 else 2)
	if count == 0 then
		State.moneyBump(State.moneyBump() + 1)
		return
	end
	if pending <= 0 then
		released = newMoney - amount
	end
	pending += amount
	State.moneyCap(released)
	local share = amount / count
	for i = 1, count do
		fly(from, icon, (i - 1) * STAGGER, share)
	end
	-- safety: whatever happens to the notes, the counter shows the real money a moment later
	task.delay(SCATTER_TIME + FLY_TIME + count * STAGGER + 1, function()
		if flying == 0 then
			pending = 0
			State.moneyCap(nil)
		end
	end)
end

function MoneyFlyController.init()
	gui = Instance.new("ScreenGui")
	gui.Name = "MoneyFly"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 30
	gui.Parent = player:WaitForChild("PlayerGui")
	Remotes.MoneyCollected.OnClientEvent:Connect(onCollected)
end

return MoneyFlyController
