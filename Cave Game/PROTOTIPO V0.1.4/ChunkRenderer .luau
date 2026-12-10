
-- ChunkRenderer
-- StarterPlayer > StarterPlayerScripts

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Player = Players.LocalPlayer

--==================================================
-- CONFIGURACIÓN
--==================================================

local Config = require(ReplicatedStorage:WaitForChild("TerrainConfig"))
local BlockDatabase = require(ReplicatedStorage:WaitForChild("BlockDatabase"))

local TreeGenerator = require(
	ReplicatedStorage:WaitForChild("Structures"):WaitForChild("TreeGenerator")
)

local TerrainNoise = require(
	ReplicatedStorage:WaitForChild("Generation"):WaitForChild("TerrainNoise")
)

local WormCaveGenerator = require(
	ReplicatedStorage:WaitForChild("Generation"):WaitForChild("WormCaveGenerator")
)

-- Configuración compartida de SpawnHouse.
local SpawnHouseConfig = require(
	ReplicatedStorage:WaitForChild("Generation"):WaitForChild("SpawnHouseConfig")
)

local BLOCK_SIZE = Config.BLOCK_SIZE
local BLOCKS_PER_SIDE = Config.BLOCKS_PER_SIDE
local WORLD_SIZE = Config.WORLD_SIZE

local CHUNK_SIZE = Config.CHUNK_SIZE
local LAYERS = Config.LAYERS
local SECTION_HEIGHT = Config.SECTION_HEIGHT
local MAX_BUILD_HEIGHT = Config.MAX_BUILD_HEIGHT

local HALF_WORLD = WORLD_SIZE / 2
local CHUNKS_PER_SIDE = Config.CHUNKS_PER_SIDE

local INITIAL_LOAD_TIMEOUT = 90

--==================================================
-- ALTURA DE GENERACIÓN PROCEDURAL
--==================================================

local maxNoiseAmplitude = 0

for _, layer in ipairs(Config.TERRAIN_NOISE) do
	maxNoiseAmplitude += math.abs(layer.AMPLITUDE)
end

local TERRAIN_SCAN_HEIGHT = math.min(
	MAX_BUILD_HEIGHT,
	math.max(
		LAYERS,
		math.ceil(Config.TERRAIN_BASE_HEIGHT + maxNoiseAmplitude) + 1
	)
)

--==================================================
-- GRAVEDAD VISUAL
--==================================================

local FALL_TWEEN_DURATION = 0.4

local FallTweenInfo = TweenInfo.new(
	FALL_TWEEN_DURATION,
	Enum.EasingStyle.Linear,
	Enum.EasingDirection.In
)

local ActiveFallTweens = {}

--==================================================
-- PLANTILLAS AUTOMÁTICAS
--==================================================

local Templates = ReplicatedStorage:WaitForChild("Bloques")

local BlockTemplates = {}
local BlockInfoByID = {}

for _, blockInfo in ipairs(BlockDatabase.GetAllBlocks()) do
	local template = Templates:WaitForChild(blockInfo.Name)

	assert(
		template:IsA("BasePart"),
		blockInfo.Name .. " debe ser una Part o MeshPart"
	)

	BlockTemplates[blockInfo.ID] = template
	BlockInfoByID[blockInfo.ID] = blockInfo
end

local function getBlockTemplate(blockID)
	return BlockTemplates[blockID]
end

--==================================================
-- TERRENO NATURAL PROCEDURAL
--==================================================

local function getNaturalBlockID(x, y, z)
	return TerrainNoise.GetBlockID(x, y, z)
end

--==================================================
-- REMOTES
--==================================================

local Remotes = ReplicatedStorage:WaitForChild("TerrainRemotes")

local BlockBroken = Remotes:WaitForChild("BlockBroken")
local BlockPlaced = Remotes:WaitForChild("BlockPlaced")
local BlockFell = Remotes:WaitForChild("BlockFell")
local GetChunkData = Remotes:WaitForChild("GetChunkData")

--==================================================
-- CARPETAS
--==================================================

local TerrainFolder = workspace:WaitForChild("Terreno")

local ChunksFolder = TerrainFolder:FindFirstChild("Chunks")

if not ChunksFolder then
	ChunksFolder = Instance.new("Folder")
	ChunksFolder.Name = "Chunks"
	ChunksFolder.Parent = TerrainFolder
end

--==================================================
-- ESTADO
--==================================================

local BrokenBlocks = {}
local PlacedBlocks = {}

local BrokenByChunk = {}
local PlacedByChunk = {}

local LoadedChunks = {}
local LoadingChunks = {}

local DesiredChunks = {}
local PendingRefresh = {}

local TreeBlocksByChunk = {}

local ProcessingQueue = false

local MAX_CONCURRENT_CHUNK_JOBS = 2
local ActiveChunkJobs = 0

local Initialized = false

local CurrentChunkX = nil
local CurrentChunkZ = nil

local CurrentRadius = Config.INITIAL_RADIUS

--==================================================
-- DIRECCIONES
--==================================================

