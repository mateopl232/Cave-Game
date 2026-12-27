-- MobDatabase
-- ReplicatedStorage

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MobDatabase = {}

--==================================================
-- VALORES PERMITIDOS
--==================================================

MobDatabase.Type = {
	Animal = "Animal",
	Undead = "Undead",
	Human = "Human"
}

MobDatabase.Behavior = {
	Passive = "Passive",       -- Nunca ataca.
	Neutral = "Neutral",       -- Solo ataca si le pegan.
	Aggressive = "Aggressive"  -- Ataca al ver a un jugador.
}

MobDatabase.Status = {
	Alive = "Alive",
	Dead = "Dead"
}

-- Carpeta de ReplicatedStorage.Entities para cada tipo.
local TypeFolders = {
	Animal = "Animal",
	Undead = "Dead",
	Human = "Human"
}

local Type = MobDatabase.Type
local Behavior = MobDatabase.Behavior

--==================================================
-- MOBS (ID es la clave primaria: única y no se reutiliza)
--==================================================

local Mobs = {
	{
		ID = 1,
		Name = "Sheep",
		Type = Type.Animal,
		Behavior = Behavior.Passive,
		MaxHealth = 8,
		WalkSpeed = 6
	},
	{
		ID = 2,
		Name = "Cow",
		Type = Type.Animal,
		Behavior = Behavior.Passive,
		MaxHealth = 10,
		WalkSpeed = 6
	},
	{
		ID = 3,
		Name = "Pig",
		Type = Type.Animal,
		Behavior = Behavior.Passive,
		MaxHealth = 10,
		WalkSpeed = 6
	},
	{
		ID = 4,
		Name = "Chicken",
		Type = Type.Animal,
		Behavior = Behavior.Passive,
		MaxHealth = 4,
		WalkSpeed = 5
	},

	-- PLACEHOLDER: Undead (modelo en Entities > Dead)
	-- {
	-- 	ID = 5,
	-- 	Name = "UndeadPlaceholder",
	-- 	Type = Type.Undead,
	-- 	Behavior = Behavior.Aggressive,
	-- 	MaxHealth = 20,
	-- 	WalkSpeed = 8
	-- },

	-- PLACEHOLDER: Human (modelo en Entities > Human)
	-- {
	-- 	ID = 6,
	-- 	Name = "HumanPlaceholder",
	-- 	Type = Type.Human,
	-- 	Behavior = Behavior.Neutral,
	-- 	MaxHealth = 20,
	-- 	WalkSpeed = 8
	-- },
}

--==================================================
-- ÍNDICES Y VALIDACIÓN
--==================================================

local ByID = {}
local ByName = {}

for _, mob in ipairs(Mobs) do
	assert(type(mob.ID) == "number", "[MobDatabase] Hay un mob sin ID.")
	assert(type(mob.Name) == "string", "[MobDatabase] Mob sin Name, ID: " .. mob.ID)
	assert(not ByID[mob.ID], "[MobDatabase] ID repetido: " .. mob.ID)
	assert(not ByName[mob.Name], "[MobDatabase] Nombre repetido: " .. mob.Name)
	assert(Type[mob.Type], "[MobDatabase] Type inválido en " .. mob.Name)
	assert(Behavior[mob.Behavior], "[MobDatabase] Behavior inválido en " .. mob.Name)

	table.freeze(mob)
	ByID[mob.ID] = mob
	ByName[mob.Name] = mob
end

--==================================================
-- CONSULTAS
--==================================================

function MobDatabase.GetMobByID(id)
	return ByID[id]
end

function MobDatabase.GetMobByName(name)
	return ByName[name]
end

function MobDatabase.IsValidID(id)
	return ByID[id] ~= nil
end

function MobDatabase.GetMobsByType(mobType)
	local result = {}

	for _, mob in ipairs(Mobs) do
		if mob.Type == mobType then
			table.insert(result, mob)
		end
	end

	return result
end

-- Devuelve el modelo original. Hay que clonarlo antes de usarlo.
function MobDatabase.GetTemplate(id)
	local mob = ByID[id]

	if not mob then
		return nil
	end

	local entities = ReplicatedStorage:WaitForChild("Entities")
	local folder = entities:WaitForChild(TypeFolders[mob.Type])

	return folder:FindFirstChild(mob.Name)
end

return MobDatabase