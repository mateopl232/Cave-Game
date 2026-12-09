
-- BlockDatabase
-- ReplicatedStorage

local BlockDatabase = {}


BlockDatabase.Blocks = {
-- ejemplo de creacion de bloque
-- {ID = 0, Name = "Air", Crafting = "N", Droppable = "N"},
	{ID = 1, Name = "Grass", Crafting = "N", Droppable = "N"},
	{ID = 2, Name = "Stone", Crafting = "N", Droppable = "N"},
	{ID = 3, Name = "Planks", Crafting = "N", Droppable = "N"},
	{ID = 4, Name = "Dirt", Crafting = "N", Droppable = "N"},
	{ID = 5, Name = "Trunk", Crafting = "N", Droppable = "N"},
	{ID = 6, Name = "Sand", Crafting = "N", Droppable = "N"},
	{ID = 7, Name = "Gravel", Crafting = "N", Droppable = "N"},
	{ID = 8, Name = "Leaves", Crafting = "N", Droppable = "N"},
	{ID = 9, Name = "StoneMined", Crafting = "N", Droppable = "N"}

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

return BlockDatabase