local Directions = {
	{1, 0, 0},
	{-1, 0, 0},
	{0, 1, 0},
	{0, -1, 0},
	{0, 0, 1},
	{0, 0, -1}
}

--==================================================
-- IDENTIFICADORES
--==================================================

local function blockKey(x, y, z)
	return tostring(x) .. "_" .. tostring(y) .. "_" .. tostring(z)
end

local function chunkKey(cx, cz)
	return tostring(cx) .. "_" .. tostring(cz)
end

local function blockName(x, y, z)
	return "Block_" .. blockKey(x, y, z)
end

--==================================================
-- OBTENER BLOQUES DE ÁRBOLES
--==================================================

local function getTreeBlockID(x, y, z)
	if x < 0 or x >= BLOCKS_PER_SIDE
		or z < 0 or z >= BLOCKS_PER_SIDE
		or y < 0 or y >= MAX_BUILD_HEIGHT then

		return nil
	end

	-- No generar árboles dentro de la SpawnHouse.
	if SpawnHouseConfig.IsInside(x, z) then
		return nil
	end

	local cx = math.floor(x / CHUNK_SIZE)
	local cz = math.floor(z / CHUNK_SIZE)

	local cKey = chunkKey(cx, cz)

	if not TreeBlocksByChunk[cKey] then
		local treeBlocks = TreeGenerator.GetTreeBlocksForChunk(cx, cz) or {}

		local blockMap = {}

		for _, block in ipairs(treeBlocks) do
			-- Excluir cualquier pieza de árbol dentro de la casa.
			if not SpawnHouseConfig.IsInside(block.x, block.z) then
				blockMap[blockKey(
					block.x,
					block.y,
					block.z
				)] = block.blockID
			end
		end

		TreeBlocksByChunk[cKey] = blockMap
	end

	return TreeBlocksByChunk[cKey][blockKey(x, y, z)]
end

--==================================================
-- POSICIÓN MUNDIAL
--==================================================

local function getBlockPosition(x, y, z)
	return Vector3.new(
		-HALF_WORLD + x * BLOCK_SIZE + BLOCK_SIZE / 2,
		Config.BASE_HEIGHT + y * BLOCK_SIZE + BLOCK_SIZE / 2,
		-HALF_WORLD + z * BLOCK_SIZE + BLOCK_SIZE / 2
	)
end

--==================================================
-- COMPROBAR BLOQUES
--==================================================

local function isSolid(x, y, z)

	if x < 0 or x >= BLOCKS_PER_SIDE then
		return false
	end

	if z < 0 or z >= BLOCKS_PER_SIDE then
		return false
	end

	if y < 0 then
		return true
	end

	if y >= MAX_BUILD_HEIGHT then
		return false
	end

	local key = blockKey(x, y, z)

	-- El suelo de SpawnHouse siempre es sólido.
	if SpawnHouseConfig.IsFloorBlock(x, y, z) then
		return true
	end

	if PlacedBlocks[key] then
		return true
	end

	if BrokenBlocks[key] then
		return false
	end

	-- Consultar el terreno especial de SpawnHouse.
	-- Dentro de esta zona no se aplican cuevas ni árboles.
	local spawnBlockID, isSpawnArea =
		SpawnHouseConfig.GetTerrainBlock(x, y, z)

	if isSpawnArea then
		return spawnBlockID ~= nil
	end

	if WormCaveGenerator.IsCarved(x, y, z) then
		return false
	end

	if getTreeBlockID(x, y, z) then
		return true
	end

	return getNaturalBlockID(x, y, z) ~= nil
end

--==================================================
-- COMPROBAR VISIBILIDAD
--==================================================

local function isVisible(x, y, z)

	if not isSolid(x, y, z) then
		return false
	end

	for _, offset in ipairs(Directions) do
		if not isSolid(
			x + offset[1],
			y + offset[2],
			z + offset[3]
			) then
			return true
		end
	end

	return false
end

--==================================================
-- OBTENER CARPETAS
--==================================================

local function getChunkFolder(cx, cz)
	return ChunksFolder:FindFirstChild(
		"Chunk_" .. chunkKey(cx, cz)
	)
end

local function getSectionFolder(cx, cz, y)
	local folder = getChunkFolder(cx, cz)

	if not folder then
		return nil
	end

	local sectionY = math.floor(y / SECTION_HEIGHT)

	return folder:FindFirstChild(
		"Section_" .. sectionY
	)
end

--==================================================
-- CREAR BLOQUE
--==================================================

