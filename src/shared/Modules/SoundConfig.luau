-- ReplicatedStorage > Modules > SoundConfig
-- Every sound in the game, by name. Paste a Roblox audio id ("rbxassetid://123...") into a slot;
-- an empty slot is simply silent, so the game works before the sounds are filled in.
-- Find sounds in Studio: View > Toolbox > Audio, search e.g. "door creak", right-click > Copy Asset ID.
-- A list means "pick one at random each time".

local SoundService = game:GetService("SoundService")

local SoundConfig = {}

SoundConfig.SOUNDS = {
	-- the house (played by HouseService at the object)
	DoorOpen = { ids = { "rbxassetid://9120839010", "rbxassetid://9120839174" }, volume = 0.7, range = 50 },
	DoorClose = { ids = { "rbxassetid://122398964277913", "rbxassetid://111763202035471" }, volume = 0.7, range = 50 },
	DoorSlam = { ids = { "rbxassetid://121982576409852", "rbxassetid://1837829565", "rbxassetid://101275852749396" }, volume = 1.2, range = 120 },
	Switch = { ids = { "rbxassetid://9120484192" }, volume = 0.5, range = 25 },
	FuseOff = { ids = { "rbxassetid://135847326073354" }, volume = 1.0, range = 90 },
	FuseOn = { ids = { "rbxassetid://93580349939446" }, volume = 1.0, range = 90 },
	BulbBurst = { ids = { "rbxassetid://121872762745603", "rbxassetid://79926859300113" }, volume = 0.9, range = 60 },

	-- ambience (AmbientSoundController, on each player's screen)
	AmbienceIndoor = { ids = { "rbxassetid://9043360237" }, volume = 0.45, looped = true },   -- low drone / room tone
	AmbienceOutdoor = { ids = { "rbxassetid://81404060588532" }, volume = 0.35, looped = true },  -- wind, distant city
	Creak = { ids = { "rbxassetid://9114493567", "rbxassetid://9114493461", "rbxassetid://9114493393" }, volume = 0.7, range = 70 },                -- floorboards, pipes settling
	Knock = { ids = { "rbxassetid://9120918417", "rbxassetid://17594884733" }, volume = 0.8, range = 80 },                -- three knocks on a wall
	Whisper = { ids = { "rbxassetid://133571705093198", "rbxassetid://89930215709196" }, volume = 0.6, range = 30 },
	Footsteps = { ids = { "rbxassetid://86695209227646" }, volume = 0.7, range = 60 },            -- someone walking upstairs
	MusicBox = { ids = { "rbxassetid://9045489028" }, volume = 0.5, range = 50 },
	ChildLaugh = { ids = { "rbxassetid://116969265328217" }, volume = 0.45, range = 60 },
	Heartbeat = { ids = { "rbxassetid://9043365842" }, volume = 0.8, looped = true }, -- for the sanity / hunt step
	Thud = { ids = { "rbxassetid://9120880067", "rbxassetid://118765450570333" }, volume = 0.9, range = 90 },

	-- the ghosts (GhostController plays these at the ghost)
	MotherPresence = { ids = { "rbxassetid://9125440141" }, volume = 0.6, range = 26, looped = true },    -- eerie whispering wind
	HollowPresence = { ids = { "rbxassetid://9113586909" }, volume = 0.7, range = 26, looped = true },    -- deep slow breathing
	GirlPresence = { ids = { "rbxassetid://109589086076673" }, volume = 0.5, range = 26, looped = true }, -- a child whispering
	HuntLoop = { ids = { "rbxassetid://9114628620" }, volume = 0.9, range = 70, looped = true, speed = 0.85 }, -- growling while hunting
	HuntStart = { ids = { "rbxassetid://130018094603454" }, volume = 1.0 },        -- the moment the lights go wrong
	Scream = { ids = { "rbxassetid://100924996444977" }, volume = 1.4 },           -- jumpscare
	Shriek = { ids = { "rbxassetid://6442864664" }, volume = 1.1, range = 120 },   -- shot / stunned / banished
	Giggle = { ids = { "rbxassetid://116969265328217" }, volume = 0.6, range = 60 },
	Sting = { ids = { "rbxassetid://9045489028" }, volume = 0.8 },                -- you looked right at her
	Breath = { ids = { "rbxassetid://125833054445078" }, volume = 0.8, range = 14 }, -- right behind you

	-- the team's gear (ItemController / GunService)
	Gunshot = { ids = { "rbxassetid://109108727131456", "rbxassetid://127683620814607" }, volume = 1.0, range = 250 },
	GunEmpty = { ids = { "rbxassetid://117629133235583" }, volume = 0.6, range = 20 },
	Reload = { ids = { "rbxassetid://139717586861911" }, volume = 0.7, range = 25, speed = 1.15 }, -- fits the 2.3 s reload
	AmmoSwap = { ids = { "rbxassetid://117629133235583" }, volume = 0.45, range = 15, speed = 1.3 }, -- Q: a cylinder click
	FlashClick = { ids = { "rbxassetid://9120484192" }, volume = 0.35, range = 12 },
	Pickup = { ids = { "rbxassetid://2575934454" }, volume = 0.6, range = 20 },
	Untie = { ids = { "rbxassetid://2575934454" }, volume = 0.8, range = 30, speed = 0.75 },
	MuffledCry = { ids = { "rbxassetid://129680589417821" }, volume = 0.7, range = 45, muffled = true },
	TVStatic = { ids = { "rbxassetid://85775672653646" }, volume = 0.5, range = 40, looped = true },
	Piano = { ids = { "rbxassetid://9117314201" }, volume = 0.8, range = 70 },
	Ignite = { ids = { "rbxassetid://71757268954484" }, volume = 1.0, range = 60 },
	Banished = { ids = { "rbxassetid://119537173008922" }, volume = 1.4 },

	-- shop gear (AbilityController / AbilityService)
	LaserStart = { ids = { "rbxassetid://72488757060232" }, volume = 0.8, range = 60, speed = 1.6 },
	LaserLoop = { ids = { "rbxassetid://75130957161939" }, volume = 0.7, range = 60, looped = true },
	FlashPin = { ids = { "rbxassetid://9114659662" }, volume = 0.8, range = 20 },
	FlashBang = { ids = { "rbxassetid://114560494672327" }, volume = 1.8, range = 220 },
	EarRing = { ids = { "rbxassetid://9069161602" }, volume = 0.5 },               -- only for players caught in the flash
}

-- Which ambient one-shots can play, and how often (seconds between them).
SoundConfig.RANDOM_EVENTS = { "Creak", "Creak", "Knock", "Whisper", "Footsteps", "MusicBox", "Thud", "ChildLaugh" }
SoundConfig.RANDOM_GAP = { 14, 38 }

local rng = Random.new()

function SoundConfig.pickId(name)
	local def = SoundConfig.SOUNDS[name]
	if not def then
		return nil
	end
	local options = {}
	for _, id in ipairs(def.ids) do
		if id ~= "" then
			table.insert(options, id)
		end
	end
	if #options == 0 then
		return nil
	end
	return options[rng:NextInteger(1, #options)]
end

-- A Sound for `name` parented to `parent` (a part or attachment = 3D sound), or nil when empty.
function SoundConfig.make(name, parent)
	local id = SoundConfig.pickId(name)
	if not id then
		return nil
	end
	local def = SoundConfig.SOUNDS[name]
	local sound = Instance.new("Sound")
	sound.Name = name
	sound.SoundId = id
	sound.Volume = def.volume or 0.6
	sound.Looped = def.looped == true
	sound.PlaybackSpeed = def.speed or 1
	if def.muffled then
		-- through a gag / a wall: cut the highs
		local eq = Instance.new("EqualizerSoundEffect")
		eq.HighGain = -30
		eq.MidGain = -6
		eq.LowGain = 2
		eq.Parent = sound
	end
	sound.RollOffMaxDistance = def.range or 60
	sound.RollOffMinDistance = 6
	sound.RollOffMode = Enum.RollOffMode.InverseTapered
	sound.Parent = parent or SoundService
	return sound
end

-- Play once and clean up.
function SoundConfig.play(name, parent, pitchJitter)
	local sound = SoundConfig.make(name, parent)
	if not sound then
		return nil
	end
	if pitchJitter then
		sound.PlaybackSpeed = sound.PlaybackSpeed * (1 + rng:NextNumber(-pitchJitter, pitchJitter))
	end
	sound:Play()
	sound.Ended:Connect(function()
		sound:Destroy()
	end)
	task.delay(30, function()
		if sound.Parent then
			sound:Destroy()
		end
	end)
	return sound
end

return SoundConfig
