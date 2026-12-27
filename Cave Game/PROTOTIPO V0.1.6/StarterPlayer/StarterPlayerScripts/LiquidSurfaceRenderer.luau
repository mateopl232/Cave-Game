-- LiquidSurfaceRenderer (LocalScript)
-- StarterPlayer > StarterPlayerScripts
-- Dibuja solo la superficie exterior de WaterBlock y LavaBlock

local RunService = game:GetService("RunService")

--==================================================
-- CONFIGURACIÓN
--==================================================

local TERRAIN_FOLDER_NAME = "Terreno"
local BLOCK_SIZE = 4
local CHUNK_SIZE = 16       -- bloques por lado de cada zona
local THICKNESS = 0.05      -- grosor de las láminas, en studs
local REBUILD_DELAY = 0.1   -- agrupa varios cambios seguidos

-- Borra una línea para que ese bloque no se modifique.
local LIQUIDS = {
	WaterBlock = {BlockID = 19},
	LavaBlock = {BlockID = nil},
}

--==================================================
-- ESTADO
--==================================================

local folder = workspace:WaitForChild(TERRAIN_FOLDER_NAME)

local surfaceFolder = Instance.new("Folder")
surfaceFolder.Name = "LiquidSurfaces"
surfaceFolder.Parent = workspace

local gridOrigin = nil
local records = {} -- [pieza] = {key, liquid}
local liquids = {} -- [posición] = nombre del líquido
local solids = {}  -- [posición] = pieza opaca
local chunks = {}  -- [zona] = {cells, panels}
local dirty = {}   -- [zona] = momento del primer cambio

local DIRECTIONS = {
	{axis = "X", u = "Y", v = "Z", sign = 1, offset = Vector3.new(1, 0, 0)},
	{axis = "X", u = "Y", v = "Z", sign = -1, offset = Vector3.new(-1, 0, 0)},
	{axis = "Y", u = "X", v = "Z", sign = 1, offset = Vector3.new(0, 1, 0)},
	{axis = "Y", u = "X", v = "Z", sign = -1, offset = Vector3.new(0, -1, 0)},
	{axis = "Z", u = "X", v = "Y", sign = 1, offset = Vector3.new(0, 0, 1)},
	{axis = "Z", u = "X", v = "Y", sign = -1, offset = Vector3.new(0, 0, -1)},
}

--==================================================
-- UTILIDADES
--==================================================

local function makeVector(axis, d, u, v)
	if axis == "X" then
		return Vector3.new(d, u, v)
	elseif axis == "Y" then
		return Vector3.new(u, d, v)
	end

	return Vector3.new(u, v, d)
end

local function getGridKey(position)
	local relative = (position - gridOrigin) / BLOCK_SIZE

	return Vector3.new(
		math.round(relative.X),
		math.round(relative.Y),
		math.round(relative.Z)
	)
end

local function getChunkKey(key)
	return Vector3.new(
		math.floor(key.X / CHUNK_SIZE),
		math.floor(key.Y / CHUNK_SIZE),
		math.floor(key.Z / CHUNK_SIZE)
	)
end

local function getLiquidName(part)
	if LIQUIDS[part.Name] then
		return part.Name
	end

	local parent = part.Parent
	if parent and parent:IsA("Model") and LIQUIDS[parent.Name] then
		return parent.Name
	end

	local blockType = part:GetAttribute("BlockType")
	if blockType ~= nil and LIQUIDS[blockType] then
		return blockType
	end

	local blockId = part:GetAttribute("BlockID")
	if blockId ~= nil then
		for name, config in pairs(LIQUIDS) do
			if config.BlockID == blockId then
				return name
			end
		end
	end

	return nil
end

local function isFullBlock(part)
	local size = part.Size

	return part:IsA("Part")
		and part.Shape == Enum.PartType.Block
		and math.abs(size.X - BLOCK_SIZE) < 0.05
		and math.abs(size.Y - BLOCK_SIZE) < 0.05
		and math.abs(size.Z - BLOCK_SIZE) < 0.05
end

local function markDirty(key)
	local chunkKey = getChunkKey(key)

	if chunks[chunkKey] and not dirty[chunkKey] then
		dirty[chunkKey] = os.clock()
	end
end

local function markAround(key)
	markDirty(key)

	for _, direction in ipairs(DIRECTIONS) do
		markDirty(key + direction.offset)
	end
end

--==================================================
-- REGISTRO DE BLOQUES
--==================================================

local function register(part)
	if records[part] or not isFullBlock(part) then
		return
	end

	local liquid = getLiquidName(part)

	if not liquid and part.Transparency > 0 then
		return
	end

	gridOrigin = gridOrigin or part.Position

	local key = getGridKey(part.Position)
	records[part] = {key = key, liquid = liquid}

	if liquid then
		local chunkKey = getChunkKey(key)
		local chunk = chunks[chunkKey]

		if not chunk then
			chunk = {cells = {}, panels = {}}
			chunks[chunkKey] = chunk
		end

		chunk.cells[key] = part
		liquids[key] = liquid
	else
		solids[key] = part
	end

	markAround(key)
end

