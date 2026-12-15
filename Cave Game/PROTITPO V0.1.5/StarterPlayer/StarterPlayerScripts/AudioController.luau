
-- AudioController
-- StarterPlayer > StarterPlayerScripts

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Debris = game:GetService("Debris")

local Player = Players.LocalPlayer

--==================================================
-- CONFIGURACIÓN
--==================================================

local Config = require(
	ReplicatedStorage:WaitForChild("TerrainConfig")
)

local BlockDatabase = require(
	ReplicatedStorage:WaitForChild("BlockDatabase")
)

local AudioDatabase = require(
	ReplicatedStorage:WaitForChild("AudioDatabase")
)

local BLOCK_SIZE = Config.BLOCK_SIZE

local STEP_INTERVAL = 0.35
local MIN_WALK_SPEED = 1

local SOUND_MAX_DISTANCE = 55
local SOUND_MIN_DISTANCE = 8

-- Duración de los sonidos de colocar y romper.
local ACTION_SOUND_DURATION = 0.18

--==================================================
-- REMOTES
--==================================================

local Remotes = ReplicatedStorage:WaitForChild("TerrainRemotes")

local BlockBroken = Remotes:WaitForChild("BlockBroken")
local BlockPlaced = Remotes:WaitForChild("BlockPlaced")

--==================================================
-- ESTADO DEL JUGADOR
--==================================================

local Character
local Humanoid
local RootPart

local FootstepSound

local LastStep = 0
local CurrentSurface = nil

--==================================================
-- POSICIONES
--==================================================

local function getBlockPosition(x, y, z)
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
-- DETECTAR SUPERFICIE
--==================================================

local function getSurfaceBlock()
	if not Character or not RootPart then
		return nil
	end

	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = {Character}
	params.IgnoreWater = true

	local origin = RootPart.Position
	local direction = Vector3.new(0, -6, 0)

	local result = workspace:Raycast(
		origin,
		direction,
		params
	)

	if not result then
		return nil
	end

	local hit = result.Instance

	if not hit:IsA("BasePart") then
		return nil
	end

	local blockID = hit:GetAttribute("BlockID")

	if blockID then
		local blockInfo = BlockDatabase.GetBlockByID(blockID)

		if blockInfo then
			return blockInfo.Name
		end
	end

	-- Compatibilidad con piezas que tengan BlockType,
	-- pero no BlockID.
	local blockType = hit:GetAttribute("BlockType")

	if blockType then
		return blockType
	end

	return nil
end

--==================================================
-- CREAR SONIDO DE PASOS
--==================================================

local function createFootstepSound()
	if not RootPart then
		return
	end

	if FootstepSound then
		FootstepSound:Destroy()
	end

	FootstepSound = Instance.new("Sound")
	FootstepSound.Name = "CaveGameFootsteps"

	FootstepSound.Looped = true
	FootstepSound.Volume = 0

	FootstepSound.RollOffMode = Enum.RollOffMode.Linear
	FootstepSound.RollOffMinDistance = SOUND_MIN_DISTANCE
	FootstepSound.RollOffMaxDistance = SOUND_MAX_DISTANCE

	FootstepSound.Parent = RootPart
end

--==================================================
-- ACTUALIZAR SONIDO DE PASOS
--==================================================

local function updateFootstepSound()
	if not Humanoid or not RootPart or not FootstepSound then
		return
	end

	local moving = Humanoid.MoveDirection.Magnitude > 0
	local grounded = Humanoid.FloorMaterial ~= Enum.Material.Air
	local speed = RootPart.AssemblyLinearVelocity.Magnitude

	if not moving or not grounded or speed < MIN_WALK_SPEED then
		FootstepSound:Stop()
		CurrentSurface = nil
		return
	end

	local surfaceName = getSurfaceBlock()

	if not surfaceName then
		FootstepSound:Stop()
		CurrentSurface = nil
		return
	end

	local soundData = AudioDatabase.GetSound(surfaceName)

	if CurrentSurface ~= surfaceName then
		CurrentSurface = surfaceName

		FootstepSound.SoundId = soundData.ID
		FootstepSound.Volume = soundData.Volume
		FootstepSound.PlaybackSpeed = soundData.Speed
	end

	if not FootstepSound.IsPlaying then
		FootstepSound:Play()
	end
end

--==================================================
-- SONIDOS DE ACCIONES
--==================================================

local function playBlockSound(x, y, z, blockID)
	if typeof(blockID) ~= "number" then
		return
	end

	local soundData = AudioDatabase.GetSoundByID(
		blockID,
		BlockDatabase
	)

	local emitter = Instance.new("Part")
	emitter.Name = "BlockAudioEmitter"

	emitter.Size = Vector3.new(0.2, 0.2, 0.2)
	emitter.Transparency = 1

	emitter.Anchored = true
	emitter.CanCollide = false
	emitter.CanTouch = false
	emitter.CanQuery = false

	emitter.Position = getBlockPosition(x, y, z)
	emitter.Parent = workspace

	local sound = Instance.new("Sound")
	sound.Name = "BlockSound"

	sound.SoundId = soundData.ID
	sound.Volume = soundData.Volume
	sound.PlaybackSpeed = soundData.Speed

	-- El sonido de acción no debe repetirse.
	sound.Looped = false

	-- Reproducir solamente el fragmento inicial.
	sound.PlaybackRegionsEnabled = true
	sound.PlaybackRegion = NumberRange.new(
		0,
		ACTION_SOUND_DURATION
	)

	sound.RollOffMode = Enum.RollOffMode.Linear
	sound.RollOffMinDistance = SOUND_MIN_DISTANCE
	sound.RollOffMaxDistance = SOUND_MAX_DISTANCE

	sound.Parent = emitter

	-- Eliminar el emisor cuando termine el fragmento.
	sound.Ended:Connect(function()
		if emitter and emitter.Parent then
			emitter:Destroy()
		end
	end)

	sound:Play()

	-- Protección por si el audio no termina correctamente.
	Debris:AddItem(emitter, 3)
end

--==================================================
-- EVENTOS DE BLOQUES
--==================================================

BlockPlaced.OnClientEvent:Connect(function(x, y, z, blockID)
	playBlockSound(x, y, z, blockID)
end)

BlockBroken.OnClientEvent:Connect(function(x, y, z, blockID)
	playBlockSound(x, y, z, blockID)
end)

--==================================================
-- PERSONAJE
--==================================================

local function setupCharacter(character)
	Character = character

	Humanoid = character:WaitForChild("Humanoid")
	RootPart = character:WaitForChild("HumanoidRootPart")

	CurrentSurface = nil
	LastStep = 0

	createFootstepSound()
end

Player.CharacterAdded:Connect(setupCharacter)

if Player.Character then
	setupCharacter(Player.Character)
end

--==================================================
-- ACTUALIZACIÓN
--==================================================

RunService.Heartbeat:Connect(function()
	if not Humanoid or not RootPart then
		return
	end

	local currentTime = os.clock()

	if currentTime - LastStep >= STEP_INTERVAL then
		LastStep = currentTime
		updateFootstepSound()
	end
end)

print("[AudioController] Sistema de sonido iniciado.")
