-- AnimalAI
-- ServerScriptService

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage:WaitForChild("TerrainConfig"))
local BlockDatabase = require(ReplicatedStorage:WaitForChild("BlockDatabase"))
local MobDatabase = require(ReplicatedStorage:WaitForChild("MobDatabase"))
local World = require(ServerScriptService:WaitForChild("WorldAPI"))
require(ServerScriptService:WaitForChild("MobService")) -- Crea ActiveMobs.

local ActiveFolder = Workspace:WaitForChild("ActiveMobs")
local BlockTemplates = ReplicatedStorage:WaitForChild("Bloques")

while not World.Ready do
	task.wait(0.2)
end

--==================================================
-- CONFIGURACIÓN
--==================================================

local TICK = 1 / 15
local GRAVITY = 80
local JUMP_SPEED = 29         -- Salta algo más de un bloque.
local STEP_UP = 0.6           -- Sube capas finas sin saltar.
local TURN_SPEED = 4
local ACTIVE_DISTANCE = 250   -- Lejos de los jugadores no se calcula.
local TORCH_RANGE = 14        -- En bloques.
local FALL_SPEED = 50
local CHICKEN_FALL_SPEED = 50 -- Pon 12 para que caiga despacio.

local HITBOX_SCALE = 0.9      -- Ancho y largo respecto al modelo.
local PUSH_SPEED = 2.5        -- Velocidad al empujarlo un jugador.
local PUSH_DISTANCE = 1.6     -- Distancia a la que empieza el empuje.
local PLAYER_STOP = 1.2       -- El animal se para a esta distancia.
local SEPARATE_SPEED = 3      -- Separación entre animales.
local BLOCK_EXIT_SPEED = 8    -- Salida si queda dentro de un bloque.

local S = Config.BLOCK_SIZE
local BASE = Config.BASE_HEIGHT
local HALF = Config.WORLD_SIZE / 2
local SIDE = Config.BLOCKS_PER_SIDE
local MAX_Y = Config.MAX_BUILD_HEIGHT

local function idOf(name)
	local info = BlockDatabase.GetBlockByName(name)
	return info and info.ID
end

local GrassID = idOf("Grass")
local TorchID = idOf("Torch")
local WaterID = idOf("WaterBlock")
local LavaID = idOf("LavaBlock")

assert(GrassID, "[AnimalAI] No se encontró Grass en BlockDatabase.")

local rng = Random.new()
local Mobs = {}
local PlayerPositions = {} -- Se actualiza en cada ciclo.

--==================================================
-- CONSULTAS DEL MUNDO
--==================================================

local BlockHeights = {}

-- Altura del bloque, o false si se puede atravesar.
local function collisionHeight(blockID)
	local cached = BlockHeights[blockID]

	if cached ~= nil then
		return cached
	end

	local info = BlockDatabase.GetBlockByID(blockID)
	local height = false

	if info and info.CanCollide == "YES" then
		local template = BlockTemplates:FindFirstChild(info.Name)
		height = template and math.min(template.Size.Y, S) or S
	end

	BlockHeights[blockID] = height
	return height
end

local function toBlock(value)
	return math.floor((value + HALF) / S)
end

local function toBlockY(value)
	return math.floor((value - BASE) / S)
end

local function blockCenter(index)
	return -HALF + (index + 0.5) * S
end

-- Memoria de medio segundo, para no recalcular los mismos bloques.
local CACHE_TIME = 0.5
local BlockCache = {}
local cacheExpires = 0

local function getBlock(bx, by, bz)
	if bx < 0 or bx >= SIDE or bz < 0 or bz >= SIDE or by < 0 or by >= MAX_Y then
		return nil
	end

	local now = os.clock()

	if now >= cacheExpires then
		BlockCache = {}
		cacheExpires = now + CACHE_TIME
	end

	local key = (bx * SIDE + bz) * MAX_Y + by
	local blockID = BlockCache[key]

	if blockID == nil then
		blockID = World.GetBlockID(bx, by, bz) or false
		BlockCache[key] = blockID
	end

	return blockID or nil
end

