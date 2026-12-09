-- ServerScriptService > Server > Services > AmbienceService
-- Sets the Dark Souls mood for everyone: lighting, fog, clouds, colour grading
-- and other post-processing, wet floors, and the timing of lightning strikes.
-- All the numbers are in ReplicatedStorage > Modules > WeatherConfig.

local Workspace = game:GetService("Workspace")
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local WeatherConfig = require(ReplicatedStorage:WaitForChild("Modules"):WaitForChild("WeatherConfig"))
local Net = require(script.Parent.Parent:WaitForChild("Net"))

local AmbienceService = {}

local services = nil

local function apply(instance, props)
	for key, value in pairs(props) do
		local ok, err = pcall(function()
			instance[key] = value
		end)
		if not ok then
			warn("[RocketRumble] Ambience: couldn't set " .. instance.ClassName .. "." .. key .. ": " .. tostring(err))
		end
	end
end

-- Replaces any existing effect of this class with a fresh, configured one.
local function effect(className, name, props, parent)
	for _, child in ipairs(parent:GetChildren()) do
		if child:IsA(className) then
			child:Destroy()
		end
	end
	local inst = Instance.new(className)
	inst.Name = name
	apply(inst, props)
	inst.Parent = parent
	return inst
end

local function setupLighting()
	apply(Lighting, WeatherConfig.LIGHTING)
	effect("Atmosphere", "StormAtmosphere", WeatherConfig.ATMOSPHERE, Lighting)
	effect("ColorCorrectionEffect", "DarkGrade", WeatherConfig.COLOR_GRADE, Lighting)
	effect("BloomEffect", "EmberBloom", WeatherConfig.BLOOM, Lighting)
	effect("SunRaysEffect", "PaleRays", WeatherConfig.SUN_RAYS, Lighting)
	effect("DepthOfFieldEffect", "DistantBlur", WeatherConfig.DEPTH_OF_FIELD, Lighting)

	local sky = effect("Sky", "StormSky", { CelestialBodiesShown = false, StarCount = 0 }, Lighting)
	sky.SunAngularSize = 0
	sky.MoonAngularSize = 0

	local terrain = Workspace:FindFirstChildOfClass("Terrain")
	if terrain then
		effect("Clouds", "StormClouds", WeatherConfig.CLOUDS, terrain)
	end
end

local function wetFloors()
	-- Only the outdoor surfaces get wet (the mall's floors stay dry and dusty).
	local outdoors = services.MapService.getOutdoors and services.MapService.getOutdoors()
	local structures = outdoors and { outdoors } or { Workspace:FindFirstChild("Floor"), services.MapService.getStructures() }
	for _, folder in ipairs(structures) do
		if folder then
			for _, part in ipairs(folder:GetDescendants()) do
				if part:IsA("BasePart") and part.Material ~= Enum.Material.Neon and part.Material ~= Enum.Material.Fabric
					and part.Transparency < 1 and part.Size.Y <= 4 and part.Size.X * part.Size.Z >= 16 then
					part.Reflectance = WeatherConfig.WET_REFLECTANCE -- flat, walkable surfaces look wet
				end
			end
		end
	end
end

local function lightningLoop()
	local rng = Random.new()
	local worldFx = Net.get("WorldFx")
	while true do
		task.wait(rng:NextNumber(WeatherConfig.LIGHTNING_MIN_GAP, WeatherConfig.LIGHTNING_MAX_GAP))
		if worldFx then
			-- Direction of the strike (for the flash) and a seed so every client flickers the same way.
			local angle = rng:NextNumber(0, math.pi * 2)
			worldFx:FireAllClients("lightning", Vector3.new(math.cos(angle), 0, math.sin(angle)), rng:NextInteger(1, 1e6))
		end
	end
end

function AmbienceService.init(allServices)
	services = allServices
end

function AmbienceService.start()
	local ok, err = pcall(setupLighting)
	if not ok then
		warn("[RocketRumble] Ambience lighting failed: " .. tostring(err))
	end
	ok, err = pcall(wetFloors)
	if not ok then
		warn("[RocketRumble] Ambience wet floors failed: " .. tostring(err))
	end
	task.spawn(lightningLoop)
end

return AmbienceService
