
-- PlacementController
-- StarterPlayer > StarterPlayerScripts

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Player = Players.LocalPlayer
local Mouse = Player:GetMouse()

local Config = require(
	ReplicatedStorage:WaitForChild("TerrainConfig")
)

local BlockDatabase = require(
	ReplicatedStorage:WaitForChild("BlockDatabase")
)

local Remotes = ReplicatedStorage:WaitForChild("TerrainRemotes")
local PlaceBlock = Remotes:WaitForChild("PlaceBlock")

local PLACE_COOLDOWN = Config.PLACE_COOLDOWN or 0.12

local TerrainFolder = workspace
	:WaitForChild("Terreno")
	:WaitForChild("Chunks")

local SpawnHouse = workspace:WaitForChild("SpawnHouse")

local LastPlace = 0

--==================================================
-- CARAS DE LOS BLOQUES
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
-- VALIDAR BLOQUE
--==================================================

local function getBlockInfo(blockID)
	if typeof(blockID) ~= "number" then
		return nil
	end

	return BlockDatabase.GetBlockByID(blockID)
end

--==================================================
-- HERRAMIENTA EQUIPADA
--==================================================

local function getEquippedBlockTool()
	local character = Player.Character

	if not character then
		warn("[COLOCACION] No existe Character.")
		return nil
	end

	for _, child in ipairs(character:GetChildren()) do
		if child:IsA("Tool") then
			local blockID = child:GetAttribute("BlockID")

			print(
				"[COLOCACION] Herramienta detectada:",
				child.Name,
				"ID:",
				blockID
			)

			if getBlockInfo(blockID) then
				return child
			end
		end
	end

	warn("[COLOCACION] No tienes una herramienta de bloque equipada.")
	return nil
end

--==================================================
-- COMPROBAR BLOQUE INTERACTIVO
--==================================================

local function isInteractableBlock(part)
	if not part then
		warn("[COLOCACION] Mouse.Target es nil.")
		return false
	end

	print(
		"[COLOCACION] Objetivo:",
		part:GetFullName()
	)

	if not part:IsA("BasePart") then
		warn("[COLOCACION] El objetivo no es un BasePart.")
		return false
	end

	local isTerrain = part:IsDescendantOf(TerrainFolder)
	local isHouse = part:IsDescendantOf(SpawnHouse)

	if not isTerrain and not isHouse then
		warn(
			"[COLOCACION] El objetivo no pertenece a Terreno ni SpawnHouse."
		)
		return false
	end

	local x = part:GetAttribute("BlockX")
	local y = part:GetAttribute("BlockY")
	local z = part:GetAttribute("BlockZ")

	if typeof(x) ~= "number"
		or typeof(y) ~= "number"
		or typeof(z) ~= "number" then

		warn("[COLOCACION] El objetivo no tiene coordenadas válidas.")
		return false
	end

	return true
end

--==================================================
-- OBTENER DIRECCIÓN DE LA CARA
--==================================================

local function getFaceOffset(part)
	local surface = Mouse.TargetSurface
	local localOffset = FaceOffsets[surface]

	if not localOffset then
		warn("[COLOCACION] No se pudo detectar la cara:", surface)
		return nil
	end

	-- Convertir la normal local de la pieza
	-- a una dirección del mundo.
	local worldOffset = part.CFrame:VectorToWorldSpace(localOffset)

	-- Ajustar a los ejes de la cuadrícula.
	local offset = Vector3.new(
		math.round(worldOffset.X),
		math.round(worldOffset.Y),
		math.round(worldOffset.Z)
	)

	-- Comprobar que sea una dirección válida.
	if math.abs(offset.X) + math.abs(offset.Y) + math.abs(offset.Z) ~= 1 then
		warn("[COLOCACION] Dirección de cara no válida:", offset)
		return nil
	end

	print(
		"[COLOCACION] Cara detectada:",
		surface.Name,
		"| Dirección mundial:",
		offset
	)

	return offset
end

--==================================================
-- COLOCAR BLOQUE
--==================================================

local function placeBlock()
	print("[COLOCACION] Ejecutando placeBlock.")

	local tool = getEquippedBlockTool()

	if not tool then
		return
	end

	if os.clock() - LastPlace < PLACE_COOLDOWN then
		warn("[COLOCACION] Cooldown activo.")
		return
	end

	local blockID = tool:GetAttribute("BlockID")
	local blockInfo = getBlockInfo(blockID)

	if not blockInfo then
		warn("[COLOCACION] ID inválido:", blockID)
		return
	end

	print(
		"[COLOCACION] Bloque seleccionado:",
		blockInfo.Name,
		"ID:",
		blockID
	)

	local target = Mouse.Target

	if not isInteractableBlock(target) then
		return
	end

	local x = target:GetAttribute("BlockX")
	local y = target:GetAttribute("BlockY")
	local z = target:GetAttribute("BlockZ")

	print("[COLOCACION] Coordenadas objetivo:", x, y, z)

	local offset = getFaceOffset(target)

	if not offset then
		return
	end

	local destinationX = x + offset.X
	local destinationY = y + offset.Y
	local destinationZ = z + offset.Z

	print(
		"[COLOCACION] Enviando al servidor:",
		destinationX,
		destinationY,
		destinationZ,
		blockID
	)

	LastPlace = os.clock()

	PlaceBlock:FireServer(
		destinationX,
		destinationY,
		destinationZ,
		blockID
	)
end

--==================================================
-- DETECTAR CLICK DERECHO
--==================================================

UserInputService.InputBegan:Connect(function(input, gameProcessed)
	if input.UserInputType == Enum.UserInputType.MouseButton2 then
		print(
			"[COLOCACION] Click derecho detectado. gameProcessed:",
			gameProcessed
		)

		if UserInputService:GetFocusedTextBox() then
			warn("[COLOCACION] Hay un cuadro de texto enfocado.")
			return
		end

		placeBlock()
	end
end)

print("[COLOCACION] Sistema de colocación iniciado.")
print("[COLOCACION] Terreno y SpawnHouse conectados.")
