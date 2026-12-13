-- A futószalag nyilai (PlotBuilder.buildConveyor): a gumiszalag tetején a textúra a haladás irányába gördül,
-- Config.Plot.Conveyor.Speed sebességgel. Csak kliens oldali. A hordozó Part -X tengelye a haladás iránya.
local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")

local TAG = "ConveyorScroll"
-- a Top lapon a kép (a nyíl) a Part -X irányába mutat, az OffsetStudsU növelése viszont +X felé tolja
-- (Studióban mérve), ezért csökkentjük: a nyilak a saját irányukba haladnak
local DIRECTION = -1

local textures: { [Texture]: number } = {}

local ConveyorScrollController = {}

local function add(instance: Instance)
	if instance:IsA("Texture") then
		local speed = instance:GetAttribute("Speed")
		textures[instance] = if typeof(speed) == "number" then speed else 0
	end
end

function ConveyorScrollController.init()
	CollectionService:GetInstanceAddedSignal(TAG):Connect(add)
	CollectionService:GetInstanceRemovedSignal(TAG):Connect(function(instance)
		textures[instance :: Texture] = nil
	end)
	for _, instance in CollectionService:GetTagged(TAG) do
		add(instance)
	end

	RunService.RenderStepped:Connect(function()
		local now = os.clock()
		for texture, speed in textures do
			texture.OffsetStudsU = (DIRECTION * speed * now) % texture.StudsPerTileU
		end
	end)
end

return ConveyorScrollController
