-- ReplicatedStorage > Modules > Remotes
-- The single list of RemoteEvent names. The server creates them in
-- ReplicatedStorage > Remotes at startup; clients only ever wait for them.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Remotes = {}

-- Created in every server.
Remotes.EVENTS = {
	"WorldFx",    -- server -> client: lightning strikes
	"Item",       -- client -> server: ("equip", slot) / ("flashlight") / ("mode" [, mode]) / ("reload") / ("ammo" [, kind])
	"Shoot",      -- client -> server: origin, direction
	"GunFx",      -- server -> client: someone fired (for everyone else's muzzle flash and sound)
	"GhostFx",    -- server -> client: jumpscares, hunts starting/ending, screams, haunt effects
	"GhostSeen",  -- client -> server: "I'm looking right at the ghost that's watching me"
	"Notify",     -- server -> client: toasts, subtitles, round banners, keypad, lobby/match changes
	"Objective",  -- client -> server: ("safe", "1234") a code typed on the safe's keypad
	"Shop",       -- client -> server: ("buy", "Laser" | "Flashbang")
	"Ability",    -- client -> server: ("laser", on) / ("flash", direction)
	"AbilityFx",  -- server -> client: ("flash", position) a flashbang went off
}

-- Unreliable (fine to drop now and then): where each player's flashlight points.
Remotes.UNRELIABLE = {
	"Aim",
}

-- Created only when the server runs inside Roblox Studio.
Remotes.DEV_EVENT = "DevAction"

function Remotes.getFolder()
	return ReplicatedStorage:WaitForChild("Remotes")
end

function Remotes.get(name, timeout)
	return Remotes.getFolder():WaitForChild(name, timeout or 30)
end

return Remotes
