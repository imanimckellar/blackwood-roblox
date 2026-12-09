-- ReplicatedStorage > Modules > GhostConfig
-- The ghosts of Blackwood and how they behave. GhostService (server) runs them;
-- GhostController (each player) draws, animates and voices them.
--
-- What a ghost does, roughly in order of how often:
--   roam      invisible. Drifts room to room; you hear her breathing and humming when she's
--             close. Doors creak open as she passes, lights go out, things knock and whisper.
--   watch     appears for ONE player only, far off, standing still and staring.
--             Look straight at her and she's gone.
--   behind    appears right behind ONE player. You hear her breathe. Don't turn around.
--   manifest  everyone nearby sees her for a few seconds (crossing a hallway, in a doorway).
--   hunt      the lights stutter, then she comes for you. If she reaches you she hurts you.
--             Shooting her stuns her; enough bullets banish her for a while. Salt shells stop her
--             dead, seal rounds bind her in place, the blue Spirit beam makes her stagger.
--             After every hunt there is a long quiet (huntCooldown, HUNT_GLOBAL_GAP).
--             Ghosts only hunt and hurt INSIDE their own home: get out of the house and you're safe.

local GhostConfig = {}

-- Where they live: `homes` lists room-zone Home names (MapKit.setHome): "Apartments", one of the
-- houses ("Miller", "Ash", "Hart", "Blackwood") or "Park". A ghost only roams, shows itself, hunts
-- and hurts you INSIDE its home. Step outside and a hunting ghost loses you (LEAVE_GRACE).
-- `outdoors` lets a ghost use the outdoor zones of its home (the playground). `look` is a GhostRig
-- look: the same body with other colours and effects.
GhostConfig.GHOSTS = {
	{
		id = "Mother",
		name = "The Mother",
		who = "Agnes Ward",
		kind = "woman",
		homes = { "Apartments" },
		where = "Blackwood Apartments",
		violent = true,
		main = true,                     -- only the ritual can lay her to rest
		health = 150,
		roamSpeed = 7,
		huntSpeed = 15.5,                -- you can outrun her sprinting, not walking
		damage = 34,
		attackRange = 4.2,
		huntLength = { 16, 24 },
		huntCooldown = { 110, 170 },     -- her own rest after a hunt (see also HUNT_GLOBAL_GAP)
		presence = "MotherPresence",     -- the sound you hear when she's near (SoundConfig)
		journal = "A tall woman in a burnt nightgown, hair hanging over her face. She hums a lullaby. "
			.. "When the lights stutter she is hunting. Get behind a closed door, or shoot her: "
			.. "bullets drive her back.",
	},
	{
		id = "Hollow",
		name = "The Hollow Man",
		who = "Harold Blackwood",
		kind = "shade",
		homes = { "Blackwood" },
		where = "the Blackwood house (16 Elm Street)",
		violent = true,
		health = 110,
		roamSpeed = 8,
		huntSpeed = 14.5,
		damage = 26,
		attackRange = 4.4,
		huntLength = { 14, 22 },
		huntCooldown = { 130, 200 },
		presence = "HollowPresence",
		journal = "A tall, thin shape in a long coat and a hat. No face. He watches from the top of the "
			.. "stairs and from the upstairs windows of his house. He hunts in the Blackwood house.",
	},
	{
		id = "Widow",
		name = "The Widow",
		who = "Ruth Miller",
		kind = "woman",
		look = "widow",
		homes = { "Miller" },
		where = "the Miller house (9 Elm Street)",
		violent = true,
		health = 120,
		roamSpeed = 6.5,
		huntSpeed = 14.5,
		damage = 28,
		attackRange = 4.2,
		huntLength = { 14, 20 },
		huntCooldown = { 120, 190 },
		presence = "MotherPresence",
		journal = "A woman in black mourning clothes and a lace veil, still waiting for her husband to come home. "
			.. "She sits in the dark of the abandoned Miller house. She hates light and noise.",
	},
	{
		id = "Burnt",
		name = "The Burnt Man",
		who = "Thomas Ash",
		kind = "shade",
		look = "burnt",
		homes = { "Ash" },
		where = "the Ash house (11 Elm Street)",
		violent = true,
		health = 120,
		roamSpeed = 7.5,
		huntSpeed = 15,
		damage = 30,
		attackRange = 4.4,
		huntLength = { 12, 18 },
		huntCooldown = { 130, 200 },
		presence = "HollowPresence",
		journal = "Charred black, with embers still glowing in his chest. He smells of smoke. "
			.. "The Ash house burned with him inside. He hunts fast but not for long.",
	},
	{
		id = "Drowned",
		name = "The Drowned Woman",
		who = "Edith Hart",
		kind = "woman",
		look = "drowned",
		homes = { "Hart" },
		where = "the Hart house (14 Elm Street) and its cellar",
		violent = true,
		health = 130,
		roamSpeed = 6,
		huntSpeed = 14,
		damage = 30,
		attackRange = 4.2,
		huntLength = { 16, 22 },
		huntCooldown = { 120, 180 },
		presence = "MotherPresence",
		journal = "Grey-blue skin, soaked hair and a nightdress that never dries. Water drips where she stood. "
			.. "She comes up from the Hart cellar.",
	},
	{
		id = "Annie",
		name = "The Cellar Child",
		who = "Annie Hart",
		kind = "child",
		look = "drowned",
		homes = { "Hart" },
		where = "the Hart house",
		violent = false,                 -- she only wants her mother
		health = 60,
		roamSpeed = 8,
		huntSpeed = 0,
		damage = 0,
		attackRange = 0,
		huntLength = { 0, 0 },
		huntCooldown = { 0, 0 },
		presence = "GirlPresence",
		journal = "A small soaked girl who follows the Drowned Woman through the Hart house. "
			.. "She giggles on the stairs and hides in the cellar.",
	},
	{
		id = "Girl",
		name = "The Girl",
		who = "Lily Ward",
		kind = "child",
		homes = { "Park", "Apartments" },
		outdoors = true,                 -- she plays on the playground
		where = "the playground in Elm Street park and the apartments",
		violent = false,                 -- she never hurts you. She just wants to play.
		health = 60,
		roamSpeed = 9,
		huntSpeed = 0,
		damage = 0,
		attackRange = 0,
		huntLength = { 0, 0 },
		huntCooldown = { 0, 0 },
		presence = "GirlPresence",
		journal = "A little girl in a white nightdress, hair over her face. She giggles and runs. "
			.. "She plays on the swings in the park and hides where you aren't looking. She plays with dolls.",
	},
}

