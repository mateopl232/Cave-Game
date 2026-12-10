
		local LightingEngine = {}

		local ReplicatedStorage = game:GetService("ReplicatedStorage")
		local BlockDatabase = require(
			ReplicatedStorage:WaitForChild("BlockDatabase")
		)
		

		local MAX_LIGHT = 15
		local OPAQUE_LIGHT = 15

		local Directions = {
			{ 1, 0, 0 },
			{-1, 0, 0 },
			{ 0, 1, 0 },
			{ 0,-1, 0 },
			{ 0, 0, 1 },
			{ 0, 0,-1 },
		}

		local function getOpacity(blockID)
			if blockID == nil then
				return 0
			end

			return BlockDatabase.GetLightOpacityByID(blockID) or 0
		end

		-- El aire pierde un nivel.
		-- Los bloques transparentes utilizan su propia opacidad.
		local function getAttenuation(blockID, opacity)
			if blockID == nil then
			return 1
		end

		return opacity
		end

		function LightingEngine.ComputeSkyLight(
			minX, maxX,
			minY, maxY,
			minZ, maxZ,
			getBlockID
		)
			assert(type(getBlockID) == "function", "getBlockID debe ser una función")
			assert(minX <= maxX and minY <= maxY and minZ <= maxZ,
				"Rangos de iluminación inválidos")

			local sizeX = maxX - minX + 1
			local sizeY = maxY - minY + 1
			local sizeZ = maxZ - minZ + 1

			local totalCells = sizeX * sizeY * sizeZ
			local light = table.create(totalCells, 0)

			local function getIndex(x, y, z)
				return (
					((y - minY) * sizeZ + (z - minZ)) * sizeX
						+ (x - minX)
				) + 1
			end

			local function isInside(x, y, z)
				return x >= minX and x <= maxX
					and y >= minY and y <= maxY
					and z >= minZ and z <= maxZ
			end

			-- FASE 1: calcular la luz solar vertical.
			for x = minX, maxX do
				for z = minZ, maxZ do
					local sunlight = MAX_LIGHT

					for y = maxY, minY, -1 do
						local blockID = getBlockID(x, y, z)
						local opacity = getOpacity(blockID)

						sunlight = math.max(0, sunlight - opacity)

						light[getIndex(x, y, z)] = sunlight
					end
				end
			end

			-- FASE 2: propagar la luz en seis direcciones.
			local queue = {}
			local head = 1
			local tail = 0

			for index = 1, totalCells do
				if light[index] > 0 then
					tail += 1
					queue[tail] = index
				end
			end

			while head <= tail do
				local index = queue[head]
				head += 1

				local currentLight = light[index]

				if currentLight > 0 then
					local zeroIndex = index - 1

					local x = (zeroIndex % sizeX) + minX

					local z = (
						math.floor(zeroIndex / sizeX) % sizeZ
					) + minZ

					local y = (
						math.floor(zeroIndex / (sizeX * sizeZ))
					) + minY

					for _, direction in ipairs(Directions) do
						local nx = x + direction[1]
						local ny = y + direction[2]
						local nz = z + direction[3]

						if isInside(nx, ny, nz) then
							local neighborIndex = getIndex(nx, ny, nz)
							local neighborID = getBlockID(nx, ny, nz)
							local opacity = getOpacity(neighborID)

							if opacity < OPAQUE_LIGHT then
						local attenuation = getAttenuation(neighborID, opacity)
								local newLight = currentLight - attenuation

								if newLight > light[neighborIndex] then
									light[neighborIndex] = newLight

									tail += 1
									queue[tail] = neighborIndex
								end
							end
						end
					end
				end
			end

			-- FASE 3: devolver los resultados.
			local result = {
				MinX = minX,
				MaxX = maxX,
				MinY = minY,
				MaxY = maxY,
				MinZ = minZ,
				MaxZ = maxZ,
				SizeX = sizeX,
				SizeY = sizeY,
				SizeZ = sizeZ,
			}

			function result:GetLight(x, y, z)
				if not isInside(x, y, z) then
					return 0
				end

				return light[getIndex(x, y, z)] or 0	
			end

			return result
		end

		return LightingEngine