-- Altura mundial de la parte superior de un bloque con colisión.
local function topOf(bx, by, bz)
	if by < 0 then
		return BASE
	end

	if bx < 0 or bx >= SIDE or bz < 0 or bz >= SIDE then
		return BASE + (by + 1) * S
	end

	local blockID = getBlock(bx, by, bz)
	local height = blockID and collisionHeight(blockID)

	return height and (BASE + by * S + height) or nil
end

local function surfaceID(mob, x, z)
	local bx, bz = toBlock(x), toBlock(z)
	local startY = toBlockY(mob.foot + 0.1) + 1

	for by = startY, startY - 4, -1 do
		local blockID = getBlock(bx, by, bz)

		if blockID and collisionHeight(blockID) then
			return blockID
		end
	end

	return nil
end

--==================================================
-- FORMA DEL CUERPO
--==================================================

-- Recalcula el espacio que ocupa la hitbox según su giro.
local function updateShape(mob)
	local sin, cos = math.sin(mob.yaw), math.cos(mob.yaw)
	local box, center = mob.boxHalf, mob.boxCenter

	mob.sin = sin
	mob.cos = cos
	mob.offsetX = cos * center.X + sin * center.Z
	mob.offsetZ = -sin * center.X + cos * center.Z
	mob.extentX = math.abs(cos) * box.X + math.abs(sin) * box.Z
	mob.extentZ = math.abs(sin) * box.X + math.abs(cos) * box.Z
end

-- Bloques que ocupa el cuerpo en una posición.
local function getCells(mob, x, z)
	local cx, cz = x + mob.offsetX, z + mob.offsetZ

	return toBlock(cx - mob.extentX + 0.05),
		toBlock(cx + mob.extentX - 0.05),
		toBlock(cz - mob.extentZ + 0.05),
		toBlock(cz + mob.extentZ - 0.05)
end

local function sharesHeight(mob, bottom, top)
	return mob.foot < top and mob.foot + mob.height > bottom
end

--==================================================
-- COLISIÓN CON BLOQUES
--==================================================

local function isObstacle(mob, bx, by, bz)
	local top = topOf(bx, by, bz)
	return top ~= nil and top - mob.foot > STEP_UP
end

-- Impide entrar en un bloque nuevo o hundirse más en uno.
-- Si ya está dentro, sí le deja salir.
local function isBlocked(mob, dx, dz)
	local minX, maxX, minZ, maxZ = getCells(mob, mob.x + dx, mob.z + dz)
	local oldMinX, oldMaxX, oldMinZ, oldMaxZ = getCells(mob, mob.x, mob.z)
	local cx, cz = mob.x + mob.offsetX, mob.z + mob.offsetZ

	for by = toBlockY(mob.foot + 0.1), toBlockY(mob.foot + mob.height - 0.1) do
		for bx = minX, maxX do
			for bz = minZ, maxZ do
				if isObstacle(mob, bx, by, bz) then
					local inside = bx >= oldMinX and bx <= oldMaxX
						and bz >= oldMinZ and bz <= oldMaxZ
					local deeper = dx * (blockCenter(bx) - cx)
						+ dz * (blockCenter(bz) - cz) > 0

					if not inside or deeper then
						return true
					end
				end
			end
		end
	end

	return false
end

-- Mueve cada eje por separado, para no entrar por las esquinas.
local function moveBy(mob, dx, dz)
	local blockedX = dx ~= 0 and isBlocked(mob, dx, 0)

	if not blockedX then
		mob.x += dx
	end

	local blockedZ = dz ~= 0 and isBlocked(mob, 0, dz)

	if not blockedZ then
		mob.z += dz
	end

	return blockedX or blockedZ
end

-- Si queda dentro de un bloque, lo saca por el lado más corto.
local function leaveBlocks(mob, dt)
	local minX, maxX, minZ, maxZ = getCells(mob, mob.x, mob.z)
	local cx, cz = mob.x + mob.offsetX, mob.z + mob.offsetZ
	local rightward, leftward, forward, backward = 0, 0, 0, 0

	for by = toBlockY(mob.foot + 0.1), toBlockY(mob.foot + mob.height - 0.1) do
		for bx = minX, maxX do
			for bz = minZ, maxZ do
				if isObstacle(mob, bx, by, bz) then
					local dx, dz = cx - blockCenter(bx), cz - blockCenter(bz)
					local depthX = mob.extentX + S / 2 - math.abs(dx)
					local depthZ = mob.extentZ + S / 2 - math.abs(dz)

					if depthX < depthZ then
						if dx >= 0 then
							rightward = math.max(rightward, depthX)
						else
							leftward = math.max(leftward, depthX)
						end
					elseif dz >= 0 then
						forward = math.max(forward, depthZ)
					else
						backward = math.max(backward, depthZ)
					end
				end
			end
		end
	end

	local limit = BLOCK_EXIT_SPEED * dt
	local moveX = math.clamp(rightward - leftward, -limit, limit)
	local moveZ = math.clamp(forward - backward, -limit, limit)

	if moveX ~= 0 or moveZ ~= 0 then
		moveBy(mob, moveX, moveZ)
	end
