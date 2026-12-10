
--==================================================
-- CAVE GAME
-- SPAWN HANDLER
-- V0.1.4
--==================================================

local Players = game:GetService("Players")

local SpawnHouse = workspace:WaitForChild("SpawnHouse")

--==================================================
-- CONFIGURACIÓN
--==================================================

-- El pivot está en el centro de la primera capa
-- (el suelo de la casa).
--
-- 2 studs = mitad de altura del suelo.
-- 3 studs = altura aproximada hasta el centro
-- del HumanoidRootPart.

local SPAWN_HEIGHT = 5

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

local function getSpawnCFrame()

	local housePivot = SpawnHouse:GetPivot()

	return housePivot * CFrame.new(
		0,
		SPAWN_HEIGHT,
		0
	)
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
-- COLOCAR JUGADOR
--==================================================

local function spawnCharacter(character)

	local humanoid = character:WaitForChild("Humanoid")
	local rootPart = character:WaitForChild("HumanoidRootPart")

	-- Esperar a que el personaje esté en Workspace
	if not character:IsDescendantOf(workspace) then
		character.AncestryChanged:Wait()
	end

	-- Colocar al jugador dentro de SpawnHouse
	character:PivotTo(getSpawnCFrame())

	-- Eliminar cualquier ForceField
	removeForceField(character)

	print(
		"[SpawnHandler] Jugador aparecido:",
		character.Name
	)
end

--==================================================
-- JUGADORES
--==================================================

local function onPlayerAdded(player)

	player.CharacterAdded:Connect(function(character)

		spawnCharacter(character)

	end)
end

Players.PlayerAdded:Connect(onPlayerAdded)

-- Jugadores que ya estaban conectados
for _, player in ipairs(Players:GetPlayers()) do
	onPlayerAdded(player)

	if player.Character then
		task.spawn(spawnCharacter, player.Character)
	end
end

print("[SpawnHandler] Sistema de spawneo iniciado.")