-- Timing (seconds) ----------------------------------------------------------------------------
GhostConfig.FIRST_HUNT_DELAY = 180     -- no hunts this early in a night
GhostConfig.HUNT_CHECK = 8             -- how often a ghost thinks about hunting
GhostConfig.HUNT_SANITY = 60           -- she only hunts someone whose sanity is below this...
GhostConfig.HUNT_MAX_CHANCE = 0.3      -- ...and the lower it is, the likelier (per check)
GhostConfig.HUNT_GLOBAL_GAP = { 75, 120 } -- after ANY hunt ends, no ghost may start one for this long
GhostConfig.HUNT_LIT_MULT = 0.5        -- a target standing in a lit room is half as likely to be hunted
GhostConfig.HUNT_WARNING = 3           -- lights stutter this long before she appears
GhostConfig.LOSE_TARGET = 6            -- out of sight this long and she loses you
GhostConfig.LEAVE_GRACE = 1.5          -- you got out of her house: she stops at the door, then gives up
GhostConfig.SLEEP_RADIUS = 220         -- nobody this close: the ghost waits where it is (saves the server)
GhostConfig.STUN_TIME = 1.3            -- after a bullet
GhostConfig.BANISH_TIME = 75           -- shot down to nothing: gone this long
GhostConfig.ACTION_GAP = { 7, 15 }     -- between haunting actions when someone is near
GhostConfig.APPEAR_GAP = { 22, 48 }    -- between appearances (watch / behind / manifest)
GhostConfig.WATCH_TIME = { 6, 11 }
GhostConfig.BEHIND_TIME = 6
GhostConfig.MANIFEST_TIME = { 3, 5.5 }
GhostConfig.ACTIVE_RADIUS = 70         -- she only bothers with players this close

-- Distances (studs) -------------------------------------------------------------------------------
GhostConfig.NEAR_SOUND_RADIUS = 26     -- you hear her presence within this
GhostConfig.HEARTBEAT_RADIUS = 45      -- your heart pounds when a hunting ghost is this close
GhostConfig.FLICKER_RADIUS = 55        -- lights within this stutter during a hunt
GhostConfig.COLD_RADIUS = 18           -- your breath fogs when a ghost is this close

-- Things she writes on the walls ("%s" = the name of the player she's writing for)
GhostConfig.WRITINGS = {
	"GET OUT", "BEHIND YOU", "I SEE YOU", "SHE IS AWAKE", "PLAY WITH ME", "%s", "%s STAY",
	"GIVE HER BACK", "WHY ARE YOU HERE", "LILY WANTS FRIENDS", "%s IS NEXT", "DON'T LOOK",
}
-- Things she whispers to one player (shown as a subtitle with the whisper sound)
GhostConfig.WHISPERS = {
	"...%s...", "...get out...", "...she's mine...", "...stay with us, %s...", "...behind you...",
	"...why are you in my house...", "...I can see your light...", "...come down to the basement...",
}

function GhostConfig.get(id)
	for _, g in ipairs(GhostConfig.GHOSTS) do
		if g.id == id then
			return g
		end
	end
	return nil
end

return GhostConfig