local function createBlock(x, y, z, chunkFolder)

	if y < 0 or y >= MAX_BUILD_HEIGHT then
		return
	end

	-- El suelo físico de SpawnHouse ya ocupa estas posiciones.
	-- No crear bloques voxel encima de las piezas del modelo.
	if SpawnHouseConfig.IsFloorBlock(x, y, z) then
		return
	end

	if not isVisible(x, y, z) then
		return
	end

	local sectionY = math.floor(y / SECTION_HEIGHT)

	local section = chunkFolder:FindFirstChild(
		"Section_" .. sectionY
	)

	if not section then
		return
	end

	local name = blockName(x, y, z)

	if section:FindFirstChild(name) then
		return
	end

	local key = blockKey(x, y, z)

	local blockID = PlacedBlocks[key]

	if not blockID then
		local treeBlockID = getTreeBlockID(x, y, z)

		if treeBlockID then
			blockID = treeBlockID
		else
			-- En la huella de SpawnHouse usamos el terreno especial.
			local spawnBlockID, isSpawnArea =
				SpawnHouseConfig.GetTerrainBlock(x, y, z)

			if isSpawnArea then
				blockID = spawnBlockID
			else
				blockID = getNaturalBlockID(x, y, z)
			end
		end
	end

	if not blockID then
		return
	end

	local template = getBlockTemplate(blockID)

	if not template then
		warn("[ChunkRenderer] Plantilla no encontrada para ID:", blockID)
		return
	end

	local block = template:Clone()

	block.Name = name

	block.Size = Vector3.new(
		BLOCK_SIZE,
		BLOCK_SIZE,
		BLOCK_SIZE
	)

	block.Position = getBlockPosition(x, y, z)

	block.Anchored = true
	block.CanCollide = true
	block.CanQuery = true
	block.CanTouch = false

	block.CastShadow = BlockInfoByID[blockID].Name ~= "Glass"

	block:SetAttribute("BlockX", x)
	block:SetAttribute("BlockY", y)
	block:SetAttribute("BlockZ", z)
	block:SetAttribute("BlockID", blockID)
	block:SetAttribute("BlockType", BlockInfoByID[blockID].Name)

	block.Parent = section
end

--==================================================
-- ACTUALIZAR BLOQUE
--==================================================

local function refreshBlock(x, y, z)

	if x < 0 or x >= BLOCKS_PER_SIDE
		or z < 0 or z >= BLOCKS_PER_SIDE
		or y < 0 or y >= MAX_BUILD_HEIGHT then

		return
	end

	local cx = math.floor(x / CHUNK_SIZE)
	local cz = math.floor(z / CHUNK_SIZE)

	local key = chunkKey(cx, cz)

	if LoadingChunks[key] then
		PendingRefresh[key] = PendingRefresh[key] or {}

		table.insert(PendingRefresh[key], {
			x = x,
			y = y,
			z = z
		})

		return
	end

	if not LoadedChunks[key] then
		return
	end

	local section = getSectionFolder(cx, cz, y)

	if not section then
		return
	end

	local name = blockName(x, y, z)
	local existing = section:FindFirstChild(name)

	if existing then
		existing:Destroy()
	end

	local folder = getChunkFolder(cx, cz)

	if folder then
		createBlock(x, y, z, folder)
	end
end

--==================================================
-- CREAR CARPETAS DE CHUNK
--==================================================

local function createChunkFolders(cx, cz)

	local oldFolder = getChunkFolder(cx, cz)

	if oldFolder then
		oldFolder:Destroy()
	end

	local folder = Instance.new("Folder")

	folder.Name = "Chunk_" .. chunkKey(cx, cz)
	folder.Parent = ChunksFolder

	local sectionCount = math.ceil(
		MAX_BUILD_HEIGHT / SECTION_HEIGHT
	)

	for sectionY = 0, sectionCount - 1 do
		local section = Instance.new("Folder")

		section.Name = "Section_" .. sectionY
		section.Parent = folder
	end

	return folder
end

--==================================================
-- DESCARGAR CHUNK
--==================================================

local function unloadChunk(cx, cz)

	local key = chunkKey(cx, cz)

	if not DesiredChunks[key] then
		LoadedChunks[key] = nil

		local folder = getChunkFolder(cx, cz)

		if folder then
			folder:Destroy()
		end
	end
end

--==================================================
-- ORDEN DE SECCIONES
--==================================================

local function getSectionOrder()

	local camera = workspace.CurrentCamera

	local cameraY = camera
		and camera.CFrame.Position.Y
		or Config.BASE_HEIGHT

	local sections = {}

	local count = math.ceil(
		TERRAIN_SCAN_HEIGHT / SECTION_HEIGHT
	)

	for sectionY = 0, count - 1 do

		local centerY = Config.BASE_HEIGHT
			+ (sectionY * SECTION_HEIGHT + SECTION_HEIGHT / 2)
			* BLOCK_SIZE

		table.insert(sections, {
			y = sectionY,
			distance = math.abs(centerY - cameraY)
		})
	end

	table.sort(sections, function(a, b)
		return a.distance < b.distance
	end)

	return sections
end

--==================================================
-- PROCESAR DATOS DEL SERVIDOR
--==================================================

