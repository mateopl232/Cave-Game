--==================================================
-- CAVE GAME
-- SPAWN HANDLER
-- V0.1.5
--==================================================

local Players = game:GetService("Players")
local StarterPlayer = game:GetService("StarterPlayer")

local SpawnHouse = workspace:WaitForChild("SpawnHouse")

--==================================================
-- CONFIGURACIÓN
--==================================================

-- 2 studs = mitad de altura del suelo.
-- 3 studs = altura aproximada hasta el centro
-- del HumanoidRootPart.
local SPAWN_HEIGHT = 5

-- Segundos máximos de espera para las piezas del personaje.
local CHARACTER_TIMEOUT = 10

--==================================================
-- DESACTIVAR FORCEFIELD DE SPAWNLOCATIONS
--==================================================

for _, object in ipairs(workspace:GetDescendants()) do
	if object:IsA("SpawnLocation") then
		object.Duration = 0
	end
end

--==================================================
-- POSICIÓN DE SPAWN
--==================================================

local function waitForSpawnHouse()
	-- TerrainGenerator activa SpawnReady al colocar la casa.
	while not SpawnHouse:GetAttribute("SpawnReady") do
		task.wait()
	end
end

local function getSpawnCFrame()
	return SpawnHouse:GetPivot() * CFrame.new(0, SPAWN_HEIGHT, 0)
end

--==================================================
-- ELIMINAR FORCEFIELD
--==================================================

local function removeForceField(character)
	for _, object in ipairs(character:GetChildren()) do
		if object:IsA("ForceField") then
			object:Destroy()
		end
	end
end

--==================================================
-- DIAGNÓSTICO
--==================================================

local function reportMissingRoot(character)
	local names = {}

	for _, object in ipairs(character:GetChildren()) do
		table.insert(names, object.Name .. " (" .. object.ClassName .. ")")
	end

	warn("[SpawnHandler] Falta HumanoidRootPart en:", character.Name)
	warn("[SpawnHandler] Contenido:", table.concat(names, ", "))

	local starterCharacter = StarterPlayer:FindFirstChild("StarterCharacter")

	if not starterCharacter then
		warn("[SpawnHandler] No hay StarterCharacter personalizado.")
	elseif not starterCharacter:FindFirstChild("HumanoidRootPart") then
		warn("[SpawnHandler] StarterCharacter no tiene HumanoidRootPart.")
	else
		warn("[SpawnHandler] StarterCharacter sí tiene HumanoidRootPart: algo lo elimina.")
	end
end

--==================================================
-- COLOCAR JUGADOR
--==================================================

local function spawnCharacter(character)
	local rootPart = character:WaitForChild(
		"HumanoidRootPart",
		CHARACTER_TIMEOUT
	)

	if not rootPart then
		-- Si el personaje ya fue eliminado, no hay nada que avisar.
		if character.Parent then
			reportMissingRoot(character)
		end

		return
	end

	waitForSpawnHouse()

	-- El personaje pudo desaparecer durante la espera.
	if not character:IsDescendantOf(workspace) then
		return
	end

	-- Colocar al jugador dentro de SpawnHouse.
	character:PivotTo(getSpawnCFrame())

	removeForceField(character)

	print("[SpawnHandler] Jugador aparecido:", character.Name)
end

--==================================================
-- JUGADORES
--==================================================

local function onPlayerAdded(player)
	player.CharacterAdded:Connect(spawnCharacter)

	if player.Character then
		task.spawn(spawnCharacter, player.Character)
	end
end

Players.PlayerAdded:Connect(onPlayerAdded)

-- Jugadores que ya estaban conectados.
for _, player in ipairs(Players:GetPlayers()) do
	task.spawn(onPlayerAdded, player)
end

print("[SpawnHandler] Sistema de spawneo iniciado.")