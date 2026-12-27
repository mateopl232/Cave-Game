
-- TerrainConfig
-- ReplicatedStorage

local Config = {}

--==================================================
-- DIMENSIONES DEL MUNDO
--==================================================

Config.WORLD_SIZE = 1480
Config.BLOCK_SIZE = 4

Config.BLOCKS_PER_SIDE =
	Config.WORLD_SIZE / Config.BLOCK_SIZE

--==================================================
-- CAPAS DEL TERRENO
--==================================================

Config.LAYERS = 64

Config.GRASS_Y = 63

Config.DIRT_MIN_Y = 60
Config.DIRT_MAX_Y = 62

Config.MIXED_LAYER_Y = 59
Config.MIXED_DIRT_CHANCE = 0.5

Config.STONE_LAYERS = 59
Config.DIRT_LAYERS = 3
Config.GRASS_LAYERS = 1

Config.MIXED_LAYER_SEED = 12345

--==================================================
-- ALTURA MÁXIMA DE CONSTRUCCIÓN
--==================================================

Config.MAX_BUILD_HEIGHT = 256

--==================================================
-- CHUNKS
--==================================================

Config.CHUNK_SIZE = 16
Config.SECTION_HEIGHT = 16

Config.CHUNKS_PER_SIDE =
	math.ceil(Config.BLOCKS_PER_SIDE / Config.CHUNK_SIZE)

--==================================================
-- DISTANCIAS DE RENDERIZADO
--==================================================

Config.RENDER_DISTANCE = 16
Config.INITIAL_RADIUS = 1

--==================================================
-- GENERACIÓN PROGRESIVA
--==================================================

Config.BLOCKS_PER_STEP = 1024
Config.UPDATE_INTERVAL = 0.15
Config.RETRY_DELAY = 0.5

--==================================================
-- DESTRUCCIÓN
--==================================================

Config.BREAK_DISTANCE = 32
Config.BREAK_COOLDOWN = 0.12

--==================================================
-- COLOCACIÓN
--==================================================

Config.PLACE_DISTANCE = 32
Config.PLACE_COOLDOWN = 0.12

--==================================================
-- ALTURA DEL TERRENO
--==================================================

Config.BASE_HEIGHT = 0.5

-- GENERACIÓN PROCEDURAL DEL TERRENO
Config.TERRAIN_SEED = 82731
Config.TERRAIN_BASE_HEIGHT = 63

Config.TERRAIN_NOISE = {
	{
		FREQUENCY = 0.012,
		AMPLITUDE = 10
	},
	{
		FREQUENCY = 0.035,
		AMPLITUDE = 3
	},
	{
		FREQUENCY = 0.080,
		AMPLITUDE = 1
	}
}

--==================================================
-- GENERACIÓN DE CUEVAS
--==================================================

Config.CAVE_ENABLED = true

-- Tamaño de las regiones utilizadas para generar gusanos.
Config.CAVE_REGION_SIZE = 64

-- Cantidad de gusanos por región.
Config.CAVE_WORMS_PER_REGION = 4

-- Profundidad mínima respecto a la superficie.
Config.CAVE_SURFACE_PROTECTION = 5

-- Altura mínima a la que pueden excavarse cuevas.
Config.CAVE_MIN_HEIGHT = 4

-- Longitudes máximas aproximadas de los gusanos.
Config.CAVE_SMALL_LENGTH = {18, 28}
Config.CAVE_MEDIUM_LENGTH = {28, 40}
Config.CAVE_LARGE_LENGTH = {38, 48}

-- Probabilidades de cada tamaño.
Config.CAVE_SMALL_CHANCE = 0.55
Config.CAVE_MEDIUM_CHANCE = 0.35
Config.CAVE_LARGE_CHANCE = 0.10

-- CUEVAS
Config.CAVE_ENABLED = true

Config.CAVE_REGION_SIZE = 32
Config.CAVE_WORMS_PER_REGION = 3

Config.CAVE_MIN_HEIGHT = 4
Config.CAVE_SURFACE_PROTECTION = 5

-- Probabilidad de tipos
Config.CAVE_SMALL_CHANCE = 0.45
Config.CAVE_MEDIUM_CHANCE = 0.35

-- Longitudes
Config.CAVE_SMALL_LENGTH = { 20, 40 }
Config.CAVE_MEDIUM_LENGTH = { 45, 80 }
Config.CAVE_LARGE_LENGTH = { 80, 140 }

-- Entradas superficiales
Config.CAVE_SURFACE_ENTRANCE_CHANCE = 0.25
Config.CAVE_ENTRANCE_MIN_RADIUS = 2
Config.CAVE_ENTRANCE_MAX_RADIUS = 5

return Config
