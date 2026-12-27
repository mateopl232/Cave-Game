-- LiquidController (LocalScript)
-- StarterPlayer > StarterPlayerScripts
-- Cave Game V0.1.7
-- WaterBlock y LavaBlock imitan el agua de Terrain (R6 y R15)
--
-- WASD             Nadar hacia donde mira la cámara
-- Espacio / Saltar Ascender y saltar fuera en la superficie
-- Ctrl izquierdo   Sumergirse
-- Sin pulsar       Flotar hasta la superficie

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Player = Players.LocalPlayer

--==================================================
-- CONFIGURACIÓN
--==================================================

local TERRAIN_FOLDER_NAME = "Terreno"

-- SpeedMultiplier: velocidad de nado respecto a WalkSpeed.
-- FloatSpeed:      velocidad al flotar sin pulsar nada.
-- Response:        cuanto menor, más inercia (líquido más denso).
-- JumpHeight:      altura del salto al salir, en studs.
local LIQUIDS = {
	WaterBlock = {
		BlockID = 19,
		SpeedMultiplier = 0.875,
		FloatSpeed = 5,
		Response = 8,
		JumpHeight = 7,
	},
	LavaBlock = {
		BlockID = nil, -- pon aquí el ID de la lava si usas BlockID
		SpeedMultiplier = 0.875,
		FloatSpeed = 5,
		Response = 8,
		JumpHeight = 7,
	},
}

-- Distancia del HumanoidRootPart bajo la superficie.
local FLOAT_OFFSET = 1
local SURFACE_OFFSET = 0.4
local JUMP_DEPTH = 0.9

-- Inclinación de cámara ignorada para poder nadar en horizontal.
local LEVEL_DEADZONE = 0.3

-- Altura máxima revisada sobre el jugador al buscar la superficie.
local MAX_SURFACE_DISTANCE = 12

-- Fuerza máxima por unidad de masa.
local MAX_ACCELERATION = 1000

local BLOCKED_STATES = {
	Enum.HumanoidStateType.GettingUp,
	Enum.HumanoidStateType.Jumping,
	Enum.HumanoidStateType.Climbing,
	Enum.HumanoidStateType.FallingDown,
}

--==================================================
-- ESTADO
--==================================================

local Humanoid = nil
local RootPart = nil
local SwimVelocity = nil
local rootHeight = 3

local inLiquid = false
local ignoreLiquidUntil = 0
local savedStates = {}
local searchRoot = nil

local liquidParams = OverlapParams.new()
liquidParams.FilterType = Enum.RaycastFilterType.Include

local solidParams = RaycastParams.new()
solidParams.FilterType = Enum.RaycastFilterType.Exclude
solidParams.RespectCanCollide = true

--==================================================
-- DETECCIÓN DE LÍQUIDOS
--==================================================

-- Usa la carpeta "Terreno"; si no existe, busca en todo workspace.
local function updateSearchRoot()
	local root = workspace:FindFirstChild(TERRAIN_FOLDER_NAME) or workspace

	if root ~= searchRoot then
		searchRoot = root
		liquidParams.FilterDescendantsInstances = {root}
	end
end

-- Reconoce el bloque por nombre, modelo padre, BlockType o BlockID.
local function getLiquidConfig(part)
	local config = LIQUIDS[part.Name]
	if config then
		return config
	end

	local parent = part.Parent
	if parent and parent:IsA("Model") and LIQUIDS[parent.Name] then
		return LIQUIDS[parent.Name]
	end

	local blockType = part:GetAttribute("BlockType")
	if blockType ~= nil and LIQUIDS[blockType] then
		return LIQUIDS[blockType]
	end

	local blockId = part:GetAttribute("BlockID")
	if blockId ~= nil then
		for _, liquid in pairs(LIQUIDS) do
			if liquid.BlockID == blockId then
				return liquid
			end
		end
	end

	return nil
end

