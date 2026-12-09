
-- TreeGenerator
-- ReplicatedStorage > Structures

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(
	ReplicatedStorage:WaitForChild("TerrainConfig")
)

local BlockDatabase = require(
	ReplicatedStorage:WaitForChild("BlockDatabase")
)

local Structures = script.Parent
local TreeTemplate = Structures:WaitForChild("Tree")

local Generator = {}

--==================================================
-- CONFIGURACIÓN
--==================================================

local BLOCK_SIZE = Config.BLOCK_SIZE
local BLOCKS_PER_SIDE = Config.BLOCKS_PER_SIDE
local CHUNK_SIZE = Config.CHUNK_SIZE

local TREE_DENSITY = 12
local MIN_TREE_DISTANCE = 8
local TREE_SEED = 82731

-- La superficie está en Y=63.
-- El Pivot se coloca en Y=63 y el primer Trunk,
-- cuyo offset es +1, queda en Y=64.
local TREE_BASE_Y = Config.GRASS_Y

--==================================================
-- IDENTIFICAR BLOQUES
--==================================================

local TrunkInfo = BlockDatabase.GetBlockByName("Trunk")
local LeavesInfo = BlockDatabase.GetBlockByName("Leaves")

assert(TrunkInfo, "No se encontró Trunk en BlockDatabase")
assert(LeavesInfo, "No se encontró Leaves en BlockDatabase")

local BlockIDs = {
	Trunk = TrunkInfo.ID,
	Leaves = LeavesInfo.ID
}

--==================================================
-- LEER MODELO
--==================================================

assert(
	TreeTemplate:IsA("Model"),
	"Tree debe ser un Model"
)

local Pivot = TreeTemplate:GetPivot()

local TreeParts = {}

local MinOffsetX = math.huge
local MaxOffsetX = -math.huge
local MinOffsetZ = math.huge
local MaxOffsetZ = -math.huge

local TrunkCount = 0
local LeavesCount = 0

for _, part in ipairs(TreeTemplate:GetDescendants()) do
	if part:IsA("BasePart") then
		local blockID = BlockIDs[part.Name]

		assert(
			blockID,
			"Nombre de pieza inválido en Tree: " .. part.Name
		)

		local relativePosition = part.Position - Pivot.Position

		local offsetX = math.round(relativePosition.X / BLOCK_SIZE)
		local offsetY = math.round(relativePosition.Y / BLOCK_SIZE)
		local offsetZ = math.round(relativePosition.Z / BLOCK_SIZE)

		assert(
			math.abs(relativePosition.X - offsetX * BLOCK_SIZE) < 0.01
				and math.abs(relativePosition.Y - offsetY * BLOCK_SIZE) < 0.01
				and math.abs(relativePosition.Z - offsetZ * BLOCK_SIZE) < 0.01,
			"La pieza " .. part.Name .. " no está alineada con la cuadrícula"
		)

		table.insert(TreeParts, {
			x = offsetX,
			y = offsetY,
			z = offsetZ,
			blockID = blockID
		})

		MinOffsetX = math.min(MinOffsetX, offsetX)
		MaxOffsetX = math.max(MaxOffsetX, offsetX)
		MinOffsetZ = math.min(MinOffsetZ, offsetZ)
		MaxOffsetZ = math.max(MaxOffsetZ, offsetZ)

		if part.Name == "Trunk" then
			TrunkCount += 1
		elseif part.Name == "Leaves" then
			LeavesCount += 1
		end
	end
end

assert(TrunkCount == 4, "Tree debe contener exactamente 4 Trunks")
assert(LeavesCount == 55, "Tree debe contener exactamente 55 Leaves")

--==================================================
-- HASH DETERMINISTA
--==================================================

local function getHash(x, z)
	return (
		x * 73856093
			+ z * 19349663
			+ TREE_SEED * 83492791
	) % 2147483647
end

--==================================================
-- CANDIDATOS
--==================================================

local function isCandidate(x, z)
	if x < 0 or x >= BLOCKS_PER_SIDE
		or z < 0 or z >= BLOCKS_PER_SIDE then
		return false
	end

	return getHash(x, z) % 100 < TREE_DENSITY
end

--==================================================
-- SEPARACIÓN ENTRE ÁRBOLES
--==================================================

local function canGenerateTree(x, z)
	if not isCandidate(x, z) then
		return false
	end

	local ownHash = getHash(x, z)

	for dx = -MIN_TREE_DISTANCE, MIN_TREE_DISTANCE do
		for dz = -MIN_TREE_DISTANCE, MIN_TREE_DISTANCE do
			if dx ~= 0 or dz ~= 0 then
				local distanceSquared = dx * dx + dz * dz

				if distanceSquared < MIN_TREE_DISTANCE ^ 2 then
					local otherX = x + dx
					local otherZ = z + dz

					if isCandidate(otherX, otherZ) then
						if getHash(otherX, otherZ) < ownHash then
							return false
						end
					end
				end
			end
		end
	end

	return true
end

--==================================================
-- COMPROBAR LÍMITES DEL ÁRBOL
--==================================================

local function treeFitsWorld(originX, originZ)
	for _, part in ipairs(TreeParts) do
		local x = originX + part.x
		local z = originZ + part.z

		if x < 0 or x >= BLOCKS_PER_SIDE
			or z < 0 or z >= BLOCKS_PER_SIDE then
			return false
		end
	end

	return true
end

--==================================================
-- OBTENER ÁRBOLES DE UN CHUNK
--==================================================

function Generator.GetTreeBlocksForChunk(cx, cz)
	local result = {}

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

	-- Buscar orígenes que puedan tener piezas dentro
	-- del chunk solicitado.
	local originMinX = startX - MaxOffsetX
	local originMaxX = endX - MinOffsetX

	local originMinZ = startZ - MaxOffsetZ
	local originMaxZ = endZ - MinOffsetZ

	for originX = originMinX, originMaxX do
		for originZ = originMinZ, originMaxZ do
			if canGenerateTree(originX, originZ)
				and treeFitsWorld(originX, originZ) then

				for _, part in ipairs(TreeParts) do
					local x = originX + part.x
					local y = TREE_BASE_Y + part.y
					local z = originZ + part.z

					-- Cada bloque pertenece a un único chunk.
					if math.floor(x / CHUNK_SIZE) == cx
						and math.floor(z / CHUNK_SIZE) == cz then

						table.insert(result, {
							x = x,
							y = y,
							z = z,
							blockID = part.blockID
						})
					end
				end
			end
		end
	end

	return result
end

return Generator
