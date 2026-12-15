
--==================================================
-- PigSpawner
-- StarterPlayer > StarterPlayerScripts
--
-- Gestiona UN SOLO cerdo local por jugador.
-- La inicialización no depende de que aparezca un cerdo.
--==================================================

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Player = Players.LocalPlayer
local PlayerScripts = Player:WaitForChild("PlayerScripts")

-- Evitar que un estado anterior indique que ya está preparado.
PlayerScripts:SetAttribute("PigSpawnerReady", false)

local Config = {
	MODEL_FOLDER = "Entities",
	MODEL_NAME = "Pig",
	ENTITY_FOLDER_NAME = "LocalEntities",
	GRASS_BLOCK_NAME = "Grass",
	PLAYER_SAFE_DISTANCE = 12,
	SPAWN_HEIGHT_OFFSET = 0.08,
	MIN_CLEARANCE_HEIGHT = 2,
	MAX_CANDIDATE_ATTEMPTS = 40,
	PIG_WALK_SPEED = 9,
}

--==================================================
-- REFERENCIAS
--==================================================

local TerrainFolder = workspace:WaitForChild("Terreno")
local ChunksFolder = TerrainFolder:WaitForChild("Chunks")

local EntitiesFolder = TerrainFolder:FindFirstChild(Config.ENTITY_FOLDER_NAME)

if not EntitiesFolder then
	EntitiesFolder = Instance.new("Folder")
	EntitiesFolder.Name = Config.ENTITY_FOLDER_NAME
	EntitiesFolder.Parent = TerrainFolder
end

local EventsFolder = PlayerScripts:WaitForChild("PigChunkEvents")
local ChunkLoadedEvent = EventsFolder:WaitForChild("ChunkLoaded")
local ChunkUnloadingEvent = EventsFolder:WaitForChild("ChunkUnloading")

local TemplateFolder = ReplicatedStorage:WaitForChild(Config.MODEL_FOLDER)
local PigTemplate = TemplateFolder:WaitForChild(Config.MODEL_NAME)

assert(PigTemplate:IsA("Model"), "[PigSpawner] ReplicatedStorage.Entities.Pig debe ser un Model.")

--==================================================
-- ESTADO
--==================================================

local LoadedChunkFolders = {}
local ActivePig = nil
local ActivePigChunkKey = nil
local IsSpawning = false

local Random = Random.new()

--==================================================
-- UTILIDADES
--==================================================

local function getPlayerRoot()
	local character = Player.Character
	return character and character:FindFirstChild("HumanoidRootPart")
end

local function shuffle(array)
	for i = #array, 2, -1 do
		local j = Random:NextInteger(1, i)
		array[i], array[j] = array[j], array[i]
	end
end

local function getBlockCoordinateKey(x, y, z)
	return tostring(x) .. "_" .. tostring(y) .. "_" .. tostring(z)
end

local function removeActivePig()
	if ActivePig then
		ActivePig:Destroy()
	end

	ActivePig = nil
	ActivePigChunkKey = nil
end

local function getTemplateBounds(model)
	local boxCFrame, boxSize = model:GetBoundingBox()
	local pivot = model:GetPivot()
	local pivotToBox = pivot:ToObjectSpace(boxCFrame)
	return boxSize, pivotToBox
end

local function isPigAIConfigured(model)
	local foundClientScript = false

	for _, descendant in ipairs(model:GetDescendants()) do
		if descendant:IsA("Script") then
			if descendant.RunContext == Enum.RunContext.Client then
				foundClientScript = true
			else
				warn(
					"[PigSpawner] El Script '" .. descendant:GetFullName()
						.. "' debe tener RunContext = Client para ejecutarse en el cerdo local."
				)
			end
		elseif descendant:IsA("LocalScript") then
			warn(
				"[PigSpawner] Los LocalScripts dentro de un modelo en Workspace no son la opción adecuada. "
					.. "Convierte la IA en Script y configura RunContext = Client."
			)
		end
	end

	if not foundClientScript then
		warn(
			"[PigSpawner] No se ha encontrado un Script con RunContext = Client dentro de ReplicatedStorage.Entities.Pig. "
				.. "El cerdo podrá aparecer, pero su IA no se ejecutará hasta configurar ese Script."
		)
	end
end

--==================================================
-- BUSCAR SUPERFICIES GRASS SEGURAS
--==================================================

local function getGrassCandidates(chunkFolder)
	local candidates = {}
	local occupied = {}

	for _, part in ipairs(chunkFolder:GetDescendants()) do
		if part:IsA("BasePart") then
			local x = part:GetAttribute("BlockX")
			local y = part:GetAttribute("BlockY")
			local z = part:GetAttribute("BlockZ")

			if typeof(x) == "number"
				and typeof(y) == "number"
				and typeof(z) == "number" then
				occupied[getBlockCoordinateKey(x, y, z)] = true
			end
		end
	end

	for _, part in ipairs(chunkFolder:GetDescendants()) do
		if not part:IsA("BasePart") then
			continue
		end

		if part:GetAttribute("BlockType") ~= Config.GRASS_BLOCK_NAME then
			continue
		end

		if not part.CanCollide then
			continue
		end

		local x = part:GetAttribute("BlockX")
		local y = part:GetAttribute("BlockY")
		local z = part:GetAttribute("BlockZ")

		if typeof(x) ~= "number"
			or typeof(y) ~= "number"
			or typeof(z) ~= "number" then
			continue
		end

		if occupied[getBlockCoordinateKey(x, y + 1, z)] then
			continue
		end

		table.insert(candidates, part)
	end

	shuffle(candidates)
	return candidates
end

