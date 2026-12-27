
-- BlockToolGenerator
-- ServerScriptService

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPack = game:GetService("StarterPack")

local BlockDatabase = require(
	ReplicatedStorage:WaitForChild("BlockDatabase")
)

local GENERATED_ATTRIBUTE = "GeneratedBlockTool"

-- Eliminar las herramientas generadas anteriormente.
for _, child in ipairs(StarterPack:GetChildren()) do
	if child:IsA("Tool")
		and child:GetAttribute(GENERATED_ATTRIBUTE) == true then

		child:Destroy()
	end
end

-- Crear una herramienta por cada bloque registrado.
for _, block in ipairs(BlockDatabase.GetAllBlocks()) do
	local tool = Instance.new("Tool")

	tool.Name = block.Name
	tool.RequiresHandle = false
	tool.CanBeDropped = false

	tool:SetAttribute("BlockID", block.ID)
	tool:SetAttribute(GENERATED_ATTRIBUTE, true)

	tool.ToolTip = block.Name

	tool.Parent = StarterPack
end

print(
	"[BlockToolGenerator] "
		.. #BlockDatabase.GetAllBlocks()
		.. " herramientas generadas."
)