end

-- Suelo más alto bajo cualquier parte del cuerpo.
local function getGround(mob)
	local minX, maxX, minZ, maxZ = getCells(mob, mob.x, mob.z)
	local startY = toBlockY(mob.foot + STEP_UP)

	for by = startY, startY - 3, -1 do
		local best = -math.huge

		for bx = minX, maxX do
			for bz = minZ, maxZ do
				local top = topOf(bx, by, bz)

				if top and top <= mob.foot + STEP_UP then
					best = math.max(best, top)
				end
			end
		end

		if best > -math.huge then
			return best
		end
	end

	return -math.huge
end

local function hitsCeiling(mob, deltaY)
	local headNow = toBlockY(mob.foot + mob.height - 0.1)
	local headNew = toBlockY(mob.foot + mob.height + deltaY)

	if deltaY <= 0 or headNew <= headNow then
		return false
	end

	local minX, maxX, minZ, maxZ = getCells(mob, mob.x, mob.z)

	for bx = minX, maxX do
		for bz = minZ, maxZ do
			if topOf(bx, headNew, bz) and not isObstacle(mob, bx, headNow, bz) then
				return true
			end
		end
	end

	return false
end

--==================================================
-- COLISIÓN CON JUGADORES
--==================================================

local function updatePlayerPositions()
	table.clear(PlayerPositions)

	for _, player in ipairs(Players:GetPlayers()) do
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")

		if root then
			table.insert(PlayerPositions, root.Position)
		end
	end
end

-- Si el jugador está de pie encima, no cuenta como contacto lateral.
local function isPlayerBeside(mob, position)
	return sharesHeight(mob, position.Y - 2.5 + 0.3, position.Y + 2)
end

-- Distancia del jugador a la hitbox y dirección en que la empuja.
local function getPlayerGap(mob, x, z, position)
	local dx = position.X - (x + mob.offsetX)
	local dz = position.Z - (z + mob.offsetZ)
	local localX = mob.cos * dx - mob.sin * dz
	local localZ = mob.sin * dx + mob.cos * dz
	local box = mob.boxHalf
	local pushX = math.clamp(localX, -box.X, box.X) - localX
	local pushZ = math.clamp(localZ, -box.Z, box.Z) - localZ
	local distance = math.sqrt(pushX * pushX + pushZ * pushZ)
	local length = distance

	if distance < 0.001 then
		-- El jugador está dentro: empujar desde su posición.
		distance = 0
		pushX, pushZ = -localX, -localZ
		length = math.sqrt(pushX * pushX + pushZ * pushZ)

		if length < 0.001 then
			pushX, pushZ, length = 0, 1, 1
		end
	end

	pushX /= length
	pushZ /= length

	return distance,
		mob.cos * pushX + mob.sin * pushZ,
		-mob.sin * pushX + mob.cos * pushZ
end

local function isPlayerInWay(mob, x, z)
	for _, position in ipairs(PlayerPositions) do
		if isPlayerBeside(mob, position) then
			local after = getPlayerGap(mob, x, z, position)

			if after < PLAYER_STOP
				and after < getPlayerGap(mob, mob.x, mob.z, position) then
				return true
			end
		end
	end

	return false
end

local function applyPlayerPush(mob, dt)
	local pushX, pushZ = 0, 0

	for _, position in ipairs(PlayerPositions) do
		if isPlayerBeside(mob, position) then
			local distance, dirX, dirZ = getPlayerGap(mob, mob.x, mob.z, position)

			if distance < PUSH_DISTANCE then
				pushX += dirX
				pushZ += dirZ
			end
		end
	end

	local length = math.sqrt(pushX * pushX + pushZ * pushZ)

	if length > 0.01 then
		local step = PUSH_SPEED * dt / length
		moveBy(mob, pushX * step, pushZ * step)
	end
