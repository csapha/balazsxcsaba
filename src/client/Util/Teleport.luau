-- Teleport a saját telekre / a Tojás térre (GDD 9.3 navigáció).
-- A játékos a saját karakterét mozgatja (a kliens birtokolja), ezért nem kell szerver kérés.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Formulas = require(ReplicatedStorage.Shared.Formulas)

local Teleport = {}

local function moveTo(cframe: CFrame)
	local character = Players.LocalPlayer.Character
	if character and character:FindFirstChild("HumanoidRootPart") then
		character:PivotTo(cframe)
	end
end

function Teleport.home()
	-- StreamingEnabled: a telek modellje nem kell hozzá (lehet, hogy épp nincs betöltve), az origó számolható
	local index = Players.LocalPlayer:GetAttribute("PlotIndex")
	if type(index) ~= "number" then
		return
	end
	local origin = Formulas.plotOrigin(index)
	local layout = Config.Plot
	local position = layout.Spawn + Vector3.new(0, layout.FloorTop + 3, 0)
	local lookAt = layout.SpawnLookAt + Vector3.new(0, layout.FloorTop + 3, 0)
	moveTo(origin * CFrame.lookAt(position, lookAt))
end

function Teleport.eggs()
	local plaza = Config.Pets.Plaza
	local position = plaza.Center + plaza.Facing * 12 + Vector3.new(0, 3, 0)
	moveTo(CFrame.lookAt(position, plaza.Center + Vector3.new(0, 3, 0)))
end

return Teleport
