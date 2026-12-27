-- TerrainGenerator
-- ServerScriptService

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")
local ServerStorage = game:GetService("ServerStorage")

--==================================================
-- CONFIGURACIÓN
--==================================================

local Config = require(
	ReplicatedStorage:WaitForChild("TerrainConfig")
)

local BlockDatabase = require(
	ReplicatedStorage:WaitForChild("BlockDatabase")
)

local TerrainNoise = require(
	ReplicatedStorage:WaitForChild("Generation"):WaitForChild("TerrainNoise")
)

local SpawnHouseConfig = require(
	ReplicatedStorage:WaitForChild("Generation"):WaitForChild("SpawnHouseConfig")
)

local TreeGenerator = require(
	ReplicatedStorage:WaitForChild("Structures"):WaitForChild("TreeGenerator")
)

local WormCaveGenerator = require(
	ReplicatedStorage:WaitForChild("Generation"):WaitForChild("WormCaveGenerator")
)

--==================================================
-- CARPETAS
--==================================================

local TerrainFolder = Workspace:FindFirstChild("Terreno")

if not TerrainFolder then
	TerrainFolder = Instance.new("Folder")
	TerrainFolder.Name = "Terreno"
	TerrainFolder.Parent = Workspace
end

-- El servidor todavía no está preparado.
TerrainFolder:SetAttribute("TerrainServerReady", false)

--==================================================
-- SPAWNHOUSE
--==================================================

local StructuresFolder = ServerStorage:WaitForChild("Structures", 10)

assert(
	StructuresFolder,
	"[SpawnHouse] No se encontró ServerStorage.Structures."
)

local SpawnHouseTemplate = StructuresFolder:WaitForChild(
	SpawnHouseConfig.MODEL_NAME,
	10
)

assert(
	SpawnHouseTemplate,
	"[SpawnHouse] No se encontró la plantilla en ServerStorage.Structures."
)

assert(
	SpawnHouseTemplate:IsA("Model"),
	"[SpawnHouse] La plantilla debe ser un Model."
)

local SpawnHouse = Workspace:FindFirstChild(
	SpawnHouseConfig.MODEL_NAME
)

if not SpawnHouse then
	SpawnHouse = SpawnHouseTemplate:Clone()
	SpawnHouse.Parent = Workspace

	print("[SpawnHouse] Plantilla clonada desde ServerStorage.")
end

assert(
	SpawnHouse:IsA("Model"),
	"[SpawnHouse] SpawnHouse debe ser un Model."
)

-- Evitar que un estado anterior indique que está preparada.
SpawnHouse:SetAttribute("SpawnReady", false)

local function positionSpawnHouse()
	local targetPosition = SpawnHouseConfig.GetWorldPosition()

	local currentPivot = SpawnHouse:GetPivot()
	local currentRotation = currentPivot - currentPivot.Position

	local targetPivot = CFrame.new(targetPosition) * currentRotation

	SpawnHouse:PivotTo(targetPivot)

	-- La casa ya está correctamente colocada.
	SpawnHouse:SetAttribute("SpawnReady", true)

	print("[SpawnHouse] Casa colocada en:", targetPosition)
	print("[SpawnHouse] Altura del suelo:", SpawnHouseConfig.GetFloorY())
end

positionSpawnHouse()

--==================================================
-- REMOTES
--==================================================

local RemotesFolder = ReplicatedStorage:FindFirstChild("TerrainRemotes")

if not RemotesFolder then
	RemotesFolder = Instance.new("Folder")
	RemotesFolder.Name = "TerrainRemotes"
	RemotesFolder.Parent = ReplicatedStorage
end

local function getRemote(name, className)
	local remote = RemotesFolder:FindFirstChild(name)

	if remote then
		assert(
			remote.ClassName == className,
			name .. " debe ser de tipo " .. className
		)

		return remote
	end

	local newRemote = Instance.new(className)
	newRemote.Name = name
	newRemote.Parent = RemotesFolder

	return newRemote
end

local BreakBlock = getRemote("BreakBlock", "RemoteEvent")
local BlockBroken = getRemote("BlockBroken", "RemoteEvent")
local GetBrokenBlocks = getRemote("GetBrokenBlocks", "RemoteFunction")

local PlaceBlock = getRemote("PlaceBlock", "RemoteEvent")
local BlockPlaced = getRemote("BlockPlaced", "RemoteEvent")
local GetChunkData = getRemote("GetChunkData", "RemoteFunction")

local LavaSourcePlaced = getRemote(
	"LavaSourcePlaced",
	"RemoteEvent"
)

local BlockFell = getRemote("BlockFell", "RemoteEvent")

--==================================================
-- BLOQUES CON GRAVEDAD
--==================================================

local SandInfo = BlockDatabase.GetBlockByName("Sand")
local GravelInfo = BlockDatabase.GetBlockByName("Gravel")

local SandID = SandInfo and SandInfo.ID
local GravelID = GravelInfo and GravelInfo.ID

if not SandID then
	warn("[Gravity] No se encontró Sand en BlockDatabase.")
end

if not GravelID then
	warn("[Gravity] No se encontró Gravel en BlockDatabase.")