end

--==================================================
-- COLISIÓN ENTRE ANIMALES
--==================================================

-- Cada animal se compara como dos círculos: delante y detrás.
-- Devuelve la separación y la dirección para alejarse del otro.
local function getMobGap(mob, x, z, other)
	local ax, az = x + mob.offsetX, z + mob.offsetZ
	local bx, bz = other.x + other.offsetX, other.z + other.offsetZ
	local radius = mob.circleRadius + other.circleRadius
	local reach = radius + mob.circleOffset + other.circleOffset

	if (ax - bx) ^ 2 + (az - bz) ^ 2 > reach * reach then
		return math.huge, 0, 0
	end

	local best, bestX, bestZ = math.huge, 0, 0

	for i = -1, 1, 2 do
		for j = -1, 1, 2 do
			local dx = (ax + mob.sin * mob.circleOffset * i)
			- (bx + other.sin * other.circleOffset * j)
			local dz = (az + mob.cos * mob.circleOffset * i)
			- (bz + other.cos * other.circleOffset * j)
			local distance = math.sqrt(dx * dx + dz * dz)

			if distance < best then
				best, bestX, bestZ = distance, dx, dz
			end
		end
	end

	if best < 0.001 then
		return -radius, mob.sin, mob.cos
	end

	return best - radius, bestX / best, bestZ / best
end

local function isMobInWay(mob, x, z)
	for _, other in pairs(Mobs) do
		if other ~= mob and sharesHeight(mob, other.foot, other.foot + other.height) then
			local after = getMobGap(mob, x, z, other)

			if after < 0 and after < getMobGap(mob, mob.x, mob.z, other) then
				return true
			end
		end
	end

	return false
end

local function separateMobs(mob, dt)
	for _, other in pairs(Mobs) do
		if other ~= mob and sharesHeight(mob, other.foot, other.foot + other.height) then
			local gap, dirX, dirZ = getMobGap(mob, mob.x, mob.z, other)

			if gap < 0 then
				local step = math.min(-gap, SEPARATE_SPEED * dt)
				moveBy(mob, dirX * step, dirZ * step)
			end
		end
	end
end

--==================================================
-- ANIMACIONES
--==================================================

local AnimationsByName = {}

local function indexAnimations(container)
	if not container then
		return
	end

	for _, item in ipairs(container:GetDescendants()) do
		if item:IsA("Animation") and item.AnimationId ~= "" then
			AnimationsByName[string.lower(item.Name)] = item
		end
	end
end

indexAnimations(Workspace:FindFirstChild("MOBS"))
indexAnimations(ReplicatedStorage)

local function loadTrack(animator, name, looped, priority)
	local animation = AnimationsByName[string.lower(name)]

	if not animation then
		warn("[AnimalAI] No se encontró la Animation:", name)
		return nil
	end

	local track = animator:LoadAnimation(animation)
	track.Looped = looped
	track.Priority = priority
	return track
end

--==================================================
-- DECISIONES
--==================================================

local function getLook(yaw)
	return Vector3.new(-math.sin(yaw), 0, -math.cos(yaw))
end

local function angleDifference(target, current)
	return (target - current + math.pi) % (2 * math.pi) - math.pi
end

local function getNearbyTorches(mob)
	local torches = {}
	local isNight = Lighting.ClockTime < 6 or Lighting.ClockTime >= 18

	if not isNight or not TorchID then
		return torches
	end

	local cx = math.floor(toBlock(mob.x) / Config.CHUNK_SIZE)
	local cz = math.floor(toBlock(mob.z) / Config.CHUNK_SIZE)

	for dx = -1, 1 do
		for dz = -1, 1 do
			local placed = World.GetPlacedInChunk(cx + dx, cz + dz)

			if placed then
				for _, block in pairs(placed) do
					if block.blockID == TorchID then
						table.insert(torches, block)
					end
				end
			end
		end
	end

	return torches
end