local function registerServerData(data, cx, cz)

	if typeof(data) ~= "table" then
		warn("[ChunkRenderer] Datos de chunk inválidos.")
		return
	end

	local chunkId = chunkKey(cx, cz)

	BrokenByChunk[chunkId] = BrokenByChunk[chunkId] or {}
	PlacedByChunk[chunkId] = PlacedByChunk[chunkId] or {}

	if typeof(data.broken) == "table" then

		for _, coords in ipairs(data.broken) do

			if typeof(coords) == "table"
				and typeof(coords.x) == "number"
				and typeof(coords.y) == "number"
				and typeof(coords.z) == "number" then

				local x = coords.x
				local y = coords.y
				local z = coords.z

				if x >= 0 and x < BLOCKS_PER_SIDE
					and z >= 0 and z < BLOCKS_PER_SIDE
					and y >= 0 and y < MAX_BUILD_HEIGHT then

					local key = blockKey(x, y, z)

					BrokenBlocks[key] = true

					BrokenByChunk[chunkId][key] = {
						x = x,
						y = y,
						z = z
					}
				end
			end
		end
	end

	if typeof(data.placed) == "table" then

		for _, block in ipairs(data.placed) do

			if typeof(block) == "table"
				and typeof(block.x) == "number"
				and typeof(block.y) == "number"
				and typeof(block.z) == "number"
				and BlockInfoByID[block.blockID] then

				local x = block.x
				local y = block.y
				local z = block.z
				local blockID = block.blockID

				if x >= 0 and x < BLOCKS_PER_SIDE
					and z >= 0 and z < BLOCKS_PER_SIDE
					and y >= 0 and y < MAX_BUILD_HEIGHT then

					local key = blockKey(x, y, z)

					PlacedBlocks[key] = blockID

					PlacedByChunk[chunkId][key] = {
						x = x,
						y = y,
						z = z,
						blockID = blockID
					}
				end
			end
		end
	end
end

--==================================================
-- ACTUALIZAR FRONTERAS
--==================================================

local function refreshChunkBorders(cx, cz)

	local startX = cx * CHUNK_SIZE
	local startZ = cz * CHUNK_SIZE

	local endX = math.min(
		startX + CHUNK_SIZE - 1,
		BLOCKS_PER_SIDE - 1
	)

	local endZ = math.min(
		startZ + CHUNK_SIZE - 1,
		BLOCKS_PER_SIDE - 1
	)

	for y = 0, TERRAIN_SCAN_HEIGHT - 1 do

		for z = startZ, endZ do

			refreshBlock(startX, y, z)
			refreshBlock(endX, y, z)

			if startX > 0 then
				refreshBlock(startX - 1, y, z)
			end

			if endX < BLOCKS_PER_SIDE - 1 then
				refreshBlock(endX + 1, y, z)
			end
		end

		for x = startX, endX do

			refreshBlock(x, y, startZ)
			refreshBlock(x, y, endZ)

			if startZ > 0 then
				refreshBlock(x, y, startZ - 1)
			end

			if endZ < BLOCKS_PER_SIDE - 1 then
				refreshBlock(x, y, endZ + 1)
			end
		end
	end

	local cKey = chunkKey(cx, cz)
	local placed = PlacedByChunk[cKey]

	if placed then

		for _, block in pairs(placed) do

			refreshBlock(block.x, block.y, block.z)

			for _, offset in ipairs(Directions) do
				refreshBlock(
					block.x + offset[1],
					block.y + offset[2],
					block.z + offset[3]
				)
			end
		end
	end
end

--==================================================
-- GENERACIÓN INTERNA
--==================================================