end

local function hasGravity(blockID)
	return blockID == SandID or blockID == GravelID
end

--==================================================
-- IDENTIFICADORES DE LÍQUIDOS
--==================================================

local WaterInfo = BlockDatabase.GetBlockByName("WaterBlock")
local LavaInfo = BlockDatabase.GetBlockByName("LavaBlock")

local WaterID = WaterInfo and WaterInfo.ID
local LavaID = LavaInfo and LavaInfo.ID

assert(WaterID, "[Liquid] No se encontró WaterBlock en BlockDatabase.")
assert(LavaID, "[Liquid] No se encontró LavaBlock en BlockDatabase.")

local function isLiquid(blockID)
	return blockID == WaterID or blockID == LavaID
end

local LiquidSettings = {
	[WaterID] = {
		Delay = 0.15
	},

	[LavaID] = {
		Delay = 0.8
	}
}

--==================================================
-- IDENTIFICADOR DE ANTORCHAS
--==================================================

local TorchInfo = BlockDatabase.GetBlockByName("Torch")
local TorchID = TorchInfo and TorchInfo.ID

if not TorchID then
	warn("[Torch] No se encontró Torch en BlockDatabase.")
end

-- "Bottom" no está incluido: el servidor nunca acepta
-- una antorcha colocada en un techo.
local ValidTorchFaces = {
	Top = true,
	Right = true,
	Left = true,
	Front = true,
	Back = true
}

--==================================================
-- IDENTIFICADORES DE ÁRBOLES
--==================================================

local TrunkInfo = BlockDatabase.GetBlockByName("Trunk")
local LeavesInfo = BlockDatabase.GetBlockByName("Leaves")

local TrunkID = TrunkInfo and TrunkInfo.ID
local LeavesID = LeavesInfo and LeavesInfo.ID

assert(TrunkID, "[TreeGenerator] No se encontró Trunk en BlockDatabase.")
assert(LeavesID, "[TreeGenerator] No se encontró Leaves en BlockDatabase.")

local TreeBlocksByChunk = {}

--==================================================
-- ESTADO DEL MUNDO
--==================================================

local BrokenBlocks = {}
local BrokenByChunk = {}

local PlacedBlocks = {}
local PlacedByChunk = {}

local LastBreak = {}
local LastPlace = {}

--==================================================
-- COORDENADAS
--==================================================

local function getBlockKey(x, y, z)
	return tostring(x) .. "_" .. tostring(y) .. "_" .. tostring(z)
end

local function getChunkKey(cx, cz)
	return tostring(cx) .. "_" .. tostring(cz)
end

local function isInteger(value)
	return typeof(value) == "number"
		and value == math.floor(value)
end

local function isValidBlockCoordinate(x, y, z)
	return x >= 0
		and x < Config.BLOCKS_PER_SIDE
		and z >= 0
		and z < Config.BLOCKS_PER_SIDE
		and y >= 0
		and y < Config.MAX_BUILD_HEIGHT
end

local function getBlockPosition(x, y, z)
	return Vector3.new(
		-Config.WORLD_SIZE / 2
			+ x * Config.BLOCK_SIZE
			+ Config.BLOCK_SIZE / 2,

		Config.BASE_HEIGHT
			+ y * Config.BLOCK_SIZE
			+ Config.BLOCK_SIZE / 2,

		-Config.WORLD_SIZE / 2
			+ z * Config.BLOCK_SIZE
			+ Config.BLOCK_SIZE / 2
	)
end

--==================================================
-- REGISTRO DE PIEZAS DE SPAWNHOUSE
--==================================================

local SpawnHousePartsByKey = {}

local function indexSpawnHouseParts()
	table.clear(SpawnHousePartsByKey)

	for _, part in ipairs(SpawnHouse:GetDescendants()) do
		if not part:IsA("BasePart") then
			continue
		end

		local x = math.floor(
			(part.Position.X + Config.WORLD_SIZE / 2)
				/ Config.BLOCK_SIZE
		)

		local y = math.floor(
			(part.Position.Y - Config.BASE_HEIGHT)
				/ Config.BLOCK_SIZE
		)

		local z = math.floor(
			(part.Position.Z + Config.WORLD_SIZE / 2)
				/ Config.BLOCK_SIZE
		)

		if not isValidBlockCoordinate(x, y, z) then
			warn("[SpawnHouse] Pieza fuera del mundo:", part:GetFullName())
			continue
		end

		local expectedPosition = getBlockPosition(x, y, z)

		if (part.Position - expectedPosition).Magnitude > 0.15 then
			warn(
				"[SpawnHouse] Pieza desalineada:",
				part:GetFullName(),
				part.Position
			)
			continue
		end

		local key = getBlockKey(x, y, z)

		if SpawnHousePartsByKey[key] then
			warn(
				"[SpawnHouse] Dos piezas ocupan la misma coordenada:",
				x, y, z
			)
			continue
		end

		part:SetAttribute("BlockX", x)
		part:SetAttribute("BlockY", y)
		part:SetAttribute("BlockZ", z)
		part:SetAttribute("IsSpawnHouseBlock", true)

		SpawnHousePartsByKey[key] = part
	end

	print(
		"[SpawnHouse] Piezas registradas:",
		#SpawnHouse:GetDescendants()
	)
