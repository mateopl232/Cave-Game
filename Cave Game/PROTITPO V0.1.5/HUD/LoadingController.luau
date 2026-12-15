
-- LoadingController
-- StarterGui > LoadingScreen

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Player = Players.LocalPlayer
local PlayerScripts = Player:WaitForChild("PlayerScripts")

local ScreenGui = script.Parent

local LoadingPanel = ScreenGui:WaitForChild("LoadingPanel")
local Status = LoadingPanel:WaitForChild("Status")

local ProgressBar = LoadingPanel:WaitForChild("ProgressBar")
local Fill = ProgressBar:WaitForChild("Fill")

-- Referencias de los sistemas
local TerrainFolder = workspace:WaitForChild("Terreno")

local ChunkLoadingProgress = ReplicatedStorage:WaitForChild(
	"ChunkLoadingProgress"
)

-- CONFIGURACIÓN
local HIDE_DELAY = 0.5

-- Estado de las fases
local serverReady = false
local chunksComplete = false
local faunaReady = false
local loadedCompletely = false

local chunkPercentage = 0
local currentTween = nil

--==================================================
-- ESTADO INICIAL
--==================================================

Fill.Size = UDim2.new(0, 0, 1, 0)
Status.Text = "Preparing world..."

--==================================================
-- ANIMACIÓN DE LA BARRA
--==================================================

local function updateProgress(percentage)
	percentage = math.clamp(percentage, 0, 100)

	if currentTween then
		currentTween:Cancel()
	end

	currentTween = TweenService:Create(
		Fill,
		TweenInfo.new(
			0.2,
			Enum.EasingStyle.Quad,
			Enum.EasingDirection.Out
		),
		{
			Size = UDim2.new(percentage / 100, 0, 1, 0)
		}
	)

	currentTween:Play()
end

--==================================================
-- ACTUALIZAR PROGRESO GLOBAL
--==================================================

local function refreshProgress()
	if loadedCompletely then
		return
	end

	-- Reparto:
	-- Servidor: 10 %
	-- Chunks:   80 %
	-- Fauna:    10 %

	local progress = 0

	if serverReady then
		progress += 10
	end

	progress += chunkPercentage * 0.8

	if faunaReady then
		progress += 10
	end

	updateProgress(progress)

	-- Mostrar la fase que todavía está pendiente.
	if not serverReady then
		Status.Text = "Preparing server..."
		return
	end

	if not chunksComplete then
		Status.Text = string.format(
			"Generating terrain... %d%%",
			chunkPercentage
		)
		return
	end

	if not faunaReady then
		Status.Text = "Preparing entities..."
		return
	end

	-- Todas las fases han terminado.
	loadedCompletely = true

	Status.Text = "World generated!"
	updateProgress(100)

	print("[LoadingController] All systems ready.")

	task.delay(HIDE_DELAY, function()
		ScreenGui.Enabled = false
		print("[LoadingController] Loading screen hidden.")
	end)
end

--==================================================
-- FASE 1: SERVIDOR
--==================================================

local function checkServerReady()
	serverReady = TerrainFolder:GetAttribute("TerrainServerReady") == true
	refreshProgress()
end

TerrainFolder:GetAttributeChangedSignal("TerrainServerReady"):Connect(
	checkServerReady
)

--==================================================
-- FASE 2: CHUNKS
--==================================================

ChunkLoadingProgress.Event:Connect(function(
	loaded,
	total,
	percentage,
	complete
)
	if loadedCompletely then
		return
	end

	if total <= 0 then
		return
	end

	chunkPercentage = math.clamp(percentage, 0, 100)
	chunksComplete = complete == true

	refreshProgress()
end)

--==================================================
-- FASE 3: SISTEMA DE FAUNA
--==================================================

local function checkFaunaReady()
	faunaReady = PlayerScripts:GetAttribute("PigSpawnerReady") == true
	refreshProgress()
end

PlayerScripts:GetAttributeChangedSignal("PigSpawnerReady"):Connect(
	checkFaunaReady
)

--==================================================
-- COMPROBACIÓN INICIAL
--==================================================

-- Leer los estados actuales por si algún sistema
-- terminó de prepararse antes de este LocalScript.

checkServerReady()
checkFaunaReady()

print("[LoadingController] Waiting for all systems.")
