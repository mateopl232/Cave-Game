
-- BlockDatabase
-- ReplicatedStorage

local BlockDatabase = {}

BlockDatabase.Blocks = {
	-- Bloques originales

	{ID = 1, Name = "Grass", Image = "rbxassetid://82307589761850", Crafting = "N", Droppable = "N", Transparent = false, Transparency = 0, LightOpacity = 15, CanCollide = "YES"},
	{ID = 2, Name = "Stone", Image = "rbxassetid://135541241560941", Crafting = "N", Droppable = "N", Transparent = false, Transparency = 0, LightOpacity = 15, CanCollide = "YES"},
	{ID = 3, Name = "Planks", Image = "rbxassetid://113556513752274", Crafting = "N", Droppable = "N", Transparent = false, Transparency = 0, LightOpacity = 15, CanCollide = "YES"},
	{ID = 4, Name = "Dirt", Image = "rbxassetid://87299522312063", Crafting = "N", Droppable = "N", Transparent = false, Transparency = 0, LightOpacity = 15, CanCollide = "YES"},
	{ID = 5, Name = "Trunk", Image = "rbxassetid://118109839027170", Crafting = "N", Droppable = "N", Transparent = false, Transparency = 0, LightOpacity = 15, CanCollide = "YES"},
	{ID = 6, Name = "Sand", Image = "rbxassetid://99601077978641", Crafting = "N", Droppable = "N", Transparent = false, Transparency = 0, LightOpacity = 15, CanCollide = "YES"},
	{ID = 7, Name = "Gravel", Image = "rbxassetid://125354145750607", Crafting = "N", Droppable = "N", Transparent = false, Transparency = 0, LightOpacity = 15, CanCollide = "YES"},
	{ID = 8, Name = "Leaves", Image = "rbxassetid://109231412794143", Crafting = "N", Droppable = "N", Transparent = true, Transparency = 0, LightOpacity = 1, CanCollide = "YES"},
	{ID = 9, Name = "StoneMined", Image = "rbxassetid://78117663214082", Crafting = "N", Droppable = "N", Transparent = false, Transparency = 0, LightOpacity = 15, CanCollide = "YES"},
	{ID = 10, Name = "Glass", Image = "rbxassetid://114945740458367", Crafting = "N", Droppable = "N", Transparent = true, Transparency = 0.45, LightOpacity = 0, CanCollide = "YES"},

	-- Nuevos bloques V0.1.5

	{ID = 11, Name = "Bricks", Image = "rbxassetid://74606378789419", Crafting = "N", Droppable = "N", Transparent = false, Transparency = 0, LightOpacity = 15, CanCollide = "YES"},
	{ID = 12, Name = "Sapling", Image = "rbxassetid://105256897142770", Crafting = "N", Droppable = "N", Transparent = true, Transparency = 0, LightOpacity = 0, CanCollide = "NO"},
	{ID = 13, Name = "LayerSnow", Image = "rbxassetid://113929175739061", Crafting = "N", Droppable = "N", Transparent = false, Transparency = 0, LightOpacity = 15, CanCollide = "NO"},
	{ID = 14, Name = "Snow", Image = "rbxassetid://83158533683732", Crafting = "N", Droppable = "N", Transparent = false, Transparency = 0, LightOpacity = 15, CanCollide = "YES"},
	{ID = 15, Name = "LightBlock", Image = "rbxassetid://101818278645661", Crafting = "N", Droppable = "N", Transparent = false, Transparency = 0, LightOpacity = 0, CanCollide = "YES"},
	{ID = 16, Name = "Rose", Image = "rbxassetid://110155085704138", Crafting = "N", Droppable = "N", Transparent = true, Transparency = 0, LightOpacity = 0, CanCollide = "NO"},
	{ID = 17, Name = "Dandelion", Image = "rbxassetid://102589318933154", Crafting = "N", Droppable = "N", Transparent = true, Transparency = 0, LightOpacity = 0, CanCollide = "NO"},

	-- Nuevos bloques V0.1.6

	{ID = 18, Name = "Torch", Image = "rbxassetid://115113480784504", Crafting = "N", Droppable = "N", Transparent = true, Transparency = 0, LightOpacity = 0, CanCollide = "NO"},
	{ID = 19, Name = "WaterBlock", Image = "rbxassetid://107708703894088", Crafting = "N", Droppable = "N", Transparent = true, Transparency = 0.2, LightOpacity = 0, CanCollide = "NO"},
	{ID = 20, Name = "LavaBlock", Image = "rbxassetid://78742565641172", Crafting = "N", Droppable = "N", Transparent = true, Transparency = 0, LightOpacity = 0, CanCollide = "NO"}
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
		type(block.Transparency) == "number"
			and block.Transparency >= 0
			and block.Transparency <= 1,
		"Transparency debe ser un número entre 0 y 1: " .. block.Name
	)

	assert(
		type(block.LightOpacity) == "number"
			and block.LightOpacity >= 0
			and block.LightOpacity <= 15
			and block.LightOpacity == math.floor(block.LightOpacity),
		"LightOpacity debe ser un entero entre 0 y 15: " .. block.Name
	)

	assert(
		block.CanCollide == "YES" or block.CanCollide == "NO",
		"CanCollide debe ser YES o NO: " .. block.Name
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
