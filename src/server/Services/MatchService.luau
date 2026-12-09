-- ServerScriptService > Server > Services > MatchService
-- The lobby and the hunts. Everyone arrives in Blackwood Manor (Map > Lobby). Standing on a pad in the
-- departure hall puts you in its queue; when the pad is full, or its countdown runs out, the group goes
-- to the map together.
--
--   Published game: the group is teleported to a reserved server of this same place (one match per
--     server, so many groups can hunt at once). That server knows it's a match from TeleportData and
--     starts the night as soon as the group has arrived. At the end everyone is sent back to a lobby.
--   Studio (or if a teleport fails): the match runs right here. The pad moves the group to the van,
--     and at the end they walk back into the manor. Only one match at a time per server this way.
--
-- Player attribute InMatch (bool) says who is hunting. Everything that hurts, haunts or drains only
-- looks at InMatch players (PlayerService.getAlive). Lobby attributes for the HUD: OnPad (pad id or ""),
-- PadLeavesAt (server time), PadCount, PadSize.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TeleportService = game:GetService("TeleportService")
local Workspace = game:GetService("Workspace")

local Modules = ReplicatedStorage:WaitForChild("Modules")
local GameConfig = require(Modules:WaitForChild("GameConfig"))
local LobbyConfig = require(Modules:WaitForChild("LobbyConfig"))
local Lobby = require(script.Parent.Parent:WaitForChild("Map"):WaitForChild("Lobby"))

local M = GameConfig.MATCH
local TICK = 0.25

local MatchService = {}

local services = nil
local lobby = nil          -- Lobby.build() result
local matchServer = false  -- a reserved server made for one match
local running = false
local members = {}         -- Player -> true (in the current match)
local info = nil           -- { mode, size }
local queues = {}          -- pad id -> { Player, ... } in the order they stepped on
local leavesAt = {}        -- pad id -> server time
local launching = {}       -- pad id -> true while a teleport is being set up
local warned = {}          -- Player -> pad id they were told is full
local expected = nil       -- match server: how many players are on their way
local deadline = nil       -- match server: start without the stragglers after this

local function now()
	return Workspace:GetServerTimeNow()
end

local function state()
	return services.RoundService.getState()
end

local function alive(player)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if humanoid and root and humanoid.Health > 0 then
		return root
	end
	return nil
end

local function canTeleport()
	return not RunService:IsStudio() and game.PlaceId ~= 0 and not matchServer
end

-- Public ---------------------------------------------------------------------------------------------------

function MatchService.isMatchServer()
	return matchServer
end

function MatchService.isRunning()
	return running
end

function MatchService.count()
	local n = 0
	for player in pairs(members) do
		if player.Parent then
			n = n + 1
		end
	end
	return n
end

function MatchService.getLobbySpawns()
	return lobby and lobby.spawns or {}
end

