-- StarterPlayer > StarterPlayerScripts > Client > Controllers > WeatherController
-- Rain, splashes and lightning, drawn on your own computer around your camera
-- (so it costs the server nothing). The server (AmbienceService) decides when
-- lightning strikes so every player sees the same flash.
-- Tuning lives in ReplicatedStorage > Modules > WeatherConfig.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local Lighting = game:GetService("Lighting")
local SoundService = game:GetService("SoundService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Modules = ReplicatedStorage:WaitForChild("Modules")
local WeatherConfig = require(Modules:WaitForChild("WeatherConfig"))
local Remotes = require(Modules:WaitForChild("Remotes"))

local SOFT_TEXTURE = "rbxasset://textures/particles/smoke_main.dds"
local MAX_RATE_PER_EMITTER = 400 -- Roblox caps a single emitter, so heavy rain uses several

local player = Players.LocalPlayer

local WeatherController = {}

local rainPart = nil
local rainEmitter = nil
local splashAttachment = nil
local splashEmitter = nil
local splashBudget = 0
local splashParams = nil
local rng = Random.new()
local flash = nil
local indoors = false
local indoorCheckAt = 0
local roofParams = RaycastParams.new()
roofParams.FilterType = Enum.RaycastFilterType.Exclude

local function makeHolder(name, size)
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Transparency = 1
	part.Size = size
	part.Parent = Workspace.CurrentCamera or Workspace
	return part
end

-- How much rain this computer can handle (Roblox graphics quality 1-10; 0 = automatic).
local function qualityScale()
	local ok, level = pcall(function()
		return UserSettings():GetService("UserGameSettings").SavedQualityLevel.Value
	end)
	if not ok or type(level) ~= "number" or level == 0 then
		return 1
	end
	return math.clamp(level / 7, 0.3, 1)
end

local function buildRain()
	local area = WeatherConfig.RAIN_AREA
	rainPart = makeHolder("RainCloud", Vector3.new(area, 1, area))

	rainEmitter = Instance.new("ParticleEmitter")
	rainEmitter.Name = "Rain"
	rainEmitter.Texture = SOFT_TEXTURE
	rainEmitter.Color = ColorSequence.new(WeatherConfig.RAIN_COLOR)
	rainEmitter.LightInfluence = 0.8
	rainEmitter.LightEmission = 0.3
	rainEmitter.Orientation = Enum.ParticleOrientation.VelocityParallel
	rainEmitter.Squash = NumberSequence.new(-3) -- stretch each drop into a long streak
	rainEmitter.Size = NumberSequence.new(0.45)
	rainEmitter.Brightness = 2
	rainEmitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.08, 0.3), NumberSequenceKeypoint.new(1, 0.4),
	})
	rainEmitter.Lifetime = NumberRange.new(0.75, 0.95)
	rainEmitter.Speed = NumberRange.new(WeatherConfig.RAIN_SPEED * 0.9, WeatherConfig.RAIN_SPEED * 1.1)
	rainEmitter.EmissionDirection = Enum.NormalId.Bottom
	rainEmitter.Shape = Enum.ParticleEmitterShape.Box
	rainEmitter.Acceleration = WeatherConfig.RAIN_WIND
	local total = WeatherConfig.RAIN_RATE * qualityScale()
	local emitters = math.max(1, math.ceil(total / MAX_RATE_PER_EMITTER))
	rainEmitter.Rate = total / emitters
	rainEmitter.Parent = rainPart
	for _ = 2, emitters do
		rainEmitter:Clone().Parent = rainPart
	end

	-- One attachment that hops around the ground and emits a little splash each time.
	local splashHolder = makeHolder("RainSplashes", Vector3.new(1, 1, 1))
	splashAttachment = Instance.new("Attachment")
	splashAttachment.Parent = splashHolder
	splashEmitter = Instance.new("ParticleEmitter")
	splashEmitter.Name = "Splash"
	splashEmitter.Texture = SOFT_TEXTURE
	splashEmitter.Color = ColorSequence.new(WeatherConfig.RAIN_COLOR)
	splashEmitter.LightInfluence = 0.8
	splashEmitter.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.12), NumberSequenceKeypoint.new(1, 0.02) })
	splashEmitter.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.4), NumberSequenceKeypoint.new(1, 1) })
	splashEmitter.Lifetime = NumberRange.new(0.15, 0.3)
	splashEmitter.Speed = NumberRange.new(4, 9)
	splashEmitter.SpreadAngle = Vector2.new(70, 70)
	splashEmitter.Acceleration = Vector3.new(0, -50, 0)
	splashEmitter.Rate = 0
	splashEmitter.Parent = splashAttachment

	splashParams = RaycastParams.new()
	splashParams.FilterType = Enum.RaycastFilterType.Exclude
	splashParams.IgnoreWater = false

	if WeatherConfig.RAIN_SOUND_ID ~= "" then
		local sound = Instance.new("Sound")
		sound.Name = "RainLoop"
		sound.SoundId = WeatherConfig.RAIN_SOUND_ID
		sound.Volume = WeatherConfig.RAIN_VOLUME
		sound.Looped = true
		sound.Parent = SoundService
		sound:Play()
	end
