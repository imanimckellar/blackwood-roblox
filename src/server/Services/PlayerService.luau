-- ServerScriptService > Server > Services > PlayerService
-- The player life cycle: everyone arrives in the manor (the lobby). Hunters (InMatch, see
-- MatchService) wake up at the team's van with a flashlight and a revolver, and wake up at the van
-- again a few seconds after dying. Players.CharacterAutoLoads is OFF, so only this service spawns
-- characters. First person while hunting, a normal third-person camera in the manor.
--
-- Per-player attributes (read by the HUD):
--   Sanity (0-100)       SanityService
--   Battery (0-1)        ItemService (flashlight)
--   Ammo, Reserve        GunService
--   RespawnAt            server time you come back after dying
-- Per-character attributes: Held ("" / "Revolver" / "Doll"), Flashlight (bool), Aim (Vector3)

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage:WaitForChild("Modules"):WaitForChild("GameConfig"))

local P = GameConfig.PLAYER
local TICK = 0.25
local FALLBACK_SPAWN = CFrame.new(-22, 6, -62)

local PlayerService = {}

local services = nil
local states = {} -- Player -> { loading, pending, token, lastDamage, health }

local function chooseSpawnCFrame(player)
	if not player:GetAttribute("InMatch") and services.MatchService then
		local spawns = services.MatchService.getLobbySpawns()
		if #spawns > 0 then
			return spawns[math.random(1, #spawns)]
		end
	end
	local points = services.MapService.getSpawnPoints()
	if #points == 0 then
		return FALLBACK_SPAWN
	end
	-- prefer a spot nobody is standing on
	local best, bestScore = nil, -math.huge
	for _, point in ipairs(points) do
		local nearest = 50
		for _, other in ipairs(Players:GetPlayers()) do
			local root = other.Character and other.Character:FindFirstChild("HumanoidRootPart")
			if root then
				nearest = math.min(nearest, (root.Position - point.Position).Magnitude)
			end
		end
		local score = nearest + math.random() * 3
		if score > bestScore then
			best, bestScore = point, score
		end
	end
	return best.CFrame + Vector3.new(0, 3, 0)
end

local function spawnPlayer(player)
	local state = states[player]
	if not state or state.loading or not player.Parent then
		return
	end
	state.loading = true
	state.pending = false
	local ok, err = pcall(function()
		player:LoadCharacter()
	end)
	if states[player] then
		states[player].loading = false
	end
	if not ok then
		warn("[Blackwood] LoadCharacter failed for " .. player.Name .. ": " .. tostring(err))
		return
	end
	local character = player.Character
	if character and character.Parent and player.Parent then
		character:PivotTo(chooseSpawnCFrame(player))
	end
end

local function scheduleRespawn(player)
	local state = states[player]
	if not state then
		return
	end
	state.token = state.token + 1
	state.pending = true
	local token = state.token
	player:SetAttribute("RespawnAt", Workspace:GetServerTimeNow() + P.RESPAWN_TIME)
	task.delay(P.RESPAWN_TIME, function()
		local current = states[player]
		if current and current.token == token and player.Parent then
			spawnPlayer(player)
		end
	end)
end

local function setupCharacter(player, character)
	local humanoid = character:WaitForChild("Humanoid", 10)
	if not humanoid or not humanoid:IsA("Humanoid") then
		return
	end
	humanoid.MaxHealth = P.MAX_HEALTH
	humanoid.Health = P.MAX_HEALTH
	humanoid.WalkSpeed = P.WALK_SPEED
	humanoid.UseJumpPower = false
	humanoid.JumpHeight = P.JUMP_HEIGHT
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None -- no names floating in the dark
	humanoid.BreakJointsOnDeath = false
	player:SetAttribute("RespawnAt", nil)
	character:SetAttribute("Held", "")
	character:SetAttribute("Flashlight", false)

	local state = states[player]
	if state then
		state.health = humanoid.Health
		state.lastDamage = 0
	end
	humanoid.HealthChanged:Connect(function(health)
		local s = states[player]
		if s then
			if s.health and health < s.health then
				s.lastDamage = os.clock()
			end
			s.health = health
		end
	end)
	humanoid.Died:Connect(function()
		scheduleRespawn(player)
		for _, name in ipairs({ "ItemService", "RoundService", "SanityService" }) do
			local service = services[name]
			if service and service.onDeath then
				task.spawn(service.onDeath, player, character)
			end
		end
	end)
	for _, name in ipairs({ "ItemService", "SanityService", "GunService" }) do
		local service = services[name]
		if service and service.onSpawn then
			task.spawn(service.onSpawn, player, character)
		end
	end
end

local function applyCamera(player)
	local hunting = player:GetAttribute("InMatch") == true
	local first = hunting and GameConfig.FIRST_PERSON
	player.CameraMode = first and Enum.CameraMode.LockFirstPerson or Enum.CameraMode.Classic
	player.CameraMinZoomDistance = 0.5
	player.CameraMaxZoomDistance = first and 0.5 or (hunting and 14 or GameConfig.MATCH.LOBBY_CAMERA_ZOOM)
end

local function onPlayerAdded(player)
	if states[player] then
		return
	end
	states[player] = { loading = false, pending = false, token = 0, lastDamage = 0 }
	applyCamera(player)
	player:GetAttributeChangedSignal("InMatch"):Connect(function()
		applyCamera(player)
	end)
	for _, name in ipairs({ "SanityService", "ItemService", "GunService" }) do
		local service = services[name]
		if service and service.onJoin then
			service.onJoin(player)
		end
	end
	player.CharacterAdded:Connect(function(character)
		setupCharacter(player, character)
	end)
	spawnPlayer(player)
end

local function regenerate()
	local now = os.clock()
	for _, player in ipairs(Players:GetPlayers()) do
		local state = states[player]
		local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		if state and humanoid and humanoid.Health > 0 and humanoid.Health < humanoid.MaxHealth then
			if now - (state.lastDamage or 0) >= P.REGEN_DELAY then
				humanoid.Health = math.min(humanoid.MaxHealth, humanoid.Health + P.REGEN_PER_SECOND * TICK)
			end
		end
	end
end

local function watchdog()
	for _, player in ipairs(Players:GetPlayers()) do
		local state = states[player]
		if state and not state.loading and not state.pending then
			local character = player.Character
			if not character or not character.Parent then
				task.spawn(spawnPlayer, player)
			end
		end
	end
end

-- Living hunters (for the ghosts, sanity and the round). Players in the manor don't count.
function PlayerService.getAlive()
	local list = {}
	for _, player in ipairs(Players:GetPlayers()) do
		local character = player:GetAttribute("InMatch") == true and player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local root = character and character:FindFirstChild("HumanoidRootPart")
		local head = character and character:FindFirstChild("Head")
		if humanoid and root and head and humanoid.Health > 0 then
			table.insert(list, { player = player, character = character, humanoid = humanoid, root = root, head = head })
		end
	end
	return list
end

function PlayerService.lastDamage(player)
	local state = states[player]
	return state and state.lastDamage or 0
end

-- Spawn one player again right now (into the manor or at the van, by InMatch).
function PlayerService.respawn(player)
	local state = states[player]
	if state then
		state.token = state.token + 1
		state.pending = false
		player:SetAttribute("RespawnAt", nil)
		task.spawn(function()
			-- a character that is still loading would swallow the request: wait for it
			for _ = 1, 40 do
				local s = states[player]
				if not s or not s.loading then
					break
				end
				task.wait(0.25)
			end
			spawnPlayer(player)
		end)
	end
end

-- Every hunter back to the van (a new night).
function PlayerService.respawnAll()
	for _, player in ipairs(Players:GetPlayers()) do
		if player:GetAttribute("InMatch") == true then
			PlayerService.respawn(player)
		end
	end
end

function PlayerService.init(allServices)
	services = allServices
end

function PlayerService.start()
	Players.CharacterAutoLoads = false
	Players.PlayerAdded:Connect(onPlayerAdded)
	for _, player in ipairs(Players:GetPlayers()) do
		task.spawn(onPlayerAdded, player)
	end
	Players.PlayerRemoving:Connect(function(player)
		states[player] = nil
	end)
	local sinceWatchdog = 0
	while true do
		task.wait(TICK)
		regenerate()
		sinceWatchdog = sinceWatchdog + TICK
		if sinceWatchdog >= 2 then
			sinceWatchdog = 0
			watchdog()
		end
	end
end

return PlayerService