end

indexSpawnHouseParts()

--==================================================
-- OBTENER BLOQUES DE ÁRBOLES
--==================================================

local function getTreeBlockID(x, y, z)
	if x < 0 or x >= Config.BLOCKS_PER_SIDE
		or z < 0 or z >= Config.BLOCKS_PER_SIDE
		or y < 0 or y >= Config.MAX_BUILD_HEIGHT then

		return nil
	end

	if SpawnHouseConfig.IsInside(x, z) then
		return nil
	end

	local cx = math.floor(x / Config.CHUNK_SIZE)
	local cz = math.floor(z / Config.CHUNK_SIZE)

	local cKey = getChunkKey(cx, cz)

	if not TreeBlocksByChunk[cKey] then
		local treeBlocks = TreeGenerator.GetTreeBlocksForChunk(cx, cz) or {}

		local blockMap = {}

		for _, block in ipairs(treeBlocks) do
			if not SpawnHouseConfig.IsInside(block.x, block.z) then
				if block.blockID == TrunkID or block.blockID == LeavesID then
					blockMap[getBlockKey(
						block.x,
						block.y,
						block.z
					)] = block.blockID
				end
			end
		end

		TreeBlocksByChunk[cKey] = blockMap
	end

	return TreeBlocksByChunk[cKey][getBlockKey(x, y, z)]
end

--==================================================
-- OBTENER ID DEL BLOQUE ACTUAL
--==================================================

-- Obtiene el ID real de un bloque antes de destruirlo.
-- Respeta la prioridad utilizada por isSolid.

local function getBlockIDAt(x, y, z)
	local key = getBlockKey(x, y, z)

	-- 1. Bloques colocados por los jugadores.
	local placedBlockID = PlacedBlocks[key]

	if placedBlockID then
		return placedBlockID
	end

	-- 2. Piezas originales de SpawnHouse.
	local housePart = SpawnHousePartsByKey[key]

	if housePart and housePart.Parent then
		local blockID = housePart:GetAttribute("BlockID")

		if blockID and BlockDatabase.IsValidID(blockID) then
			return blockID
		end

		local blockName = housePart:GetAttribute("BlockType")

		if not blockName then
			blockName = housePart.Name
		end

		local blockInfo = BlockDatabase.GetBlockByName(blockName)

		if blockInfo then
			return blockInfo.ID
		end
	end

	-- 3. Terreno especial de SpawnHouse.
	local spawnBlockID, isSpawnArea =
		SpawnHouseConfig.GetTerrainBlock(x, y, z)

	if isSpawnArea then
		return spawnBlockID
	end

	-- 4. Bloques naturales de árboles.
	local treeBlockID = getTreeBlockID(x, y, z)

	if treeBlockID then
		return treeBlockID
	end

	-- 5. Terreno procedural.
	return TerrainNoise.GetBlockID(x, y, z)
end

--==================================================
-- BLOQUES SÓLIDOS
--==================================================

local function isSolid(x, y, z)

	if x < 0 or x >= Config.BLOCKS_PER_SIDE then
		return false
	end

	if z < 0 or z >= Config.BLOCKS_PER_SIDE then
		return false
	end

	if y < 0 then
		return true
	end

	if y >= Config.MAX_BUILD_HEIGHT then
		return false
	end

	local key = getBlockKey(x, y, z)

	-- Los bloques colocados tienen prioridad.
	if PlacedBlocks[key] then
		return true
	end

	-- Los bloques destruidos no deben reaparecer.
	if BrokenBlocks[key] then
		return false
	end

	-- Comprobar si existe una pieza original de SpawnHouse.
	local housePart = SpawnHousePartsByKey[key]

	if housePart and housePart.Parent then
		return true
	end

	-- Consultar el terreno especial de SpawnHouse.
	local spawnBlockID, isSpawnArea =
		SpawnHouseConfig.GetTerrainBlock(x, y, z)

	if isSpawnArea then
		return spawnBlockID ~= nil
	end

	-- Comprobar si una cueva ha excavado esta posición.
	if WormCaveGenerator.IsCarved(x, y, z) then
		return false
	end

	-- Comprobar árboles naturales.
	if getTreeBlockID(x, y, z) then
		return true
	end

	-- Consultar el terreno procedural.
	local naturalBlockID = TerrainNoise.GetBlockID(x, y, z)

	return naturalBlockID ~= nil
end

--==================================================
-- VISIBILIDAD
--==================================================

local Directions = {
	{1, 0, 0},
	{-1, 0, 0},
	{0, 1, 0},
	{0, -1, 0},
	{0, 0, 1},
	{0, 0, -1}
}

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
-- REGISTRAR BLOQUES ROTOS
--==================================================

local function registerBroken(x, y, z)
	local key = getBlockKey(x, y, z)

	BrokenBlocks[key] = true

	local cx = math.floor(x / Config.CHUNK_SIZE)
	local cz = math.floor(z / Config.CHUNK_SIZE)
	local cKey = getChunkKey(cx, cz)

	BrokenByChunk[cKey] = BrokenByChunk[cKey] or {}

	BrokenByChunk[cKey][key] = {
		x = x,
		y = y,
		z = z
	}
