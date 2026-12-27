
-- AudioDatabase
-- ReplicatedStorage

local AudioDatabase = {}

-- Sonidos heredados del antiguo IDList.
-- Cada bloque utiliza el mismo sonido para caminar, colocar y romper.

local SOUNDS = {

	-- Naturaleza y vegetación
	Grass = {
		ID = "rbxassetid://9114034817",
		Volume = 0.6,
		Speed = 1.0
	},

	LeafyGrass = {
		ID = "rbxassetid://3098847639",
		Volume = 0.6,
		Speed = 1.0
	},

	Leaves = {
		ID = "rbxassetid://3098847639",
		Volume = 0.6,
		Speed = 1.0
	},

	Sapling = {
		ID = "rbxassetid://3098847639",
		Volume = 0.6,
		Speed = 1.0
	},

	Rose = {
		ID = "rbxassetid://3098847639",
		Volume = 0.6,
		Speed = 1.0
	},

	Dandelion = {
		ID = "rbxassetid://3098847639",
		Volume = 0.6,
		Speed = 1.0
	},

	-- Tierra y arena
	Dirt = {
		ID = "rbxassetid://9064714296",
		Volume = 0.6,
		Speed = 1.0
	},

	Ground = {
		ID = "rbxassetid://9064714296",
		Volume = 0.6,
		Speed = 1.0
	},

	Mud = {
		ID = "rbxassetid://6441160246",
		Volume = 0.6,
		Speed = 1.0
	},

	Sand = {
		ID = "rbxassetid://9083846829",
		Volume = 0.4,
		Speed = 1.0
	},

	Salt = {
		ID = "rbxassetid://9083846829",
		Volume = 0.4,
		Speed = 1.0
	},

	Limestone = {
		ID = "rbxassetid://9083846829",
		Volume = 0.6,
		Speed = 1.0
	},

	-- Piedra y minerales
	Stone = {
		ID = "rbxassetid://277067660",
		Volume = 0.6,
		Speed = 1.0
	},

	StoneMined = {
		ID = "rbxassetid://9118691236",
		Volume = 0.6,
		Speed = 1.0
	},

	Rock = {
		ID = "rbxassetid://277067660",
		Volume = 0.6,
		Speed = 1.0
	},

	Gravel = {
		ID = "rbxassetid://178190837",
		Volume = 0.6,
		Speed = 1.0
	},

	Basalt = {
		ID = "rbxassetid://3190903775",
		Volume = 0.6,
		Speed = 1.0
	},

	CrackedLava = {
		ID = "rbxassetid://3190903775",
		Volume = 0.6,
		Speed = 1.0
	},

	Granite = {
		ID = "rbxassetid://178054124",
		Volume = 0.6,
		Speed = 1.0
	},

	Slate = {
		ID = "rbxassetid://178054124",
		Volume = 0.6,
		Speed = 1.0
	},

	-- Madera
	Trunk = {
		ID = "rbxassetid://3199270096",
		Volume = 0.6,
		Speed = 1.0
	},

	Wood = {
		ID = "rbxassetid://3199270096",
		Volume = 0.6,
		Speed = 1.0
	},

	Planks = {
		ID = "rbxassetid://211987063",
		Volume = 0.6,
		Speed = 1.0
	},

	WoodPlanks = {
		ID = "rbxassetid://211987063",
		Volume = 0.6,
		Speed = 1.0
	},

	-- Nieve y hielo
	Snow = {
		ID = "rbxassetid://128551000876862",
		Volume = 0.2,
		Speed = 1.0
	},

	LayerSnow = {
		ID = "rbxassetid://128551000876862",
		Volume = 0.2,
		Speed = 1.0
	},

	Ice = {
		ID = "rbxassetid://9120609785",
		Volume = 0.4,
		Speed = 1.0
	},

	Glacier = {
		ID = "rbxassetid://7047108275",
		Volume = 0.4,
		Speed = 1.0
	},

	-- Construcción y materiales artificiales
	Glass = {
		ID = "rbxassetid://178190837",
		Volume = 0.6,
		Speed = 1.0
	},

	Brick = {
		ID = "rbxassetid://178190837",
		Volume = 0.6,
		Speed = 1.0
	},

	Bricks = {
		ID = "rbxassetid://178190837",
		Volume = 0.6,
		Speed = 1.0
	},

	Cobblestone = {
		ID = "rbxassetid://178190837",
		Volume = 0.6,
		Speed = 1.0
	},

	Marble = {
		ID = "rbxassetid://178190837",
		Volume = 0.6,
		Speed = 1.0
	},

	Pebble = {
		ID = "rbxassetid://178190837",
		Volume = 0.6,
		Speed = 1.0
	},

	Fabric = {
		ID = "rbxassetid://9083849830",
		Volume = 0.4,
		Speed = 1.0
	},

	-- Metal
	Metal = {
		ID = "rbxassetid://177940974",
		Volume = 0.6,
		Speed = 1.0
	},

	CorrodedMetal = {
		ID = "rbxassetid://177940974",
		Volume = 0.6,
		Speed = 1.0
	},

	DiamondPlate = {
		ID = "rbxassetid://177940974",
		Volume = 0.6,
		Speed = 1.0
	},

	Neon = {
		ID = "rbxassetid://177940974",
		Volume = 0.6,
		Speed = 1.0
	},

	LightBlock = {
		ID = "rbxassetid://177940974",
		Volume = 0.6,
		Speed = 1.0
	},

	-- Otros materiales
	Asphalt = {
		ID = "rbxassetid://277067660",
		Volume = 0.6,
		Speed = 1.0
	},

	Pavement = {
		ID = "rbxassetid://277067660",
		Volume = 0.6,
		Speed = 1.0
	},

	Concrete = {
		ID = "rbxassetid://277067660",
		Volume = 0.6,
		Speed = 1.0
	},

	Plastic = {
		ID = "rbxassetid://4416041299",
		Volume = 0.6,
		Speed = 1.4
	},

	SmoothPlastic = {
		ID = "rbxassetid://178190837",
		Volume = 0.6,
		Speed = 1.0
	},

	Foil = {
		ID = "rbxassetid://178190837",
		Volume = 0.6,
		Speed = 1.0
	},

	Forcefield = {
		ID = "rbxassetid://329997777",
		Volume = 0.6,
		Speed = 1.0
	},

	Air = {
		ID = "rbxassetid://329997777",
		Volume = 0,
		Speed = 1.0
	},

	Sandstone = {
		ID = "rbxassetid://3190903775",
		Volume = 0.6,
		Speed = 0.75
	},
	
	WaterBlock = {
		ID = "rbxassetid://9120609652",
		Volume = 0.6,
		Speed = 0.75
	},
	
	LavaBlock = {
		ID = "rbxassetid://9095809158",
		Volume = 0.6,
		Speed = 0.75
	}
}

-- Sonido de respaldo para bloques sin asignación.
local DEFAULT_SOUND = {
	ID = "rbxassetid://178190837",
	Volume = 0.6,
	Speed = 1.0
}

function AudioDatabase.GetSound(blockName)
	return SOUNDS[blockName] or DEFAULT_SOUND
end

function AudioDatabase.GetSoundByID(blockID, BlockDatabase)
	local blockInfo = BlockDatabase.GetBlockByID(blockID)

	if not blockInfo then
		return DEFAULT_SOUND
	end

	return AudioDatabase.GetSound(blockInfo.Name)
end

return AudioDatabase