local function unregister(part)
	local record = records[part]
	if not record then
		return
	end

	local key = record.key
	records[part] = nil

	if record.liquid then
		part.LocalTransparencyModifier = 0

		local chunk = chunks[getChunkKey(key)]
		if chunk and chunk.cells[key] == part then
			chunk.cells[key] = nil
			liquids[key] = nil
		end
	elseif solids[key] == part then
		solids[key] = nil
	end

	markAround(key)
end

--==================================================
-- CREAR LA SUPERFICIE
--==================================================

local function createPanel(chunk, sample, direction, d, u, v, height, width)
	local axis = direction.axis
	local shift = 0.5 - THICKNESS / BLOCK_SIZE / 2

	local center = makeVector(
		axis,
		d + direction.sign * shift,
		u + (height - 1) / 2,
		v + (width - 1) / 2
	)

	local panel = Instance.new("Part")
	panel.Name = "LiquidSurface"
	panel.Anchored = true
	panel.CanCollide = false
	panel.CanQuery = false
	panel.CanTouch = false
	panel.CastShadow = false
	panel.TopSurface = Enum.SurfaceType.Smooth
	panel.BottomSurface = Enum.SurfaceType.Smooth
	panel.Material = sample.Material
	panel.MaterialVariant = sample.MaterialVariant
	panel.Color = sample.Color
	panel.Transparency = sample.Transparency
	panel.Reflectance = sample.Reflectance
	panel.Size = makeVector(
		axis,
		THICKNESS,
		height * BLOCK_SIZE,
		width * BLOCK_SIZE
	)
	panel.Position = gridOrigin + center * BLOCK_SIZE
	panel.Parent = surfaceFolder

	table.insert(chunk.panels, panel)
end

-- Une las caras contiguas de un mismo plano en rectángulos.
local function mergeFaces(chunk, sample, direction, d, baseU, baseV, mask)
	for u = 0, CHUNK_SIZE - 1 do
		for v = 0, CHUNK_SIZE - 1 do
			if mask[u * CHUNK_SIZE + v] then
				local width = 1
				while v + width < CHUNK_SIZE
					and mask[u * CHUNK_SIZE + v + width]
				do
					width += 1
				end

				local height = 1
				while u + height < CHUNK_SIZE do
					local complete = true

					for i = 0, width - 1 do
						if not mask[(u + height) * CHUNK_SIZE + v + i] then
							complete = false
							break
						end
					end

					if not complete then
						break
					end

					height += 1
				end

				for i = 0, height - 1 do
					for j = 0, width - 1 do
						mask[(u + i) * CHUNK_SIZE + v + j] = nil
					end
				end

				createPanel(
					chunk, sample, direction,
					d, baseU + u, baseV + v,
					height, width
				)
			end
		end
	end
end

local function rebuildChunk(chunkKey)
	local chunk = chunks[chunkKey]
	if not chunk then
		return
	end

	for _, panel in ipairs(chunk.panels) do
		panel:Destroy()
	end
	table.clear(chunk.panels)

	if next(chunk.cells) == nil then
		chunks[chunkKey] = nil
		return
	end

	local base = chunkKey * CHUNK_SIZE
	local samples = {}
	local masks = {}

	for key, part in pairs(chunk.cells) do
		local liquid = liquids[key]

		if not samples[liquid] then
			samples[liquid] = part
			masks[liquid] = {{}, {}, {}, {}, {}, {}}
		end

		-- Se oculta solo a la vista; Transparency no cambia.
		part.LocalTransparencyModifier = 1

		for index, direction in ipairs(DIRECTIONS) do
			local neighbor = key + direction.offset

			if liquids[neighbor] ~= liquid and not solids[neighbor] then
				local slices = masks[liquid][index]
				local d = key[direction.axis]
				local u = key[direction.u] - base[direction.u]
				local v = key[direction.v] - base[direction.v]

				slices[d] = slices[d] or {}
				slices[d][u * CHUNK_SIZE + v] = true
			end
		end
	end

	for liquid, sample in pairs(samples) do
		for index, direction in ipairs(DIRECTIONS) do
			for d, mask in pairs(masks[liquid][index]) do
				mergeFaces(
					chunk, sample, direction, d,
					base[direction.u], base[direction.v], mask
				)
			end
		end
	end
end

--==================================================
-- EVENTOS
--==================================================

folder.DescendantAdded:Connect(function(instance)
	if instance:IsA("BasePart") then
		register(instance)
	end
end)

folder.DescendantRemoving:Connect(function(instance)
	if instance:IsA("BasePart") then
		unregister(instance)
	end
end)

for index, instance in ipairs(folder:GetDescendants()) do
	if instance:IsA("BasePart") and instance:IsDescendantOf(folder) then
		register(instance)
	end

	if index % 2000 == 0 then
		task.wait()
	end
end

-- Como máximo una zona por frame, para evitar tirones.
RunService.Heartbeat:Connect(function()
	local now = os.clock()

	for chunkKey, changedAt in pairs(dirty) do
		if now - changedAt >= REBUILD_DELAY then
			dirty[chunkKey] = nil
			rebuildChunk(chunkKey)
			break
		end
	end
end)
