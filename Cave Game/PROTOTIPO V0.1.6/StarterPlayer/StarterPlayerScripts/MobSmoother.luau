-- MobSmoother
-- StarterPlayer > StarterPlayerScripts

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage:WaitForChild("TerrainConfig"))
local ActiveFolder = workspace:WaitForChild("ActiveMobs")
local ChunksFolder = workspace:WaitForChild("Terreno"):WaitForChild("Chunks")

local CHUNK_STUDS = Config.CHUNK_SIZE * Config.BLOCK_SIZE
local HALF = Config.WORLD_SIZE / 2
local Current = {}
local Visible = {}

ActiveFolder.ChildRemoved:Connect(function(model)
	Current[model] = nil
	Visible[model] = nil
end)

local function updateVisibility(model, position)
	local cx = math.floor((position.X + HALF) / CHUNK_STUDS)
	local cz = math.floor((position.Z + HALF) / CHUNK_STUDS)
	local visible = ChunksFolder:FindFirstChild("Chunk_" .. cx .. "_" .. cz) ~= nil

	if Visible[model] == visible then
		return
	end

	Visible[model] = visible

	for _, item in ipairs(model:GetDescendants()) do
		if item:IsA("BasePart") or item:IsA("Decal") then
			item.LocalTransparencyModifier = visible and 0 or 1
		end
	end
end

RunService.RenderStepped:Connect(function(dt)
	local alpha = 1 - math.exp(-14 * dt)

	for _, model in ipairs(ActiveFolder:GetChildren()) do
		local goal = model:GetAttribute("MobCFrame")
		local root = model:FindFirstChild("HumanoidRootPart")

		if root then
			updateVisibility(model, root.Position)
		end

		if goal and root then
			local current = Current[model]

			if not current or (current.Position - goal.Position).Magnitude > 20 then
				current = goal
			else
				current = current:Lerp(goal, alpha)
			end

			Current[model] = current
			root.CFrame = current
		end
	end
end)