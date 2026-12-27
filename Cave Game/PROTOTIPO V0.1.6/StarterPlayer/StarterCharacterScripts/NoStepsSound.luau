local character = script.Parent
local rootPart = character:WaitForChild("HumanoidRootPart")

local runningSound = rootPart:WaitForChild("Running", 5)
if runningSound then
	runningSound.Volume = 0
end