end

--==================================================
-- REGISTRAR BLOQUES COLOCADOS
--==================================================

-- face solo se usa en las antorchas; en los bloques normales es nil.
local function registerPlaced(x, y, z, blockID, face)
	local key = getBlockKey(x, y, z)

	-- Al colocar un bloque, la posición deja de estar marcada como rota.
	-- Así evitamos que un chunk devuelva la misma coordenada como rota y colocada.
	BrokenBlocks[key] = nil

	local cx = math.floor(x / Config.CHUNK_SIZE)
	local cz = math.floor(z / Config.CHUNK_SIZE)
	local cKey = getChunkKey(cx, cz)

	if BrokenByChunk[cKey] then
		BrokenByChunk[cKey][key] = nil
	end

	PlacedBlocks[key] = blockID

	PlacedByChunk[cKey] = PlacedByChunk[cKey] or {}

	PlacedByChunk[cKey][key] = {
		x = x,
		y = y,
		z = z,
		blockID = blockID,
		face = face
	}
end

local function removePlaced(x, y, z)
	local key = getBlockKey(x, y, z)

	PlacedBlocks[key] = nil

	local cx = math.floor(x / Config.CHUNK_SIZE)
	local cz = math.floor(z / Config.CHUNK_SIZE)
	local cKey = getChunkKey(cx, cz)

	if PlacedByChunk[cKey] then
		PlacedByChunk[cKey][key] = nil
	end
end

--==================================================
-- ELIMINAR ANTORCHAS SIN SOPORTE
--==================================================

-- Dirección desde el bloque de soporte hacia la antorcha.
local TorchSupportOffsets = {
	Top = {0, 1, 0},
	Right = {1, 0, 0},
	Left = {-1, 0, 0},
	Front = {0, 0, -1},
	Back = {0, 0, 1}
}

local function removeSupportedTorches(supportX, supportY, supportZ)

	for face, offset in pairs(TorchSupportOffsets) do

		-- Posición donde debería encontrarse la antorcha.
		local torchX = supportX + offset[1]
		local torchY = supportY + offset[2]
		local torchZ = supportZ + offset[3]

		if not isValidBlockCoordinate(torchX, torchY, torchZ) then
			continue
		end

		local key = getBlockKey(torchX, torchY, torchZ)

		local placedBlockID = PlacedBlocks[key]
		local placedData = PlacedByChunk[
		getChunkKey(
			math.floor(torchX / Config.CHUNK_SIZE),
			math.floor(torchZ / Config.CHUNK_SIZE)
		)
		]

		placedData = placedData and placedData[key]

		-- Comprobar que realmente es una antorcha
		-- colocada sobre la cara correspondiente.
		if placedBlockID == TorchID
			and placedData
			and placedData.face == face then

			-- Eliminar del registro de bloques colocados.
			removePlaced(torchX, torchY, torchZ)

			-- Registrar permanentemente su destrucción.
			registerBroken(torchX, torchY, torchZ)

			-- Comunicar al cliente que debe eliminarla.
			BlockBroken:FireAllClients(
				torchX,
				torchY,
				torchZ,
				TorchID
			)

			print(
				"[Torch] Antorcha eliminada por pérdida de soporte:",
				torchX,
				torchY,
				torchZ,
				"Face:",
				face
			)
		end
	end
end


--==================================================
-- PROPAGACIÓN DE AGUA Y LAVA
--==================================================

-- Ocho direcciones horizontales y una dirección hacia abajo.
local LiquidDirections = {
	{-1, 0, -1},
	{ 0, 0, -1},
	{ 1, 0, -1},

	{-1, 0,  0},
	{ 1, 0,  0},

	{-1, 0,  1},
	{ 0, 0,  1},
	{ 1, 0,  1},

	{ 0,-1,  0}
}

-- Direcciones usadas para comprobar si dos bloques líquidos
-- siguen perteneciendo a una misma red conectada.
-- Incluye las ocho direcciones horizontales y verticales.
local LiquidConnectionDirections = {
	{-1, 0, -1},
	{ 0, 0, -1},
	{ 1, 0, -1},

	{-1, 0,  0},
	{ 1, 0,  0},

	{-1, 0,  1},
	{ 0, 0,  1},
	{ 1, 0,  1},

	{ 0,-1,  0},
	{ 0, 1,  0}
}

-- Evita procesar simultáneamente el mismo bloque.
local LiquidProcessing = {}
local LiquidRecheck = {}

-- Relaciona cada líquido propagado con una fuente original.
local LiquidSources = {}
local LiquidGenerated = {}
local LiquidChildren = {}

-- Bloques que están pendientes de retirarse.
local LiquidDraining = {}

-- Comprueba si una posición puede recibir líquido.
local function canLiquidSpreadTo(x, y, z)

	if not isValidBlockCoordinate(x, y, z) then
		return false
	end

	local key = getBlockKey(x, y, z)

	-- Nunca sustituir un bloque colocado.
	if PlacedBlocks[key] then
		return false
	end

	-- Una posición destruida es aire.
	if BrokenBlocks[key] then
		return true
	end

	-- El terreno natural, los árboles y SpawnHouse
	-- siguen siendo obstáculos.
	return not isSolid(x, y, z)
