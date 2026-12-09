-- ReplicatedStorage > Modules > GameConfig
-- The rules of Blackwood: players, sanity, the flashlight and revolver, and the round.
-- Ghost tuning lives in GhostConfig, clues in ClueConfig. Clients can read this module,
-- but the server makes every decision that matters.

local GameConfig = {}

GameConfig.GAME_NAME = "BLACKWOOD"
GameConfig.FIRST_PERSON = true           -- false = normal third-person camera
GameConfig.DEV_TOOLS_IN_STUDIO = true    -- the dev panel exists ONLY when running in Roblox Studio

-- Players ------------------------------------------------------------------------------------
GameConfig.PLAYER = {
	MAX_HEALTH = 100,
	WALK_SPEED = 13,
	SPRINT_SPEED = 21,
	CROUCH_SPEED = 7,
	JUMP_HEIGHT = 4.5,
	STAMINA_MAX = 100,
	STAMINA_DRAIN = 16,          -- per second while sprinting
	STAMINA_REGEN = 14,          -- per second
	STAMINA_REGEN_DELAY = 1.2,   -- seconds after sprinting before it refills
	REGEN_DELAY = 15,            -- seconds without damage before health slowly comes back
	REGEN_PER_SECOND = 1.5,
	RESPAWN_TIME = 10,           -- seconds dead before you wake up at the van
	FOV = 72,
}

-- Sanity (0-100, shown on the HUD). Low sanity makes the ghosts bolder and the screen
-- stranger. All rates are per second unless noted.
GameConfig.SANITY = {
	MAX = 100,
	DARK_DRAIN = 0.2,            -- standing in a dark room (about 8 minutes from full)
	DARK_NO_LIGHT_EXTRA = 0.15,  -- ...with your flashlight off as well
	OUTSIDE_DRAIN = 0.08,        -- outside in the rain
	LIT_REGEN = 0.08,            -- in a room with the lights on
	VAN_REGEN = 3,               -- inside the van
	GHOST_NEAR_DRAIN = 0.6,      -- a ghost you can feel close by (scaled by distance)
	GHOST_NEAR_RADIUS = 32,
	SAW_GHOST = 7,               -- one-off: you looked straight at one
	EVENT = 3,                   -- one-off: something happened right next to you
	HIT = 15,                    -- one-off: a ghost got you
	PILLS = 35,                  -- one-off: sanity pills
	HALLUCINATE_BELOW = 35,      -- below this you start seeing things
}

-- Flashlight (F) ---------------------------------------------------------------------------------
GameConfig.FLASHLIGHT = {
	BATTERY_SECONDS = 540,       -- a full battery lasts this long switched on (white beam)
	VAN_RECHARGE = 0.08,         -- battery fraction per second, inside the van
	BATTERY_PICKUP = 0.5,        -- a spare battery adds this much
	LOW = 0.15,                  -- below this the beam starts to stutter
}

