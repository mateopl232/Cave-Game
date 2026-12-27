-- LoadingController
-- StarterGui > LoadingScreen

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")

local Player = Players.LocalPlayer
local PlayerScripts = Player:WaitForChild("PlayerScripts")

local ScreenGui = script.Parent
local LoadingPanel = ScreenGui:WaitForChild("LoadingPanel")
local Status = LoadingPanel:WaitForChild("Status")
local ProgressBar = LoadingPanel:WaitForChild("ProgressBar")
local Fill = ProgressBar:WaitForChild("Fill")

local TerrainFolder = workspace:WaitForChild("Terreno")

-- CONFIGURACIÓN
local HIDE_DELAY = 0.5
local FAUNA_TIMEOUT = 10 -- Espera máxima a los animales, en segundos.

-- Estado de las fases
local serverReady = false
local chunksComplete = false
local faunaReady = false
local loadedCompletely = false
local faunaTimerStarted = false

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

local refreshProgress

-- Los animales no deben impedir entrar al juego.
local function startFaunaTimer()
	if faunaTimerStarted then
		return
	end

	faunaTimerStarted = true

	task.delay(FAUNA_TIMEOUT, function()
		if not faunaReady then
			warn("[LoadingController] Los animales tardan demasiado. Se continúa sin esperar.")
			faunaReady = true
			refreshProgress()
		end
	end)
end

refreshProgress = function()
	if loadedCompletely then
		return
	end

	-- Reparto:
	-- Servidor: 10 %
	-- Chunks:   80 %
	-- Fauna:    10 %

	local progress = chunkPercentage * 0.8

	if serverReady then
		progress += 10
	end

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
		startFaunaTimer()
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

-- ChunkRenderer guarda su progreso en estos atributos, así que
-- se puede leer aunque haya terminado antes que este script.
local function checkChunks()
	chunkPercentage = math.clamp(
		PlayerScripts:GetAttribute("ChunksPercentage") or 0,
		0,
		100
	)
	chunksComplete = PlayerScripts:GetAttribute("ChunksComplete") == true
	refreshProgress()
end

PlayerScripts:GetAttributeChangedSignal("ChunksPercentage"):Connect(checkChunks)
PlayerScripts:GetAttributeChangedSignal("ChunksComplete"):Connect(checkChunks)

--==================================================
-- FASE 3: ANIMALES
--==================================================

task.spawn(function()
	local ActiveMobs = workspace:WaitForChild("ActiveMobs")

	local function checkFaunaReady()
		if ActiveMobs:GetAttribute("AnimalsReady") == true then
			faunaReady = true
			refreshProgress()
		end
	end

	ActiveMobs:GetAttributeChangedSignal("AnimalsReady"):Connect(
		checkFaunaReady
	)
	checkFaunaReady()
end)

--==================================================
-- COMPROBACIÓN INICIAL
--==================================================

checkServerReady()
checkChunks()

print("[LoadingController] Waiting for all systems.")