end

-- Convierte una clave "x_y_z" en coordenadas numéricas.
local function getLiquidCoordinates(key)
	local x, y, z = string.match(
		key,
		"^(%-?%d+)_(%-?%d+)_(%-?%d+)$"
	)

	return tonumber(x), tonumber(y), tonumber(z)
end

-- Inicia o solicita una nueva pasada de propagación desde un bloque.
local startLiquidFlow
startLiquidFlow = function(x, y, z, liquidID, sourceKey)

	if not isLiquid(liquidID) then
		return
	end

	if not isValidBlockCoordinate(x, y, z) then
		return
	end

	local blockKey = getBlockKey(x, y, z)
	sourceKey = sourceKey or blockKey

	-- El bloque que propaga debe seguir existiendo.
	if PlacedBlocks[blockKey] ~= liquidID then
		return
	end

	-- La fuente original debe seguir colocada.
	if LiquidSources[sourceKey] ~= liquidID
		or PlacedBlocks[sourceKey] ~= liquidID then
		return
	end

	-- Si ya tiene una tarea activa, pedirle otra comprobación.
	if LiquidProcessing[blockKey] then
		LiquidRecheck[blockKey] = sourceKey
		return
	end

	LiquidProcessing[blockKey] = true

	task.spawn(function()

		local delayTime = LiquidSettings[liquidID].Delay
		local activeSourceKey = sourceKey

		repeat
			-- Esperar ANTES de expandirse: así cada anillo
			-- aparece después del anterior.
			task.wait(delayTime)

			-- Un recálculo puede haber cambiado la fuente.
			activeSourceKey = LiquidRecheck[blockKey] or activeSourceKey
			LiquidRecheck[blockKey] = nil

			-- Detenerse si el bloque o su fuente ya no existen.
			if PlacedBlocks[blockKey] ~= liquidID
				or LiquidSources[activeSourceKey] ~= liquidID
				or PlacedBlocks[activeSourceKey] ~= liquidID then
				break
			end

			-- Colocar las 8 direcciones y abajo a la vez, sin esperas.
			for _, offset in ipairs(LiquidDirections) do

				local targetX = x + offset[1]
				local targetY = y + offset[2]
				local targetZ = z + offset[3]

				if canLiquidSpreadTo(targetX, targetY, targetZ) then

					local targetKey = getBlockKey(targetX, targetY, targetZ)

					LiquidGenerated[targetKey] = activeSourceKey
					LiquidChildren[activeSourceKey] =
						LiquidChildren[activeSourceKey] or {}
					LiquidChildren[activeSourceKey][targetKey] = true

					registerPlaced(targetX, targetY, targetZ, liquidID)

					BlockPlaced:FireAllClients(
						targetX,
						targetY,
						targetZ,
						liquidID,
						nil
					)

					-- El nuevo bloque esperará su turno para expandirse.
					startLiquidFlow(
						targetX,
						targetY,
						targetZ,
						liquidID,
						activeSourceKey
					)
				end
			end
		until not LiquidRecheck[blockKey]

		LiquidProcessing[blockKey] = nil
		LiquidRecheck[blockKey] = nil
	end)
end

-- Reactiva los líquidos vecinos de una posición que ha quedado libre.
local function wakeNeighborLiquids(x, y, z)

	for _, offset in ipairs(LiquidConnectionDirections) do

		local neighborX = x + offset[1]
		local neighborY = y + offset[2]
		local neighborZ = z + offset[3]

		local neighborKey = getBlockKey(neighborX, neighborY, neighborZ)
		local neighborID = PlacedBlocks[neighborKey]

		if isLiquid(neighborID) then
			-- Si es un bloque propagado, recuperar su fuente original.
			-- Si es una fuente, se usa su propia coordenada.
			local sourceKey = LiquidGenerated[neighborKey]
				or (LiquidSources[neighborKey] and neighborKey)

			if sourceKey then
				startLiquidFlow(
					neighborX,
					neighborY,
					neighborZ,
					neighborID,
					sourceKey
				)
			end
		end
	end
end