-- Prueba puntos al azar y prefiere césped y, de noche, antorchas.
local function chooseDestination(mob)
	local torches = getNearbyTorches(mob)
	local bestScore, bestYaw, bestDistance = -math.huge, mob.yaw, S * 3

	for _ = 1, 10 do
		local yaw = mob.yaw + rng:NextNumber(-math.pi, math.pi)
		local distance = rng:NextNumber(3, 8) * S
		local look = getLook(yaw)
		local x = mob.x + look.X * distance
		local z = mob.z + look.Z * distance
		local score = rng:NextNumber(0, 3)

		if surfaceID(mob, x, z) == GrassID then
			score += 10
		end

		local light = 0

		for _, torch in ipairs(torches) do
			local tx = torch.x - toBlock(x)
			local tz = torch.z - toBlock(z)
			light = math.max(light, TORCH_RANGE - math.sqrt(tx * tx + tz * tz))
		end

		score += light

		if score > bestScore then
			bestScore, bestYaw, bestDistance = score, yaw, distance
		end
	end

	return bestYaw, bestDistance
end

--==================================================
-- ESTADOS
--==================================================

local function setState(mob, state, duration)
	if mob.track then
		mob.track:Stop(0.2)
		mob.track = nil
	end

	mob.state = state
	mob.timer = duration or 0
end

local function startIdle(mob)
	setState(mob, "Idle", rng:NextNumber(1, 4))
end

local function startWalk(mob, yaw, distance)
	setState(mob, "Walk", distance / mob.speed)
	mob.targetYaw = yaw
	mob.track = mob.tracks.Walk

	if mob.track then
		mob.track:Play(0.2)
	end
end

local function startAction(mob, name)
	setState(mob, "Action", 0)
	mob.action = name
	mob.elapsed = 0
	mob.track = mob.tracks[name]

	if mob.track then
		mob.track:Play(0.2)
	end
end

local function decide(mob)
	local onGrass = surfaceID(mob, mob.x, mob.z) == GrassID

	if mob.tracks.Eat and onGrass and rng:NextNumber() < 0.25 then
		startAction(mob, "Eat")
		return
	end

	local yaw, distance = chooseDestination(mob)
	local difference = angleDifference(yaw, mob.yaw)

	mob.nextYaw = yaw
	mob.nextDistance = distance

	if math.abs(difference) < math.rad(20) then
		startWalk(mob, yaw, distance)
	elseif difference > 0 then
		startAction(mob, "Left")
	else
		startAction(mob, "Right")
	end
end

local function finishAction(mob)
	if mob.action == "Eat" then
		startIdle(mob)
		return
	end

	-- Después de mirar a un lado: andar, girar o quedarse quieto.
	local roll = rng:NextNumber()

	if roll < 0.55 then
		startWalk(mob, mob.nextYaw, mob.nextDistance)
	elseif roll < 0.8 then
		setState(mob, "Turn", 2)
		mob.targetYaw = mob.nextYaw
	else
		startIdle(mob)
	end
end

local function updateState(mob, dt)
	if mob.state == "Action" then
		mob.elapsed += dt

		local length = mob.track and mob.track.Length or 0

		if length <= 0 then
			length = 1
		end

		if mob.elapsed >= length then
			finishAction(mob)
		end

		return
	end

	mob.timer -= dt

	if mob.state == "Idle" then
		if mob.timer <= 0 and mob.onGround then
			decide(mob)
		end
	elseif mob.state == "Turn" then
		if mob.timer <= 0
			or math.abs(angleDifference(mob.targetYaw, mob.yaw)) < 0.03 then
			startIdle(mob)
		end
	elseif mob.timer <= 0 then
		startIdle(mob)
	end
end

--==================================================
-- MOVIMIENTO
--==================================================

local function updateWalk(mob, dt, inLiquid)
	local look = getLook(mob.yaw)
	local dx = look.X * mob.speed * dt
	local dz = look.Z * mob.speed * dt
	local x, z = mob.x + dx, mob.z + dz

	if isPlayerInWay(mob, x, z) or isMobInWay(mob, x, z) then
		-- No quedarse andando contra otro: parar enseguida.
		mob.timer = math.min(mob.timer, 0.4)
		return
	end

	-- No busca rodeos: salta contra los bloques.
	if moveBy(mob, dx, dz) and (mob.onGround or inLiquid) then
		mob.velocityY = JUMP_SPEED
		mob.onGround = false
	end
