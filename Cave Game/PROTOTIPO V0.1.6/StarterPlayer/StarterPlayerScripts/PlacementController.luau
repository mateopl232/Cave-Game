-- PlacementController
-- StarterPlayer > StarterPlayerScripts

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")

local Player = Players.LocalPlayer
local Mouse = Player:GetMouse()

--==================================================
-- MÓDULOS
--==================================================

local Config = require(
	ReplicatedStorage:WaitForChild("TerrainConfig")
)

local BlockDatabase = require(
	ReplicatedStorage:WaitForChild("BlockDatabase")
)

--==================================================
-- REMOTES
--==================================================

local Remotes = ReplicatedStorage:WaitForChild("TerrainRemotes")
local PlaceBlock = Remotes:WaitForChild("PlaceBlock")

--==================================================
-- CONFIGURACIÓN
--==================================================

local PLACE_COOLDOWN = Config.PLACE_COOLDOWN or 0.12
local ATTRIBUTE_WAIT_TIME = 1

local BLOCK_SIZE = Config.BLOCK_SIZE or 4

local MAX_INTERACTION_BLOCKS = 5
local MAX_INTERACTION_DISTANCE = BLOCK_SIZE * MAX_INTERACTION_BLOCKS

local WHITE = Color3.fromRGB(255, 255, 255)
local PREVIEW_TRANSPARENCY = 0.5

local TerrainFolder = workspace
	:WaitForChild("Terreno")
	:WaitForChild("Chunks")

local SpawnHouse = workspace:WaitForChild("SpawnHouse")

local Templates = ReplicatedStorage:WaitForChild("Bloques")

local LastPlace = 0

-- CursorController activa este atributo mientras la Backpack está abierta.
local function isBackpackOpen()
	return Player:GetAttribute("CursorUnlocked") == true
end

--==================================================
-- PLANTILLAS AUTOMÁTICAS
--==================================================

local BlockTemplates = {}

for _, blockInfo in ipairs(BlockDatabase.GetAllBlocks()) do
	local template = Templates:WaitForChild(blockInfo.Name)

	assert(
		template:IsA("BasePart"),
		blockInfo.Name .. " debe ser una BasePart."
	)

	BlockTemplates[blockInfo.ID] = template
end

local function getBlockTemplate(blockID)
	return BlockTemplates[blockID]
end

local function getBlockInfo(blockID)
	return BlockDatabase.GetBlockByID(blockID)
end

--==================================================
-- ANTORCHA
--==================================================

local TorchInfo = BlockDatabase.GetBlockByName("Torch")
local TorchID = TorchInfo and TorchInfo.ID

if not TorchID then
	warn("[COLOCACION] No se encontró Torch en BlockDatabase.")
end

--==================================================
-- ESTADO DEL PREVISUALIZADOR
--==================================================

local PreviewPart = nil
local PreviewTool = nil
local PreviewBlockID = nil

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

local function getBlockInfoByID(blockID)
	if typeof(blockID) ~= "number" then
		return nil
	end

	return getBlockInfo(blockID)
end

--==================================================
-- IDENTIFICAR ANTORCHAS
--==================================================

local function isTorchBlock(blockID)
	return blockID == TorchID
end

-- La antorcha conserva su ID.
-- La orientación se determina mediante la cara de colocación.
local function resolvePlacementBlockID(blockID, face)
	if not isTorchBlock(blockID) then
		return blockID
	end

	if face == "Top"
		or face == "Right"
		or face == "Left"
		or face == "Front"
		or face == "Back" then

		return TorchID
	end

	-- Bottom y cualquier cara inválida quedan prohibidas.
	return nil
end

--==================================================
-- PERSONAJE
--==================================================

local function getRootPart()
	local character = Player.Character

	if not character then
		return nil
	end

	return character:FindFirstChild("HumanoidRootPart")
end

--==================================================
-- COMPROBAR DISTANCIA
--==================================================

local function isWithinInteractionRange(part)
	local rootPart = getRootPart()

	if not rootPart or not part then
		return false
	end

	return (rootPart.Position - part.Position).Magnitude
		<= MAX_INTERACTION_DISTANCE
end

--==================================================
-- HERRAMIENTA EQUIPADA
--==================================================

local function getEquippedBlockTool()
	local character = Player.Character

	if not character then
		return nil
	end

	for _, child in ipairs(character:GetChildren()) do
		if child:IsA("Tool") then
			local blockID = child:GetAttribute("BlockID")

			if getBlockInfoByID(blockID) then
				return child
			end
		end
	end

	return nil