-- Retira los bloques aislados, del más cercano al más lejano
-- respecto a la posición de la fuente destruida.
local function drainLiquid(keys, liquidID, originX, originY, originZ)

	local blocks = {}
	local token = {}

	for _, key in ipairs(keys) do
		local x, y, z = getLiquidCoordinates(key)

		if x and y and z then
			local dx = x - originX
			local dy = y - originY
			local dz = z - originZ

			LiquidDraining[key] = token

			table.insert(blocks, {
				key = key,
				x = x,
				y = y,
				z = z,
				distance = dx * dx + dy * dy + dz * dz,
				angle = math.atan2(dz, dx)
			})
		end
	end

	table.sort(blocks, function(a, b)
		if a.distance ~= b.distance then
			return a.distance < b.distance
		end

		-- A igual distancia: primero los de arriba.
		if a.y ~= b.y then
			return a.y > b.y
		end

		-- Y después, girando alrededor de la fuente.
		return a.angle < b.angle
	end)

	-- Se ejecuta aparte para no bloquear la destrucción de la fuente.
	task.spawn(function()

		for _, block in ipairs(blocks) do

			-- Omitir los bloques rescatados por otra fuente.
			if LiquidDraining[block.key] ~= token then
				continue
			end

			task.wait(LiquidSettings[liquidID].Delay)

			-- Volver a comprobar después de la espera.
			if LiquidDraining[block.key] ~= token then
				continue
			end

			LiquidDraining[block.key] = nil

			if PlacedBlocks[block.key] == liquidID then
				LiquidGenerated[block.key] = nil

				removePlaced(block.x, block.y, block.z)
				registerBroken(block.x, block.y, block.z)

				BlockBroken:FireAllClients(
					block.x,
					block.y,
					block.z,
					liquidID
				)

				-- Permite que un líquido con fuente ocupe el hueco.
				wakeNeighborLiquids(block.x, block.y, block.z)
			end
		end
	end)
end

-- Recalcula la red de un tipo de líquido después de destruir una fuente.
-- Los bloques que sigan conectados a cualquier fuente permanecen;
-- los que queden aislados se eliminan progresivamente.
local function recalculateLiquidNetwork(liquidID, originX, originY, originZ)

	if not isLiquid(liquidID) then
		return
	end

	local visited = {}
	local queue = {}
	local queueIndex = 1
	local newChildren = {}

	-- Todas las fuentes supervivientes son puntos de partida.
	for sourceKey, sourceID in pairs(LiquidSources) do
		if sourceID == liquidID and PlacedBlocks[sourceKey] == liquidID then
			if not visited[sourceKey] then
				visited[sourceKey] = sourceKey
				newChildren[sourceKey] = {}
				table.insert(queue, {
					key = sourceKey,
					sourceKey = sourceKey
				})
			end
		end
	end

	-- Recorrido de toda la red de bloques líquidos conectados.
	while queueIndex <= #queue do

		local current = queue[queueIndex]
		queueIndex += 1

		local x, y, z = getLiquidCoordinates(current.key)

		if x and y and z then
			for _, offset in ipairs(LiquidConnectionDirections) do

				local neighborX = x + offset[1]
				local neighborY = y + offset[2]
				local neighborZ = z + offset[3]
				local neighborKey = getBlockKey(
					neighborX,
					neighborY,
					neighborZ
				)

				if PlacedBlocks[neighborKey] == liquidID
					and not visited[neighborKey] then

					-- No apropiarse de otra fuente original.
					if not LiquidSources[neighborKey] then
						visited[neighborKey] = current.sourceKey

						newChildren[current.sourceKey] =
							newChildren[current.sourceKey] or {}

						newChildren[current.sourceKey][neighborKey] = true

						table.insert(queue, {
							key = neighborKey,
							sourceKey = current.sourceKey
						})
					end
				end
			end
		end
	end

	for sourceKey, sourceID in pairs(LiquidSources) do
		if sourceID == liquidID then
			LiquidChildren[sourceKey] = nil
		end
	end

	-- Reconstruir las relaciones de propiedad de la red conectada.
	-- Los bloques aislados conservan la suya hasta desaparecer,
	-- así siguen sin poder romperse a mano.
	for key, sourceKey in pairs(visited) do
		LiquidDraining[key] = nil

		if not LiquidSources[key] then
			LiquidGenerated[key] = sourceKey
		end
	end

	for sourceKey, children in pairs(newChildren) do
		LiquidChildren[sourceKey] = children
	end

	-- Recoger los bloques desconectados que aún no se estén retirando.
	local orphanedBlocks = {}

	for key, blockID in pairs(PlacedBlocks) do
		if blockID == liquidID
			and not visited[key]
			and not LiquidDraining[key] then

			table.insert(orphanedBlocks, key)
		end
	end

	drainLiquid(orphanedBlocks, liquidID, originX, originY, originZ)

	-- Reanudar la propagación desde todos los bloques que siguen
	-- conectados a una fuente.
	for key, sourceKey in pairs(visited) do

		local x, y, z = getLiquidCoordinates(key)

		if x and y and z then
			startLiquidFlow(
				x,
				y,
				z,
				liquidID,
				sourceKey
			)
		end
	end
end

--==================================================
-- GRAVEDAD DE SAND Y GRAVEL
--==================================================

local function settleColumn(x, z)
	for y = 0, Config.MAX_BUILD_HEIGHT - 1 do
		local key = getBlockKey(x, y, z)
		local blockID = PlacedBlocks[key]

		if blockID and hasGravity(blockID) then
			local targetY = y

			while targetY > 0
				and not isSolid(x, targetY - 1, z) do

				targetY -= 1
			end

			if targetY < y then
				removePlaced(x, y, z)
				registerPlaced(x, targetY, z, blockID)

				BlockFell:FireAllClients(
					x,
					y,
					z,
					x,
					targetY,
					z,
					blockID
				)

				print(
					"[Gravity] Bloque caído:",
					blockID,
					"Desde:", x, y, z,
					"Hasta:", x, targetY, z
				)
				registerBroken(x, y, z)
			end
		end
	end