end

local function updateVertical(mob, dt, inLiquid)
	local deltaY

	if inLiquid and mob.velocityY < 6 then
		mob.velocityY = math.min(mob.velocityY + 120 * dt, 6)
		deltaY = mob.velocityY * dt
	else
		deltaY = mob.velocityY * dt - 0.5 * GRAVITY * dt * dt
		mob.velocityY = math.max(mob.velocityY - GRAVITY * dt, -mob.fallSpeed)
	end

	if hitsCeiling(mob, deltaY) then
		deltaY = 0
		mob.velocityY = 0
	end

	local ground = getGround(mob)
	local newFoot = mob.foot + deltaY

	if mob.velocityY <= 0 and newFoot <= ground then
		mob.foot = ground
		mob.velocityY = 0
		mob.onGround = true
	else
		mob.foot = newFoot
		mob.onGround = false
	end
end

-- Aleteo de la gallina al saltar o caer.
local function updateFly(mob, dt, inLiquid)
	local fly = mob.tracks.Fly

	if not fly then
		return
	end

	mob.airTime = (mob.onGround or inLiquid) and 0 or mob.airTime + dt

	if mob.airTime > 0.1 and not fly.IsPlaying then
		fly:Play(0.1)
	elseif mob.airTime == 0 and fly.IsPlaying then
		fly:Stop(0.15)
	end
end

local function updateMovement(mob, dt)
	if mob.state == "Walk" or mob.state == "Turn" then
		local difference = angleDifference(mob.targetYaw, mob.yaw)
		mob.yaw += math.clamp(difference, -TURN_SPEED * dt, TURN_SPEED * dt)
		updateShape(mob)
	end

	local feetID = getBlock(
		toBlock(mob.x),
		toBlockY(mob.foot + 1),
		toBlock(mob.z)
	)
	local inLiquid = feetID ~= nil and (feetID == WaterID or feetID == LavaID)

	leaveBlocks(mob, dt)
	separateMobs(mob, dt)
	applyPlayerPush(mob, dt)

	if mob.state == "Walk" then
		updateWalk(mob, dt, inLiquid)
	end

	updateVertical(mob, dt, inLiquid)
	updateFly(mob, dt, inLiquid)

	local cframe = CFrame.new(mob.x, mob.foot + mob.rootOffset, mob.z)
		* CFrame.Angles(0, mob.yaw, 0)

	if cframe ~= mob.lastCFrame then
		mob.lastCFrame = cframe
		mob.root.CFrame = cframe
		mob.model:SetAttribute("MobCFrame", cframe)
	end
end

--==================================================
-- HITBOX
--==================================================

local function createHitbox(model, root, center, size)
	local hitbox = Instance.new("Part")
	hitbox.Name = "Hitbox"
	hitbox.Size = size
	hitbox.CFrame = root.CFrame * CFrame.new(center)
	hitbox.Transparency = 1
	hitbox.CastShadow = false
	hitbox.CanCollide = true
	hitbox.CanTouch = false
	hitbox.Massless = true
	hitbox.Anchored = false

	local weld = Instance.new("Weld")
	weld.Name = "HitboxWeld"
	weld.Part0 = root
	weld.Part1 = hitbox
	weld.C0 = CFrame.new(center)
	weld.Parent = hitbox

	hitbox.Parent = model
	return hitbox
end

--==================================================
-- REGISTRO
--==================================================

-- Mide el animal respecto a su raíz.
local function measure(model, root)
	local minimum = Vector3.new(math.huge, math.huge, math.huge)
	local maximum = -minimum

	for _, part in ipairs(model:GetDescendants()) do
		if part:IsA("BasePart") then
			-- Solo choca la Hitbox, no cada pieza.
			part.CanCollide = false

			if part ~= root then
				local rel = root.CFrame:ToObjectSpace(part.CFrame)
				local r, u, l = rel.RightVector, rel.UpVector, rel.LookVector
				local h = part.Size / 2
				local extents = Vector3.new(
					math.abs(r.X) * h.X + math.abs(u.X) * h.Y + math.abs(l.X) * h.Z,
					math.abs(r.Y) * h.X + math.abs(u.Y) * h.Y + math.abs(l.Y) * h.Z,
					math.abs(r.Z) * h.X + math.abs(u.Z) * h.Y + math.abs(l.Z) * h.Z
				)

				minimum = minimum:Min(rel.Position - extents)
				maximum = maximum:Max(rel.Position + extents)
			end
		end
	end

	return minimum, maximum