end

--==================================================
-- COMPROBAR BLOQUE INTERACTIVO
--==================================================

local function isInteractableBlock(part)
	if not part or not part:IsA("BasePart") then
		return false
	end

	local isTerrain = part:IsDescendantOf(TerrainFolder)
	local isHouse = part:IsDescendantOf(SpawnHouse)

	return isTerrain or isHouse
end

--==================================================
-- ESPERAR COORDENADAS DEL BLOQUE
--==================================================

local function getBlockCoordinates(part)
	local startTime = os.clock()

	while os.clock() - startTime < ATTRIBUTE_WAIT_TIME do
		if not part.Parent then
			return nil
		end

		local x = part:GetAttribute("BlockX")
		local y = part:GetAttribute("BlockY")
		local z = part:GetAttribute("BlockZ")

		if typeof(x) == "number"
			and typeof(y) == "number"
			and typeof(z) == "number" then

			return x, y, z
		end

		task.wait(0.03)
	end

	warn(
		"[COLOCACION] No se recibieron las coordenadas:",
		part:GetFullName()
	)

	return nil
end

--==================================================
-- DIRECCIÓN DE LA CARA
--==================================================

local function getFaceOffset(part, surface)
	local localOffset = FaceOffsets[surface]

	if not localOffset then
		return nil
	end

	local worldOffset = part.CFrame:VectorToWorldSpace(localOffset)

	local offset = Vector3.new(
		math.round(worldOffset.X),
		math.round(worldOffset.Y),
		math.round(worldOffset.Z)
	)

	if math.abs(offset.X)
		+ math.abs(offset.Y)
		+ math.abs(offset.Z) ~= 1 then

		return nil
	end

	return offset
end

--==================================================
-- CONVERTIR LA DIRECCIÓN EN NOMBRE DE CARA
--==================================================

-- Se usa la dirección en el mundo (no la cara local de la pieza),
-- así el resultado es correcto aunque el bloque esté rotado.
local function getFaceNameFromOffset(offset)
	if offset.X == 1 then
		return "Right"
	elseif offset.X == -1 then
		return "Left"
	elseif offset.Y == 1 then
		return "Top"
	elseif offset.Y == -1 then
		return "Bottom"
	elseif offset.Z == 1 then
		return "Back"
	elseif offset.Z == -1 then
		return "Front"
	end

	return nil
end

--==================================================
-- CONVERTIR COORDENADAS A POSICIÓN MUNDIAL
--==================================================

local function getWorldPosition(x, y, z)
	return Vector3.new(
		-Config.WORLD_SIZE / 2
			+ x * BLOCK_SIZE
			+ BLOCK_SIZE / 2,

		Config.BASE_HEIGHT
			+ y * BLOCK_SIZE
			+ BLOCK_SIZE / 2,

		-Config.WORLD_SIZE / 2
			+ z * BLOCK_SIZE
			+ BLOCK_SIZE / 2
	)
end

--==================================================
-- POSICIONAR ANTORCHA EN PAREDES
--==================================================

local function getTorchCFrame(position, face, template)
	local originalRotation = template.CFrame - template.Position

	-- Dirección hacia la que debe inclinarse la antorcha.
	local faceNormals = {
		Right = Vector3.new(1, 0, 0),
		Left = Vector3.new(-1, 0, 0),
		Front = Vector3.new(0, 0, -1),
		Back = Vector3.new(0, 0, 1)
	}

	local rotation = originalRotation

	if face ~= "Top" then
		local normal = faceNormals[face]

		if not normal then
			return CFrame.new(position) * originalRotation
		end

		local targetUp = (Vector3.new(0, 1, 0) + normal).Unit
		local originalUp = originalRotation.UpVector

		local dot = math.clamp(originalUp:Dot(targetUp), -1, 1)

		if dot < 0.9999 then
			local axis = originalUp:Cross(targetUp).Unit
			local angle = math.acos(dot)

			rotation = CFrame.fromAxisAngle(axis, angle) * originalRotation
		end
	end

	-- Centro de la antorcha.
	local torchCFrame = CFrame.new(position) * rotation

	if face == "Top" then
		return torchCFrame
	end

	-- Desplazamiento hacia la pared.
	local normal = faceNormals[face]

	local halfDepth =
		math.abs(normal:Dot(torchCFrame.RightVector)) * template.Size.X / 2
		+ math.abs(normal:Dot(torchCFrame.UpVector)) * template.Size.Y / 2
		+ math.abs(normal:Dot(torchCFrame.LookVector)) * template.Size.Z / 2

	-- La antorcha se acerca a la superficie de contacto.
	local wallOffset = normal * (BLOCK_SIZE / 2 - halfDepth)

	return torchCFrame + wallOffset
