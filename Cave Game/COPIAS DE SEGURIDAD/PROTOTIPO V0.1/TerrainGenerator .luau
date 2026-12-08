
-- TerrainGenerator
-- ServerScriptService

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(
	ReplicatedStorage:WaitForChild("TerrainConfig")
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

--==================================================
-- ESTADO DEL MUNDO
--==================================================

local BrokenBlocks = {}
local BrokenByChunk = {}

local PlacedBlocks = {}
local PlacedByChunk = {}

local LastBreak = {}
local LastPlace = {}

local ValidBlockTypes = {
	Grass = true,
	Stone = true,
	Planks = true
}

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

	local key = getBlockKey(x, y, z)

	-- Los bloques colocados tienen prioridad.
	if PlacedBlocks[key] then
		return true
	end

	if BrokenBlocks[key] then
		return false
	end

	return y < Config.LAYERS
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

local function registerPlaced(x, y, z, blockType)
	local key = getBlockKey(x, y, z)

	PlacedBlocks[key] = blockType

	local cx = math.floor(x / Config.CHUNK_SIZE)
	local cz = math.floor(z / Config.CHUNK_SIZE)
	local cKey = getChunkKey(cx, cz)

	PlacedByChunk[cKey] = PlacedByChunk[cKey] or {}

	PlacedByChunk[cKey][key] = {
		x = x,
		y = y,
		z = z,
		blockType = blockType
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
	if not isInteger(chunkX) or not isInteger(chunkZ) then
		return {
			broken = {},
			placed = {}
		}
	end

	if chunkX < 0 or chunkX >= Config.CHUNKS_PER_SIDE
		or chunkZ < 0 or chunkZ >= Config.CHUNKS_PER_SIDE then
		return {
			broken = {},
			placed = {}
		}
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
				blockType = block.blockType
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

	local key = getBlockKey(x, y, z)

	-- No se puede destruir un espacio vacío.
	if not isSolid(x, y, z) then
		return
	end

	-- Solo bloques visibles.
	if not isVisible(x, y, z) then
		return
	end

	LastBreak[player] = currentTime

	-- El lugar queda vacío incluso si antes había
	-- un bloque colocado sobre un hueco natural.
	removePlaced(x, y, z)
	registerBroken(x, y, z)

	BlockBroken:FireAllClients(x, y, z)
end)

--==================================================
-- COLOCAR BLOQUE
--==================================================

PlaceBlock.OnServerEvent:Connect(function(player, x, y, z, blockType)
	if not isInteger(x)
		or not isInteger(y)
		or not isInteger(z) then
		return
	end

	if not ValidBlockTypes[blockType] then
		return
	end

	if not isValidBlockCoordinate(x, y, z) then
		return
	end

	local currentTime = os.clock()
	local previousPlace = LastPlace[player] or 0

	if currentTime - previousPlace < Config.PLACE_COOLDOWN then
		return
	end

	local position = getBlockPosition(x, y, z)

	if not isPlayerClose(
		player,
		position,
		Config.PLACE_DISTANCE
		) then
		return
	end

	-- No colocar dentro de otro bloque.
	if isSolid(x, y, z) then
		return
	end

	-- Debe tocar al menos un bloque sólido.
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
		return
	end

	LastPlace[player] = currentTime

	registerPlaced(x, y, z, blockType)

	BlockPlaced:FireAllClients(
		x,
		y,
		z,
		blockType
	)
end)

--==================================================
-- LIMPIEZA
--==================================================

Players.PlayerRemoving:Connect(function(player)
	LastBreak[player] = nil
	LastPlace[player] = nil
end)

print("[TerrainGenerator] Terreno, destrucción y colocación iniciados.")
