
--==================================================
-- CAVE GAME
-- TreeGenerator
-- Generación procedural de árboles.
-- V0.1.4 - Probabilidades, rotación, altura y zona protegida.
--==================================================

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(
	ReplicatedStorage:WaitForChild("TerrainConfig")
)

local BlockDatabase = require(
	ReplicatedStorage:WaitForChild("BlockDatabase")
)

local Generation = ReplicatedStorage:WaitForChild("Generation")

local TerrainNoise = require(
	Generation:WaitForChild("TerrainNoise")
)

local WormCaveGenerator = require(
	Generation:WaitForChild("WormCaveGenerator")
)

local SpawnHouseConfig = require(
	Generation:WaitForChild("SpawnHouseConfig")
)

local Structures = script.Parent
local TreesFolder = Structures:WaitForChild("Trees")

local Generator = {}

--==================================================
-- CONFIGURACIÓN GENERAL
--==================================================

local BLOCK_SIZE = Config.BLOCK_SIZE
local BLOCKS_PER_SIDE = Config.BLOCKS_PER_SIDE
local CHUNK_SIZE = Config.CHUNK_SIZE

local TREE_DENSITY = 12
local MIN_TREE_DISTANCE = 8
local TREE_SEED = 82731

--==================================================
-- PROBABILIDAD DE ÁRBOLES
--==================================================

local TREE_TYPES_CONFIG = {
	{ Name = "Tree_1", Weight = 25 },
	{ Name = "Tree_2", Weight = 12 },
	{ Name = "Tree_3", Weight = 25 },
	{ Name = "Tree_4", Weight = 25 },
	{ Name = "Tree_5", Weight = 13 }
}

local totalWeight = 0

for _, treeConfig in ipairs(TREE_TYPES_CONFIG) do
	totalWeight += treeConfig.Weight
end

assert(
	totalWeight == 100,
	"Las probabilidades de los árboles deben sumar 100"
)

--==================================================
-- ROTACIONES
--==================================================

local TREE_ROTATIONS = {
	0,
	90,
	180,
	270
}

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
-- DIMENSIONES MÁXIMAS DE LA LIBRERÍA
--==================================================

local MinOffsetX = math.huge
local MaxOffsetX = -math.huge

local MinOffsetZ = math.huge
local MaxOffsetZ = -math.huge

--==================================================
-- ROTAR POSICIONES DE BLOQUES
--==================================================

local function rotateOffset(x, z, rotation)
	local rotationCFrame = CFrame.Angles(
		0,
		math.rad(rotation),
		0
	)

	local rotated = rotationCFrame:VectorToWorldSpace(
		Vector3.new(x, 0, z)
	)

	return math.round(rotated.X), math.round(rotated.Z)
end

--==================================================
-- CREAR VARIANTES ROTADAS
--==================================================

local function createRotatedVariant(
	treeName,
	originalParts,
	rotation,
	minTrunkY
)
	local rotatedParts = {}

	local minX = math.huge
	local maxX = -math.huge

	local minZ = math.huge
	local maxZ = -math.huge

	for _, part in ipairs(originalParts) do
		local rotatedX, rotatedZ = rotateOffset(
			part.x,
			part.z,
			rotation
		)

		table.insert(rotatedParts, {
			x = rotatedX,
			y = part.y,
			z = rotatedZ,
			blockID = part.blockID
		})

		minX = math.min(minX, rotatedX)
		maxX = math.max(maxX, rotatedX)

		minZ = math.min(minZ, rotatedZ)
		maxZ = math.max(maxZ, rotatedZ)
	end

	return {
		Name = treeName,
		Rotation = rotation,

		Parts = rotatedParts,

		MinX = minX,
		MaxX = maxX,

		MinZ = minZ,
		MaxZ = maxZ,

		MinTrunkY = minTrunkY
	}
end

--==================================================
-- CARGAR MODELO DE ÁRBOL
--==================================================