-- The revolver (2) ---------------------------------------------------------------------------------
GameConfig.GUN = {
	NAME = "Revolver",
	CLIP = 6,
	START_RESERVE = 18,          -- (iron rounds; see AMMO for every kind)
	MAX_RESERVE = 42,
	DAMAGE = 25,                 -- to a ghost (players can't hurt each other)
	RANGE = 320,
	FIRE_COOLDOWN = 0.42,
	RELOAD_TIME = 2.3,
	SPREAD = 0.012,              -- radians
	AMMO_PICKUP = 6,
}

-- Bullets (Q switches what you load). Each kind has its own pocket; the cylinder holds one kind.
--   Iron   plain lead: hurts her and makes her flinch
--   Salt   rock-salt shells: barely hurt, but stop her dead for a few seconds and knock her back
--   Seal   blessed silver: binds her where she stands (no moving, no hunting) for a short while,
--          and everything hurts her more while she's bound. Rare: the old safe, the odd box.
GameConfig.AMMO_ORDER = { "Iron", "Salt", "Seal" }
GameConfig.AMMO = {
	Iron = { name = "Iron rounds", short = "IRON", damage = 25, stun = 1.3, start = 18, max = 42, pickup = 6,
		color = Color3.fromRGB(255, 205, 120) },
	Salt = { name = "Salt shells", short = "SALT", damage = 8, stun = 4.5, knockback = 9, start = 6, max = 18, pickup = 4,
		color = Color3.fromRGB(235, 240, 255) },
	Seal = { name = "Seal rounds", short = "SEAL", damage = 18, seal = 9, start = 0, max = 6, pickup = 2,
		color = Color3.fromRGB(120, 190, 255) },
}
GameConfig.SEALED_DAMAGE_MULT = 1.6      -- bullets hurt a bound ghost this much more

-- Flashlight modes (T cycles). Drain = battery use compared with the white beam.
--   White   your normal light
--   UV      a short violet beam that shows what the ghost left behind: handprints, hidden writing
--   Spirit  a hard blue beam. Hold it on a ghost you can see and she staggers back (stops a hunt
--           for a moment). Eats the battery.
GameConfig.LIGHT_ORDER = { "White", "UV", "Spirit" }
GameConfig.LIGHT_MODES = {
	White = { name = "WHITE", drain = 1, color = nil },          -- nil = WeatherConfig.FLASHLIGHT.Color
	UV = { name = "UV", drain = 1.4, color = Color3.fromRGB(150, 80, 255), brightness = 0.9, range = 30, angle = 38 },
	Spirit = { name = "SPIRIT", drain = 2.2, color = Color3.fromRGB(70, 150, 255), brightness = 1.5, range = 46, angle = 26 },
}
GameConfig.UV_REVEAL = { RANGE = 26, ANGLE = 24 }   -- what the UV beam lights up (studs, degrees)
GameConfig.SPIRIT = {
	RANGE = 34,                  -- studs
	ANGLE = 13,                  -- degrees off the beam's centre
	HOLD = 0.9,                  -- seconds on target before she staggers
	STAGGER = 3,                 -- seconds she reels (a hunt pauses)
	PUSH = 10,                   -- studs she's driven back
	DAMAGE = 10,
	COOLDOWN = 6,                -- per player, after a stagger
}

-- The shop (Robux) ----------------------------------------------------------------------------------------
-- Make these on the Creator Dashboard (your experience > Monetization) and paste their ids here:
--   a Pass called "Ghost Laser" (bought once, kept forever) -> LASER_PASS_ID
--   a Developer Product called "Flashbangs x3" (bought again and again) -> FLASHBANG_PRODUCT_ID
-- While an id is 0, that item says "Coming soon" in the live game. In Studio everything is free
-- (STUDIO_FREE), so you can test without buying anything.
GameConfig.SHOP = {
	LASER_PASS_ID = 2104804704,   -- "Ghost Laser", 149 R$
	FLASHBANG_PRODUCT_ID = 3738155379,   -- "Flashbangs x3", 25 R$
	FLASHBANG_PACK = 3,          -- flashbangs per purchase
	FLASHBANG_MAX = 99,          -- the most anyone can hold in stock
	STUDIO_FREE = true,          -- in Studio: you own the laser and start with STUDIO_FLASHBANGS
	STUDIO_FLASHBANGS = 5,
	DATASTORE = "BlackwoodShop_v1",
}

-- The Ghost Laser (game pass). Hold V (gamepad L1) with the revolver out: a red beam from the lamp
-- under the barrel. A ghost caught in it freezes where she is and burns; keep it on her for BIND_HOLD
-- seconds and she's bound like a seal round. A full charge lasts DURATION seconds, then it recharges.
GameConfig.LASER = {
	RANGE = 140,
	DURATION = 4,                -- seconds of beam from a full charge
	RECHARGE = 18,               -- seconds to refill from empty
	MIN_CHARGE = 0.12,           -- it won't start below this
	DPS = 14,                    -- damage per second (x SEALED_DAMAGE_MULT while she's bound)
	BIND_HOLD = 1.2,             -- seconds on her before she's bound
	BIND_SECONDS = 6,
	HIT_RADIUS = 1.8,            -- how close to her body the beam counts (studs)
	COLOR = Color3.fromRGB(255, 36, 30),
}

-- Flashbangs (developer product). G (gamepad R1) throws one; FUSE seconds later it goes off. A ghost the
-- blast can see is stunned (a hunt stops for STUN seconds), one that's watching you vanishes, and one
-- lurking unseen nearby won't hunt for SCARE seconds. Don't look at it.
GameConfig.FLASHBANG = {
	FUSE = 1.5,
	THROW_SPEED = 62,
	RADIUS = 30,
	STUN = 6,
	DAMAGE = 10,
	SCARE = 25,
	COOLDOWN = 1.5,
	BLIND_RADIUS = 42,           -- players looking at it get a white flash
	RING_RADIUS = 20,            -- ...and closer than this, ringing ears
}

-- Objectives in a night ---------------------------------------------------------------------------------
GameConfig.OBJECTIVES = {
	FUSES = 3,                   -- fuses to find before the fuse box works
	INGREDIENTS = { "Salt", "HolyWater", "Candles", "Sage" },   -- the seal the ritual needs
	SAFE_SEAL_ROUNDS = 6,        -- the old safe holds this many seal rounds (for whoever opens it)
	SAFE_SALT_SHELLS = 6,
	UV_TRAIL = 6,                -- UV handprints leading to each ingredient
}

-- The round ------------------------------------------------------------------------------------------
GameConfig.ROUND = {
	CLUES_FOR_RITUAL = 6,        -- clues the team must find before the ritual can work
	RITUAL_HOLD = 6,             -- seconds to hold E at the circle
	FINAL_HUNT = 40,             -- seconds to survive after the ritual starts
	RESET_DELAY = 25,            -- seconds on the end screen before everyone goes back to the lobby
}

-- The lobby and matches ----------------------------------------------------------------------------------
-- One game: everyone joins the lobby (a mansion). Walk onto a teleporter pad to form a group
-- (1, 2 or 4 players); when the pad is full, or its timer runs out, the group is sent to the map.
-- In a published game each group gets its own private server of this same place; in Studio
-- (or if teleporting fails) the match runs right here and the lobby waits.
GameConfig.MATCH = {
	PAD_COUNTDOWN = 12,          -- seconds after the first player steps on a pad
	PAD_FULL_COUNTDOWN = 4,      -- once it's full
	ARRIVAL_WAIT = 25,           -- a match server waits this long for the whole group
	LOBBY_CAMERA_ZOOM = 14,
}

-- The freed captives' run/walk/idle (Roblox's own default animations, so they load in any game).
GameConfig.CAPTIVE_ANIMS = {
	R15 = { walk = "rbxassetid://507777826", run = "rbxassetid://507767714", idle = "rbxassetid://507766388" },
	R6 = { walk = "rbxassetid://180426354", run = "rbxassetid://180426354", idle = "rbxassetid://180435571" },
}

-- What each hunter did this night: player attributes Stat_<key>, set by RoundService.stat and cleared
-- every new night. The HUD lists them under YOUR NIGHT with a score (points each); `feed` is the line
-- that pops up when one goes up (none for shots). hideZero: only listed once it happened.
GameConfig.STATS = {
	{ key = "Clues", label = "Clues found", points = 100, feed = "CLUE FOUND" },
	{ key = "Seal", label = "Seal pieces", points = 75, feed = "SEAL PIECE FOUND" },
	{ key = "Fuses", label = "Fuses fitted", points = 50, feed = "FUSE FITTED" },
	{ key = "Freed", label = "Explorers freed", points = 150, feed = "EXPLORER FREED" },
	{ key = "Seen", label = "Ghosts met", points = 50, feed = "NEW GHOST MET" },
	{ key = "Escaped", label = "Hunts survived", points = 100, feed = "HUNT SURVIVED" },
	{ key = "Stuns", label = "Ghosts stunned", points = 25, feed = "GHOST STUNNED" },
	{ key = "Banished", label = "Ghosts driven off", points = 200, feed = "GHOST DRIVEN OFF" },
	{ key = "Hits", label = "Shots on target", points = 5 },
	{ key = "Safe", label = "Safe opened", points = 100, feed = "SAFE CRACKED", hideZero = true },
	{ key = "Ritual", label = "Ritual started", points = 300, feed = "RITUAL STARTED", hideZero = true },
}

return GameConfig
