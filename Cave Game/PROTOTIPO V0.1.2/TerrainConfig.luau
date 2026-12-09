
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

Config.RENDER_DISTANCE = 3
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

return Config