-- Start a match here with these players. False if one is already running.
function MatchService.startMatch(list, matchInfo)
	if running or #list == 0 then
		return false
	end
	running = true
	info = matchInfo or { mode = "Blackwood", size = #list }
	members = {}
	local st = state()
	st:SetAttribute("Mode", "match")
	st:SetAttribute("MatchMode", info.mode)
	st:SetAttribute("MatchSize", info.size)
	for _, player in ipairs(list) do
		members[player] = true
		player:SetAttribute("OnPad", "")
		player:SetAttribute("InMatch", true)
		services.RoundService.notify(player, "match", info.mode)
	end
	local ok, err = pcall(services.RoundService.startNight)
	if not ok then
		warn("[Blackwood] starting the night failed: " .. tostring(err))
	end
	for _, player in ipairs(list) do
		services.PlayerService.respawn(player)
	end
	return true
end

-- Back to the manor (or, in a match server, back to a lobby server).
function MatchService.endMatch(reason)
	if not running then
		return
	end
	local list = {}
	for player in pairs(members) do
		if player.Parent then
			table.insert(list, player)
		end
	end
	if matchServer and not RunService:IsStudio() and #list > 0 then
		for _, player in ipairs(list) do
			services.RoundService.notify(player, "lobby", "Back to Blackwood Manor...")
		end
		local ok, err = pcall(function()
			TeleportService:TeleportAsync(game.PlaceId, list)
		end)
		if ok then
			return
		end
		warn("[Blackwood] couldn't send the team back to a lobby (" .. tostring(err) .. "); returning them here")
	end
	running = false
	members = {}
	info = nil
	local st = state()
	st:SetAttribute("Mode", "lobby")
	pcall(services.RoundService.toLobby)
	for _, player in ipairs(Players:GetPlayers()) do
		if player:GetAttribute("InMatch") then
			player:SetAttribute("InMatch", false)
			services.RoundService.notify(player, "lobby", reason == "won" and "The night is over. Rest a while." or "Back in the manor.")
			services.PlayerService.respawn(player)
		end
	end
end

-- Someone joined a match that is already running (a match server, or dev tools).
function MatchService.join(player)
	if not running or members[player] then
		return
	end
	members[player] = true
	player:SetAttribute("OnPad", "")
	player:SetAttribute("InMatch", true)
	services.RoundService.notify(player, "match", info and info.mode or "Blackwood")
	services.ItemService.refill(player)
	services.GunService.refill(player)
	services.PlayerService.respawn(player)
end

-- Pads -----------------------------------------------------------------------------------------------------

local function setPadLook(pad, count, text)
	local size = pad.def.size
	local countText = string.format("%d / %d %s", count, size, size == 1 and "PLAYER" or "PLAYERS")
	if pad.count.Text ~= countText then
		pad.count.Text = countText
	end
	if pad.status.Text ~= text then
		pad.status.Text = text
	end
	local busy = count > 0
	pad.ring.Transparency = busy and 0 or 0.15
	pad.motes.Rate = busy and 30 or 8
	pad.light.Brightness = busy and 2.2 or 1.2
end

local function launch(pad, list)
	local def = pad.def
	local matchInfo = { mode = def.mode, size = def.size }
	if canTeleport() then
		launching[def.id] = true
		setPadLook(pad, #list, "Opening the way...")
		for _, player in ipairs(list) do
			services.RoundService.notify(player, "departing", LobbyConfig.MODES[def.mode].name)
		end
		task.spawn(function()
			local ok, err = pcall(function()
				local code = TeleportService:ReserveServer(game.PlaceId)
				local options = Instance.new("TeleportOptions")
				options.ReservedServerAccessCode = code
				options:SetTeleportData({ mode = def.mode, size = def.size, count = #list })
				TeleportService:TeleportAsync(game.PlaceId, list, options)
			end)
			if not ok then
				warn("[Blackwood] teleport failed (" .. tostring(err) .. "), starting the match here")
				local still = {}
				for _, player in ipairs(list) do
					if player.Parent and not player:GetAttribute("InMatch") then
						table.insert(still, player)
					end
				end
				if not MatchService.startMatch(still, matchInfo) then
					for _, player in ipairs(still) do
						services.RoundService.notify(player, "toast", "The way is shut for now. Try again in a moment.")
					end
				end
			end
			-- if the teleport works they're gone; if it silently fails they can step on again
			task.wait(8)
			launching[def.id] = nil
		end)
		return
	end
	MatchService.startMatch(list, matchInfo)
end

local function standingOn(pad, root)
	local d = root.Position - pad.center
	return Vector3.new(d.X, 0, d.Z).Magnitude <= pad.radius + 0.4 and d.Y > -1 and d.Y < 7
end

local function updatePads()
	if not lobby then
		return
	end
	local t = now()
	local onAny = {}
	for id, pad in pairs(lobby.pads) do
		if pad.open then
			local queue = queues[id] or {}
			-- keep the ones still standing there, in order, then add newcomers
			local kept, seen = {}, {}
			for _, player in ipairs(queue) do
				local root = player.Parent and not player:GetAttribute("InMatch") and alive(player)
				if root and standingOn(pad, root) then
					table.insert(kept, player)
					seen[player] = true
				end
			end
			for _, player in ipairs(Players:GetPlayers()) do
				if not seen[player] and not player:GetAttribute("InMatch") then
					local root = alive(player)
					if root and standingOn(pad, root) then
						table.insert(kept, player)
						seen[player] = true
					end
				end
			end
			queues[id] = kept
			local size = pad.def.size
			local going = {}
			for i, player in ipairs(kept) do
				if i <= size then
					table.insert(going, player)
					onAny[player] = pad
					warned[player] = nil
				elseif warned[player] ~= id then
					warned[player] = id
					services.RoundService.notify(player, "toast", "This pad is full. Try another one.")
				end
			end
			local count = #going
			if launching[id] then
				-- waiting for the teleport
			elseif count == 0 then
				leavesAt[id] = nil
				setPadLook(pad, 0, "Step on to hunt")
			else
				local busyHere = running and not canTeleport()
				if busyHere then
					leavesAt[id] = nil
					setPadLook(pad, count, "A hunt is on. Wait for it to end.")
				else
					if not leavesAt[id] then
						leavesAt[id] = t + M.PAD_COUNTDOWN
					end
					if count >= size then
						leavesAt[id] = math.min(leavesAt[id], t + M.PAD_FULL_COUNTDOWN)
					end
					local left = math.max(0, math.ceil(leavesAt[id] - t))
					setPadLook(pad, count, count >= size and string.format("Full! Leaving in %d", left) or string.format("Leaving in %d", left))
					if t >= leavesAt[id] then
						leavesAt[id] = nil
						queues[id] = {}
						launch(pad, going)
					end
				end
			end
		end
	end
	-- the lobby HUD reads these
	for _, player in ipairs(Players:GetPlayers()) do
		local pad = onAny[player]
		local id = pad and pad.def.id or ""
		if player:GetAttribute("OnPad") ~= id then
			player:SetAttribute("OnPad", id)
		end
		if pad then
			player:SetAttribute("PadLeavesAt", leavesAt[id] or 0)
			player:SetAttribute("PadCount", #(queues[id] or {}))
			player:SetAttribute("PadSize", pad.def.size)
		end
	end
end

-- Match servers -----------------------------------------------------------------------------------------------

local function readTeleportData(player)
	local ok, data = pcall(function()
		return player:GetJoinData()
	end)
	local td = ok and type(data) == "table" and data.TeleportData or nil
	if type(td) ~= "table" then
		return nil
	end
	local mode = LobbyConfig.MODES[td.mode]
	if type(td.mode) ~= "string" or not mode or not mode.open then
		return nil
	end
	local size = tonumber(td.size)
	local count = tonumber(td.count)
	if not size or not count then
		return nil
	end
	return { mode = td.mode, size = math.clamp(math.floor(size), 1, 4), count = math.clamp(math.floor(count), 1, 4) }
end

local function onMatchServerJoin(player)
	if running then
		MatchService.join(player)
		return
	end
	local td = readTeleportData(player)
	if td and not info then
		info = { mode = td.mode, size = td.size }
		expected = td.count
	end
	if not deadline then
		deadline = now() + M.ARRIVAL_WAIT
	end
	services.RoundService.notify(player, "toast", "Waiting for the rest of your team...")
end

local function matchServerTick()
	if running or not deadline then
		return
	end
	local here = Players:GetPlayers()
	if #here == 0 then
		return
	end
	if #here >= (expected or 1) or now() >= deadline then
		MatchService.startMatch(here, info or { mode = "Blackwood", size = #here })
	end
end

-- Lifecycle ---------------------------------------------------------------------------------------------------

function MatchService.init(allServices)
	services = allServices
	matchServer = game.PrivateServerId ~= "" and game.PrivateServerOwnerId == 0
	local ok, result = pcall(Lobby.build)
	if ok then
		lobby = result
	else
		warn("[Blackwood] building the manor failed: " .. tostring(result))
	end
end

function MatchService.start()
	local st = state()
	st:SetAttribute("Mode", "lobby")
	st:SetAttribute("MatchServer", matchServer)
	Players.PlayerAdded:Connect(function(player)
		player:SetAttribute("InMatch", false)
		player:SetAttribute("OnPad", "")
		if matchServer then
			onMatchServerJoin(player)
		end
	end)
	for _, player in ipairs(Players:GetPlayers()) do
		if player:GetAttribute("InMatch") == nil then
			player:SetAttribute("InMatch", false)
		end
		if matchServer then
			onMatchServerJoin(player)
		end
	end
	Players.PlayerRemoving:Connect(function(player)
		members[player] = nil
		warned[player] = nil
		for id, queue in pairs(queues) do
			for i = #queue, 1, -1 do
				if queue[i] == player then
					table.remove(queue, i)
				end
			end
			queues[id] = queue
		end
		if running then
			task.defer(function()
				if running and MatchService.count() == 0 then
					MatchService.endMatch("empty")
				end
			end)
		end
	end)
	while true do
		task.wait(TICK)
		local ok, err = pcall(function()
			if matchServer then
				matchServerTick()
			end
			updatePads()
		end)
		if not ok then
			warn("[Blackwood] match tick: " .. tostring(err))
		end
	end
end

return MatchService