local function hasEnoughRoom(groundPart, targetBoxCFrame, boxSize)
	local character = Player.Character

	local overlapParams = OverlapParams.new()
	overlapParams.FilterType = Enum.RaycastFilterType.Exclude
	overlapParams.FilterDescendantsInstances = {
		groundPart,
		EntitiesFolder,
		character,
	}

	local clearanceSize = Vector3.new(
		math.max(1, boxSize.X * 0.85),
		math.max(Config.MIN_CLEARANCE_HEIGHT, boxSize.Y * 0.85),
		math.max(1, boxSize.Z * 0.85)
	)

	local touchingParts = workspace:GetPartBoundsInBox(
		targetBoxCFrame,
		clearanceSize,
		overlapParams
	)

	for _, part in ipairs(touchingParts) do
		if part:IsA("BasePart") and part.CanCollide then
			return false
		end
	end

	return true
end

--==================================================
-- SPAWN
--==================================================

local function trySpawnInChunk(chunkKey, chunkFolder)
	if ActivePig or IsSpawning then
		return false
	end

	if not chunkFolder or not chunkFolder.Parent then
		return false
	end

	IsSpawning = true

	local success, result = pcall(function()
		local candidates = getGrassCandidates(chunkFolder)

		if #candidates == 0 then
			return false
		end

		local boxSize, pivotToBox = getTemplateBounds(PigTemplate)
		local playerRoot = getPlayerRoot()
		local attempts = math.min(#candidates, Config.MAX_CANDIDATE_ATTEMPTS)

		for index = 1, attempts do
			local groundPart = candidates[index]

			if not groundPart.Parent then
				continue
			end

			local groundTop = groundPart.Position.Y + groundPart.Size.Y / 2

			local targetBoxPosition = Vector3.new(
				groundPart.Position.X,
				groundTop + boxSize.Y / 2 + Config.SPAWN_HEIGHT_OFFSET,
				groundPart.Position.Z
			)

			local targetBoxCFrame = CFrame.new(targetBoxPosition)

			if playerRoot
				and (targetBoxPosition - playerRoot.Position).Magnitude < Config.PLAYER_SAFE_DISTANCE then
				continue
			end

			if not hasEnoughRoom(groundPart, targetBoxCFrame, boxSize) then
				continue
			end

			local pig = PigTemplate:Clone()
			pig.Name = "Pig"

			local humanoid = pig:FindFirstChildOfClass("Humanoid")
			local root = pig:FindFirstChild("HumanoidRootPart")

			if not humanoid or not root then
				pig:Destroy()
				warn("[PigSpawner] El modelo Pig necesita Humanoid y HumanoidRootPart.")
				return false
			end

			pig.PrimaryPart = root
			humanoid.WalkSpeed = Config.PIG_WALK_SPEED
			humanoid.AutoRotate = false

			local targetPivot = targetBoxCFrame * pivotToBox:Inverse()
			pig:PivotTo(targetPivot)

			pig:SetAttribute("SpawnChunkKey", chunkKey)
			pig:SetAttribute("LocalAmbientEntity", true)

			isPigAIConfigured(pig)
			pig.Parent = EntitiesFolder

			ActivePig = pig
			ActivePigChunkKey = chunkKey

			print("[PigSpawner] Cerdo generado en chunk " .. chunkKey .. ".")
			return true
		end

		return false
	end)

	IsSpawning = false

	if not success then
		warn("[PigSpawner] Error al generar el cerdo: " .. tostring(result))
		return false
	end

	return result == true
end

local function trySpawnInAnyLoadedChunk()
	if ActivePig or IsSpawning then
		return
	end

	local keys = {}

	for key in pairs(LoadedChunkFolders) do
		table.insert(keys, key)
	end

	shuffle(keys)

	for _, key in ipairs(keys) do
		local folder = LoadedChunkFolders[key]

		if folder and folder.Parent then
			if trySpawnInChunk(key, folder) then
				return
			end
		end
	end
end

--==================================================
-- EVENTOS DEL CHUNKRENDERER
--==================================================

ChunkLoadedEvent.Event:Connect(function(cx, cz, key, chunkFolder)
	if typeof(key) ~= "string" or not chunkFolder then
		return
	end

	LoadedChunkFolders[key] = chunkFolder

	if not ActivePig then
		trySpawnInChunk(key, chunkFolder)
	end
end)

ChunkUnloadingEvent.Event:Connect(function(key)
	if typeof(key) ~= "string" then
		return
	end

	LoadedChunkFolders[key] = nil

	if ActivePigChunkKey == key then
		removeActivePig()
		task.defer(trySpawnInAnyLoadedChunk)
	end
end)

--==================================================
-- INICIALIZACIÓN
--==================================================

task.defer(function()
	-- Recuperar chunks que ya estaban cargados.
	for _, chunkFolder in ipairs(ChunksFolder:GetChildren()) do
		if chunkFolder:IsA("Folder")
			and chunkFolder.Name:match("^Chunk_%-?%d+_%-?%d+$") then

			local key = chunkFolder.Name:gsub("^Chunk_", "")
			LoadedChunkFolders[key] = chunkFolder
		end
	end

	print("[PigSpawner] Chunks recuperados:", #table.clone(LoadedChunkFolders))

	-- El sistema ya tiene sus referencias y eventos preparados.
	-- No es necesario que exista un cerdo para considerar
	-- que la fauna está inicializada.
	PlayerScripts:SetAttribute("PigSpawnerReady", true)

	print("[PigSpawner] Sistema de fauna preparado.")

	-- Intentar generar el cerdo sin bloquear la confirmación
	-- de inicialización ni la pantalla de carga.
	task.spawn(function()
		trySpawnInAnyLoadedChunk()
	end)
end)

print("[PigSpawner] Sistema de fauna local iniciado. Máximo: 1 cerdo por jugador.")
