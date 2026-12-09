
-- BlockInteraction
-- StarterPlayer > StarterPlayerScripts

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Player = Players.LocalPlayer
local Mouse = Player:GetMouse()

local BlockDatabase = require(
	ReplicatedStorage:WaitForChild("BlockDatabase")
)

local Remotes = ReplicatedStorage:WaitForChild("TerrainRemotes")
local BreakEvent = Remotes:WaitForChild("BreakBlock")

local TerrainFolder = workspace:WaitForChild("Terreno")
	:WaitForChild("Chunks")

--==================================================
-- CONFIGURACIÓN
--==================================================

local BLINK_INTERVAL = 1
local WHITE = Color3.fromRGB(255, 255, 255)
local BREAK_COOLDOWN = 0.12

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
		if child:IsA("Tool") then
			local blockID = child:GetAttribute("BlockID")

			if BlockDatabase.IsValidID(blockID) then
				return true
			end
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
	local target = Mouse.Target

	if not isTerrainBlock(target) then
		restoreBlock()
		return
	end

	if target ~= CurrentBlock then
		restoreBlock()

		CurrentBlock = target
		OriginalColor = target.Color

		LastBlink = os.clock()
		IsWhite = true

		target.Color = WHITE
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
	-- Si hay una herramienta de bloque equipada,
	-- el click izquierdo no destruye.
	if hasBlockToolEquipped() then
		return
	end

	local target = Mouse.Target

	if not isTerrainBlock(target) then
		return
	end

	if os.clock() - LastBreak < BREAK_COOLDOWN then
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

	LastBreak = os.clock()

	BreakEvent:FireServer(x, y, z)
end)

print("[BlockInteraction] Destrucción basada en BlockDatabase iniciada.")
