
-- PlayerHitbox
-- ServerScriptService

local Players = game:GetService("Players")

-- Grupos de colisión
local TERRAIN_GROUP = "TerrainBlocks"
local PLAYER_GROUP = "PlayerHitbox"

-- Registrar grupos si no existen
local function registerGroup(name)

	if not workspace:IsCollisionGroupRegistered(name) then

		pcall(function()
			workspace:RegisterCollisionGroup(name)
		end)

	end
end

registerGroup(TERRAIN_GROUP)
registerGroup(PLAYER_GROUP)

-- Configurar colisiones
workspace:CollisionGroupSetCollidable(
	PLAYER_GROUP,
	TERRAIN_GROUP,
	true
)

workspace:CollisionGroupSetCollidable(
	PLAYER_GROUP,
	"Default",
	true
)

workspace:CollisionGroupSetCollidable(
	PLAYER_GROUP,
	PLAYER_GROUP,
	false
)

-- Preparar personaje
local function setupCharacter(character)

	local root = character:WaitForChild("HumanoidRootPart")
	character:WaitForChild("Humanoid")

	-- Desactivar colisiones del cuerpo
	for _, part in ipairs(character:GetDescendants()) do

		if part:IsA("BasePart") then
			part.CanCollide = false
		end

	end

	-- Eliminar hitbox anterior si existe
	local oldHitbox = character:FindFirstChild("PlayerHitbox")

	if oldHitbox then
		oldHitbox:Destroy()
	end

	-- Crear hitbox
	local hitbox = Instance.new("Part")

	hitbox.Name = "PlayerHitbox"

	hitbox.Size = Vector3.new(
		2.5,
		5,
		2.5
	)

	hitbox.Transparency = 1
	hitbox.Anchored = false
	hitbox.Massless = true

	hitbox.CanCollide = true
	hitbox.CanTouch = false
	hitbox.CanQuery = false

	hitbox.CastShadow = false

	hitbox.CollisionGroup = PLAYER_GROUP

	-- Colocar hitbox en el centro del personaje
	hitbox.CFrame = root.CFrame

	hitbox.Parent = character

	-- Unir hitbox al HumanoidRootPart
	local weld = Instance.new("WeldConstraint")

	weld.Part0 = root
	weld.Part1 = hitbox

	weld.Parent = hitbox

	-- Desactivar colisiones de accesorios y piezas nuevas
	character.DescendantAdded:Connect(function(part)

		if part:IsA("BasePart")
			and part ~= hitbox then

			part.CanCollide = false

		end

	end)

end

-- Jugadores nuevos
Players.PlayerAdded:Connect(function(player)

	player.CharacterAdded:Connect(setupCharacter)

	if player.Character then
		setupCharacter(player.Character)
	end

end)

-- Jugadores que ya existen
for _, player in ipairs(Players:GetPlayers()) do

	player.CharacterAdded:Connect(setupCharacter)

	if player.Character then
		task.spawn(setupCharacter, player.Character)
	end

end
