
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local LightingEngine = require(
	ReplicatedStorage:WaitForChild("LightingEngine")
)

local BlockDatabase = require(
	ReplicatedStorage:WaitForChild("BlockDatabase")
)

local StoneID = BlockDatabase.GetBlockByName("Stone").ID
local GlassID = BlockDatabase.GetBlockByName("Glass").ID
local LeavesID = BlockDatabase.GetBlockByName("Leaves").ID

local blocks = {}

local function key(x, y, z)
	return x .. "_" .. y .. "_" .. z
end

local function getBlockID(x, y, z)
	return blocks[key(x, y, z)]
end

-- Techo de piedra.
for x = 0, 60 do
	for z = 0, 60 do
		blocks[key(x, 7, z)] = StoneID
	end
end

-- Ventana de cristal.
blocks[key(45, 7, 45)] = GlassID

-- Cubierta de hojas en otra zona.
for x = 65, 75 do
	for z = 65, 75 do
		blocks[key(x, 7, z)] = LeavesID
	end
end

local result = LightingEngine.ComputeSkyLight(
	0, 80,
	0, 10,
	0, 80,
	getBlockID
)

print("----- PRUEBA DE ILUMINACIÓN -----")

print("Piedra:", result:GetLight(30, 7, 30))
print("Sombra bajo piedra:", result:GetLight(30, 6, 30))

print("Cristal:", result:GetLight(45, 7, 45))
print("Luz bajo cristal:", result:GetLight(45, 6, 45))

print("Hojas:", result:GetLight(70, 7, 70))
print("Luz bajo hojas:", result:GetLight(70, 6, 70))

print("Exterior:", result:GetLight(30, 8, 30))

print("--------------------------------")
	