end

local function register(model)
	if Mobs[model] or model:GetAttribute("Type") ~= "Animal" then
		return
	end

	local info = MobDatabase.GetMobByID(model:GetAttribute("MobID"))
	local root = model:FindFirstChild("HumanoidRootPart")
	local animator = model:FindFirstChildWhichIsA("Animator", true)

	if not info or not root or not animator then
		warn("[AnimalAI] Falta el rig o los datos de:", model.Name)
		return
	end

	root.Anchored = true

	local minimum, maximum = measure(model, root)
	local center = (minimum + maximum) / 2
	local full = maximum - minimum
	local size = Vector3.new(
		math.max(full.X * HITBOX_SCALE, 1),
		math.max(full.Y, 1),
		math.max(full.Z * HITBOX_SCALE, 1)
	)
	local boxHalf = size / 2
	local isLong = boxHalf.Z >= boxHalf.X
	local look = root.CFrame.LookVector
	local action = Enum.AnimationPriority.Action
	local isChicken = info.Name == "Chicken"

	local mob = {
		model = model,
		root = root,
		hitbox = createHitbox(model, root, center, size),
		boxHalf = boxHalf,
		boxCenter = center,
		circleRadius = isLong and boxHalf.X or (boxHalf.X + boxHalf.Z) / 2,
		circleOffset = isLong and boxHalf.Z - boxHalf.X or 0,
		speed = info.WalkSpeed,
		fallSpeed = isChicken and CHICKEN_FALL_SPEED or FALL_SPEED,
		x = root.Position.X,
		z = root.Position.Z,
		foot = root.Position.Y + minimum.Y,
		rootOffset = -minimum.Y,
		height = full.Y,
		yaw = math.atan2(-look.X, -look.Z),
		velocityY = 0,
		airTime = 0,
		onGround = false,
		tracks = {
			Walk = loadTrack(animator, info.Name .. "_Walk", true, Enum.AnimationPriority.Movement),
			Left = loadTrack(animator, info.Name .. "_Left", false, action),
			Right = loadTrack(animator, info.Name .. "_Right", false, action)
		}
	}

	if info.Name == "Sheep" or isChicken then
		mob.tracks.Eat = loadTrack(animator, info.Name .. "_Eat", false, action)
	end

	if isChicken then
		mob.tracks.Fly = loadTrack(
			animator,
			"Chicken_Fly_Fall",
			true,
			Enum.AnimationPriority.Action2
		)
	end

	updateShape(mob)
	startIdle(mob)
	Mobs[model] = mob
end

ActiveFolder.ChildAdded:Connect(register)

ActiveFolder.ChildRemoved:Connect(function(model)
	Mobs[model] = nil
end)

for _, model in ipairs(ActiveFolder:GetChildren()) do
	register(model)
end

--==================================================
-- BUCLE PRINCIPAL
--==================================================

local function isNearPlayer(mob)
	for _, position in ipairs(PlayerPositions) do
		if (position - mob.root.Position).Magnitude < ACTIVE_DISTANCE then
			return true
		end
	end

	return false
end

local accumulated = 0

RunService.Heartbeat:Connect(function(dt)
	accumulated += dt

	if accumulated < TICK then
		return
	end

	local step = math.min(accumulated, 0.1)
	accumulated = 0
	updatePlayerPositions()

	for model, mob in pairs(Mobs) do
		if model:GetAttribute("Status") ~= "Alive" then
			setState(mob, "Dead")

			if mob.tracks.Fly then
				mob.tracks.Fly:Stop()
			end

			-- Un animal muerto no estorba al jugador.
			mob.hitbox.CanCollide = false
			Mobs[model] = nil
		elseif isNearPlayer(mob) then
			updateState(mob, step)
			updateMovement(mob, step)
		elseif mob.track then
			startIdle(mob)
		end
	end
end)

print("[AnimalAI] IA de animales iniciada.")