local function generateChunkInternal(cx, cz, key)

	local data = GetChunkData:InvokeServer(cx, cz)

	registerServerData(data, cx, cz)

	if not DesiredChunks[key] then
		return false
	end

	local chunkFolder = createChunkFolders(cx, cz)

	-- Obtener árboles de forma segura.
	local treeBlocks = TreeGenerator.GetTreeBlocksForChunk(cx, cz) or {}

	local treeMap = {}

	for _, block in ipairs(treeBlocks) do
		-- Excluir cualquier pieza de árbol dentro de SpawnHouse.
		if not SpawnHouseConfig.IsInside(block.x, block.z) then
			treeMap[blockKey(
				block.x,
				block.y,
				block.z
			)] = block.blockID
		end
	end

	TreeBlocksByChunk[key] = treeMap

	local startX = cx * CHUNK_SIZE
	local startZ = cz * CHUNK_SIZE

	local endX = math.min(
		startX + CHUNK_SIZE - 1,
		BLOCKS_PER_SIDE - 1
	)

	local endZ = math.min(
		startZ + CHUNK_SIZE - 1,
		BLOCKS_PER_SIDE - 1
	)

	--==================================================
	-- ORDEN DE SECCIONES
	--==================================================

	local sectionOrder = getSectionOrder()
	local scanned = 0

	--==================================================
	-- GENERAR TERRENO POR PROXIMIDAD DINÁMICA
	--==================================================

	for _, sectionData in ipairs(sectionOrder) do

		local sectionY = sectionData.y
		local minY = sectionY * SECTION_HEIGHT

		local maxY = math.min(
			minY + SECTION_HEIGHT - 1,
			TERRAIN_SCAN_HEIGHT - 1
		)

		for y = minY, maxY do

			-- Consultar la posición actual del jugador.
			local character = Player.Character
			local root = character
				and character:FindFirstChild("HumanoidRootPart")

			local playerBlockX = startX + CHUNK_SIZE / 2
			local playerBlockZ = startZ + CHUNK_SIZE / 2

			if root then
				playerBlockX = (root.Position.X + HALF_WORLD) / BLOCK_SIZE
				playerBlockZ = (root.Position.Z + HALF_WORLD) / BLOCK_SIZE
			end

			-- Ordenar las columnas según su distancia actual.
			local columnOrder = {}

			for x = startX, endX do
				for z = startZ, endZ do

					local dx = (x + 0.5) - playerBlockX
					local dz = (z + 0.5) - playerBlockZ

					table.insert(columnOrder, {
						x = x,
						z = z,
						distance = dx * dx + dz * dz
					})
				end
			end

			table.sort(columnOrder, function(a, b)
				return a.distance < b.distance
			end)

			-- Generar primero las columnas más cercanas.
			for _, column in ipairs(columnOrder) do

				scanned += 1

				createBlock(
					column.x,
					y,
					column.z,
					chunkFolder
				)

				if scanned % Config.BLOCKS_PER_STEP == 0 then

					if not DesiredChunks[key] then
						chunkFolder:Destroy()
						return false
					end

					task.wait()
				end
			end
		end
	end

	if not DesiredChunks[key] then
		chunkFolder:Destroy()
		return false
	end

	--==================================================
	-- GENERAR ÁRBOLES
	--==================================================

	for _, block in ipairs(treeBlocks) do
		if not SpawnHouseConfig.IsInside(block.x, block.z) then
			createBlock(
				block.x,
				block.y,
				block.z,
				chunkFolder
			)
		end
	end

	--==================================================
	-- GENERAR BLOQUES COLOCADOS
	--==================================================

	local placed = PlacedByChunk[key]

	if placed then
		for _, block in pairs(placed) do
			createBlock(
				block.x,
				block.y,
				block.z,
				chunkFolder
			)
		end
	end

	--==================================================
	-- PROCESAR ACTUALIZACIONES PENDIENTES
	--==================================================

	local pending = PendingRefresh[key]

	if pending then

		PendingRefresh[key] = nil

		for _, coords in ipairs(pending) do

			local sectionY = math.floor(
				coords.y / SECTION_HEIGHT
			)

			local section = chunkFolder:FindFirstChild(
				"Section_" .. sectionY
			)

			if section then

				local name = blockName(
					coords.x,
					coords.y,
					coords.z
				)

				local existing = section:FindFirstChild(name)

				if existing then
					existing:Destroy()
				end

				createBlock(
					coords.x,
					coords.y,
					coords.z,
					chunkFolder
				)
			end
		end
	end

	--==================================================
	-- FINALIZAR
	--==================================================

	LoadedChunks[key] = true

	refreshChunkBorders(cx, cz)

	return true
end

--==================================================
-- GENERAR CHUNK CON PROTECCIÓN
--==================================================

local function generateChunk(cx, cz)

	if typeof(cx) ~= "number"
		or typeof(cz) ~= "number" then

		warn("[ChunkRenderer] Coordenadas de chunk inválidas.")
		return false
	end

	if cx < 0 or cx >= CHUNKS_PER_SIDE
		or cz < 0 or cz >= CHUNKS_PER_SIDE then

		return false
	end

	local key = chunkKey(cx, cz)

	if LoadedChunks[key] or LoadingChunks[key] then
		return true
	end

	LoadingChunks[key] = true

	local success, result = pcall(
		generateChunkInternal,
		cx,
		cz,
		key
	)

	LoadingChunks[key] = nil

	if not success then

		LoadedChunks[key] = nil
		PendingRefresh[key] = nil

		local folder = getChunkFolder(cx, cz)

		if folder then
			folder:Destroy()
		end

		warn(
			"[ChunkRenderer] Error generando chunk "
				.. key .. ": " .. tostring(result)
		)

		return false
	end

	if result ~= true then

		LoadedChunks[key] = nil

		local folder = getChunkFolder(cx, cz)

		if folder then
			folder:Destroy()
		end

		return false
	end

	return true
end

--==================================================
-- PRIORIDAD DE CÁMARA
--==================================================

local function getChunkVisualPriority(cx, cz)

	local camera = workspace.CurrentCamera

	if not camera then
		return 0
	end

	local center = Vector3.new(
		-HALF_WORLD
			+ (cx * CHUNK_SIZE + CHUNK_SIZE / 2) * BLOCK_SIZE,
		0,
		-HALF_WORLD
			+ (cz * CHUNK_SIZE + CHUNK_SIZE / 2) * BLOCK_SIZE
	)

	local cameraPosition = camera.CFrame.Position

	local direction = Vector3.new(
		center.X - cameraPosition.X,
		0,
		center.Z - cameraPosition.Z
	)

	local cameraLook = Vector3.new(
		camera.CFrame.LookVector.X,
		0,
		camera.CFrame.LookVector.Z
	)

	if direction.Magnitude == 0 or cameraLook.Magnitude == 0 then
		return 0
	end

	return cameraLook.Unit:Dot(direction.Unit)
end

