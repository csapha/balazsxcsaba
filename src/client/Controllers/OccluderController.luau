-- Config.Play.Camera: tall plot props between the camera and your character (the counter's awning, stalls,
-- the oven generation board) fade out, so you can always see yourself. The voxel models are MeshParts with
-- CanQuery off (raycasts go through them), so this tests the head → camera line against each prop's box.
-- Runs just before the camera each frame.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)

local OccluderController = {}

local FADE = 0.75
local MIN_HEIGHT = 4.5 -- props lower than this never hide the character
local NEAR = 60 -- only props this close to the character are tested

local player = Players.LocalPlayer
local candidates: { [BasePart]: boolean } = {}
local faded: { [BasePart]: boolean } = {}

local function consider(instance: Instance)
	if instance:IsA("BasePart") and instance.Size.Y >= MIN_HEIGHT and instance.Transparency < 0.9 then
		-- characters (customers, chefs) stay as they are
		local model = instance:FindFirstAncestorOfClass("Model")
		if model and model:FindFirstChildOfClass("Humanoid") then
			return
		end
		candidates[instance] = true
	end
end

-- Does the segment a → b cross the part's box? (slab test in the part's own space)
local function crosses(part: BasePart, a: Vector3, b: Vector3): boolean
	local cf = part.CFrame
	local from = cf:PointToObjectSpace(a)
	local delta = cf:PointToObjectSpace(b) - from
	local half = part.Size / 2
	local enter, leave = 0, 1
	for _, axis in { "X", "Y", "Z" } do
		local start = (from :: any)[axis]
		local step = (delta :: any)[axis]
		local limit = (half :: any)[axis]
		if math.abs(step) < 1e-6 then
			if start < -limit or start > limit then
				return false
			end
		else
			local t1 = (-limit - start) / step
			local t2 = (limit - start) / step
			if t1 > t2 then
				t1, t2 = t2, t1
			end
			enter = math.max(enter, t1)
			leave = math.min(leave, t2)
			if enter > leave then
				return false
			end
		end
	end
	return true
end

local function update()
	local camera = workspace.CurrentCamera
	local character = player.Character
	local head = character and character:FindFirstChild("Head") :: BasePart?
	local now: { [BasePart]: boolean } = {}

	if camera and head then
		local origin = head.Position
		local eye = camera.CFrame.Position
		for part in candidates do
			if not part.Parent then
				candidates[part] = nil
			elseif (part.Position - origin).Magnitude < NEAR + part.Size.Magnitude / 2 and crosses(part, origin, eye) then
				now[part] = true
			end
		end
	end

	for part in now do
		if not faded[part] then
			part.LocalTransparencyModifier = FADE
		end
	end
	for part in faded do
		if not now[part] and part.Parent then
			part.LocalTransparencyModifier = 0
		end
	end
	faded = now
end

function OccluderController.init()
	if not Config.Play.Camera.FadeOccluders then
		return
	end
	local plots = workspace:WaitForChild("Plots")
	plots.DescendantAdded:Connect(consider)
	for _, instance in plots:GetDescendants() do
		consider(instance)
	end
	RunService:BindToRenderStep("FadeOccluders", Enum.RenderPriority.Camera.Value + 1, update)
end

return OccluderController
