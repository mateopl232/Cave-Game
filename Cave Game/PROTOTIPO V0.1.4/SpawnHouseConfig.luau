
--==================================================
-- CAVE GAME
-- SpawnHouseConfig
-- ReplicatedStorage > Generation
--==================================================

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(
	ReplicatedStorage:WaitForChild("TerrainConfig")
)

local TerrainNoise = require(
	script.Parent:WaitForChild("TerrainNoise")
)

local SpawnHouseConfig = {}

--==================================================
-- CONFIGURACIÓN DE SPAWNHOUSE
--==================================================

-- Centro de la casa en coordenadas de bloques.
SpawnHouseConfig.CENTER_X = 185
SpawnHouseConfig.CENTER_Z = 185

-- Casa de 5x5 bloques.
SpawnHouseConfig.RADIUS = 2

-- Margen de seguridad para los árboles.
-- Se mide desde el perímetro de la casa.
SpawnHouseConfig.TREE_CLEARANCE = 10

SpawnHouseConfig.MODEL_NAME = "SpawnHouse"

--==================================================
-- COORDENADAS DE LA ZONA
--==================================================

function SpawnHouseConfig.IsInside(x, z)
	return x >= SpawnHouseConfig.CENTER_X - SpawnHouseConfig.RADIUS
		and x <= SpawnHouseConfig.CENTER_X + SpawnHouseConfig.RADIUS
		and z >= SpawnHouseConfig.CENTER_Z - SpawnHouseConfig.RADIUS
		and z <= SpawnHouseConfig.CENTER_Z + SpawnHouseConfig.RADIUS
end

--==================================================
-- ZONA DE EXCLUSIÓN DE ÁRBOLES
--==================================================

function SpawnHouseConfig.IsTreeExcluded(x, z)
	local exclusionRadius =
		SpawnHouseConfig.RADIUS
		+ SpawnHouseConfig.TREE_CLEARANCE

	return math.abs(x - SpawnHouseConfig.CENTER_X) <= exclusionRadius
		and math.abs(z - SpawnHouseConfig.CENTER_Z) <= exclusionRadius
end

--==================================================
-- ALTURA DEL SUELO
--==================================================

local cachedFloorY = nil

function SpawnHouseConfig.GetFloorY()
	if cachedFloorY then
		return cachedFloorY
	end

	local highestSurface = 0

	for x = SpawnHouseConfig.CENTER_X - SpawnHouseConfig.RADIUS,
		SpawnHouseConfig.CENTER_X + SpawnHouseConfig.RADIUS do

		for z = SpawnHouseConfig.CENTER_Z - SpawnHouseConfig.RADIUS,
			SpawnHouseConfig.CENTER_Z + SpawnHouseConfig.RADIUS do

			local surfaceY = TerrainNoise.GetHeight(x, z)

			highestSurface = math.max(
				highestSurface,
				surfaceY
			)
		end
	end

	cachedFloorY = highestSurface

	return cachedFloorY
end

--==================================================
-- POSICIÓN MUNDIAL DEL PIVOTE
--==================================================

function SpawnHouseConfig.GetWorldPosition()
	local floorY = SpawnHouseConfig.GetFloorY()

	return Vector3.new(
		-Config.WORLD_SIZE / 2
			+ SpawnHouseConfig.CENTER_X * Config.BLOCK_SIZE
			+ Config.BLOCK_SIZE / 2,

		Config.BASE_HEIGHT
			+ floorY * Config.BLOCK_SIZE
			+ Config.BLOCK_SIZE / 2,

		-Config.WORLD_SIZE / 2
			+ SpawnHouseConfig.CENTER_Z * Config.BLOCK_SIZE
			+ Config.BLOCK_SIZE / 2
	)
end

--==================================================
-- BLOQUE NATURAL DENTRO DE LA ZONA
--==================================================

local BlockDatabase = require(
	ReplicatedStorage:WaitForChild("BlockDatabase")
)

local StoneInfo = BlockDatabase.GetBlockByName("Stone")

assert(
	StoneInfo,
	"[SpawnHouseConfig] No se encontró Stone en BlockDatabase."
)

function SpawnHouseConfig.GetTerrainBlock(x, y, z)
	if not SpawnHouseConfig.IsInside(x, z) then
		return nil, false
	end

	local floorY = SpawnHouseConfig.GetFloorY()

	-- El suelo de la casa ocupa esta capa.
	if y >= floorY then
		return nil, true
	end

	local surfaceY = TerrainNoise.GetHeight(x, z)

	-- Rellenar los desniveles debajo del suelo de la casa.
	if y > surfaceY then
		return StoneInfo.ID, true
	end

	-- Mantener el terreno natural que queda debajo.
	return TerrainNoise.GetBlockID(x, y, z), true
end

--==================================================
-- BLOQUE DEL SUELO DE LA CASA
--==================================================

function SpawnHouseConfig.IsFloorBlock(x, y, z)
	return SpawnHouseConfig.IsInside(x, z)
		and y == SpawnHouseConfig.GetFloorY()
end

return SpawnHouseConfig
