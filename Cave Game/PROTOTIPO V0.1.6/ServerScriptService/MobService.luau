-- MobService
-- ServerScriptService

local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local MobDatabase = require(ReplicatedStorage:WaitForChild("MobDatabase"))

local MobService = {}
local ActiveMobs = {}

local ActiveFolder = Workspace:FindFirstChild("ActiveMobs")

if not ActiveFolder then
	ActiveFolder = Instance.new("Folder")
	ActiveFolder.Name = "ActiveMobs"
	ActiveFolder.Parent = Workspace
end

function MobService.Spawn(mobID, cframe)
	local info = MobDatabase.GetMobByID(mobID)

	if not info then
		warn("[MobService] ID inexistente:", mobID)
		return nil
	end

	local template = MobDatabase.GetTemplate(mobID)

	if not template then
		warn("[MobService] Falta el modelo en Entities:", info.Name)
		return nil
	end

	local model = template:Clone()
	local uniqueID = HttpService:GenerateGUID(false)

	model:SetAttribute("MobID", info.ID)
	model:SetAttribute("UniqueID", uniqueID)
	model:SetAttribute("Type", info.Type)
	model:SetAttribute("Behavior", info.Behavior)
	model:SetAttribute("Status", MobDatabase.Status.Alive)
	model:SetAttribute("Health", info.MaxHealth)

	model:PivotTo(cframe)
	model.Parent = ActiveFolder
	ActiveMobs[uniqueID] = model

	model.Destroying:Connect(function()
		ActiveMobs[uniqueID] = nil
	end)

	return model
end

function MobService.GetByUniqueID(uniqueID)
	return ActiveMobs[uniqueID]
end

function MobService.IsAlive(model)
	return model:GetAttribute("Status") == MobDatabase.Status.Alive
end

function MobService.TakeDamage(model, amount)
	if not MobService.IsAlive(model) then
		return
	end

	local health = math.max(0, model:GetAttribute("Health") - amount)
	model:SetAttribute("Health", health)

	if health <= 0 then
		model:SetAttribute("Status", MobDatabase.Status.Dead)
	end
end

return MobService