end

--==================================================
-- DATOS DE CHUNK
--==================================================

GetBrokenBlocks.OnServerInvoke = function(player, chunkX, chunkZ)
	if not isInteger(chunkX) or not isInteger(chunkZ) then
		return {}
	end

	if chunkX < 0 or chunkX >= Config.CHUNKS_PER_SIDE
		or chunkZ < 0 or chunkZ >= Config.CHUNKS_PER_SIDE then

		return {}
	end

	local result = {}
	local chunk = BrokenByChunk[getChunkKey(chunkX, chunkZ)]

	if chunk then
		for _, coords in pairs(chunk) do
			table.insert(result, {
				x = coords.x,
				y = coords.y,
				z = coords.z
			})
		end
	end

	return result
end

GetChunkData.OnServerInvoke = function(player, chunkX, chunkZ)
	local emptyResult = {
		broken = {},
		placed = {}
	}

	if not isInteger(chunkX) or not isInteger(chunkZ) then
		return emptyResult
	end

	if chunkX < 0 or chunkX >= Config.CHUNKS_PER_SIDE
		or chunkZ < 0 or chunkZ >= Config.CHUNKS_PER_SIDE then

		return emptyResult
	end

	local cKey = getChunkKey(chunkX, chunkZ)

	local result = {
		broken = {},
		placed = {}
	}

	local broken = BrokenByChunk[cKey]

	if broken then
		for _, coords in pairs(broken) do
			table.insert(result.broken, {
				x = coords.x,
				y = coords.y,
				z = coords.z
			})
		end
	end

	local placed = PlacedByChunk[cKey]

	if placed then
		for _, block in pairs(placed) do
			-- Se incluye la cara para reconstruir la orientación
			-- de las antorchas al volver a cargar el chunk.
			table.insert(result.placed, {
				x = block.x,
				y = block.y,
				z = block.z,
				blockID = block.blockID,
				face = block.face
			})
		end
	end

	return result
end

--==================================================
-- VALIDAR DISTANCIA
--==================================================

local function isPlayerClose(player, position, maxDistance)
	local character = player.Character

	if not character then
		return false
	end

	local root = character:FindFirstChild("HumanoidRootPart")

	if not root or not root:IsA("BasePart") then
		return false
	end

	return (root.Position - position).Magnitude <= maxDistance
end

--==================================================
-- DESTRUIR BLOQUE
--==================================================

BreakBlock.OnServerEvent:Connect(function(player, x, y, z)
	if not isInteger(x)
		or not isInteger(y)
		or not isInteger(z) then
		return
	end

	if not isValidBlockCoordinate(x, y, z) then
		return
	end

	local key = getBlockKey(x, y, z)

	-- Los bloques creados por propagación no se pueden romper.
	if LiquidGenerated[key] then
		return
	end

	local currentTime = os.clock()
	local previousBreak = LastBreak[player] or 0

	if currentTime - previousBreak < Config.BREAK_COOLDOWN then
		return
	end

	local position = getBlockPosition(x, y, z)

	if not isPlayerClose(
		player,
		position,
		Config.BREAK_DISTANCE
		) then
		return
	end

	if not isSolid(x, y, z) then
		return
	end

	if not isVisible(x, y, z) then
		return
	end

	-- Obtener el ID antes de modificar o destruir el bloque.
	local blockID = getBlockIDAt(x, y, z)

	if not blockID or not BlockDatabase.IsValidID(blockID) then
		warn(
			"[Audio] No se pudo identificar el bloque destruido:",
			x, y, z
		)
		return
	end

	LastBreak[player] = currentTime

	-- Comprobar si es una pieza original de SpawnHouse.
	local housePart = SpawnHousePartsByKey[key]

	if housePart and housePart.Parent then
		SpawnHousePartsByKey[key] = nil

		housePart:Destroy()
	end

	-- Comprobar si el bloque destruido era una fuente original.
	-- La fuente se retira antes de recalcular la red para que
	-- el recorrido solo use las fuentes que siguen existiendo.
	local destroyedLiquidSource = LiquidSources[key]

	if destroyedLiquidSource then
		LiquidSources[key] = nil
		LiquidChildren[key] = nil
	end

	-- Si era un bloque colocado, eliminarlo de su registro.
	removePlaced(x, y, z)

	-- Registrar la posición como destruida.
	registerBroken(x, y, z)

	-- Recalcular el líquido del mismo tipo. Los bloques que aún
	-- estén conectados a otra fuente permanecen en el mundo.
	if destroyedLiquidSource then
		recalculateLiquidNetwork(destroyedLiquidSource, x, y, z)
	end

	-- Comprobar líquidos cercanos a la abertura.
	wakeNeighborLiquids(x, y, z)

	-- Sincronizar la destrucción del bloque original.
	BlockBroken:FireAllClients(x, y, z, blockID)

	-- Eliminar las antorchas que dependían de este bloque.
	removeSupportedTorches(x, y, z)

	print(
		"[Audio] Bloque destruido:",
		BlockDatabase.GetBlockByID(blockID).Name,
		"ID:", blockID
	)

	-- Actualizar la gravedad de la columna.
	settleColumn(x, z)
end)