--==================================================
-- SIGUIENTE CHUNK
--==================================================

local function getNextChunk()

	if CurrentChunkX == nil or CurrentChunkZ == nil then
		return nil
	end

	local character = Player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")

	if not root then
		return nil
	end

	local playerX = root.Position.X
	local playerZ = root.Position.Z

	local bestChunk = nil
	local bestDistance = math.huge
	local bestFacing = -math.huge

	for key, coords in pairs(DesiredChunks) do

		if not LoadedChunks[key] and not LoadingChunks[key] then

			local minX = -HALF_WORLD
				+ coords.x * CHUNK_SIZE * BLOCK_SIZE

			local maxX = minX + CHUNK_SIZE * BLOCK_SIZE

			local minZ = -HALF_WORLD
				+ coords.z * CHUNK_SIZE * BLOCK_SIZE

			local maxZ = minZ + CHUNK_SIZE * BLOCK_SIZE

			local closestX = math.clamp(playerX, minX, maxX)
			local closestZ = math.clamp(playerZ, minZ, maxZ)

			local dx = playerX - closestX
			local dz = playerZ - closestZ

			local distance = dx * dx + dz * dz

			local facing = getChunkVisualPriority(
				coords.x,
				coords.z
			)

			if distance < bestDistance
				or (distance == bestDistance and facing > bestFacing) then

				bestDistance = distance
				bestFacing = facing
				bestChunk = coords
			end
		end
	end

	return bestChunk
end

--==================================================
-- COLA DE GENERACIÓN MULTICHUNK
--==================================================

local function processQueue()

	if ProcessingQueue then
		return
	end

	ProcessingQueue = true

	while true do

		while ActiveChunkJobs < MAX_CONCURRENT_CHUNK_JOBS do

			local nextChunk = getNextChunk()

			if not nextChunk then
				break
			end

			ActiveChunkJobs += 1

			local cx = nextChunk.x
			local cz = nextChunk.z

			task.spawn(function()

				generateChunk(cx, cz)

				ActiveChunkJobs -= 1
			end)
		end

		if ActiveChunkJobs == 0 then
			if not getNextChunk() then
				break
			end
		end

		task.wait()
	end

	ProcessingQueue = false

	if getNextChunk() then
		task.spawn(processQueue)
	end
end

--==================================================
-- CALCULAR CHUNKS NECESARIOS
--==================================================

local function rebuildDesiredChunks(centerX, centerZ, radius)

	local newDesired = {}

	for dx = -radius, radius do
		for dz = -radius, radius do

			if dx * dx + dz * dz <= radius * radius then

				local cx = centerX + dx
				local cz = centerZ + dz

				if cx >= 0 and cx < CHUNKS_PER_SIDE
					and cz >= 0 and cz < CHUNKS_PER_SIDE then

					local key = chunkKey(cx, cz)

					newDesired[key] = {
						x = cx,
						z = cz
					}
				end
			end
		end
	end

	DesiredChunks = newDesired

	for key in pairs(LoadedChunks) do

		if not DesiredChunks[key] then

			local cx, cz = key:match("(-?%d+)_(-?%d+)")

			if cx and cz then
				unloadChunk(
					tonumber(cx),
					tonumber(cz)
				)
			end
		end
	end

	for key in pairs(LoadingChunks) do

		if not DesiredChunks[key] then

			local cx, cz = key:match("(-?%d+)_(-?%d+)")

			if cx and cz then

				local folder = getChunkFolder(
					tonumber(cx),
					tonumber(cz)
				)

				if folder then
					folder:Destroy()
				end
			end
		end
	end
end

--==================================================
-- ACTUALIZAR POSICIÓN
--==================================================

local function updatePlayerPosition()

	if not Initialized then
		return
	end

	local character = Player.Character

	if not character then
		return
	end

	local root = character:FindFirstChild("HumanoidRootPart")

	if not root then
		return
	end

	local x = math.clamp(
		math.floor((root.Position.X + HALF_WORLD) / BLOCK_SIZE),
		0,
		BLOCKS_PER_SIDE - 1
	)

	local z = math.clamp(
		math.floor((root.Position.Z + HALF_WORLD) / BLOCK_SIZE),
		0,
		BLOCKS_PER_SIDE - 1
	)

	local cx = math.floor(x / CHUNK_SIZE)
	local cz = math.floor(z / CHUNK_SIZE)

	if cx == CurrentChunkX and cz == CurrentChunkZ then
		return
	end

	CurrentChunkX = cx
	CurrentChunkZ = cz

	rebuildDesiredChunks(
		cx,
		cz,
		CurrentRadius
	)

	task.spawn(processQueue)
end

--==================================================
-- REGISTRAR BLOQUE ROTO
--==================================================

local function registerBrokenBlock(x, y, z)

	local key = blockKey(x, y, z)

	BrokenBlocks[key] = true

	local cx = math.floor(x / CHUNK_SIZE)
	local cz = math.floor(z / CHUNK_SIZE)

	local cKey = chunkKey(cx, cz)

	BrokenByChunk[cKey] = BrokenByChunk[cKey] or {}

	BrokenByChunk[cKey][key] = {
		x = x,
		y = y,
		z = z
	}

	PlacedBlocks[key] = nil

	if PlacedByChunk[cKey] then
		PlacedByChunk[cKey][key] = nil
	end