end

-- Under a roof? Then no rain and no splashes (checked a few times a second).
local function updateIndoors(position)
	local now = os.clock()
	if now < indoorCheckAt then
		return
	end
	indoorCheckAt = now + 0.25
	local character = player.Character
	roofParams.FilterDescendantsInstances = character and { character, Workspace.CurrentCamera } or { Workspace.CurrentCamera }
	local hit = Workspace:Raycast(position, Vector3.new(0, 150, 0), roofParams)
	local now_indoors = hit ~= nil and hit.Instance.Transparency < 0.9
	if now_indoors ~= indoors then
		indoors = now_indoors
		for _, emitter in ipairs(rainPart:GetChildren()) do
			if emitter:IsA("ParticleEmitter") then
				emitter.Enabled = not indoors
			end
		end
	end
end

local function updateRain(dt)
	local camera = Workspace.CurrentCamera
	if not camera or not rainPart then
		return
	end
	local position = camera.CFrame.Position
	updateIndoors(position)
	if indoors then
		splashBudget = 0
		return
	end
	-- Lead the cloud a little in the wind and ahead of where you're looking.
	local look = camera.CFrame.LookVector
	local ahead = Vector3.new(look.X, 0, look.Z) * 20
	rainPart.CFrame = CFrame.new(position + Vector3.new(0, WeatherConfig.RAIN_HEIGHT, 0) + ahead - WeatherConfig.RAIN_WIND * 0.5)

	-- Splashes on whatever is under the rain near you.
	splashBudget = splashBudget + WeatherConfig.SPLASHES_PER_SECOND * qualityScale() * dt
	local character = player.Character
	splashParams.FilterDescendantsInstances = character and { character, camera } or { camera }
	local radius = WeatherConfig.SPLASH_RADIUS
	local tries = 0
	while splashBudget >= 1 and tries < 12 do
		splashBudget = splashBudget - 1
		tries = tries + 1
		local offset = Vector3.new(rng:NextNumber(-radius, radius), 0, rng:NextNumber(-radius, radius))
		local origin = position + ahead + offset + Vector3.new(0, 60, 0)
		local hit = Workspace:Raycast(origin, Vector3.new(0, -160, 0), splashParams)
		if hit then
			splashAttachment.WorldCFrame = CFrame.lookAt(hit.Position, hit.Position + hit.Normal) * CFrame.Angles(-math.pi / 2, 0, 0)
			splashEmitter:Emit(2)
		end
	end
	splashBudget = math.min(splashBudget, 4)
end

-- Lightning -----------------------------------------------------------------------------------

local function strike(direction, seed)
	if not flash then
		flash = Instance.new("ColorCorrectionEffect")
		flash.Name = "LightningFlash"
		flash.Parent = Lighting -- a local copy: only this player's screen
	end
	local pattern = Random.new(typeof(seed) == "number" and seed or 1)
	task.spawn(function()
		local flickers = pattern:NextInteger(2, 3)
		for i = 1, flickers do
			flash.Brightness = pattern:NextNumber(0.35, 0.6) * (indoors and WeatherConfig.INDOOR_FLASH or 1)
			flash.Contrast = -0.1
			flash.TintColor = Color3.fromRGB(205, 215, 255)
			task.wait(pattern:NextNumber(0.04, 0.08))
			flash.Brightness = 0
			flash.Contrast = 0
			flash.TintColor = Color3.new(1, 1, 1)
			if i < flickers then
				task.wait(pattern:NextNumber(0.05, 0.14))
			end
		end
	end)
	if WeatherConfig.THUNDER_SOUND_ID ~= "" then
		local delayRange = WeatherConfig.THUNDER_DELAY
		task.delay(pattern:NextNumber(delayRange[1], delayRange[2]), function()
			local sound = Instance.new("Sound")
			sound.SoundId = WeatherConfig.THUNDER_SOUND_ID
			sound.Volume = WeatherConfig.THUNDER_VOLUME
			sound.Parent = SoundService
			sound:Play()
			sound.Ended:Once(function()
				sound:Destroy()
			end)
		end)
	end
end

function WeatherController.init() end

function WeatherController.start()
	if WeatherConfig.RAIN_ENABLED then
		buildRain()
		RunService.RenderStepped:Connect(function(dt)
			local ok, err = pcall(updateRain, dt)
			if not ok then
				warn("[RocketRumble] Rain update failed: " .. tostring(err))
			end
		end)
	end
	local worldFx = Remotes.get("WorldFx")
	if worldFx then
		worldFx.OnClientEvent:Connect(function(kind, direction, seed)
			if kind == "lightning" then
				strike(direction, seed)
			end
		end)
	end
end

return WeatherController
