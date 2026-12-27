-- LavaAudioController
-- StarterPlayer > StarterPlayerScripts
-- Cave Game V0.1.7

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

--==================================================
-- CONFIGURACION
--==================================================

local SOUND_ID = "rbxassetid://9095809158"

local SOUND_VOLUME = 0.65
local SOUND_MAX_DISTANCE = 60
local SOUND_MIN_DISTANCE = 8

local UPDATE_INTERVAL = 0.5   -- cada cuánto se revisa la lava
local MAX_SOUNDS = 5          -- sonidos simultáneos como máximo
local MIN_SEPARATION = 14     -- distancia mínima entre dos sonidos
local GRACE_TIME = 1.5        -- margen si el bloque se regenera
local ACTIVE_BONUS = 8        -- prioridad a los que ya suenan

--==================================================
-- REFERENCIAS
--==================================================

local Remotes = ReplicatedStorage:WaitForChild("TerrainRemotes")
local LavaSourcePlaced = Remotes:WaitForChild("LavaSourcePlaced")
local TerrainFolder = Workspace:WaitForChild("Terreno")

--==================================================
-- ESTADO
--==================================================

local LavaBlocks = {}    -- [bloque] = true
local ActiveSounds = {}  -- [clave] = { Attachment, Sound, LastSeen }

--==================================================
-- UTILIDADES
--==================================================

local function isLavaSource(block)
	return block:GetAttribute("BlockType") == "LavaBlock"
		or block:GetAttribute("BlockID") == 20
end

local function getPositionKey(position)
	return string.format(
		"%d_%d_%d",
		math.round(position.X),
		math.round(position.Y),
		math.round(position.Z)
	)
end

--==================================================
-- REGISTRO DE BLOQUES
--==================================================

local function registerBlock(instance)
	if not instance:IsA("BasePart") then
		return
	end

	if isLavaSource(instance) then
		LavaBlocks[instance] = true
		return
	end

	-- Los atributos pueden asignarse justo después de crear el bloque
	if instance:GetAttribute("BlockType") == nil
		and instance:GetAttribute("BlockID") == nil then

		task.defer(function()
			if instance.Parent and isLavaSource(instance) then
				LavaBlocks[instance] = true
			end
		end)
	end
end

--==================================================
-- CREAR / DESTRUIR SONIDOS
--==================================================

local function createSound(key, position)
	-- El sonido va en un Attachment propio, NO dentro del bloque
	local attachment = Instance.new("Attachment")
	attachment.Name = "LavaAudio_" .. key
	attachment.Parent = Workspace.Terrain
	attachment.WorldPosition = position

	local sound = Instance.new("Sound")
	sound.Name = "LavaAmbientSound"
	sound.SoundId = SOUND_ID
	sound.Volume = SOUND_VOLUME
	sound.Looped = true
	sound.RollOffMode = Enum.RollOffMode.InverseTapered
	sound.RollOffMinDistance = SOUND_MIN_DISTANCE
	sound.RollOffMaxDistance = SOUND_MAX_DISTANCE
	sound.Parent = attachment
	sound:Play()

	ActiveSounds[key] = {
		Attachment = attachment,
		Sound = sound,
		LastSeen = os.clock(),
	}
end

local function destroySound(key)
	local data = ActiveSounds[key]

	if data then
		ActiveSounds[key] = nil
		data.Attachment:Destroy()
	end
end

--==================================================
-- ELEGIR LA LAVA MAS CERCANA
--==================================================

local function getSelectedSources(listenerPosition)
	local candidates = {}

	for block in pairs(LavaBlocks) do
		if not block:IsDescendantOf(TerrainFolder)
			or not isLavaSource(block) then

			LavaBlocks[block] = nil
		else
			local position = block.Position
			local distance = (position - listenerPosition).Magnitude

			if distance <= SOUND_MAX_DISTANCE then
				local key = getPositionKey(position)

				table.insert(candidates, {
					Key = key,
					Position = position,
					Score = distance - (ActiveSounds[key] and ACTIVE_BONUS or 0),
				})
			end
		end
	end

	table.sort(candidates, function(a, b)
		return a.Score < b.Score
	end)

	local selected = {}

	for _, candidate in ipairs(candidates) do
		if #selected >= MAX_SOUNDS then
			break
		end

		local tooClose = false

		for _, other in ipairs(selected) do
			if (candidate.Position - other.Position).Magnitude < MIN_SEPARATION then
				tooClose = true
				break
			end
		end

		if not tooClose then
			table.insert(selected, candidate)
		end
	end

	return selected
end

--==================================================
-- ACTUALIZAR
--==================================================

local function updateSounds()
	local camera = Workspace.CurrentCamera

	if not camera then
		return
	end

	local now = os.clock()

	for _, source in ipairs(getSelectedSources(camera.CFrame.Position)) do
		local data = ActiveSounds[source.Key]

		if data then
			data.LastSeen = now

			if not data.Sound.IsPlaying then
				data.Sound:Play()
			end
		else
			createSound(source.Key, source.Position)
		end
	end

	for key, data in pairs(ActiveSounds) do
		if now - data.LastSeen > GRACE_TIME then
			destroySound(key)
		end
	end
end

--==================================================
-- EVENTOS
--==================================================

TerrainFolder.DescendantAdded:Connect(registerBlock)

TerrainFolder.DescendantRemoving:Connect(function(instance)
	LavaBlocks[instance] = nil
end)

-- Respaldo por si el bloque tarda en llegar o en recibir atributos
LavaSourcePlaced.OnClientEvent:Connect(function(x, y, z)
	if typeof(x) ~= "number"
		or typeof(y) ~= "number"
		or typeof(z) ~= "number" then
		return
	end

	local name = "Block_" .. x .. "_" .. y .. "_" .. z
	local deadline = os.clock() + 5

	repeat
		local block = TerrainFolder:FindFirstChild(name, true)

		if block and block:IsA("BasePart") and isLavaSource(block) then
			LavaBlocks[block] = true
			return
		end

		task.wait(0.25)
	until os.clock() >= deadline
end)

--==================================================
-- INICIO
--==================================================

for _, instance in ipairs(TerrainFolder:GetDescendants()) do
	registerBlock(instance)
end

print("[LavaAudio] Controlador iniciado.")

while true do
	updateSounds()
	task.wait(UPDATE_INTERVAL)
end
