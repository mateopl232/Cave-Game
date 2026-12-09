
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

local LastPlace = 0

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
-- COMPROBAR BLOQUE DEL TERRENO
--==================================================

local function isTerrainBlock(part)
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

	if not part:IsDescendantOf(TerrainFolder) then
		warn("[COLOCACION] El objetivo no pertenece a Terreno/Chunks.")
		return false
	end

	if part:GetAttribute("BlockX") == nil
		or part:GetAttribute("BlockY") == nil
		or part:GetAttribute("BlockZ") == nil then

		warn("[COLOCACION] El objetivo no tiene coordenadas de bloque.")
		return false
	end

	return true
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

	if not isTerrainBlock(target) then
		return
	end

	local x = target:GetAttribute("BlockX")
	local y = target:GetAttribute("BlockY")
	local z = target:GetAttribute("BlockZ")

	print("[COLOCACION] Coordenadas objetivo:", x, y, z)

	local surface = Mouse.TargetSurface
	local offset = FaceOffsets[surface]

	if not offset then
		warn("[COLOCACION] No se pudo detectar la cara:", surface)
		return
	end

	print("[COLOCACION] Cara detectada:", surface.Name)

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

print("[COLOCACION] Controlador de diagnóstico iniciado.")
