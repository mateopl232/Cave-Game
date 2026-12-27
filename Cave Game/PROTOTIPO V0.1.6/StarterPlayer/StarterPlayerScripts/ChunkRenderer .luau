-- ChunkRenderer
-- StarterPlayer > StarterPlayerScripts

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Player = Players.LocalPlayer

local Generation = ReplicatedStorage:WaitForChild("Generation")
local Config = require(ReplicatedStorage:WaitForChild("TerrainConfig"))
local BlockDatabase = require(ReplicatedStorage:WaitForChild("BlockDatabase"))
local TreeGenerator = require(
	ReplicatedStorage:WaitForChild("Structures"):WaitForChild("TreeGenerator")
)
local TerrainNoise = require(Generation:WaitForChild("TerrainNoise"))
local WormCaveGenerator = require(Generation:WaitForChild("WormCaveGenerator"))
local SpawnHouseConfig = require(Generation:WaitForChild("SpawnHouseConfig"))

--==================================================
-- RENDIMIENTO (ajustable)
--==================================================

local PLAY_BUDGET = 0.003      -- Segundos de trabajo por frame al jugar.
local SLOW_BUDGET = 0.0015     -- Si los FPS bajan de 45.
local LOADING_BUDGET = 0.012   -- Durante la pantalla de carga.

local PLAY_PARTS = 100         -- Bloques creados por frame al jugar.
local SLOW_PARTS = 40
local LOADING_PARTS = 400

local DESTROY_PER_FRAME = 150
local PREFETCH = 6             -- Chunks pedidos al servidor por adelantado.
local KEEP_MARGIN = 1          -- Chunks extra antes de descargar.
local GRID_MARGIN = 6          -- Chunks extra que se recuerdan en memoria.

--==================================================
-- CONSTANTES
--==================================================

local CHUNK = 16
assert(Config.CHUNK_SIZE == CHUNK, "[ChunkRenderer] Config.CHUNK_SIZE debe ser 16.")

local SIZE = Config.BLOCK_SIZE
local SIDE = Config.BLOCKS_PER_SIDE
local CHUNKS = Config.CHUNKS_PER_SIDE
local HEIGHT = Config.MAX_BUILD_HEIGHT
local SECTION = Config.SECTION_HEIGHT
local BASE_Y = Config.BASE_HEIGHT
local HALF = Config.WORLD_SIZE / 2

local STEP_Z = HEIGHT
local STEP_X = CHUNK * HEIGHT
local GRID_SIZE = CHUNK * CHUNK * HEIGHT
local BEDROCK = 255

local amplitude = 0

for _, layer in ipairs(Config.TERRAIN_NOISE) do
	amplitude += math.abs(layer.AMPLITUDE)
end

local SCAN_HEIGHT = math.min(
	HEIGHT,
	math.max(Config.LAYERS, math.ceil(Config.TERRAIN_BASE_HEIGHT + amplitude) + 1)
)

local readu8, writeu8 = buffer.readu8, buffer.writeu8

--==================================================
-- PLANTILLAS PREPARADAS
--==================================================

local Templates = ReplicatedStorage:WaitForChild("Bloques")

local Prepared = {}
local Rotations = {}
local HeightOffsets = {}
local HasChildParts = {}
local CanCollide = {}
local InfoByName = {}
local AlwaysDrawn = {}
local SeeThrough = {[0] = true}
local Liquids = {}

for _, info in ipairs(BlockDatabase.GetAllBlocks()) do
	local id = info.ID
	local template = Templates:WaitForChild(info.Name)

	assert(id >= 1 and id < BEDROCK, "[ChunkRenderer] ID fuera de 1-254: " .. info.Name)
	assert(template:IsA("BasePart"), info.Name .. " debe ser una Part o MeshPart")
	assert(
		info.CanCollide == "YES" or info.CanCollide == "NO",
		"[ChunkRenderer] CanCollide inválido para " .. info.Name
	)

	local isTorch = info.Name == "Torch"
	local block = template:Clone()

	-- Todo lo común se configura una sola vez.
	block.Anchored = true
	block.Transparency = info.Transparency or 0
	block.CanCollide = info.CanCollide == "YES" and not isTorch
	block.CanQuery = true
	block.CanTouch = false
	block.CastShadow = info.Name ~= "Glass"
	block:SetAttribute("BlockID", id)
	block:SetAttribute("BlockType", info.Name)

	for _, item in ipairs(block:GetDescendants()) do
		if item:IsA("BasePart") then
			HasChildParts[id] = true

			if isTorch then
				item.CanCollide = false
				item.CanTouch = false
			end
		end
	end

	Prepared[id] = block
	Rotations[id] = template.CFrame.Rotation
	HeightOffsets[id] = (SIZE - template.Size.Y) / 2
	CanCollide[id] = info.CanCollide == "YES"
	InfoByName[info.Name] = info

	if info.Name == "WaterBlock" or info.Name == "LavaBlock" then
		Liquids[id] = true
	end

	if info.Transparent == true or info.Name == "LayerSnow" or isTorch then
		SeeThrough[id] = true
		AlwaysDrawn[id] = true
	end
