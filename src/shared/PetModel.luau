-- 3D pet modellek (Blender voxel: Schnitzel_Models/scripts/pets.py, Pet_Voxel_Modellek_Claude_Blender_MCP.md).
-- A sablonok a place-ben vannak (nem Rojo): ReplicatedStorage.Assets.Pets.<petId>, pl. Assets.Pets.Borju.
-- Egy sablon Model: MeshPartok a pet paletta textúrával, pivot = a talp közepe, a pet eleje -Z.
-- Amelyik petnek még nincs modellje, annál a hívó a régi helyőrzőt használja (PetsWindow.avatar, blokkos figura).
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local PetModel = {}

function PetModel.template(petId: string): Model?
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local folder = assets and assets:FindFirstChild("Pets")
	local template = folder and folder:FindFirstChild(petId)
	return if template and template:IsA("Model") then template else nil
end

function PetModel.has(petId: string): boolean
	return PetModel.template(petId) ~= nil
end

-- Másolat a sablonról, a talpa a CFrame.identity-n.
function PetModel.clone(petId: string): Model?
	local template = PetModel.template(petId)
	if not template then
		return nil
	end
	local model = template:Clone()
	model:PivotTo(CFrame.identity)
	return model
end

return PetModel
