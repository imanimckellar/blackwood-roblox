-- ServerScriptService > Server > Services > SanityService
-- Every player's sanity (attribute "Sanity", 0-100). It drains in the dark, faster with your
-- flashlight off, and much faster when a ghost is close. Lit rooms barely help; the van and
-- sanity pills bring it back. The lower it gets, the bolder the ghosts are (GhostService reads it)
-- and the stranger your screen looks (HUDController).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage:WaitForChild("Modules"):WaitForChild("GameConfig"))

local S = GameConfig.SANITY
local TICK = 0.5

local SanityService = {}

local services = nil

local function set(player, value)
	player:SetAttribute("Sanity", math.clamp(value, 0, S.MAX))
end

function SanityService.get(player)
	return player:GetAttribute("Sanity") or S.MAX
end

function SanityService.add(player, amount)
	set(player, SanityService.get(player) + amount)
end

function SanityService.drain(player, amount)
	set(player, SanityService.get(player) - amount)
end

-- Drain everyone within `radius` of a point (something just happened there).
function SanityService.event(position, radius, amount)
	for _, p in ipairs(services.PlayerService.getAlive()) do
		local d = (p.root.Position - position).Magnitude
		if d <= radius then
			SanityService.drain(p.player, amount * (1 - d / radius * 0.5))
		end
	end
end

-- The team's average (ghosts get bolder as it drops).
function SanityService.average()
	local total, n = 0, 0
	for _, player in ipairs(Players:GetPlayers()) do
		if player:GetAttribute("InMatch") == true then
			total = total + SanityService.get(player)
			n = n + 1
		end
	end
	return n > 0 and total / n or S.MAX
end

function SanityService.onJoin(player)
	set(player, S.MAX)
end

function SanityService.onSpawn(player)
	-- waking up at the van takes the edge off, but you remember
	set(player, math.max(SanityService.get(player), 60))
end

function SanityService.reset()
	for _, player in ipairs(Players:GetPlayers()) do
		set(player, S.MAX)
	end
end

local function step()
	for _, p in ipairs(services.PlayerService.getAlive()) do
		local position = p.root.Position
		local delta = 0
		if services.MapService.inVan(position) then
			delta = S.VAN_REGEN
		else
			local zone = services.MapService.roomAt(position)
			local outdoor = not zone or zone:GetAttribute("Outdoor") == true
			local lit
			if outdoor then
				lit = services.MapService.nearStreetLight(position)
				delta = lit and 0 or -S.OUTSIDE_DRAIN
			else
				lit = services.HouseService.isRoomLit(zone:GetAttribute("Room"))
				if lit then
					delta = S.LIT_REGEN
				else
					delta = -S.DARK_DRAIN
					if not p.character:GetAttribute("Flashlight") then
						delta = delta - S.DARK_NO_LIGHT_EXTRA
					end
				end
			end
			local pressure = services.GhostService.pressureAt(position)
			delta = delta - S.GHOST_NEAR_DRAIN * pressure
		end
		SanityService.add(p.player, delta * TICK)
	end
end

function SanityService.init(allServices)
	services = allServices
end

function SanityService.start()
	while true do
		task.wait(TICK)
		local ok, err = pcall(step)
		if not ok then
			warn("[Blackwood] sanity: " .. tostring(err))
		end
	end
end

return SanityService
