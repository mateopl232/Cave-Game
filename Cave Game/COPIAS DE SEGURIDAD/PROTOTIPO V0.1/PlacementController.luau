
-- PlacementController
-- StarterPlayer > StarterPlayerScripts

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Player = Players.LocalPlayer
local Mouse = Player:GetMouse()

--==================================================
-- REMOTES
--==================================================

local Remotes = ReplicatedStorage:WaitForChild("TerrainRemotes")

local PlaceBlock = Remotes:WaitForChild("PlaceBlock")

--==================================================
-- CONFIGURACIÓN
--==================================================

local Config = require(
	ReplicatedStorage:WaitForChild("TerrainConfig")
)

local PLACE_COOLDOWN = Config.PLACE_COOLDOWN

local BlockTools = {
	Grass = true,
	Stone = true,
	Planks = true
}

--==================================================
-- CARPETA DEL TERRENO
--==================================================

local TerrainFolder = workspace:WaitForChild("Terreno")
	:WaitForChild("Chunks")

--==================================================
-- ESTADO
--==================================================

local LastPlace = 0

--==================================================
-- DESPLAZAMIENTO DE LAS CARAS
--==================================================

local FaceOffsets = {
	[Enum.NormalId.Top] = Vector3.new(0, 1, 0),
	[Enum.NormalId.Bottom] = Vector3.new(0, -1, 0),

	[Enum.NormalId.Right] = Vector3.new(1, 0, 0),
	[Enum.NormalId.Left] = Vector3.new(-1, 0, 0),

	[Enum.NormalId.Front] = Vector3.new(0, 0, -1),
	[Enum.NormalId.Back] = Vector3.new(0, 0, 1)
}

--==================================================
-- OBTENER HERRAMIENTA EQUIPADA
--==================================================

local function getEquippedBlockTool()
	local character = Player.Character

	if not character then
		return nil
	end

	for _, child in ipairs(character:GetChildren()) do
		if child:IsA("Tool") and BlockTools[child.Name] then
			return child
		end
	end

	return nil
end

--==================================================
-- COMPROBAR BLOQUE
--==================================================

local function isTerrainBlock(part)
	return part ~= nil
		and part:IsA("BasePart")
		and part:IsDescendantOf(TerrainFolder)
		and part:GetAttribute("BlockX") ~= nil
		and part:GetAttribute("BlockY") ~= nil
		and part:GetAttribute("BlockZ") ~= nil
end

--==================================================
-- COLOCAR BLOQUE
--==================================================

local function placeBlock()
	local tool = getEquippedBlockTool()

	if not tool then
		return
	end

	if os.clock() - LastPlace < PLACE_COOLDOWN then
		return
	end

	local target = Mouse.Target

	if not isTerrainBlock(target) then
		return
	end

	local x = target:GetAttribute("BlockX")
	local y = target:GetAttribute("BlockY")
	local z = target:GetAttribute("BlockZ")

	if typeof(x) ~= "number"
		or typeof(y) ~= "number"
		or typeof(z) ~= "number" then
		return
	end

	local offset = FaceOffsets[Mouse.TargetSurface]

	if not offset then
		return
	end

	local destinationX = x + offset.X
	local destinationY = y + offset.Y
	local destinationZ = z + offset.Z

	LastPlace = os.clock()

	PlaceBlock:FireServer(
		destinationX,
		destinationY,
		destinationZ,
		tool.Name
	)
end

--==================================================
-- CLICK DERECHO
--==================================================

UserInputService.InputBegan:Connect(function(input, gameProcessed)
	if gameProcessed then
		return
	end

	if input.UserInputType == Enum.UserInputType.MouseButton2 then
		placeBlock()
	end
end)

print("[PlacementController] Colocación con click derecho iniciada.")