end

--==================================================
-- REGISTRAR BLOQUE COLOCADO
--==================================================

local function registerPlacedBlock(x, y, z, blockID)

	if not BlockInfoByID[blockID] then
		return
	end

	local key = blockKey(x, y, z)

	PlacedBlocks[key] = blockID

	local cx = math.floor(x / CHUNK_SIZE)
	local cz = math.floor(z / CHUNK_SIZE)

	local cKey = chunkKey(cx, cz)

	PlacedByChunk[cKey] = PlacedByChunk[cKey] or {}

	PlacedByChunk[cKey][key] = {
		x = x,
		y = y,
		z = z,
		blockID = blockID
	}
end

--==================================================
-- REGISTRAR MOVIMIENTO DE BLOQUE
--==================================================

local function registerFallenBlock(
	x, y, z,
	newX, newY, newZ,
	blockID
)

	local oldKey = blockKey(x, y, z)
	local newKey = blockKey(newX, newY, newZ)

	local oldCX = math.floor(x / CHUNK_SIZE)
	local oldCZ = math.floor(z / CHUNK_SIZE)

	local newCX = math.floor(newX / CHUNK_SIZE)
	local newCZ = math.floor(newZ / CHUNK_SIZE)

	local oldChunkKey = chunkKey(oldCX, oldCZ)
	local newChunkKey = chunkKey(newCX, newCZ)

	PlacedBlocks[oldKey] = nil

	if PlacedByChunk[oldChunkKey] then
		PlacedByChunk[oldChunkKey][oldKey] = nil
	end

	PlacedBlocks[newKey] = blockID

	PlacedByChunk[newChunkKey] = PlacedByChunk[newChunkKey] or {}

	PlacedByChunk[newChunkKey][newKey] = {
		x = newX,
		y = newY,
		z = newZ,
		blockID = blockID
	}
end

--==================================================
-- ACTUALIZAR VECINOS
--==================================================

local function refreshBlockAndNeighbors(x, y, z)

	refreshBlock(x, y, z)

	for _, offset in ipairs(Directions) do
		refreshBlock(
			x + offset[1],
			y + offset[2],
			z + offset[3]
		)
	end
end

--==================================================
-- SINCRONIZAR CAÍDAS
--==================================================

BlockFell.OnClientEvent:Connect(function(
	x, y, z,
	newX, newY, newZ,
	blockID
)

	if typeof(x) ~= "number"
		or typeof(y) ~= "number"
		or typeof(z) ~= "number"
		or typeof(newX) ~= "number"
		or typeof(newY) ~= "number"
		or typeof(newZ) ~= "number"
		or typeof(blockID) ~= "number" then

		warn("[ChunkRenderer] Datos de BlockFell inválidos.")
		return
	end

	if not BlockInfoByID[blockID] then
		warn("[ChunkRenderer] ID inválido recibido en BlockFell:", blockID)
		return
	end

	if newY < 0 or newY >= MAX_BUILD_HEIGHT then
		return
	end

	registerFallenBlock(
		x, y, z,
		newX, newY, newZ,
		blockID
	)

	local cx = math.floor(x / CHUNK_SIZE)
	local cz = math.floor(z / CHUNK_SIZE)

	local cKey = chunkKey(cx, cz)

	if not LoadedChunks[cKey] or LoadingChunks[cKey] then
		return
	end

	local oldSection = getSectionFolder(cx, cz, y)
	local newSection = getSectionFolder(cx, cz, newY)

	if not oldSection or not newSection then

		refreshBlockAndNeighbors(x, y, z)
		refreshBlockAndNeighbors(newX, newY, newZ)

		return
	end

	local oldName = blockName(x, y, z)
	local newName = blockName(newX, newY, newZ)

	local block = oldSection:FindFirstChild(oldName)

	local existingTarget = newSection:FindFirstChild(newName)

	if existingTarget and existingTarget ~= block then
		existingTarget:Destroy()
	end

	if not block or not block:IsA("BasePart") then

		refreshBlockAndNeighbors(x, y, z)
		refreshBlockAndNeighbors(newX, newY, newZ)

		return
	end

	local previousTween = ActiveFallTweens[block]

	if previousTween then
		previousTween:Cancel()
		ActiveFallTweens[block] = nil
	end

	block.Name = newName

	block:SetAttribute("BlockX", newX)
	block:SetAttribute("BlockY", newY)
	block:SetAttribute("BlockZ", newZ)
	block:SetAttribute("BlockID", blockID)
	block:SetAttribute("BlockType", BlockInfoByID[blockID].Name)

	if block.Parent ~= newSection then
		block.Parent = newSection
	end

	local destination = getBlockPosition(newX, newY, newZ)

	local tween = TweenService:Create(
		block,
		FallTweenInfo,
		{
			Position = destination
		}
	)

	ActiveFallTweens[block] = tween

	tween.Completed:Connect(function(playbackState)

		if ActiveFallTweens[block] ~= tween then
			return
		end

		ActiveFallTweens[block] = nil

		if playbackState ~= Enum.PlaybackState.Completed then
			return
		end

		if not block or not block.Parent then
			return
		end

		block.Position = destination

		refreshBlockAndNeighbors(x, y, z)
		refreshBlockAndNeighbors(newX, newY, newZ)
	end)

	tween:Play()
end)

