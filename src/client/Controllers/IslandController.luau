-- A sziget mozgó részei (a szerver IslandBuilder "IslandSpin" taggel jelöli): a szélmalom lapátjai a saját
-- Z tengelyük körül forognak. Csak kliens oldali (a szerveren a rész áll, nincs hálózati forgalom).
local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")

local SPIN_TAG = "IslandSpin" -- = IslandBuilder.SpinTag (szerver)

type Spinner = { base: CFrame, speed: number }

local spinners: { [BasePart]: Spinner } = {}

local IslandController = {}

local function add(instance: Instance)
	if not instance:IsA("BasePart") then
		return
	end
	local speed = instance:GetAttribute("Spin")
	spinners[instance] = {
		base = instance.CFrame,
		speed = if typeof(speed) == "number" then speed else 1,
	}
end

function IslandController.init()
	CollectionService:GetInstanceAddedSignal(SPIN_TAG):Connect(add)
	CollectionService:GetInstanceRemovedSignal(SPIN_TAG):Connect(function(instance)
		spinners[instance :: BasePart] = nil
	end)
	for _, instance in CollectionService:GetTagged(SPIN_TAG) do
		add(instance)
	end

	RunService.RenderStepped:Connect(function()
		local now = os.clock()
		for part, spinner in spinners do
			part.CFrame = spinner.base * CFrame.Angles(0, 0, now * spinner.speed)
		end
	end)
end

return IslandController
