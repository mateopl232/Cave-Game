
--==================================================
-- CAVE GAME
-- TerrainNoise
-- Generación procedural de superficie mediante Perlin.
--==================================================

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(
	ReplicatedStorage:WaitForChild("TerrainConfig")
)

local TerrainNoise = {}

--==================================================
-- IDENTIFICADORES DE BLOQUES
--==================================================

local BlockIDs = {
	Grass = 1,
	Stone = 2,
	Dirt = 4
}

--==================================================
-- GENERACIÓN DE ALTURA
--==================================================

function TerrainNoise.GetHeight(x, z)

	local totalNoise = 0

	local seed = Config.TERRAIN_SEED * 0.001

	for index, layer in ipairs(Config.TERRAIN_NOISE) do

		local noise = math.noise(
			x * layer.FREQUENCY,
			z * layer.FREQUENCY,
			seed + index * 10
		)

		totalNoise += noise * layer.AMPLITUDE
	end

	local height =
		Config.TERRAIN_BASE_HEIGHT + totalNoise

	height = math.floor(height + 0.5)

	height = math.clamp(
		height,
		1,
		Config.MAX_BUILD_HEIGHT - 1
	)

	return height
end

--==================================================
-- GENERACIÓN DE MATERIALES
--==================================================

function TerrainNoise.GetBlockID(x, y, z)

	local surfaceHeight = TerrainNoise.GetHeight(x, z)

	-- Aire.
	if y > surfaceHeight then
		return nil
	end

	-- Superficie.
	if y == surfaceHeight then
		return BlockIDs.Grass
	end

	-- Tres capas de tierra.
	if y >= surfaceHeight - 3 then
		return BlockIDs.Dirt
	end

	-- Subsuelo.
	return BlockIDs.Stone
end

--==================================================
-- CONSULTAS
--==================================================

function TerrainNoise.GetBlockIDs()
	return BlockIDs
end

return TerrainNoise