--==================================================
-- SINCRONIZAR DESTRUCCIONES
--==================================================

BlockBroken.OnClientEvent:Connect(function(x, y, z)

	if typeof(x) ~= "number"
		or typeof(y) ~= "number"
		or typeof(z) ~= "number" then

		return
	end

	-- Protección adicional del suelo de SpawnHouse.
	if SpawnHouseConfig.IsFloorBlock(x, y, z) then
		return
	end

	registerBrokenBlock(x, y, z)

	refreshBlockAndNeighbors(x, y, z)
end)

--==================================================
-- SINCRONIZAR COLOCACIONES
--==================================================

BlockPlaced.OnClientEvent:Connect(function(x, y, z, blockID)

	if typeof(x) ~= "number"
		or typeof(y) ~= "number"
		or typeof(z) ~= "number"
		or typeof(blockID) ~= "number" then

		return
	end

	registerPlacedBlock(x, y, z, blockID)

	refreshBlockAndNeighbors(x, y, z)
end)

--==================================================
-- BLOQUEAR MOVIMIENTO
--==================================================

local function lockPlayer(humanoid)

	local previous = {
		WalkSpeed = humanoid.WalkSpeed,
		JumpPower = humanoid.JumpPower,
		JumpHeight = humanoid.JumpHeight,
		AutoRotate = humanoid.AutoRotate
	}

	humanoid.WalkSpeed = 0
	humanoid.JumpPower = 0
	humanoid.JumpHeight = 0
	humanoid.AutoRotate = false

	return previous
end

local function unlockPlayer(humanoid, previous)

	if not humanoid or not humanoid.Parent then
		return
	end

	humanoid.WalkSpeed = previous.WalkSpeed
	humanoid.JumpPower = previous.JumpPower
	humanoid.JumpHeight = previous.JumpHeight
	humanoid.AutoRotate = previous.AutoRotate
end

--==================================================
-- CARGA INICIAL
--==================================================

local function initialLoad()

	-- Esperar a que el servidor haya colocado SpawnHouse.
	local spawnHouse = workspace:WaitForChild(
		SpawnHouseConfig.MODEL_NAME
	)

	while spawnHouse:GetAttribute("SpawnReady") ~= true do
		spawnHouse:GetAttributeChangedSignal("SpawnReady"):Wait()
	end

	local character = Player.Character
		or Player.CharacterAdded:Wait()

	local humanoid = character:WaitForChild("Humanoid")
	local root = character:WaitForChild("HumanoidRootPart")

	local previousMovement = lockPlayer(humanoid)

	local x = math.clamp(
		math.floor((root.Position.X + HALF_WORLD) / BLOCK_SIZE),
		0,
		BLOCKS_PER_SIDE - 1
	)

	local z = math.clamp(
		math.floor((root.Position.Z + HALF_WORLD) / BLOCK_SIZE),
		0,
		BLOCKS_PER_SIDE - 1
	)

	CurrentChunkX = math.floor(x / CHUNK_SIZE)
	CurrentChunkZ = math.floor(z / CHUNK_SIZE)

	CurrentRadius = Config.INITIAL_RADIUS

	rebuildDesiredChunks(
		CurrentChunkX,
		CurrentChunkZ,
		CurrentRadius
	)

	task.spawn(processQueue)

	local startTime = os.clock()
	local complete = false

	while os.clock() - startTime < INITIAL_LOAD_TIMEOUT do

		complete = true

		for key in pairs(DesiredChunks) do
			if not LoadedChunks[key] or LoadingChunks[key] then
				complete = false
				break
			end
		end

		if complete then
			break
		end

		task.wait(0.1)
	end

	if not complete then
		warn(
			"[ChunkRenderer] Tiempo de espera agotado. "
				.. "La generación continuará en segundo plano."
		)
	end

	CurrentRadius = Config.RENDER_DISTANCE

	rebuildDesiredChunks(
		CurrentChunkX,
		CurrentChunkZ,
		CurrentRadius
	)

	Initialized = true

	unlockPlayer(humanoid, previousMovement)

	task.spawn(processQueue)

	print("[ChunkRenderer] Carga inicial finalizada.")
end

--==================================================
-- INICIAR
--==================================================

task.spawn(initialLoad)

--==================================================
-- SEGUIMIENTO
--==================================================

task.spawn(function()

	while true do

		updatePlayerPosition()

		task.wait(Config.UPDATE_INTERVAL)
	end
end)

print("[ChunkRenderer] Sistema de bloques dinámicos iniciado.")
print("[ChunkRenderer] Integración de SpawnHouse activada.")