local function getLiquidAt(position)
	local parts = workspace:GetPartBoundsInBox(
		CFrame.new(position),
		Vector3.new(0.1, 0.1, 0.1),
		liquidParams
	)

	for _, part in ipairs(parts) do
		local config = getLiquidConfig(part)
		if config then
			return part, config
		end
	end

	return nil, nil
end

local function getTopY(part)
	return part.Position.Y + part.Size.Y / 2
end

-- Devuelve la configuración del líquido y la altura de su superficie.
local function getLiquid()
	updateSearchRoot()

	local position = RootPart.Position
	local part, config = getLiquidAt(position)

	-- Margen al nadar para no entrar y salir continuamente.
	if not part and inLiquid then
		part, config = getLiquidAt(position - Vector3.new(0, 0.5, 0))
	end

	if not part then
		return nil, nil
	end

	local topY = getTopY(part)

	while topY < position.Y + MAX_SURFACE_DISTANCE do
		local above = getLiquidAt(
			Vector3.new(position.X, topY + 0.25, position.Z)
		)

		if not above then
			break
		end

		local aboveTopY = getTopY(above)
		if aboveTopY <= topY then
			break
		end

		topY = aboveTopY
	end

	return config, topY
end

--==================================================
-- ENTRAR Y SALIR
--==================================================

local function enterLiquid()
	if not inLiquid then
		inLiquid = true
		table.clear(savedStates)

		for _, state in ipairs(BLOCKED_STATES) do
			savedStates[state] = Humanoid:GetStateEnabled(state)
			Humanoid:SetStateEnabled(state, false)
		end
	end

	if Humanoid:GetState() ~= Enum.HumanoidStateType.Swimming then
		Humanoid:ChangeState(Enum.HumanoidStateType.Swimming)
	end
end

local function leaveLiquid()
	if SwimVelocity then
		SwimVelocity.Enabled = false
	end

	if not inLiquid then
		return
	end

	inLiquid = false

	for state, wasEnabled in pairs(savedStates) do
		Humanoid:SetStateEnabled(state, wasEnabled)
	end
	table.clear(savedStates)

	if Humanoid.Health > 0
		and Humanoid:GetState() == Enum.HumanoidStateType.Swimming
	then
		Humanoid:ChangeState(Enum.HumanoidStateType.Freefall)
	end
end

local function jumpOut(config)
	local velocity = RootPart.AssemblyLinearVelocity
	local speed = math.sqrt(2 * workspace.Gravity * config.JumpHeight)

	leaveLiquid()
	ignoreLiquidUntil = os.clock() + 0.25

	RootPart.AssemblyLinearVelocity =
		Vector3.new(velocity.X, speed, velocity.Z)
end

--==================================================
-- CONTROLES Y ENTORNO
--==================================================

local function isKeyHeld(keyCode)
	return UserInputService:GetFocusedTextBox() == nil
		and UserInputService:IsKeyDown(keyCode)
end

-- En Swimming, MoveDirection sigue la cámara y puede tener componente Y.
local function getMoveDirection()
	local move = Humanoid.MoveDirection
	local flat = Vector3.new(move.X, 0, move.Z)

	if math.abs(move.Y) < LEVEL_DEADZONE and flat.Magnitude > 0.01 then
		return flat.Unit * move.Magnitude
	end

	return move
end

-- Evita que las piernas atraviesen el fondo.
local function limitByFloor(verticalSpeed, swimSpeed)
	local result = workspace:Raycast(
		RootPart.Position,
		Vector3.new(0, -(rootHeight + 3), 0),
		solidParams
	)

	if not result then
		return verticalSpeed
	end

	local minimumSpeed = math.min(
		(rootHeight - result.Distance) * 6,
		math.max(swimSpeed, 5)
	)

	return math.max(verticalSpeed, minimumSpeed)
end

--==================================================
-- ACTUALIZACIÓN
--==================================================

