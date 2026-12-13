-- A voxel modellek forgó részei (Shared.VoxelModel): a tér tojásai lassan forognak, a Lv14 sütő klopfolója
-- lebegve pörög. Csak kliens oldali (a szerveren a részek állnak, nincs hálózati forgalom).
-- A rész a szülője (a tartó Part) koordinátarendszerében forog a saját függőleges tengelye körül, így
-- a sütő leesés animációjával is együtt mozog.
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local VoxelModel = require(ReplicatedStorage.Shared.VoxelModel)

local BOB_HEIGHT = 0.12
local BOB_SPEED = 2

-- children: a forgó rész saját (nem forgó taggel jelölt) gyerek részei, hozzá képest rögzítve
type Spinner = { base: CFrame, speed: number, phase: number, children: { [BasePart]: CFrame } }

local spinners: { [BasePart]: Spinner } = {}

local VoxelSpinController = {}

local function add(instance: Instance)
	if not instance:IsA("BasePart") then
		return
	end
	local parent = instance.Parent
	if not parent or not parent:IsA("BasePart") then
		return
	end
	local speed = instance:GetAttribute("Spin")
	local children = {}
	for _, child in instance:GetChildren() do
		if child:IsA("BasePart") and not CollectionService:HasTag(child, VoxelModel.SpinTag) then
			children[child] = instance.CFrame:ToObjectSpace(child.CFrame)
		end
	end
	spinners[instance] = {
		base = parent.CFrame:ToObjectSpace(instance.CFrame),
		speed = if typeof(speed) == "number" then speed else 1,
		-- eltérő kezdőszög, hogy a tojások ne egyszerre forduljanak
		phase = (instance.Position.X * 0.37 + instance.Position.Z * 0.11) % (2 * math.pi),
		children = children,
	}
end

function VoxelSpinController.init()
	CollectionService:GetInstanceAddedSignal(VoxelModel.SpinTag):Connect(function(instance)
		task.defer(add, instance) -- a szülő ugyanabban a replikációs csomagban érkezik
	end)
	CollectionService:GetInstanceRemovedSignal(VoxelModel.SpinTag):Connect(function(instance)
		spinners[instance :: BasePart] = nil
	end)
	for _, instance in CollectionService:GetTagged(VoxelModel.SpinTag) do
		add(instance)
	end

	RunService.RenderStepped:Connect(function()
		local now = os.clock()
		for part, spinner in spinners do
			local parent = part.Parent
			if not parent or not parent:IsA("BasePart") then
				spinners[part] = nil
				continue
			end
			local angle = spinner.phase + now * spinner.speed
			local bob = math.sin(spinner.phase + now * BOB_SPEED) * BOB_HEIGHT
			local cframe = parent.CFrame * spinner.base * CFrame.new(0, bob, 0) * CFrame.Angles(0, angle, 0)
			part.CFrame = cframe
			for child, offset in spinner.children do
				child.CFrame = cframe * offset
			end
		end
	end)
end

return VoxelSpinController
