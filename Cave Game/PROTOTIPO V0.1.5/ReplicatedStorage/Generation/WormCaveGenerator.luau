
--==================================================
-- CAVE GAME
-- WormCaveGenerator
-- Generación procedural de cuevas mediante gusanos.
-- V0.1.4 - Entradas superficiales y túneles ampliados.
--==================================================

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(
	ReplicatedStorage:WaitForChild("TerrainConfig")
)

local TerrainNoise = require(
	ReplicatedStorage:WaitForChild("Generation"):WaitForChild("TerrainNoise")
)

local WormCaveGenerator = {}

--==================================================
-- CACHÉ
--==================================================

local RegionCache = {}

local REGION_SIZE = Config.CAVE_REGION_SIZE

-- Los gusanos permanecen dentro de su región
-- y las ocho regiones vecinas.
local REGION_SEARCH_RADIUS = 1

-- Radio máximo de excavación.
local MAX_CAVE_RADIUS = Config.CAVE_ENTRANCE_MAX_RADIUS

--==================================================
-- UTILIDADES
--==================================================

local function getBlockKey(x, y, z)
	return x .. ":" .. y .. ":" .. z
end

local function normalizeDirection(x, y, z)

	local magnitude = math.sqrt(
		x * x + y * y + z * z
	)

	if magnitude == 0 then
		return 1, 0, 0
	end

	return
		x / magnitude,
		y / magnitude,
		z / magnitude
end

--==================================================
-- SEMILLA DETERMINISTA
--==================================================

local function getRegionSeed(regionX, regionZ)

	local seed =
		Config.TERRAIN_SEED
		+ regionX * 73856093
		+ regionZ * 19349663

	return math.floor(seed % 2147483647)
end

--==================================================
-- PERFILES DE GUSANOS
--==================================================

local function getWormProfile(random)

	local chance = random:NextNumber()

	if chance <= Config.CAVE_SMALL_CHANCE then

		return {
			Length = Config.CAVE_SMALL_LENGTH,
			Radius = 1
		}

	elseif chance <=
		Config.CAVE_SMALL_CHANCE + Config.CAVE_MEDIUM_CHANCE then

		return {
			Length = Config.CAVE_MEDIUM_LENGTH,
			Radius = 2
		}

	else

		return {
			Length = Config.CAVE_LARGE_LENGTH,
			Radius = 3.5
		}
	end
end

--==================================================
-- EXCAVACIÓN
--==================================================

local function carveSphere(
	carvedBlocks,
	centerX,
	centerY,
	centerZ,
	radius,
	allowSurface
)

	local integerX = math.floor(centerX + 0.5)
	local integerY = math.floor(centerY + 0.5)
	local integerZ = math.floor(centerZ + 0.5)

	local searchRadius = math.ceil(radius)

	for x = integerX - searchRadius, integerX + searchRadius do
		for y = integerY - searchRadius, integerY + searchRadius do
			for z = integerZ - searchRadius, integerZ + searchRadius do

				local distanceX = x - centerX
				local distanceY = y - centerY
				local distanceZ = z - centerZ

				local distanceSquared =
					distanceX * distanceX
					+ distanceY * distanceY
					+ distanceZ * distanceZ

				if distanceSquared <= radius * radius
					and y >= Config.CAVE_MIN_HEIGHT then

					local surfaceHeight =
						TerrainNoise.GetHeight(x, z)

					if allowSurface then

						-- Las entradas pueden atravesar
						-- la protección superficial, pero
						-- nunca excavan por encima del terreno.
						if y <= surfaceHeight then
							carvedBlocks[getBlockKey(x, y, z)] = true
						end

					else

						if y <= surfaceHeight - Config.CAVE_SURFACE_PROTECTION then
							carvedBlocks[getBlockKey(x, y, z)] = true
						end
					end
				end
			end
		end
	end
end

--==================================================
-- ENTRADA SUPERFICIAL
--==================================================

local function generateSurfaceEntrance(
	random,
	carvedBlocks,
	x,
	z,
	startY,
	radius
)

	local surfaceHeight = TerrainNoise.GetHeight(x, z)

	local entranceRadius = random:NextNumber(
		Config.CAVE_ENTRANCE_MIN_RADIUS,
		Config.CAVE_ENTRANCE_MAX_RADIUS
	)

	-- El conducto conecta la superficie con el túnel.
	local distance = surfaceHeight - startY

	for step = 0, math.ceil(distance) do

		local alpha = step / math.max(distance, 1)

		local y = surfaceHeight - step

		-- La entrada se estrecha al descender.
		local currentRadius =
			entranceRadius
		- (entranceRadius - radius) * alpha

		carveSphere(
			carvedBlocks,
			x,
			y,
			z,
			currentRadius,
			true
		)
	end
end

--==================================================
-- GENERACIÓN DE UN GUSANO
--==================================================