end

--==================================================
-- CONFIGURAR PREVISUALIZACIÓN
--==================================================

local function configurePreview(part)
	part.Anchored = true

	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false

	part.Color = WHITE
	part.Transparency = PREVIEW_TRANSPARENCY

	part.LocalTransparencyModifier = 0

	if part:IsA("UnionOperation") then
		part.UsePartColor = true
	end

	for _, descendant in ipairs(part:GetDescendants()) do
		-- Eliminar cualquier script heredado.
		if descendant:IsA("Script")
			or descendant:IsA("LocalScript") then

			descendant:Destroy()

			-- La previsualización de la antorcha no debe iluminar
			-- ni mostrar fuego o partículas.
		elseif descendant:IsA("Light")
			or descendant:IsA("Fire")
			or descendant:IsA("Smoke")
			or descendant:IsA("Sparkles")
			or descendant:IsA("ParticleEmitter") then

			descendant:Destroy()

		elseif descendant:IsA("BasePart") then
			descendant.Anchored = true
			descendant.CanCollide = false
			descendant.CanTouch = false
			descendant.CanQuery = false
			descendant.Transparency = PREVIEW_TRANSPARENCY
		end
	end
end

--==================================================
-- ELIMINAR PREVISUALIZACIÓN
--==================================================

local function destroyPreview()
	if PreviewPart then
		PreviewPart:Destroy()
	end

	PreviewPart = nil
	PreviewTool = nil
	PreviewBlockID = nil
end

--==================================================
-- OCULTAR PREVISUALIZACIÓN
--==================================================

local function hidePreview()
	if PreviewPart then
		PreviewPart.LocalTransparencyModifier = 1

		for _, descendant in ipairs(PreviewPart:GetDescendants()) do
			if descendant:IsA("BasePart") then
				descendant.LocalTransparencyModifier = 1
			end
		end
	end
end

local function showPreview()
	if PreviewPart then
		PreviewPart.LocalTransparencyModifier = 0

		for _, descendant in ipairs(PreviewPart:GetDescendants()) do
			if descendant:IsA("BasePart") then
				descendant.LocalTransparencyModifier = 0
			end
		end
	end
end

--==================================================
-- CREAR PREVISUALIZACIÓN
--==================================================

-- blockID es el ID que se va a mostrar.
local function createPreview(tool, blockID)
	destroyPreview()

	local template = getBlockTemplate(blockID)

	if not template then
		warn("[COLOCACION] No existe plantilla para ID:", blockID)
		return
	end

	local preview = template:Clone()

	configurePreview(preview)

	preview.Name = "BlockPlacementPreview"
	preview.Parent = workspace

	PreviewPart = preview
	PreviewTool = tool
	PreviewBlockID = blockID

	print(
		"[COLOCACION] Previsualización creada:",
		template.Name
	)
end

--==================================================
-- ACTUALIZAR PREVISUALIZACIÓN
--==================================================