--==================================================
-- COLOCAR BLOQUE
--==================================================

PlaceBlock.OnServerEvent:Connect(function(player, x, y, z, blockID, face)
	print("[PLACE SERVER] Petición recibida:", player.Name, x, y, z, blockID, face)

	if not isInteger(x) or not isInteger(y) or not isInteger(z) then
		warn("[PLACE SERVER] Coordenadas inválidas.")
		return
	end

	if not isInteger(blockID) then
		warn("[PLACE SERVER] ID no entero.")
		return
	end

	local blockInfo = BlockDatabase.GetBlockByID(blockID)

	if not blockInfo then
		warn("[PLACE SERVER] ID inexistente:", blockID)
		return
	end

	-- Validar la cara de colocación de las antorchas.
	if blockID == TorchID then
		if typeof(face) ~= "string" or not ValidTorchFaces[face] then
			warn("[PLACE SERVER] Cara inválida para Torch:", face)
			return
		end
	else
		-- Los demás bloques no necesitan orientación.
		face = nil
	end

	if not isValidBlockCoordinate(x, y, z) then
		warn("[PLACE SERVER] Coordenadas fuera del mundo:", x, y, z)
		return
	end

	local currentTime = os.clock()
	local previousPlace = LastPlace[player] or 0

	if currentTime - previousPlace < Config.PLACE_COOLDOWN then
		warn("[PLACE SERVER] Cooldown.")
		return
	end

	local position = getBlockPosition(x, y, z)

	local placeDistance = Config.PLACE_DISTANCE
		or Config.BREAK_DISTANCE

	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")

	if not root then
		warn("[PLACE SERVER] No se encuentra HumanoidRootPart.")
		return
	end

	local distance = (root.Position - position).Magnitude

	print("[PLACE SERVER] Distancia:", distance, "Máxima:", placeDistance)

	if distance > placeDistance then
		warn("[PLACE SERVER] Demasiado lejos.")
		return
	end

	-- Los árboles y el suelo de SpawnHouse
	-- también cuentan como espacio ocupado.
	if isSolid(x, y, z) then
		warn("[PLACE SERVER] El espacio está ocupado.")
		return
	end

	-- Las antorchas pueden flotar.
	-- Los demás bloques necesitan estar junto a otro bloque.
	if blockID ~= TorchID then
		local adjacent = false

		for _, offset in ipairs(Directions) do
			if isSolid(
				x + offset[1],
				y + offset[2],
				z + offset[3]
				) then
				adjacent = true
				break
			end
		end

		if not adjacent then
			warn("[PLACE SERVER] No hay bloques adyacentes.")
			return
		end
	end

	LastPlace[player] = currentTime

	registerPlaced(x, y, z, blockID, face)

	print(
		"[PLACE SERVER] BLOQUE COLOCADO:",
		blockInfo.Name,
		x, y, z,
		face or ""
	)

	-- Se transmite el ID y la cara (nil para bloques normales).
	BlockPlaced:FireAllClients(x, y, z, blockID, face)
	
	-- Registrar la fuente original e iniciar la propagación.
	if isLiquid(blockID) then
		local sourceKey = getBlockKey(x, y, z)

		LiquidSources[sourceKey] = blockID
		LiquidChildren[sourceKey] = {}

		-- Solo las fuentes originales de LavaBlock emiten sonido.
		if blockID == LavaID then
			LavaSourcePlaced:FireAllClients(x, y, z)
		end

		startLiquidFlow(x, y, z, blockID, sourceKey)
	end

	-- Si se coloca Sand o Gravel en una zona sin suelo,
	-- el bloque caerá automáticamente.
	if hasGravity(blockID) then
		settleColumn(x, z)
	end
end)

--==================================================
-- LIMPIEZA
--==================================================

Players.PlayerRemoving:Connect(function(player)
	LastBreak[player] = nil
	LastPlace[player] = nil
end)



--==================================================
-- SERVIDOR PREPARADO
--==================================================

local WorldAPI = require(
	game:GetService("ServerScriptService"):WaitForChild("WorldAPI")
)

WorldAPI.GetBlockID = function(x, y, z)
	if not isValidBlockCoordinate(x, y, z) or not isSolid(x, y, z) then
		return nil
	end

	return getBlockIDAt(x, y, z)
end

WorldAPI.GetPlacedInChunk = function(cx, cz)
	return PlacedByChunk[getChunkKey(cx, cz)]
end

WorldAPI.Ready = true

TerrainFolder:SetAttribute("TerrainServerReady", true)

print("[TerrainGenerator] Servidor preparado. Sistema de terreno listo.")

print("[TerrainGenerator] Sistema de bloques basado en BlockDatabase iniciado.")
print("[TerrainGenerator] Gravedad de Sand y Gravel activada.")
print("[TerrainGenerator] Generación y colisión de árboles activadas.")
print("[TerrainGenerator] SpawnHouse integrada en el terreno.")
print("[TerrainGenerator] Identificación de bloques para audio activada.")
print("[TerrainGenerator] Antorchas con orientación activadas (techo prohibido).")