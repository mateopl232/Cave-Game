
-- BlockHotbarController
-- StarterPlayer > StarterPlayerScripts

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Player = Players.LocalPlayer

--==================================================
-- MÓDULOS
--==================================================

local BlockDatabase = require(
	ReplicatedStorage:WaitForChild("BlockDatabase")
)

--==================================================
-- CONFIGURACIÓN
--==================================================

local TOOL_ATTRIBUTE = "BlockID"

--==================================================
-- CREAR TOOL DE BLOQUE
--==================================================

local function createBlockTool(blockInfo)
	local tool = Instance.new("Tool")

	tool.Name = blockInfo.Name
	tool.ToolTip = blockInfo.Name

	tool.TextureId = blockInfo.Image

	tool.RequiresHandle = false
	tool.CanBeDropped = false
	tool.ManualActivationOnly = true

	tool:SetAttribute(TOOL_ATTRIBUTE, blockInfo.ID)

	return tool
end

--==================================================
-- GENERAR HOTBAR
--==================================================

local function setupHotbar()
	local backpack = Player:WaitForChild("Backpack")

	-- Evitar duplicados.
	for _, child in ipairs(backpack:GetChildren()) do
		if child:IsA("Tool")
			and BlockDatabase.IsValidID(
				child:GetAttribute(TOOL_ATTRIBUTE)
			) then

			child:Destroy()
		end
	end

	local blocks = BlockDatabase.GetAllBlocks()

	for _, blockInfo in ipairs(blocks) do
		local tool = createBlockTool(blockInfo)

		-- Se añaden siguiendo el orden de BlockDatabase.
		tool.Parent = backpack
	end

	print(
		"[BlockHotbarController] Hotbar generada:",
		#blocks,
		"bloques."
	)
end

--==================================================
-- INICIALIZACIÓN Y RESPAWN
--==================================================

setupHotbar()

Player.CharacterAdded:Connect(function()
	task.wait(0.2)
	setupHotbar()
end)

print("[BlockHotbarController] Sistema iniciado.")
