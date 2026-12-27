-- CursorController
-- StarterPlayer > StarterPlayerScripts

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Player = Players.LocalPlayer

local ACTION_NAME = "CaveGameCursorController"
local TOGGLE_KEY = Enum.KeyCode.Backquote

-- true = Backpack abierta y cursor libre.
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

local function setCursorUnlocked(unlocked)
	if cursorUnlocked == unlocked then
		return
	end

	cursorUnlocked = unlocked
	updateCursor()

	print(
		"[CursorController]",
		cursorUnlocked and "CURSOR LIBRE" or "CURSOR BLOQUEADO"
	)
end

-- Detectar las teclas
UserInputService.InputBegan:Connect(function(input, gameProcessed)
	-- Esc se comprueba antes que gameProcessed,
	-- porque Roblox lo usa para abrir su menú.
	if input.KeyCode == Enum.KeyCode.Escape then
		setCursorUnlocked(false)
		return
	end

	if input.KeyCode == TOGGLE_KEY and not gameProcessed then
		setCursorUnlocked(not cursorUnlocked)
	end
end)

-- También cubre abrir el menú con el botón de Roblox.
GuiService.MenuOpened:Connect(function()
	setCursorUnlocked(false)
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
UserInputService.WindowFocused:Connect(updateCursor)