-- AnimalSpawner
-- ServerScriptService

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage:WaitForChild("TerrainConfig"))
local BlockDatabase = require(ReplicatedStorage:WaitForChild("BlockDatabase"))
local MobDatabase = require(ReplicatedStorage:WaitForChild("MobDatabase"))
local SpawnHouseConfig = require(
	ReplicatedStorage:WaitForChild("Generation"):WaitForChild("SpawnHouseConfig")
)
local World = require(ServerScriptService:WaitForChild("WorldAPI"))
local MobService = require(ServerScriptService:WaitForChild("MobService"))

--==================================================
-- CONFIGURACIÓN
--==================================================

local CHUNK_CHANCE = 0.15 -- 15 % de los chunks tienen animales.
local MIN_GROUP = 2
local MAX_GROUP = 4
local MAX_ANIMALS = 50    -- Límite para crear animales nuevos.
local SPAWN_TRIES = 20    -- Intentos de encontrar césped por chunk.

local RADIUS = Config.RENDER_DISTANCE
local UNLOAD_RADIUS = RADIUS + 1
local SIZE = Config.BLOCK_SIZE
local HALF = Config.WORLD_SIZE / 2
local CHUNK_STUDS = Config.CHUNK_SIZE * SIZE

while not World.Ready do
	task.wait(0.2)
end

local ActiveFolder = Workspace:WaitForChild("ActiveMobs")
local GrassID = BlockDatabase.GetBlockByName("Grass").ID
local Animals = MobDatabase.GetMobsByType("Animal")
local rng = Random.new()

local Populated = {}   -- Chunks que ya decidieron si tienen animales.
local Saved = {}       -- Animales guardados por chunk.
local PlayerChunks = {} -- Último chunk conocido de cada jugador.

Players.PlayerRemoving:Connect(function(player)
	PlayerChunks[player] = nil
end)

local function toChunk(position)
	return math.floor((position.X + HALF) / CHUNK_STUDS),
		math.floor((position.Z + HALF) / CHUNK_STUDS)
end

local function updatePlayerChunks()
	for _, player in ipairs(Players:GetPlayers()) do
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")

		if root then
			local cx, cz = toChunk(root.Position)
			PlayerChunks[player] = {x = cx, z = cz}
		end
	end
end

local function isInRange(cx, cz, radius)
	for _, chunk in pairs(PlayerChunks) do
		local dx, dz = cx - chunk.x, cz - chunk.z

		if dx * dx + dz * dz <= radius * radius then
			return true
		end
	end

	return false
end

--==================================================
-- GUARDAR Y RESTAURAR
--==================================================

local function unloadFarAnimals()
	local count = 0

	for _, model in ipairs(ActiveFolder:GetChildren()) do
		if model:GetAttribute("Type") == "Animal" then
			local cframe = model:GetPivot()
			local cx, cz = toChunk(cframe.Position)

			if isInRange(cx, cz, UNLOAD_RADIUS) then
				count += 1
			else
				if MobService.IsAlive(model) then
					local key = cx .. "_" .. cz
					Saved[key] = Saved[key] or {}
					table.insert(Saved[key], {
						id = model:GetAttribute("MobID"),
						health = model:GetAttribute("Health"),
						cframe = cframe
					})
				end

				model:Destroy()
			end
		end
	end

	return count
end

local function restoreChunk(key)
	local list = Saved[key]
	Saved[key] = nil

	for _, data in ipairs(list) do
		local model = MobService.Spawn(data.id, data.cframe)

		if model then
			model:SetAttribute("Health", data.health)
		end
	end
end

--==================================================
-- CREAR ANIMALES NUEVOS
--==================================================

local function getGrassPosition(cx, cz)
	local x = cx * Config.CHUNK_SIZE + rng:NextInteger(0, Config.CHUNK_SIZE - 1)
	local z = cz * Config.CHUNK_SIZE + rng:NextInteger(0, Config.CHUNK_SIZE - 1)

	if x >= Config.BLOCKS_PER_SIDE or z >= Config.BLOCKS_PER_SIDE
		or SpawnHouseConfig.IsInside(x, z) then
		return nil
	end

	for y = Config.MAX_BUILD_HEIGHT - 1, 0, -1 do
		local blockID = World.GetBlockID(x, y, z)

		if blockID then
			if blockID ~= GrassID then
				return nil
			end

			return Vector3.new(
				-HALF + (x + 0.5) * SIZE,
				Config.BASE_HEIGHT + (y + 1) * SIZE + 6,
				-HALF + (z + 0.5) * SIZE
			)
		end
	end

	return nil
end

local function populateChunk(cx, cz)
	local animal = Animals[rng:NextInteger(1, #Animals)]
	local remaining = rng:NextInteger(MIN_GROUP, MAX_GROUP)
	local spawned = 0

	for _ = 1, SPAWN_TRIES do
		if remaining <= 0 then
			break
		end

		local position = getGrassPosition(cx, cz)

		if position then
			local rotation = CFrame.Angles(0, rng:NextNumber(0, 2 * math.pi), 0)

			if MobService.Spawn(animal.ID, CFrame.new(position) * rotation) then
				spawned += 1
			end

			remaining -= 1
		end
	end

	return spawned
end

--==================================================
-- BUCLE
--==================================================

-- BUCLE
--==================================================

-- Orden aleatorio, para que el límite no llene solo un lado.
local Offsets = {}

for dx = -RADIUS, RADIUS do
	for dz = -RADIUS, RADIUS do
		if dx * dx + dz * dz <= RADIUS * RADIUS then
			table.insert(Offsets, {x = dx, z = dz})
		end
	end
end

rng:Shuffle(Offsets)

-- Chunks sin decidir porque se alcanzó el límite.
local Skipped = {}

while true do
	updatePlayerChunks()

	if next(PlayerChunks) then
		local count = unloadFarAnimals()
		local centers = {}

		-- Al alejarte, esos chunks tendrán otra oportunidad.
		for key, chunk in pairs(Skipped) do
			if not isInRange(chunk.x, chunk.z, UNLOAD_RADIUS) then
				Skipped[key] = nil
				Populated[key] = nil
			end
		end

		for _, chunk in pairs(PlayerChunks) do
			table.insert(centers, chunk)
		end

		for _, center in ipairs(centers) do
			for _, offset in ipairs(Offsets) do
				local cx, cz = center.x + offset.x, center.z + offset.z

				if cx >= 0 and cx < Config.CHUNKS_PER_SIDE
					and cz >= 0 and cz < Config.CHUNKS_PER_SIDE then

					local key = cx .. "_" .. cz

					if Saved[key] then
						count += #Saved[key]
						restoreChunk(key)
					end

					if not Populated[key] then
						Populated[key] = true

						if count >= MAX_ANIMALS then
							Skipped[key] = {x = cx, z = cz}
						elseif rng:NextNumber() < CHUNK_CHANCE then
							count += populateChunk(cx, cz)
							task.wait()
						end
					end
				end
			end
		end
	end


	-- Avisar a la pantalla de carga tras la primera pasada.
	if next(PlayerChunks) then
		ActiveFolder:SetAttribute("AnimalsReady", true)
	end
	task.wait(1)
end