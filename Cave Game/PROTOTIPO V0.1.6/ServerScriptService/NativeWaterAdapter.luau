
-- NativeWaterAdapter
-- ServerScriptService

local Terrain = workspace.Terrain

local NativeWaterAdapter = {}

local BLOCK_SIZE = 4

-- Convierte las coordenadas de la cuadrícula de Cave Game
-- a la posición central del vóxel de Roblox Terrain.
local function getWorldPosition(x, y, z, origin)
	return Vector3.new(
		origin.X + x * BLOCK_SIZE + BLOCK_SIZE / 2,
		origin.Y + y * BLOCK_SIZE + BLOCK_SIZE / 2,
		origin.Z + z * BLOCK_SIZE + BLOCK_SIZE / 2
	)
end

-- Coloca un vóxel de agua nativa.
function NativeWaterAdapter.AddWater(x, y, z, origin)
	local position = getWorldPosition(x, y, z, origin)

	Terrain:FillBlock(
		CFrame.new(position),
		Vector3.new(BLOCK_SIZE, BLOCK_SIZE, BLOCK_SIZE),
		Enum.Material.Water
	)
end

-- Elimina el agua nativa de una posición.
function NativeWaterAdapter.RemoveWater(x, y, z, origin)
	local position = getWorldPosition(x, y, z, origin)

	Terrain:FillBlock(
		CFrame.new(position),
		Vector3.new(BLOCK_SIZE, BLOCK_SIZE, BLOCK_SIZE),
		Enum.Material.Air
	)
end

-- Elimina todos los vóxeles de agua de una lista de coordenadas.
function NativeWaterAdapter.RemoveWaterBatch(positions, origin)
	for _, position in ipairs(positions) do
		NativeWaterAdapter.RemoveWater(
			position.x,
			position.y,
			position.z,
			origin
		)
	end
end

return NativeWaterAdapter
