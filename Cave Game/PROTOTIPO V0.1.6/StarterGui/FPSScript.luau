
local RunService = game:GetService("RunService")

local label = script.Parent

local elapsedTime = 0
local frameCount = 0

local UPDATE_INTERVAL = 0.5

RunService.PreRender:Connect(function(deltaTime)
	elapsedTime += deltaTime
	frameCount += 1

	if elapsedTime >= UPDATE_INTERVAL then
		local fps = math.round(frameCount / elapsedTime)

		label.Text = "FPS: " .. fps

		frameCount = 0
		elapsedTime = 0
	end
end)
