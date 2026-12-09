-- StarterPlayer > StarterPlayerScripts > Client > Controllers > AmbientSoundController
-- The building's sound on your screen: a low room tone indoors, wind outdoors, and every
-- so often a sound somewhere near you (a creak, three knocks, a whisper, footsteps above,
-- a music box...), only while you're hunting. Sounds are listed in ReplicatedStorage > Modules > SoundConfig.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local SoundConfig = require(ReplicatedStorage:WaitForChild("Modules"):WaitForChild("SoundConfig"))

local AmbientSoundController = {}

local player = Players.LocalPlayer
local rng = Random.new()
local indoor, outdoor

local function isIndoors(position)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { player.Character }
	return Workspace:Raycast(position, Vector3.new(0, 60, 0), params) ~= nil
end

local function fade(sound, target)
	if sound then
		sound.Volume = sound.Volume + (target - sound.Volume) * 0.15
	end
end

local function randomSoundNear(position)
	local name = SoundConfig.RANDOM_EVENTS[rng:NextInteger(1, #SoundConfig.RANDOM_EVENTS)]
	if not SoundConfig.pickId(name) then
		return
	end
	local angle = rng:NextNumber(0, math.pi * 2)
	local distance = rng:NextNumber(12, 32)
	local height = name == "Footsteps" and 12 or rng:NextNumber(-2, 6)
	local spot = position + Vector3.new(math.cos(angle) * distance, height, math.sin(angle) * distance)
	local attachment = Instance.new("Attachment")
	attachment.WorldPosition = spot
	attachment.Parent = Workspace.Terrain
	SoundConfig.play(name, attachment, 0.1)
	task.delay(20, function()
		attachment:Destroy()
	end)
end

function AmbientSoundController.init() end

function AmbientSoundController.start()
	indoor = SoundConfig.make("AmbienceIndoor")
	outdoor = SoundConfig.make("AmbienceOutdoor")
	local indoorVolume = indoor and indoor.Volume or 0
	local outdoorVolume = outdoor and outdoor.Volume or 0
	if indoor then
		indoor.Volume = 0
		indoor:Play()
	end
	if outdoor then
		outdoor.Volume = 0
		outdoor:Play()
	end
	local nextEvent = os.clock() + rng:NextNumber(SoundConfig.RANDOM_GAP[1], SoundConfig.RANDOM_GAP[2])
	while true do
		task.wait(0.25)
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if root then
			local inside = isIndoors(root.Position)
			-- the manor is a safe place: a quiet room tone, and nothing creaks or whispers there
			local hunting = player:GetAttribute("InMatch") == true
			local room = hunting and indoorVolume or indoorVolume * 0.35
			fade(indoor, inside and room or room * 0.2)
			fade(outdoor, inside and outdoorVolume * 0.25 or outdoorVolume)
			if hunting and inside and os.clock() >= nextEvent then
				nextEvent = os.clock() + rng:NextNumber(SoundConfig.RANDOM_GAP[1], SoundConfig.RANDOM_GAP[2])
				local ok, err = pcall(randomSoundNear, root.Position)
				if not ok then
					warn("[Ambience] " .. tostring(err))
				end
			end
		end
	end
end

return AmbientSoundController