local function generateWorm(
	random,
	carvedBlocks,
	regionX,
	regionZ
)

	local profile = getWormProfile(random)

	local length = random:NextInteger(
		profile.Length[1],
		profile.Length[2]
	)

	-- Posición inicial dentro de la región.
	local x =
		regionX * REGION_SIZE
		+ random:NextInteger(0, REGION_SIZE - 1)

	local z =
		regionZ * REGION_SIZE
		+ random:NextInteger(0, REGION_SIZE - 1)

	--==================================================
	-- LÍMITES HORIZONTALES
	--==================================================

	-- El gusano puede recorrer su región de origen
	-- y las ocho regiones que la rodean.
	-- Se reserva espacio para que la excavación
	-- tampoco salga de esos límites.

	local minX =
		regionX * REGION_SIZE
	- REGION_SIZE
		+ MAX_CAVE_RADIUS

	local maxX =
		(regionX + 2) * REGION_SIZE
	- 1
	- MAX_CAVE_RADIUS

	local minZ =
		regionZ * REGION_SIZE
	- REGION_SIZE
		+ MAX_CAVE_RADIUS

	local maxZ =
		(regionZ + 2) * REGION_SIZE
	- 1
	- MAX_CAVE_RADIUS

	local surfaceHeight = TerrainNoise.GetHeight(x, z)

	-- Probabilidad de crear una entrada superficial.
	local hasEntrance =
		random:NextNumber() <= Config.CAVE_SURFACE_ENTRANCE_CHANCE

	local depth

	if hasEntrance then
		depth = random:NextInteger(15, 30)
	else
		depth = random:NextInteger(8, 30)
	end

	local y = math.max(
		Config.CAVE_MIN_HEIGHT + profile.Radius,
		surfaceHeight - depth
	)

	-- Crear el conducto de entrada.
	if hasEntrance then

		generateSurfaceEntrance(
			random,
			carvedBlocks,
			x,
			z,
			y,
			profile.Radius
		)
	end

	-- Dirección inicial.
	local directionX = random:NextNumber(-1, 1)
	local directionY = random:NextNumber(-0.2, 0.2)
	local directionZ = random:NextNumber(-1, 1)

	directionX, directionY, directionZ =
		normalizeDirection(
			directionX,
			directionY,
			directionZ
		)

	--==================================================
	-- GENERAR EL TÚNEL PRINCIPAL
	--==================================================

	for step = 1, length do

		carveSphere(
			carvedBlocks,
			x,
			y,
			z,
			profile.Radius,
			false
		)

		-- Cambios suaves de dirección.
		directionX += random:NextNumber(-0.2, 0.2)
		directionY += random:NextNumber(-0.10, 0.10)
		directionZ += random:NextNumber(-0.2, 0.2)

		directionX, directionY, directionZ =
			normalizeDirection(
				directionX,
				directionY,
				directionZ
			)

		--==================================================
		-- MOVIMIENTO HORIZONTAL LIMITADO
		--==================================================

		local nextX = x + directionX
		local nextZ = z + directionZ

		-- Rebotar al alcanzar el límite en X.
		if nextX < minX or nextX > maxX then

			directionX = -directionX
			nextX = x + directionX
		end

		-- Rebotar al alcanzar el límite en Z.
		if nextZ < minZ or nextZ > maxZ then

			directionZ = -directionZ
			nextZ = z + directionZ
		end

		-- Mantener el gusano dentro de los límites.
		x = math.clamp(nextX, minX, maxX)
		z = math.clamp(nextZ, minZ, maxZ)

		-- Movimiento vertical independiente.
		y += directionY

		--==================================================
		-- CONTROL DE ALTURA
		--==================================================

		-- La altura máxima se calcula según el terreno
		-- que hay en la posición actual, no el inicial.
		local currentSurface = TerrainNoise.GetHeight(
			math.floor(x + 0.5),
			math.floor(z + 0.5)
		)

		local minimumY =
			Config.CAVE_MIN_HEIGHT + profile.Radius

		local maximumY =
			currentSurface - Config.CAVE_SURFACE_PROTECTION

		if maximumY < minimumY then
			maximumY = minimumY
		end

		y = math.clamp(y, minimumY, maximumY)
	end
end

--==================================================
-- GENERACIÓN DE REGIONES
--==================================================

local function generateRegion(regionX, regionZ)

	local regionKey = regionX .. ":" .. regionZ

	if RegionCache[regionKey] then
		return RegionCache[regionKey]
	end

	local random = Random.new(
		getRegionSeed(regionX, regionZ)
	)

	local carvedBlocks = {}

	for worm = 1, Config.CAVE_WORMS_PER_REGION do

		generateWorm(
			random,
			carvedBlocks,
			regionX,
			regionZ
		)
	end

	RegionCache[regionKey] = carvedBlocks

	return carvedBlocks
end

--==================================================
-- CONSULTA DE CUEVAS
--==================================================

function WormCaveGenerator.IsCarved(x, y, z)

	if not Config.CAVE_ENABLED then
		return false
	end

	if x % 1 ~= 0 or y % 1 ~= 0 or z % 1 ~= 0 then
		return false
	end

	if y < Config.CAVE_MIN_HEIGHT then
		return false
	end

	local regionX = math.floor(x / REGION_SIZE)
	local regionZ = math.floor(z / REGION_SIZE)

	local blockKey = getBlockKey(x, y, z)

	-- Solo consultamos la región actual
	-- y sus ocho regiones vecinas.
	for offsetX = -REGION_SEARCH_RADIUS, REGION_SEARCH_RADIUS do
		for offsetZ = -REGION_SEARCH_RADIUS, REGION_SEARCH_RADIUS do

			local regionBlocks = generateRegion(
				regionX + offsetX,
				regionZ + offsetZ
			)

			if regionBlocks[blockKey] then
				return true
			end
		end
	end

	return false
end

return WormCaveGenerator
