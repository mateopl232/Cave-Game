
-- DayNightCycle
-- ServerScriptService

local ReplicatedStorage = game:GetService("ReplicatedStorage")

-- CONFIGURACIÓN DEL CICLO

local DAY_DURATION = 600
local SUNSET_DURATION = 90
local NIGHT_DURATION = 420
local SUNRISE_DURATION = 90

local CYCLE_DURATION =
	DAY_DURATION
	+ SUNSET_DURATION
	+ NIGHT_DURATION
	+ SUNRISE_DURATION

local START_CLOCK = 7.5 -- 07:30

-- ATRIBUTOS COMPARTIDOS

local START_TIME_ATTRIBUTE = "DayNightCycleStartTime"
local PHASE_ATTRIBUTE = "DayNightPhase"
local NIGHT_ATTRIBUTE = "IsNight"
local CLOCK_ATTRIBUTE = "DayNightClock"

-- CALCULAR LA FASE ACTUAL

local function getPhase(elapsed)
	if elapsed < DAY_DURATION then
		return "Day"

	elseif elapsed < DAY_DURATION + SUNSET_DURATION then
		return "Sunset"

	elseif elapsed < DAY_DURATION + SUNSET_DURATION + NIGHT_DURATION then
		return "Night"

	else
		return "Sunrise"
	end
end

-- INICIAR CICLO

local startTime = workspace:GetServerTimeNow()

ReplicatedStorage:SetAttribute(START_TIME_ATTRIBUTE, startTime)
ReplicatedStorage:SetAttribute(PHASE_ATTRIBUTE, "Day")
ReplicatedStorage:SetAttribute(NIGHT_ATTRIBUTE, false)
ReplicatedStorage:SetAttribute(CLOCK_ATTRIBUTE, START_CLOCK)

print("[DayNightCycle] Ciclo iniciado a las 07:30.")

-- ACTUALIZAR FASE

local previousPhase = nil

while true do
	local currentTime = workspace:GetServerTimeNow()

	local elapsed = (currentTime - startTime) % CYCLE_DURATION

	local phase = getPhase(elapsed)

	local gameClock = (
		START_CLOCK + (elapsed / CYCLE_DURATION) * 24
	) % 24

	ReplicatedStorage:SetAttribute(CLOCK_ATTRIBUTE, gameClock)

	if phase ~= previousPhase then
		previousPhase = phase

		ReplicatedStorage:SetAttribute(PHASE_ATTRIBUTE, phase)
		ReplicatedStorage:SetAttribute(NIGHT_ATTRIBUTE, phase == "Night")

		print("[DayNightCycle] Fase actual:", phase)
	end

	task.wait(0.25)
end
