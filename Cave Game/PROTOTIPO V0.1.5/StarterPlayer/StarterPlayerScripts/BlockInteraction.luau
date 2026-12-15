
	-- BlockInteraction
	-- StarterPlayer > StarterPlayerScripts

	local Players = game:GetService("Players")
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local RunService = game:GetService("RunService")

	local Player = Players.LocalPlayer
	local Mouse = Player:GetMouse()

	local Config = require(
		ReplicatedStorage:WaitForChild("TerrainConfig")
	)

	local BlockDatabase = require(
		ReplicatedStorage:WaitForChild("BlockDatabase")
	)

	local Remotes = ReplicatedStorage:WaitForChild("TerrainRemotes")
	local BreakEvent = Remotes:WaitForChild("BreakBlock")

	local TerrainFolder = workspace:WaitForChild("Terreno")
		:WaitForChild("Chunks")

	local SpawnHouse = workspace:WaitForChild("SpawnHouse")

	--==================================================
	-- CONFIGURACIÓN
	--==================================================

	local BLOCK_SIZE = Config.BLOCK_SIZE or 4

	local MAX_INTERACTION_BLOCKS = 5
	local MAX_INTERACTION_DISTANCE =
		BLOCK_SIZE * MAX_INTERACTION_BLOCKS

	local BLINK_INTERVAL = 1

	local WHITE = Color3.fromRGB(255, 255, 255)
	local SELECTION_MATERIAL = Enum.Material.SmoothPlastic

	local BREAK_COOLDOWN = 0.12

	--==================================================
	-- ESTADO
	--==================================================

	local CurrentBlock = nil
	local OriginalProperties = nil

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
	-- OBTENER PERSONAJE
	--==================================================

	local function getRootPart()
		local character = Player.Character

		if not character then
			return nil
		end

		return character:FindFirstChild("HumanoidRootPart")
	end

	--==================================================
	-- COMPROBAR DISTANCIA
	--==================================================

	local function isWithinInteractionRange(part)
		local rootPart = getRootPart()

		if not rootPart or not part then
			return false
		end

		local distance = (rootPart.Position - part.Position).Magnitude

		return distance <= MAX_INTERACTION_DISTANCE
	end

	--==================================================
	-- COMPROBAR BLOQUE
	--==================================================

	local function isInteractableBlock(part)
		if not part or not part:IsA("BasePart") then
			return false
		end

		local isTerrain = part:IsDescendantOf(TerrainFolder)
		local isSpawnHouse = part:IsDescendantOf(SpawnHouse)

		if not isTerrain and not isSpawnHouse then
			return false
		end

		return typeof(part:GetAttribute("BlockX")) == "number"
			and typeof(part:GetAttribute("BlockY")) == "number"
			and typeof(part:GetAttribute("BlockZ")) == "number"
	end

	--==================================================
	-- GUARDAR PROPIEDADES ORIGINALES
	--==================================================

	local function getOriginalProperties(part)
		local properties = {
			Color = part.Color,
			Material = part.Material,
			Transparency = part.Transparency,
			UsePartColor = nil
		}

		if part:IsA("UnionOperation") then
			properties.UsePartColor = part.UsePartColor
		end

		return properties
	end

	--==================================================
	-- APLICAR ASPECTO DE SELECCIÓN
	--==================================================

	local function applySelectionAppearance(part)
		part.Color = WHITE
		part.Material = SELECTION_MATERIAL
		part.Transparency = 0

		if part:IsA("UnionOperation") then
			part.UsePartColor = true
		end
	end

	--==================================================
	-- RESTAURAR BLOQUE
	--==================================================

	local function restoreBlock()
		if CurrentBlock
			and CurrentBlock.Parent
			and OriginalProperties then

			CurrentBlock.Color = OriginalProperties.Color
			CurrentBlock.Material = OriginalProperties.Material
			CurrentBlock.Transparency = OriginalProperties.Transparency

			if CurrentBlock:IsA("UnionOperation")
				and OriginalProperties.UsePartColor ~= nil then

				CurrentBlock.UsePartColor =
					OriginalProperties.UsePartColor
			end
		end

		CurrentBlock = nil
		OriginalProperties = nil
		IsWhite = false
	end

	--==================================================
	-- SELECCIÓN Y PARPADEO
	--==================================================

	RunService.RenderStepped:Connect(function()

		-- Si el jugador tiene un bloque equipado,
		-- desactivar completamente la selección blanca.
		if hasBlockToolEquipped() then
			restoreBlock()
			return
		end

		local target = Mouse.Target

		if not isInteractableBlock(target)
			or not isWithinInteractionRange(target) then

			restoreBlock()
			return
		end

		-- Nuevo bloque seleccionado.
		if target ~= CurrentBlock then
			restoreBlock()

			CurrentBlock = target
			OriginalProperties = getOriginalProperties(target)

			LastBlink = os.clock()
			IsWhite = true

			applySelectionAppearance(target)
			return
		end

		-- Parpadeo.
		if os.clock() - LastBlink >= BLINK_INTERVAL then
			LastBlink = os.clock()
			IsWhite = not IsWhite

			if IsWhite then
				applySelectionAppearance(CurrentBlock)
			else
				CurrentBlock.Color = OriginalProperties.Color
				CurrentBlock.Material = OriginalProperties.Material
				CurrentBlock.Transparency = OriginalProperties.Transparency

				if CurrentBlock:IsA("UnionOperation")
					and OriginalProperties.UsePartColor ~= nil then

					CurrentBlock.UsePartColor =
						OriginalProperties.UsePartColor
				end
			end
		end
	end)

	--==================================================
	-- DESTRUIR BLOQUE CON CLICK IZQUIERDO
	--==================================================

	Mouse.Button1Down:Connect(function()

		-- No destruir bloques mientras se utiliza
		-- una herramienta de colocación.
		if hasBlockToolEquipped() then
			return
		end

		local target = Mouse.Target

		if not isInteractableBlock(target) then
			return
		end

		if not isWithinInteractionRange(target) then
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

	--==================================================
	-- CAMBIO DE PERSONAJE
	--==================================================

	Player.CharacterAdded:Connect(function()
		restoreBlock()
	end)

	--==================================================
	-- INICIALIZACIÓN
	--==================================================

	print("[BlockInteraction] Sistema iniciado.")
	print("[BlockInteraction] Terreno y SpawnHouse conectados.")
	print("[BlockInteraction] Rango máximo:", MAX_INTERACTION_BLOCKS, "bloques.")
	print("[BlockInteraction] Selección blanca activada.")
	print("[BlockInteraction] Selección desactivada al equipar bloques.")
