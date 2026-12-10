
-- BlockDatabase
-- ReplicatedStorage

local BlockDatabase = {}

BlockDatabase.Blocks = {
	-- ID, nombre, fabricación, drops, transparencia y opacidad.

	{ID = 1, Name = "Grass", Crafting = "N", Droppable = "N", Transparent = false, LightOpacity = 15},
	{ID = 2, Name = "Stone", Crafting = "N", Droppable = "N", Transparent = false, LightOpacity = 15},
	{ID = 3, Name = "Planks", Crafting = "N", Droppable = "N", Transparent = false, LightOpacity = 15},
	{ID = 4, Name = "Dirt", Crafting = "N", Droppable = "N", Transparent = false, LightOpacity = 15},
	{ID = 5, Name = "Trunk", Crafting = "N", Droppable = "N", Transparent = false, LightOpacity = 15},
	{ID = 6, Name = "Sand", Crafting = "N", Droppable = "N", Transparent = false, LightOpacity = 15},
	{ID = 7, Name = "Gravel", Crafting = "N", Droppable = "N", Transparent = false, LightOpacity = 15},
	{ID = 8, Name = "Leaves", Crafting = "N", Droppable = "N", Transparent = true, LightOpacity = 1},
	{ID = 9, Name = "StoneMined", Crafting = "N", Droppable = "N", Transparent = false, LightOpacity = 15},
	{ID = 10, Name = "Glass", Crafting = "N", Droppable = "N", Transparent = true, LightOpacity = 0}
}

local ByID = {}
local ByName = {}

for _, block in ipairs(BlockDatabase.Blocks) do
	assert(type(block.ID) == "number", "ID inválido")
	assert(type(block.Name) == "string", "Name inválido")

	assert(
		block.Crafting == "Y" or block.Crafting == "N",
		"Crafting debe ser Y o N"
	)

	assert(
		block.Droppable == "Y" or block.Droppable == "N",
		"Droppable debe ser Y o N"
	)

	assert(
		type(block.Transparent) == "boolean",
		"Transparent debe ser true o false: " .. block.Name
	)

	assert(
		type(block.LightOpacity) == "number"
			and block.LightOpacity >= 0
			and block.LightOpacity <= 15
			and block.LightOpacity == math.floor(block.LightOpacity),
		"LightOpacity debe ser un entero entre 0 y 15: " .. block.Name
	)

	assert(not ByID[block.ID], "ID duplicado: " .. block.ID)
	assert(not ByName[block.Name], "Nombre duplicado: " .. block.Name)

	ByID[block.ID] = block
	ByName[block.Name] = block
end

function BlockDatabase.GetBlockByID(id)
	return ByID[id]
end

function BlockDatabase.GetBlockByName(name)
	return ByName[name]
end

function BlockDatabase.IsValidID(id)
	return ByID[id] ~= nil
end

function BlockDatabase.IsValidBlock(name)
	return ByName[name] ~= nil
end

function BlockDatabase.GetAllBlocks()
	return BlockDatabase.Blocks
end

-- Devuelve la opacidad de un bloque.
-- nil representa aire y permite el paso de luz.
function BlockDatabase.GetLightOpacityByID(id)
	local block = ByID[id]

	if not block then
		return 0
	end

	return block.LightOpacity
end

-- Indica si un bloque permite transmitir luz.
function BlockDatabase.IsTransparent(id)
	local block = ByID[id]

	if not block then
		return true
	end

	return block.Transparent
end

return BlockDatabase