end

local TorchID = InfoByName.Torch and InfoByName.Torch.ID
local SnowID = InfoByName.LayerSnow and InfoByName.LayerSnow.ID

if not TorchID then
	warn("[ChunkRenderer] No se encontró Torch en BlockDatabase.")
end

--==================================================
-- REMOTES, CARPETAS Y EVENTOS
--==================================================

local Remotes = ReplicatedStorage:WaitForChild("TerrainRemotes")
local BlockBroken = Remotes:WaitForChild("BlockBroken")
local BlockPlaced = Remotes:WaitForChild("BlockPlaced")
local BlockFell = Remotes:WaitForChild("BlockFell")
local GetChunkData = Remotes:WaitForChild("GetChunkData")

local function getOrCreate(parent, className, name)
	local item = parent:FindFirstChild(name)

	if not item then
		item = Instance.new(className)
		item.Name = name
		item.Parent = parent
	end

	return item
end

local TerrainFolder = workspace:WaitForChild("Terreno")
local ChunksFolder = getOrCreate(TerrainFolder, "Folder", "Chunks")
local ChunkLoadingProgress = getOrCreate(
	ReplicatedStorage, "BindableEvent", "ChunkLoadingProgress"
)
local PigChunkEvents = getOrCreate(script.Parent, "Folder", "PigChunkEvents")
local PigChunkLoaded = getOrCreate(PigChunkEvents, "BindableEvent", "ChunkLoaded")
local PigChunkUnloading = getOrCreate(PigChunkEvents, "BindableEvent", "ChunkUnloading")

--==================================================
-- ESTADO
--==================================================

local Placed = {}      -- [clave] = ID
local Faces = {}       -- [clave] = cara de la antorcha
local Broken = {}      -- [clave] = true
local HouseParts = {}  -- [clave] = Part
local HouseIDs = {}    -- [clave] = ID
local Changes = {}     -- [chunk] = claves que difieren del terreno natural

local TreeMaps = {}
local Grids = {}       -- [chunk] = buffer con el ID de cada posición
local Tops = {}        -- [chunk] = altura del bloque más alto
local DataState = {}   -- [chunk] = "loading" / "ready"

local Desired = {}
local Rendered = {}
local InitialChunks = {}
local InitialTotal = 0

local Trash = {}
local FallTweens = {}

local Initialized = false
local CurrentCX, CurrentCZ = nil, nil
local CurrentRadius = Config.INITIAL_RADIUS

--==================================================
-- CLAVES
--==================================================

local function blockKey(x, y, z)
	return (x * SIDE + z) * HEIGHT + y
end

local function fromKey(key)
	local column = key // HEIGHT
	return column // SIDE, key % HEIGHT, column % SIDE
end

local function chunkKey(cx, cz)
	return cx * CHUNKS + cz
end