local function loadTree(modelName)
	local model = TreesFolder:WaitForChild(modelName)

	assert(
		model:IsA("Model"),
		modelName .. " debe ser un Model"
	)

	local pivot = model:GetPivot()

	local originalParts = {}

	local trunkCount = 0
	local leavesCount = 0

	local minTrunkY = math.huge

	for _, part in ipairs(model:GetDescendants()) do
		if part:IsA("BasePart") then
			local blockID = BlockIDs[part.Name]

			assert(
				blockID,
				"Nombre de pieza inválido en "
					.. modelName .. ": " .. part.Name
			)

			local relativePosition = pivot:VectorToObjectSpace(
				part.Position - pivot.Position
			)

			local offsetX = math.round(relativePosition.X / BLOCK_SIZE)
			local offsetY = math.round(relativePosition.Y / BLOCK_SIZE)
			local offsetZ = math.round(relativePosition.Z / BLOCK_SIZE)

			assert(
				math.abs(relativePosition.X - offsetX * BLOCK_SIZE) < 0.01
					and math.abs(relativePosition.Y - offsetY * BLOCK_SIZE) < 0.01
					and math.abs(relativePosition.Z - offsetZ * BLOCK_SIZE) < 0.01,
				"La pieza de " .. modelName
					.. " no está alineada con la cuadrícula"
			)

			table.insert(originalParts, {
				x = offsetX,
				y = offsetY,
				z = offsetZ,
				blockID = blockID
			})

			if part.Name == "Trunk" then
				trunkCount += 1
				minTrunkY = math.min(minTrunkY, offsetY)

			elseif part.Name == "Leaves" then
				leavesCount += 1
			end
		end
	end

	assert(#originalParts > 0, modelName .. " no contiene bloques")
	assert(trunkCount > 0, modelName .. " no tiene bloques Trunk")
	assert(leavesCount > 0, modelName .. " no tiene bloques Leaves")
	assert(minTrunkY ~= math.huge, modelName .. " no tiene una capa inferior de Trunks")

	local treeData = {
		Name = modelName,
		Weight = nil,
		Variants = {}
	}

	for _, rotation in ipairs(TREE_ROTATIONS) do
		local variant = createRotatedVariant(
			modelName,
			originalParts,
			rotation,
			minTrunkY
		)

		table.insert(treeData.Variants, variant)

		MinOffsetX = math.min(MinOffsetX, variant.MinX)
		MaxOffsetX = math.max(MaxOffsetX, variant.MaxX)

		MinOffsetZ = math.min(MinOffsetZ, variant.MinZ)
		MaxOffsetZ = math.max(MaxOffsetZ, variant.MaxZ)
	end

	print(
		"[TreeGenerator] Cargado:",
		modelName,
		"| Bloques:",
		#originalParts,
		"| Trunks:",
		trunkCount,
		"| Leaves:",
		leavesCount,
		"| Base Y:",
		minTrunkY
	)

	return treeData
end

--==================================================
-- CARGAR TODOS LOS ÁRBOLES
--==================================================

local TreeTypes = {}

for _, treeConfig in ipairs(TREE_TYPES_CONFIG) do
	local treeData = loadTree(treeConfig.Name)

	treeData.Weight = treeConfig.Weight

	table.insert(TreeTypes, treeData)

	print(
		"[TreeGenerator] Probabilidad:",
		treeConfig.Name,
		treeConfig.Weight .. "%"
	)
end

--==================================================
-- HASH DETERMINISTA
--==================================================

local function getHash(x, z, salt)
	salt = salt or 0

	local hash = bit32.bxor(
		bit32.band(x * 374761393, 0xFFFFFFFF),
		bit32.band(z * 668265263, 0xFFFFFFFF),
		TREE_SEED,
		salt * 2246822519
	)

	hash = bit32.bxor(hash, bit32.rshift(hash, 13))
	hash = bit32.bxor(hash, bit32.lshift(hash, 17))
	hash = bit32.bxor(hash, bit32.rshift(hash, 5))

	return hash
end

--==================================================
-- HASH INDEPENDIENTE PARA SELECCIONES
--==================================================

local function getIndependentHash(x, z, salt)
	local hash = bit32.bxor(
		x * 73856093,
		z * 19349663,
		TREE_SEED,
		salt
	)

	hash = bit32.bxor(hash, bit32.rshift(hash, 16))
	hash = bit32.bxor(hash, bit32.lshift(hash, 7))
	hash = bit32.bxor(hash, bit32.rshift(hash, 13))
	hash = bit32.bxor(hash, bit32.lshift(hash, 11))

	return hash
end

--==================================================
-- SELECCIÓN DEL TIPO DE ÁRBOL
--==================================================

local function getTreeType(x, z)
	local hash = getIndependentHash(x, z, 12345)

	local selection = hash % 100
	local accumulatedWeight = 0

	for _, treeData in ipairs(TreeTypes) do
		accumulatedWeight += treeData.Weight

		if selection < accumulatedWeight then
			return treeData
		end
	end

	return TreeTypes[#TreeTypes]
end

--==================================================
-- SELECCIÓN DE ROTACIÓN
--==================================================

local function getTreeRotation(x, z, treeData)
	local hash = getIndependentHash(x, z, 98765)

	local rotationIndex = (hash % #TREE_ROTATIONS) + 1

	return treeData.Variants[rotationIndex]
end

--==================================================
-- CANDIDATOS
--==================================================

local function isCandidate(x, z)
	if x < 0 or x >= BLOCKS_PER_SIDE
		or z < 0 or z >= BLOCKS_PER_SIDE then

		return false
	end

	-- Evitar candidatos dentro de la zona protegida.
	if SpawnHouseConfig.IsTreeExcluded(x, z) then
		return false
	end

	return getHash(x, z, 0) % 100 < TREE_DENSITY
end

--==================================================
-- SEPARACIÓN ENTRE ÁRBOLES
--==================================================

local function canGenerateTree(x, z)
	if not isCandidate(x, z) then
		return false
	end

	local ownHash = getHash(x, z, 0)

	for dx = -MIN_TREE_DISTANCE, MIN_TREE_DISTANCE do
		for dz = -MIN_TREE_DISTANCE, MIN_TREE_DISTANCE do
			if dx ~= 0 or dz ~= 0 then
				local distanceSquared = dx * dx + dz * dz

				if distanceSquared < MIN_TREE_DISTANCE ^ 2 then
					local otherX = x + dx
					local otherZ = z + dz

					if isCandidate(otherX, otherZ) then
						if getHash(otherX, otherZ, 0) < ownHash then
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
-- CACHÉ DE ALTURA
--==================================================

local TreeBaseCache = {}

local function getTreeBaseY(originX, originZ, treeData)
	local cacheKey = originX .. ":"
		.. originZ .. ":"
		.. treeData.Name .. ":"
		.. treeData.Rotation

	if TreeBaseCache[cacheKey] ~= nil then
		return TreeBaseCache[cacheKey] or nil
	end

	local baseY = nil
	local checkedSupports = {}

	for _, part in ipairs(treeData.Parts) do
		if part.blockID == BlockIDs.Trunk
			and part.y == treeData.MinTrunkY then

			local supportX = originX + part.x
			local supportZ = originZ + part.z

			local supportKey = supportX .. ":" .. supportZ

			if not checkedSupports[supportKey] then
				checkedSupports[supportKey] = true

				local surfaceHeight = TerrainNoise.GetHeight(
					supportX,
					supportZ
				)

				if baseY == nil then
					baseY = surfaceHeight

				elseif surfaceHeight ~= baseY then
					TreeBaseCache[cacheKey] = false
					return nil
				end

				if WormCaveGenerator.IsCarved(
					supportX,
					surfaceHeight,
					supportZ
					) then
					TreeBaseCache[cacheKey] = false
					return nil
				end
			end
		end
	end

	if baseY == nil then
		TreeBaseCache[cacheKey] = false
		return nil
	end

	local treeBaseY = baseY + 1

	TreeBaseCache[cacheKey] = treeBaseY

	return treeBaseY
end

--==================================================
-- LÍMITES DEL MUNDO
--==================================================

local function treeFitsWorld(originX, originZ, treeData)
	for _, part in ipairs(treeData.Parts) do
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
-- ZONA DE EXCLUSIÓN DE SPAWNHOUSE
--==================================================

local function treeFitsSpawnHouse(originX, originZ, treeData)
	for _, part in ipairs(treeData.Parts) do
		local x = originX + part.x
		local z = originZ + part.z

		-- Comprobar todas las piezas:
		-- tanto troncos como hojas.
		if SpawnHouseConfig.IsTreeExcluded(x, z) then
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

	-- Buscar árboles cuyo modelo pueda ocupar
	-- alguna columna del chunk solicitado.
	local originMinX = startX - MaxOffsetX
	local originMaxX = endX - MinOffsetX

	local originMinZ = startZ - MaxOffsetZ
	local originMaxZ = endZ - MinOffsetZ

	for originX = originMinX, originMaxX do
		for originZ = originMinZ, originMaxZ do
			if canGenerateTree(originX, originZ) then
				local selectedTree = getTreeType(
					originX,
					originZ
				)

				local treeData = getTreeRotation(
					originX,
					originZ,
					selectedTree
				)

				if treeFitsWorld(originX, originZ, treeData)
					and treeFitsSpawnHouse(originX, originZ, treeData) then

					local treeBaseY = getTreeBaseY(
						originX,
						originZ,
						treeData
					)

					if treeBaseY then
						for _, part in ipairs(treeData.Parts) do
							local x = originX + part.x

							local y = treeBaseY
								+ (part.y - treeData.MinTrunkY)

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
		end
	end

	return result
end

return Generator
