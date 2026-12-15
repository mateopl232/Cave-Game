
-- CursorController
-- StarterPlayer > StarterPlayerScripts

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")

local Player = Players.LocalPlayer

local ACTION_NAME = "CaveGameCursorController"
local TOGGLE_KEY = Enum.KeyCode.Backquote

local cursorUnlocked = false

-- Estado del cursor
local function updateCursor()
	Player:SetAttribute("CursorUnlocked", cursorUnlocked)

	if cursorUnlocked then
		-- Cursor libre para utilizar el inventario.
		UserInputService.MouseBehavior = Enum.MouseBehavior.Default
		UserInputService.MouseIconEnabled = true
	else
		-- Cursor centrado para jugar en primera persona.
		UserInputService.MouseBehavior = Enum.MouseBehavior.LockCenter
		UserInputService.MouseIconEnabled = false
	end
end

-- Alternar estado
local function toggleCursor()
	cursorUnlocked = not cursorUnlocked
	updateCursor()

	print(
		"[CursorController]",
		cursorUnlocked and "CURSOR LIBRE" or "CURSOR BLOQUEADO"
	)
end

-- Detectar la tecla
UserInputService.InputBegan:Connect(function(input, gameProcessed)
	if input.KeyCode == TOGGLE_KEY then
		if gameProcessed then
			return
		end

		toggleCursor()
	end
end)

-- Aplicar después de actualizar la cámara de Roblox.
RunService:BindToRenderStep(
	ACTION_NAME,
	Enum.RenderPriority.Camera.Value + 1,
	updateCursor
)

-- Estado inicial
updateCursor()

-- Recuperar el estado al volver a la ventana del juego.
UserInputService.WindowFocused:Connect(function()
	updateCursor()
end)
