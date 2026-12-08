
-- BlockInteraction
-- StarterPlayer > StarterPlayerScripts

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Player = Players.LocalPlayer
local Mouse = Player:GetMouse()

--==================================================
-- REMOTES
--==================================================

local Remotes = ReplicatedStorage:WaitForChild("TerrainRemotes")

local BreakEvent = Remotes:WaitForChild("BreakBlock")

--==================================================
-- CARPETA DEL TERRENO
--==================================================

local TerrainFolder = workspace:WaitForChild("Terreno")
	:WaitForChild("Chunks")

--==================================================
-- CONFIGURACIÓN
--==================================================

local BLINK_INTERVAL = 1
local WHITE = Color3.fromRGB(255, 255, 255)

local BREAK_COOLDOWN = 0.12

local BlockTools = {
	Grass = true,
	Stone = true,
	Planks = true
}

--==================================================
-- ESTADO
--==================================================

local CurrentBlock = nil
local OriginalColor = nil

local LastBlink = 0
local LastBreak = 0

local IsWhite = false

--==================================================
-- DETECTAR HERRAMIENTA EQUIPADA
--==================================================

local function hasBlockToolEquipped()
	local character = Player.Character

	if not character then
		return false
	end

	for _, child in ipairs(character:GetChildren()) do
		if child:IsA("Tool") and BlockTools[child.Name] then
			return true
		end
	end

	return false
end

--==================================================
-- COMPROBAR BLOQUE
--==================================================

local function isTerrainBlock(part)
	if not part then
		return false
	end

	return part:IsA("BasePart")
		and part:IsDescendantOf(TerrainFolder)
		and part:GetAttribute("BlockX") ~= nil
		and part:GetAttribute("BlockY") ~= nil
		and part:GetAttribute("BlockZ") ~= nil
end

--==================================================
-- RESTAURAR COLOR
--==================================================

local function restoreBlock()
	if CurrentBlock and CurrentBlock.Parent then
		CurrentBlock.Color = OriginalColor
	end

	CurrentBlock = nil
	OriginalColor = nil

	IsWhite = false
end

--==================================================
-- SELECCIÓN Y PARPADEO
--==================================================

RunService.RenderStepped:Connect(function()
	local Target = Mouse.Target

	if not isTerrainBlock(Target) then
		restoreBlock()
		return
	end

	if Target ~= CurrentBlock then
		restoreBlock()

		CurrentBlock = Target
		OriginalColor = Target.Color

		LastBlink = os.clock()
		IsWhite = true

		Target.Color = WHITE
		return
	end

	if os.clock() - LastBlink >= BLINK_INTERVAL then
		LastBlink = os.clock()
		IsWhite = not IsWhite

		if IsWhite then
			CurrentBlock.Color = WHITE
		else
			CurrentBlock.Color = OriginalColor
		end
	end
end)

--==================================================
-- DESTRUIR BLOQUE CON CLICK IZQUIERDO
--==================================================

Mouse.Button1Down:Connect(function()
	-- Si hay una herramienta de bloques equipada,
	-- el click izquierdo no destruye.
	if hasBlockToolEquipped() then
		return
	end

	local Target = Mouse.Target

	if not isTerrainBlock(Target) then
		return
	end

	if os.clock() - LastBreak < BREAK_COOLDOWN then
		return
	end

	local x = Target:GetAttribute("BlockX")
	local y = Target:GetAttribute("BlockY")
	local z = Target:GetAttribute("BlockZ")

	if typeof(x) ~= "number"
		or typeof(y) ~= "number"
		or typeof(z) ~= "number" then
		return
	end

	LastBreak = os.clock()

	BreakEvent:FireServer(x, y, z)
end)

print("[BlockInteraction] Destrucción y selección iniciadas.")