local function chunkOf(x, z)
	return chunkKey(x // CHUNK, z // CHUNK)
end

local function isInside(x, y, z)
	return x >= 0 and x < SIDE and z >= 0 and z < SIDE and y >= 0 and y < HEIGHT
end

local function markChanged(x, y, z, key)
	local ck = chunkOf(x, z)
	local changes = Changes[ck]

	if not changes then
		changes = {}
		Changes[ck] = changes
	end

	changes[key] = true
end

--==================================================
-- CONTROL DE TIEMPO POR FRAME
--==================================================

local budget, partLimit = LOADING_BUDGET, LOADING_PARTS
local sliceStart, sliceParts = os.clock(), 0
local lastFrame = 1 / 60

RunService.Heartbeat:Connect(function(dt)
	lastFrame = dt
end)

local Stats = {Calculo = 0, Bloques = 0}
local phase = "Calculo"
local phaseStart = os.clock()

local function setPhase(name)
	local now = os.clock()
	Stats[phase] += now - phaseStart
	phase = name
	phaseStart = now
end

-- Solo lo usa el hilo que construye chunks.
local function rest()
	setPhase(phase)
	task.wait()

	if not Initialized then
		budget, partLimit = LOADING_BUDGET, LOADING_PARTS
	elseif lastFrame > 1 / 45 then
		budget, partLimit = SLOW_BUDGET, SLOW_PARTS
	else
		budget, partLimit = PLAY_BUDGET, PLAY_PARTS
	end

	sliceStart = os.clock()
	phaseStart = sliceStart
	sliceParts = 0
end

local function breathe()
	if os.clock() - sliceStart >= budget or sliceParts >= partLimit then
		rest()
	end
end

--==================================================
-- CÁLCULO DE BLOQUES
--==================================================

local function getTreeMap(cx, cz)
	local ck = chunkKey(cx, cz)
	local map = TreeMaps[ck]

	if map then
		return map
	end

	map = {}

	for _, block in ipairs(TreeGenerator.GetTreeBlocksForChunk(cx, cz) or {}) do
		local x, y, z = block.x, block.y, block.z

		if isInside(x, y, z)
			and x // CHUNK == cx and z // CHUNK == cz
			and not SpawnHouseConfig.IsInside(x, z) then
			map[blockKey(x, y, z)] = block.blockID
		end
	end

	TreeMaps[ck] = map
	return map
end

-- Posición sin tener en cuenta árboles ni cambios.
local function getTerrainID(x, y, z)
	local spawnID, isSpawnArea = SpawnHouseConfig.GetTerrainBlock(x, y, z)

	if isSpawnArea then
		return spawnID or 0
	end

	if WormCaveGenerator.IsCarved(x, y, z) then
		return 0
	end

	return TerrainNoise.GetBlockID(x, y, z) or 0
end

local function isTreeAllowed(x, y, z)
	local _, isSpawnArea = SpawnHouseConfig.GetTerrainBlock(x, y, z)
	return not isSpawnArea and not WormCaveGenerator.IsCarved(x, y, z)
end

-- Cálculo completo de una posición. Lento: solo si no hay cuadrícula.
local function computeID(x, y, z)
	local key = blockKey(x, y, z)

	if Placed[key] then
		return Placed[key]
	end

	if Broken[key] then
		return 0
	end

	if HouseParts[key] then
		return HouseIDs[key]
	end

	local treeID = getTreeMap(x // CHUNK, z // CHUNK)[key]

	if treeID and isTreeAllowed(x, y, z) then
		return treeID
	end

	return y < SCAN_HEIGHT and getTerrainID(x, y, z) or 0
end

local function getID(x, y, z)
	if y < 0 then
		return BEDROCK
	end

	if not isInside(x, y, z) then
		return 0
	end

	local grid = Grids[chunkOf(x, z)]

	if grid then
		return readu8(grid, (x % CHUNK) * STEP_X + (z % CHUNK) * STEP_Z + y)
	end

	return computeID(x, y, z)
end

local function updateCell(x, y, z)
	local ck = chunkOf(x, z)
	local grid = Grids[ck]

	if not grid then
		return
	end

	local id = computeID(x, y, z)
	writeu8(grid, (x % CHUNK) * STEP_X + (z % CHUNK) * STEP_Z + y, id)

	if id ~= 0 and y > Tops[ck] then
		Tops[ck] = y
	end
end

local function buildGrid(cx, cz, ck)
	local grid = buffer.create(GRID_SIZE)
	local top = 0
	local startX, startZ = cx * CHUNK, cz * CHUNK

	for lx = 0, math.min(CHUNK, SIDE - startX) - 1 do
		for lz = 0, math.min(CHUNK, SIDE - startZ) - 1 do
			if not Desired[ck] then
				return nil
			end

			local x, z = startX + lx, startZ + lz
			local column = lx * STEP_X + lz * STEP_Z

			for y = 0, SCAN_HEIGHT - 1 do
				local id = getTerrainID(x, y, z)

				if id ~= 0 then
					writeu8(grid, column + y, id)

					if y > top then
						top = y
					end
				end

				if y % 16 == 15 then
					breathe()
				end
			end
		end
	end

	-- Desde aquí no hay pausas: ningún cambio puede perderse.
	for key, id in pairs(getTreeMap(cx, cz)) do
		local x, y, z = fromKey(key)

		if isTreeAllowed(x, y, z) then
			writeu8(grid, (x % CHUNK) * STEP_X + (z % CHUNK) * STEP_Z + y, id)
			top = math.max(top, y)
		end
	end

	Grids[ck] = grid
	Tops[ck] = top

	for key in pairs(Changes[ck] or {}) do
		updateCell(fromKey(key))
	end

	return grid
end

--==================================================
-- VISIBILIDAD
--==================================================

local function isExposed(grid, x, y, z, id)
	if AlwaysDrawn[id] then
		return true
	end

	-- Un líquido no necesita dibujarse contra sí mismo.
	local same = Liquids[id] and id or -1
	local lx, lz = x % CHUNK, z % CHUNK
	local index = lx * STEP_X + lz * STEP_Z + y

	local n = y < HEIGHT - 1 and readu8(grid, index + 1) or 0
	if SeeThrough[n] and n ~= same then return true end

	n = y > 0 and readu8(grid, index - 1) or BEDROCK
	if SeeThrough[n] and n ~= same then return true end

	n = lx < CHUNK - 1 and readu8(grid, index + STEP_X) or getID(x + 1, y, z)
	if SeeThrough[n] and n ~= same then return true end

	n = lx > 0 and readu8(grid, index - STEP_X) or getID(x - 1, y, z)
	if SeeThrough[n] and n ~= same then return true end

	n = lz < CHUNK - 1 and readu8(grid, index + STEP_Z) or getID(x, y, z + 1)
	if SeeThrough[n] and n ~= same then return true end

	n = lz > 0 and readu8(grid, index - STEP_Z) or getID(x, y, z - 1)
	return SeeThrough[n] == true and n ~= same
end

--==================================================
-- CREAR BLOQUES
--==================================================

local TorchNormals = {
	Top = Vector3.new(0, 1, 0),
	Right = Vector3.new(1, 0, 0),
	Left = Vector3.new(-1, 0, 0),
	Front = Vector3.new(0, 0, -1),
	Back = Vector3.new(0, 0, 1)
}

local function getBlockPosition(x, y, z, id)
	return Vector3.new(
		-HALF + (x + 0.5) * SIZE,
		BASE_Y + (y + 0.5) * SIZE - HeightOffsets[id],
		-HALF + (z + 0.5) * SIZE
	)
end

local function getTorchCFrame(position, face)
	local normal = TorchNormals[face]
	local rotation = Rotations[TorchID]
	local up = rotation.UpVector
	local targetUp = face == "Top" and normal or (Vector3.yAxis + normal).Unit
	local dot = math.clamp(up:Dot(targetUp), -1, 1)
	local delta = CFrame.new()

	if dot < -0.9999 then
		delta = CFrame.fromAxisAngle(rotation.RightVector, math.pi)
	elseif dot <= 0.9999 then
		delta = CFrame.fromAxisAngle(up:Cross(targetUp).Unit, math.acos(dot))
	end

	if face ~= "Top" then
		position -= normal * (SIZE / 2 - 0.5)
	end

	return CFrame.new(position) * delta * rotation
end

local function moveBlock(block, id, target)
	if HasChildParts[id] then
		local transform = target * block.CFrame:Inverse()

		for _, item in ipairs(block:GetDescendants()) do
			if item:IsA("BasePart") then
				item.CFrame = transform * item.CFrame
			end
		end
	end

	block.CFrame = target
end

local function getSection(render, y)
	local index = y // SECTION
	local section = render.sections[index]

	if not section then
		section = Instance.new("Folder")
		section.Name = "Section_" .. index
		section.Parent = render.folder
		render.sections[index] = section
	end

	return section
end

local function createBlock(render, x, y, z, id, key)
	local block = Prepared[id]:Clone()
	local position = getBlockPosition(x, y, z, id)

	block.Name = "Block_" .. x .. "_" .. y .. "_" .. z

	if id == TorchID then
		local face = Faces[key] or "Top"
		moveBlock(block, id, getTorchCFrame(position, face))
		block:SetAttribute("TorchFace", face)
	else
		moveBlock(block, id, CFrame.new(position) * Rotations[id])
	end

	block:SetAttribute("BlockX", x)
	block:SetAttribute("BlockY", y)
	block:SetAttribute("BlockZ", z)
	block.Parent = getSection(render, y)

	render.parts[key] = block
	render.ids[key] = id
end

--==================================================
-- ACTUALIZAR BLOQUES
--==================================================

local function refreshBlock(x, y, z, force)
	if not isInside(x, y, z) then
		return
	end

	local ck = chunkOf(x, z)
	local render, grid = Rendered[ck], Grids[ck]

	if not render or not grid then
		return
	end

	local key = blockKey(x, y, z)
	local id = getID(x, y, z)
	local wanted = nil

	if id ~= 0
		and (Placed[key] or not HouseParts[key])
		and isExposed(grid, x, y, z, id) then
		wanted = id
	end

	-- Si ya está como debe, no se toca.
	if render.ids[key] == wanted and not force then
		return
	end

	if render.parts[key] then
		render.parts[key]:Destroy()
		render.parts[key] = nil
		render.ids[key] = nil
	end

	if wanted then
		createBlock(render, x, y, z, wanted, key)
	end
end

local function refreshNeighbors(x, y, z)
	refreshBlock(x + 1, y, z)
	refreshBlock(x - 1, y, z)
	refreshBlock(x, y + 1, z)
	refreshBlock(x, y - 1, z)
	refreshBlock(x, y, z + 1)
	refreshBlock(x, y, z - 1)
end

local function refreshAround(x, y, z)
	refreshBlock(x, y, z, getID(x, y, z) == TorchID)
	refreshNeighbors(x, y, z)
end

local function setBroken(x, y, z)
	local key = blockKey(x, y, z)
	Broken[key] = true
	Placed[key] = nil
	Faces[key] = nil
	HouseParts[key] = nil
	HouseIDs[key] = nil
	markChanged(x, y, z, key)
	updateCell(x, y, z)
end

local function setPlaced(x, y, z, id, face)
	local key = blockKey(x, y, z)
	Placed[key] = id
	Faces[key] = id == TorchID and face or nil
	Broken[key] = nil
	markChanged(x, y, z, key)
	updateCell(x, y, z)
end

--==================================================
-- SPAWNHOUSE
--==================================================

local function getHouseID(part)
	local id = part:GetAttribute("BlockID")

	if typeof(id) == "number" and Prepared[id] then
		return id
	end

	local info = InfoByName[part:GetAttribute("BlockType")] or InfoByName[part.Name]
	return info and info.ID or 0
end

-- Usa la posición de la pieza, sin depender de que lleguen sus atributos.
local function registerHousePart(part)
	if not part:IsA("BasePart") then
		return false
	end

	local position = part.Position
	local x = math.floor((position.X + HALF) / SIZE)
	local y = math.floor((position.Y - BASE_Y) / SIZE)
	local z = math.floor((position.Z + HALF) / SIZE)

	if not isInside(x, y, z) then
		return false
	end

	local center = Vector3.new(
		-HALF + (x + 0.5) * SIZE,
		BASE_Y + (y + 0.5) * SIZE,
		-HALF + (z + 0.5) * SIZE
	)

	if (position - center).Magnitude > 0.15 then
		return false
	end

	local id = getHouseID(part)

	if id ~= 0 then
		part.CanCollide = CanCollide[id]
	end

	local key = blockKey(x, y, z)

	if Broken[key] or (HouseParts[key] and HouseParts[key].Parent) then
		return false
	end

	HouseParts[key] = part
	HouseIDs[key] = id
	markChanged(x, y, z, key)
	updateCell(x, y, z)
	refreshAround(x, y, z)
	return true
end

local function setupSpawnHouse()
	local house = workspace:WaitForChild(SpawnHouseConfig.MODEL_NAME)

	while house:GetAttribute("SpawnReady") ~= true do
		house:GetAttributeChangedSignal("SpawnReady"):Wait()
	end

	-- Las piezas pueden tardar un poco en llegar.
	local limit = os.clock() + 5

	while not house:FindFirstChildWhichIsA("BasePart", true) and os.clock() < limit do
		task.wait(0.1)
	end

	house.DescendantAdded:Connect(function(item)
		task.defer(registerHousePart, item)
	end)

	local count = 0

	for _, item in ipairs(house:GetDescendants()) do
		if registerHousePart(item) then
			count += 1
		end
	end

	print("[ChunkRenderer] Piezas de SpawnHouse registradas:", count)
end

--==================================================
-- DATOS DEL SERVIDOR
--==================================================

local function isValidEntry(entry)
	return typeof(entry) == "table"
		and typeof(entry.x) == "number"
		and typeof(entry.y) == "number"
		and typeof(entry.z) == "number"
		and isInside(entry.x, entry.y, entry.z)
end

local function registerServerData(data)
	local touched = {}

	for _, entry in ipairs(data.broken or {}) do
		if isValidEntry(entry) then
			setBroken(entry.x, entry.y, entry.z)
			table.insert(touched, entry)
		end
	end

	for _, entry in ipairs(data.placed or {}) do
		if isValidEntry(entry) and Prepared[entry.blockID] then
			setPlaced(entry.x, entry.y, entry.z, entry.blockID, entry.face)
			table.insert(touched, entry)
		end
	end

	-- Corregir los bordes de los chunks vecinos ya dibujados.
	for _, entry in ipairs(touched) do
		local lx, lz = entry.x % CHUNK, entry.z % CHUNK

		if lx == 0 or lx == CHUNK - 1 or lz == 0 or lz == CHUNK - 1 then
			refreshNeighbors(entry.x, entry.y, entry.z)
		end
	end
end

-- Cada chunk se pide una vez; después lo mantienen al día los eventos.
local function requestData(chunk)
	local ck = chunk.key

	if DataState[ck] then
		return
	end

	DataState[ck] = "loading"

	task.spawn(function()
		local ok, data = pcall(function()
			return GetChunkData:InvokeServer(chunk.x, chunk.z)
		end)

		if ok and typeof(data) == "table" then
			registerServerData(data)
			DataState[ck] = "ready"
		else
			warn("[ChunkRenderer] No se recibieron datos del chunk:", chunk.x, chunk.z, data)
			task.wait(1)
			DataState[ck] = nil
		end
	end)
end

--==================================================
-- PROGRESO DE CARGA
--==================================================

local LoadingState = script.Parent

local function updateLoadingProgress()
	local loaded = 0

	for ck in pairs(InitialChunks) do
		if Rendered[ck] and Rendered[ck].loaded then
			loaded += 1
		end
	end

	local percentage = InitialTotal > 0 and math.floor(loaded / InitialTotal * 100) or 0
	local complete = InitialTotal > 0 and loaded >= InitialTotal

	LoadingState:SetAttribute("ChunksLoaded", loaded)
	LoadingState:SetAttribute("ChunksTotal", InitialTotal)
	LoadingState:SetAttribute("ChunksPercentage", percentage)
	LoadingState:SetAttribute("ChunksComplete", complete)
	ChunkLoadingProgress:Fire(loaded, InitialTotal, percentage, complete)

	return complete
end

LoadingState:SetAttribute("ChunksLoaded", 0)
LoadingState:SetAttribute("ChunksTotal", 0)
LoadingState:SetAttribute("ChunksPercentage", 0)
LoadingState:SetAttribute("ChunksComplete", false)

--==================================================
-- DESCARGAR CHUNKS
--==================================================

local function unloadChunk(ck)
	local render = Rendered[ck]

	if not render then
		return
	end

	PigChunkUnloading:Fire(render.name)
	Rendered[ck] = nil
	render.folder.Name = "Unloading"

	-- La carpeta va primero para borrarse la última.
	table.insert(Trash, render.folder)

	for _, part in pairs(render.parts) do
		table.insert(Trash, part)
	end
end

task.spawn(function()
	while true do
		for _ = 1, math.min(DESTROY_PER_FRAME, #Trash) do
			table.remove(Trash):Destroy()
		end

		task.wait()
	end
end)

--==================================================
-- CONSTRUIR CHUNKS
--==================================================

local function getSectionOrder(top)
	local camera = workspace.CurrentCamera
	local cameraY = camera and camera.CFrame.Position.Y or BASE_Y
	local order = {}

	for index = 0, top // SECTION do
		local centerY = BASE_Y + (index + 0.5) * SECTION * SIZE
		table.insert(order, {index = index, distance = math.abs(centerY - cameraY)})
	end

	table.sort(order, function(a, b)
		return a.distance < b.distance
	end)

	return order
end

local function buildChunk(chunk)
	local ck, cx, cz = chunk.key, chunk.x, chunk.z

	setPhase("Calculo")
	local grid = Grids[ck] or buildGrid(cx, cz, ck)

	if not grid then
		return
	end

	setPhase("Bloques")

	local folder = Instance.new("Folder")
	folder.Name = "Chunk_" .. cx .. "_" .. cz
	folder.Parent = ChunksFolder

	local render = {
		folder = folder,
		name = cx .. "_" .. cz,
		x = cx,
		z = cz,
		sections = {},
		parts = {},
		ids = {},
		loaded = false
	}
	Rendered[ck] = render

	local startX, startZ = cx * CHUNK, cz * CHUNK
	local endX = math.min(startX + CHUNK, SIDE) - 1
	local endZ = math.min(startZ + CHUNK, SIDE) - 1
	local top = Tops[ck]

	for _, section in ipairs(getSectionOrder(top)) do
		local minY = section.index * SECTION

		for y = minY, math.min(minY + SECTION - 1, top) do
			for x = startX, endX do
				breathe()

				-- El chunk se descargó durante la pausa.
				if Rendered[ck] ~= render then
					return
				end

				local row = (x - startX) * STEP_X + y

				for z = startZ, endZ do
					local id = readu8(grid, row + (z - startZ) * STEP_Z)

					if id ~= 0 then
						local key = blockKey(x, y, z)

						if not render.parts[key]
							and (Placed[key] or not HouseParts[key])
							and isExposed(grid, x, y, z, id) then
							createBlock(render, x, y, z, id, key)
							sliceParts += 1
						end
					end
				end
			end
		end
	end

	render.loaded = true
	updateLoadingProgress()
	PigChunkLoaded:Fire(cx, cz, render.name, folder)
end

--==================================================
-- ELEGIR CHUNKS
--==================================================

local function getMissingChunks()
	local character = Player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local chunkStuds = CHUNK * SIZE
	local px = root and root.Position.X or -HALF + (CurrentCX + 0.5) * chunkStuds
	local pz = root and root.Position.Z or -HALF + (CurrentCZ + 0.5) * chunkStuds
	local camera = workspace.CurrentCamera
	local look = camera and camera.CFrame.LookVector or Vector3.zero
	local list = {}

	for ck, chunk in pairs(Desired) do
		if not (Rendered[ck] and Rendered[ck].loaded) then
			local dx = -HALF + (chunk.x + 0.5) * chunkStuds - px
			local dz = -HALF + (chunk.z + 0.5) * chunkStuds - pz
			local distance = math.sqrt(dx * dx + dz * dz)
			local facing = distance > 0 and (dx * look.X + dz * look.Z) / distance or 0

			-- Primero lo cercano y, después, hacia donde miras.
			chunk.score = distance * (1 - 0.3 * facing)

			if chunk.x == CurrentCX and chunk.z == CurrentCZ then
				chunk.score = -1
			end

			table.insert(list, chunk)
		end
	end

	table.sort(list, function(a, b)
		return a.score < b.score
	end)

	return list
end

local function runWorker()
	while true do
		local missing = getMissingChunks()
		local nextChunk = nil

		for index = 1, math.min(PREFETCH, #missing) do
			local chunk = missing[index]
			requestData(chunk)

			if not nextChunk and DataState[chunk.key] == "ready" then
				nextChunk = chunk
			end
		end

		if nextChunk then
			local ok, message = pcall(buildChunk, nextChunk)

			if not ok then
				warn("[ChunkRenderer] Error generando chunk:", nextChunk.x, nextChunk.z, message)
				unloadChunk(nextChunk.key)
				task.wait(1)
			end

			breathe()
		else
			rest()
		end
	end
end

local function rebuildDesired()
	local radius = CurrentRadius
	local wanted = {}

	for dx = -radius, radius do
		for dz = -radius, radius do
			local cx, cz = CurrentCX + dx, CurrentCZ + dz

			if dx * dx + dz * dz <= radius * radius
				and cx >= 0 and cx < CHUNKS
				and cz >= 0 and cz < CHUNKS then
				local ck = chunkKey(cx, cz)
				wanted[ck] = {x = cx, z = cz, key = ck}
			end
		end
	end

	Desired = wanted

	-- El margen evita cargar y descargar sin parar en un borde.
	local keep = radius + KEEP_MARGIN

	for ck, render in pairs(Rendered) do
		local dx, dz = render.x - CurrentCX, render.z - CurrentCZ

		if dx * dx + dz * dz > keep * keep then
			unloadChunk(ck)
		end
	end

	-- Olvidar las cuadrículas muy lejanas.
	local remember = radius + GRID_MARGIN

	for ck in pairs(TreeMaps) do
		local dx, dz = ck // CHUNKS - CurrentCX, ck % CHUNKS - CurrentCZ

		if dx * dx + dz * dz > remember * remember then
			TreeMaps[ck] = nil
			Grids[ck] = nil
			Tops[ck] = nil
		end
	end
end

local function getChunkAt(position)
	local x = math.clamp(math.floor((position.X + HALF) / SIZE), 0, SIDE - 1)
	local z = math.clamp(math.floor((position.Z + HALF) / SIZE), 0, SIDE - 1)
	return x // CHUNK, z // CHUNK
end

--==================================================
-- SINCRONIZACIÓN CON EL SERVIDOR
--==================================================

BlockBroken.OnClientEvent:Connect(function(x, y, z)
	if not isValidEntry({x = x, y = y, z = z}) then
		return
	end

	setBroken(x, y, z)
	refreshAround(x, y, z)

	-- La nieve no puede quedarse sin soporte.
	if SnowID and getID(x, y + 1, z) == SnowID then
		setBroken(x, y + 1, z)
		refreshAround(x, y + 1, z)
	end
end)

BlockPlaced.OnClientEvent:Connect(function(x, y, z, id, face)
	if not isValidEntry({x = x, y = y, z = z}) or not Prepared[id] then
		return
	end

	if id == TorchID and not TorchNormals[face] then
		warn("[ChunkRenderer] Orientación de antorcha inválida:", face)
		return
	end

	setPlaced(x, y, z, id, face)
	refreshAround(x, y, z)
end)

local FallInfo = TweenInfo.new(0.4, Enum.EasingStyle.Linear)

BlockFell.OnClientEvent:Connect(function(x, y, z, newX, newY, newZ, id)
	if not isValidEntry({x = x, y = y, z = z})
		or not isValidEntry({x = newX, y = newY, z = newZ})
		or not Prepared[id] then
		return
	end

	local render = Rendered[chunkOf(x, z)]
	local oldKey, newKey = blockKey(x, y, z), blockKey(newX, newY, newZ)
	local block = render and render.parts[oldKey]

	setBroken(x, y, z)
	setPlaced(newX, newY, newZ, id)

	-- Sin pieza que animar, o cambia de chunk: actualizar directamente.
	if not block or render ~= Rendered[chunkOf(newX, newZ)] then
		refreshAround(x, y, z)
		refreshAround(newX, newY, newZ)
		return
	end

	if render.parts[newKey] then
		render.parts[newKey]:Destroy()
	end

	render.parts[oldKey] = nil
	render.ids[oldKey] = nil
	render.parts[newKey] = block
	render.ids[newKey] = id

	block.Name = "Block_" .. newX .. "_" .. newY .. "_" .. newZ
	block:SetAttribute("BlockX", newX)
	block:SetAttribute("BlockY", newY)
	block:SetAttribute("BlockZ", newZ)
	block.Parent = getSection(render, newY)

	refreshNeighbors(x, y, z)

	if FallTweens[block] then
		FallTweens[block]:Cancel()
	end

	local tween = TweenService:Create(block, FallInfo, {
		Position = getBlockPosition(newX, newY, newZ, id)
	})
	FallTweens[block] = tween

	tween.Completed:Connect(function()
		if FallTweens[block] == tween then
			FallTweens[block] = nil
			refreshAround(newX, newY, newZ)
		end
	end)

	tween:Play()
end)

--==================================================
-- CARGA INICIAL
--==================================================

local function initialLoad()
	setupSpawnHouse()

	local character = Player.Character or Player.CharacterAdded:Wait()
	local humanoid = character:WaitForChild("Humanoid")
	local root = character:WaitForChild("HumanoidRootPart")

	local previous = {
		WalkSpeed = humanoid.WalkSpeed,
		JumpPower = humanoid.JumpPower,
		JumpHeight = humanoid.JumpHeight,
		AutoRotate = humanoid.AutoRotate
	}

	humanoid.WalkSpeed = 0
	humanoid.JumpPower = 0
	humanoid.JumpHeight = 0
	humanoid.AutoRotate = false

	CurrentCX, CurrentCZ = getChunkAt(root.Position)
	rebuildDesired()

	for ck in pairs(Desired) do
		InitialChunks[ck] = true
		InitialTotal += 1
	end

	local started = os.clock()
	updateLoadingProgress()
	task.spawn(runWorker)

	while not updateLoadingProgress() do
		task.wait(0.1)
	end

	Initialized = true
	CurrentRadius = Config.RENDER_DISTANCE
	rebuildDesired()

	if humanoid.Parent then
		for property, value in pairs(previous) do
			humanoid[property] = value
		end
	end

	print(string.format(
		"[ChunkRenderer] Carga inicial: %d chunks en %.1f s | Cálculo: %.2f s | Bloques: %.2f s",
		InitialTotal,
		os.clock() - started,
		Stats.Calculo,
		Stats.Bloques
		))
end

task.spawn(initialLoad)

--==================================================
-- SEGUIMIENTO DEL JUGADOR
--==================================================

task.spawn(function()
	while true do
		task.wait(Config.UPDATE_INTERVAL)

		local character = Player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")

		if Initialized and root then
			local cx, cz = getChunkAt(root.Position)

			if cx ~= CurrentCX or cz ~= CurrentCZ then
				CurrentCX, CurrentCZ = cx, cz
				rebuildDesired()
			end
		end
	end
end)

print("[ChunkRenderer] Sistema de chunks optimizado iniciado.")