local function updateSwimming(deltaTime)
	if not (Humanoid and RootPart and RootPart.Parent and SwimVelocity) then
		return
	end

	if Humanoid.Health <= 0 or Humanoid.Sit or Humanoid.PlatformStand then
		leaveLiquid()
		return
	end

	if os.clock() < ignoreLiquidUntil then
		return
	end

	local config, surfaceY = getLiquid()

	if not config then
		leaveLiquid()
		return
	end

	enterLiquid()

	-- Con WalkSpeed = 0 (carga de chunks) el jugador solo flota.
	local swimSpeed = Humanoid.WalkSpeed * config.SpeedMultiplier
	local canSwim = swimSpeed > 0
	local depth = surfaceY - RootPart.Position.Y
	local move = getMoveDirection()

	local swimUp = canSwim
		and (isKeyHeld(Enum.KeyCode.Space) or Humanoid.Jump)
	local swimDown = canSwim and isKeyHeld(Enum.KeyCode.LeftControl)

	if swimUp and not swimDown and depth < JUMP_DEPTH then
		jumpOut(config)
		return
	end

	local verticalSpeed

	if swimUp and not swimDown then
		verticalSpeed = swimSpeed
	elseif swimDown and not swimUp then
		verticalSpeed = -swimSpeed
	elseif math.abs(move.Y) >= LEVEL_DEADZONE then
		verticalSpeed = move.Y * swimSpeed
	else
		verticalSpeed = math.clamp(
			(depth - FLOAT_OFFSET) * 4,
			-config.FloatSpeed,
			config.FloatSpeed
		)
	end

	-- Nadar hacia arriba no saca al personaje; para eso está el salto.
	verticalSpeed = math.min(verticalSpeed, (depth - SURFACE_OFFSET) * 6)
	verticalSpeed = limitByFloor(verticalSpeed, swimSpeed)

	local target = Vector3.new(
		move.X * swimSpeed,
		verticalSpeed,
		move.Z * swimSpeed
	)

	-- Resistencia del líquido: la velocidad cambia de forma gradual.
	local alpha = 1 - math.exp(-config.Response * deltaTime)

	SwimVelocity.VectorVelocity =
		RootPart.AssemblyLinearVelocity:Lerp(target, alpha)
	SwimVelocity.MaxForce = RootPart.AssemblyMass * MAX_ACCELERATION
	SwimVelocity.Enabled = true
end

--==================================================
-- PERSONAJE
--==================================================

local function setupCharacter(character)
	Humanoid = nil
	RootPart = nil
	SwimVelocity = nil
	inLiquid = false
	ignoreLiquidUntil = 0
	table.clear(savedStates)

	local humanoid = character:WaitForChild("Humanoid")
	local root = character:WaitForChild("HumanoidRootPart")

	-- El personaje pudo cambiar mientras se esperaba.
	if Player.Character ~= character then
		return
	end

	rootHeight = humanoid.HipHeight + root.Size.Y / 2
	if humanoid.RigType == Enum.HumanoidRigType.R6 then
		rootHeight += 2 -- piernas de R6
	end

	humanoid:SetStateEnabled(Enum.HumanoidStateType.Swimming, true)
	solidParams.FilterDescendantsInstances = {character}

	local attachment = Instance.new("Attachment")
	attachment.Name = "LiquidAttachment"
	attachment.Parent = root

	local velocity = Instance.new("LinearVelocity")
	velocity.Name = "LiquidVelocity"
	velocity.Attachment0 = attachment
	velocity.RelativeTo = Enum.ActuatorRelativeTo.World
	velocity.VelocityConstraintMode = Enum.VelocityConstraintMode.Vector
	velocity.VectorVelocity = Vector3.zero
	velocity.MaxForce = 0
	velocity.Enabled = false
	velocity.Parent = root

	Humanoid = humanoid
	RootPart = root
	SwimVelocity = velocity
end

Player.CharacterAdded:Connect(setupCharacter)

if Player.Character then
	task.spawn(setupCharacter, Player.Character)
end

RunService.PreSimulation:Connect(updateSwimming)
