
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

local function registerPlaced(x, y, z, blockID)
	local key = getBlockKey(x, y, z)

	PlacedBlocks[key] = blockID

	local cx = math.floor(x / Config.CHUNK_SIZE)
	local cz = math.floor(z / Config.CHUNK_SIZE)
	local cKey = getChunkKey(cx, cz)

	PlacedByChunk[cKey] = PlacedByChunk[cKey] or {}

	PlacedByChunk[cKey][key] = {
		x = x,
		y = y,
		z = z,
		blockID = blockID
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
			table.insert(result.placed, {
				x = block.x,
				y = block.y,
				z = block.z,
				blockID = block.blockID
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

	local key = getBlockKey(x, y, z)

	-- Comprobar si es una pieza original de SpawnHouse.
	local housePart = SpawnHousePartsByKey[key]

	if housePart and housePart.Parent then
		SpawnHousePartsByKey[key] = nil

		housePart:Destroy()
	end

	-- Si era un bloque colocado, eliminarlo de su registro.
	removePlaced(x, y, z)

	-- Registrar la posición como destruida.
	registerBroken(x, y, z)

	-- Sincronizar la destrucción y comunicar el BlockID.
	BlockBroken:FireAllClients(x, y, z, blockID)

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

PlaceBlock.OnServerEvent:Connect(function(player, x, y, z, blockID)
	print("[PLACE SERVER] Petición recibida:", player.Name, x, y, z, blockID)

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

	LastPlace[player] = currentTime

	registerPlaced(x, y, z, blockID)

	print(
		"[PLACE SERVER] BLOQUE COLOCADO:",
		blockInfo.Name,
		x, y, z
	)

	-- BlockPlaced ya transmite el ID del bloque.
	BlockPlaced:FireAllClients(x, y, z, blockID)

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

TerrainFolder:SetAttribute("TerrainServerReady", true)

print("[TerrainGenerator] Servidor preparado. Sistema de terreno listo.")

print("[TerrainGenerator] Sistema de bloques basado en BlockDatabase iniciado.")
print("[TerrainGenerator] Gravedad de Sand y Gravel activada.")
print("[TerrainGenerator] Generación y colisión de árboles activadas.")
print("[TerrainGenerator] SpawnHouse integrada en el terreno.")
print("[TerrainGenerator] Identificación de bloques para audio activada.")
