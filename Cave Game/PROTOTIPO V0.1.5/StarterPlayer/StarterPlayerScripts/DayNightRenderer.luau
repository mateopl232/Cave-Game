
-- DayNightRenderer
-- StarterPlayer > StarterPlayerScripts

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Lighting = game:GetService("Lighting")

-- CONFIGURACIÓN

local DAY_DURATION = 600
local SUNSET_DURATION = 90
local NIGHT_DURATION = 420
local SUNRISE_DURATION = 90

local CYCLE_DURATION =
	DAY_DURATION
	+ SUNSET_DURATION
	+ NIGHT_DURATION
	+ SUNRISE_DURATION

local START_CLOCK = 7.5

local START_TIME_ATTRIBUTE = "DayNightCycleStartTime"

-- ESPERAR AL SERVIDOR

local startTime = ReplicatedStorage:GetAttribute(START_TIME_ATTRIBUTE)

while typeof(startTime) ~= "number" do
	ReplicatedStorage:GetAttributeChangedSignal(
		START_TIME_ATTRIBUTE
	):Wait()

	startTime = ReplicatedStorage:GetAttribute(START_TIME_ATTRIBUTE)
end

-- CONFIGURACIÓN VISUAL DE CADA FASE

local Styles = {
	Day = {
		Brightness = 2.2,
		Ambient = Color3.fromRGB(110, 110, 110),
		OutdoorAmbient = Color3.fromRGB(140, 140, 140),
		ColorShift_Top = Color3.fromRGB(255, 255, 255),
		ColorShift_Bottom = Color3.fromRGB(255, 255, 255),
		ExposureCompensation = 0,
	},

	Sunset = {
		Brightness = 1.5,
		Ambient = Color3.fromRGB(105, 72, 65),
		OutdoorAmbient = Color3.fromRGB(150, 95, 75),
		ColorShift_Top = Color3.fromRGB(255, 160, 100),
		ColorShift_Bottom = Color3.fromRGB(255, 130, 100),
		ExposureCompensation = -0.1,
	},

	Night = {
		Brightness = 0.45,
		Ambient = Color3.fromRGB(20, 25, 45),
		OutdoorAmbient = Color3.fromRGB(35, 45, 70),
		ColorShift_Top = Color3.fromRGB(80, 100, 160),
		ColorShift_Bottom = Color3.fromRGB(50, 60, 110),
		ExposureCompensation = -0.4,
	},

	Sunrise = {
		Brightness = 1.4,
		Ambient = Color3.fromRGB(115, 85, 75),
		OutdoorAmbient = Color3.fromRGB(160, 115, 95),
		ColorShift_Top = Color3.fromRGB(255, 185, 130),
		ColorShift_Bottom = Color3.fromRGB(255, 165, 125),
		ExposureCompensation = -0.05,
	},
}

-- INTERPOLACIÓN

local function smoothStep(alpha)
	return alpha * alpha * (3 - 2 * alpha)
end

local function lerpValue(a, b, alpha)
	return a + (b - a) * alpha
end

local function interpolateStyle(styleA, styleB, alpha)
	alpha = smoothStep(math.clamp(alpha, 0, 1))

	Lighting.Brightness = lerpValue(
		styleA.Brightness,
		styleB.Brightness,
		alpha
	)

	Lighting.Ambient = styleA.Ambient:Lerp(
		styleB.Ambient,
		alpha
	)

	Lighting.OutdoorAmbient = styleA.OutdoorAmbient:Lerp(
		styleB.OutdoorAmbient,
		alpha
	)

	Lighting.ColorShift_Top = styleA.ColorShift_Top:Lerp(
		styleB.ColorShift_Top,
		alpha
	)

	Lighting.ColorShift_Bottom = styleA.ColorShift_Bottom:Lerp(
		styleB.ColorShift_Bottom,
		alpha
	)

	Lighting.ExposureCompensation = lerpValue(
		styleA.ExposureCompensation,
		styleB.ExposureCompensation,
		alpha
	)
end

-- ACTUALIZACIÓN DEL RELOJ Y LA ILUMINACIÓN

local function updateLighting()
	local currentTime = workspace:GetServerTimeNow()

	local elapsed = (currentTime - startTime) % CYCLE_DURATION

	-- Reloj del juego: 07:30 hasta 07:30 del siguiente ciclo.

	local gameClock = (
		START_CLOCK + (elapsed / CYCLE_DURATION) * 24
	) % 24

	Lighting.ClockTime = gameClock

	-- DÍA

	if elapsed < DAY_DURATION then
		interpolateStyle(
			Styles.Day,
			Styles.Day,
			0
		)

		-- ATARDECER

	elseif elapsed < DAY_DURATION + SUNSET_DURATION then
		local sunsetElapsed = elapsed - DAY_DURATION

		if sunsetElapsed < 60 then
			local alpha = sunsetElapsed / 60

			interpolateStyle(
				Styles.Day,
				Styles.Sunset,
				alpha
			)
		else
			local alpha = (sunsetElapsed - 60) / 30

			interpolateStyle(
				Styles.Sunset,
				Styles.Night,
				alpha
			)
		end

		-- NOCHE

	elseif elapsed < DAY_DURATION + SUNSET_DURATION + NIGHT_DURATION then
		interpolateStyle(
			Styles.Night,
			Styles.Night,
			0
		)

		-- AMANECER

	else
		local sunriseElapsed =
			elapsed
		- DAY_DURATION
		- SUNSET_DURATION
		- NIGHT_DURATION

		if sunriseElapsed < 30 then
			local alpha = sunriseElapsed / 30

			interpolateStyle(
				Styles.Night,
				Styles.Sunrise,
				alpha
			)
		else
			local alpha = (sunriseElapsed - 30) / 60

			interpolateStyle(
				Styles.Sunrise,
				Styles.Day,
				alpha
			)
		end
	end
end

-- BUCLE VISUAL

RunService.RenderStepped:Connect(updateLighting)

print("[DayNightRenderer] Sistema de iluminación iniciado.")