local function updatePreview()
	if isBackpackOpen() then
		hidePreview()
		return
	end

	local tool = getEquippedBlockTool()

	if not tool then
		destroyPreview()
		return
	end

	local blockID = tool:GetAttribute("BlockID")

	local target = Mouse.Target

	if not isInteractableBlock(target) then
		hidePreview()
		return
	end

	if not isWithinInteractionRange(target) then
		hidePreview()
		return
	end

	-- En el render no esperamos a que lleguen atributos.
	local x = target:GetAttribute("BlockX")
	local y = target:GetAttribute("BlockY")
	local z = target:GetAttribute("BlockZ")

	if typeof(x) ~= "number"
		or typeof(y) ~= "number"
		or typeof(z) ~= "number" then

		hidePreview()
		return
	end

	local offset = getFaceOffset(target, Mouse.TargetSurface)

	if not offset then
		hidePreview()
		return
	end

	-- Las antorchas no pueden colocarse en techos.
	if isTorchBlock(blockID) and offset.Y == -1 then
		hidePreview()
		return
	end

	local face = getFaceNameFromOffset(offset)

	if not face then
		hidePreview()
		return
	end

	local previewID = resolvePlacementBlockID(blockID, face)

	if not previewID then
		hidePreview()
		return
	end

	if tool ~= PreviewTool
		or previewID ~= PreviewBlockID
		or not PreviewPart then

		createPreview(tool, previewID)
	end

	if not PreviewPart then
		return
	end

	local destinationX = x + offset.X
	local destinationY = y + offset.Y
	local destinationZ = z + offset.Z

	local position = getWorldPosition(
		destinationX,
		destinationY,
		destinationZ
	)

	--==================================================
	-- ORIENTACIÓN Y POSICIÓN DE ANTORCHA
	--==================================================

	local template = getBlockTemplate(previewID)
	local rotation = template.CFrame - template.Position

	local finalCFrame = CFrame.new(position) * rotation

	if isTorchBlock(blockID) then

		-- Desplazamiento hacia la superficie de apoyo.
		local WALL_OFFSET = 0.5

		if face ~= "Top" then

			local wallNormal = Vector3.new(
				offset.X,
				0,
				offset.Z
			)

			finalCFrame = finalCFrame
				+ wallNormal * (BLOCK_SIZE / 2 - WALL_OFFSET)
		end
	end

	PreviewPart.CFrame = finalCFrame

	showPreview()
end

--==================================================
-- COLOCAR BLOQUE
--==================================================

local function placeBlock()
	if isBackpackOpen() then
		return
	end

	local currentTime = os.clock()

	local tool = getEquippedBlockTool()

	if not tool then
		return
	end

	local blockID = tool:GetAttribute("BlockID")
	local blockInfo = getBlockInfoByID(blockID)

	if not blockInfo then
		warn("[COLOCACION] ID de bloque inválido:", blockID)
		return
	end

	local target = Mouse.Target
	local surface = Mouse.TargetSurface

	if not isInteractableBlock(target) then
		return
	end

	if not isWithinInteractionRange(target) then
		return
	end

	local x, y, z = getBlockCoordinates(target)

	if not x then
		return
	end

	-- Volver a comprobar tras la posible espera de atributos.
	if isBackpackOpen()
		or not isInteractableBlock(target)
		or not isWithinInteractionRange(target) then

		return
	end

	local offset = getFaceOffset(target, surface)

	if not offset then
		return
	end

	-- Las antorchas no pueden colocarse en techos.
	if isTorchBlock(blockID) and offset.Y == -1 then
		return
	end

	local face = getFaceNameFromOffset(offset)

	if not face then
		return
	end

	local placeID = resolvePlacementBlockID(blockID, face)

	if not placeID then
		warn("[COLOCACION] No se pudo determinar el bloque a colocar.")
		return
	end

	local destinationX = x + offset.X
	local destinationY = y + offset.Y
	local destinationZ = z + offset.Z

	local placeInfo = getBlockInfoByID(placeID)

	print(
		"[COLOCACION] Colocando:",
		placeInfo and placeInfo.Name or blockInfo.Name,
		"| Cara:",
		face,
		"| Coordenadas:",
		destinationX,
		destinationY,
		destinationZ
	)

	LastPlace = os.clock()

	PlaceBlock:FireServer(
		destinationX,
		destinationY,
		destinationZ,
		placeID,
		face
	)
end

--==================================================
-- ACTUALIZACIÓN VISUAL
--==================================================

RunService.RenderStepped:Connect(function()
	updatePreview()
end)

--==================================================
-- CLICK DERECHO
--==================================================

UserInputService.InputBegan:Connect(function(input, gameProcessed)
	if input.UserInputType ~= Enum.UserInputType.MouseButton2 then
		return
	end

	if gameProcessed then
		return
	end

	if UserInputService:GetFocusedTextBox() then
		return
	end

	placeBlock()
end)

--==================================================
-- CAMBIO DE PERSONAJE
--==================================================

Player.CharacterAdded:Connect(function()
	destroyPreview()
end)

--==================================================
-- INICIALIZACIÓN
--==================================================

print("[COLOCACION] Sistema de colocación iniciado.")
print("[COLOCACION] Plantillas conectadas a ReplicatedStorage.Bloques.")
print("[COLOCACION] Rango máximo:", MAX_INTERACTION_BLOCKS, "bloques.")
print("[COLOCACION] Previsualización activada.")
print("[COLOCACION] Antorchas: Top y caras laterales permitidas; Bottom prohibida.")