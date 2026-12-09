-- ServerScriptService > Server > Services > RoundService
-- One "night" at Blackwood, from arriving at the van to the end screen:
--   lobby        nobody is hunting (everyone is in the manor). MatchService starts the night.
--   investigate  find clues (ClueService), free the captives (CaptiveService), restore the power,
--                gather the seal and crack the safe (ObjectiveService)
--   ritual       someone carried Lily's doll into the circle: every ghost hunts. Survive.
--   won / lost   the end screen, then everyone goes back to the manor (MatchService.endMatch).
-- Lily's doll and the ritual circle live here too. The whole team shares one state, published
-- in ReplicatedStorage > GameState (attributes + the Clues and Seen folders) for the HUD and
-- the journal.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")
local Workspace = game:GetService("Workspace")

local Modules = ReplicatedStorage:WaitForChild("Modules")
local GameConfig = require(Modules:WaitForChild("GameConfig"))
local ClueConfig = require(Modules:WaitForChild("ClueConfig"))
local GhostConfig = require(Modules:WaitForChild("GhostConfig"))
local ItemModels = require(Modules:WaitForChild("ItemModels"))
local SoundConfig = require(Modules:WaitForChild("SoundConfig"))
local Net = require(script.Parent.Parent:WaitForChild("Net"))

local R = GameConfig.ROUND

local RoundService = {}

local services = nil
local state = nil         -- ReplicatedStorage.GameState
local doll = nil          -- the doll lying in the world (when nobody carries it)
local carrier = nil       -- the player carrying it
local circle = nil        -- the ritual circle part
local circlePrompt = nil
local candles = {}
local night = 0
local token = 0
local metBy = {}          -- [player][ghost id] = true: ghosts each player has met this night

-- State -------------------------------------------------------------------------------------------------

local function ensureState()
	state = ReplicatedStorage:FindFirstChild("GameState")
	if not state then
		state = Instance.new("Folder")
		state.Name = "GameState"
		state.Parent = ReplicatedStorage
	end
	for _, name in ipairs({ "Clues", "Seen" }) do
		if not state:FindFirstChild(name) then
			local f = Instance.new("Folder")
			f.Name = name
			f.Parent = state
		end
	end
end

function RoundService.getState()
	return state
end

function RoundService.phase()
	return state and state:GetAttribute("Phase") or "lobby"
end

function RoundService.cluesFound()
	return state and state:GetAttribute("CluesFound") or 0
end

-- Notify one player (or everyone with player = nil): ("toast", text) / ("subtitle", who, text, seconds)
-- / ("banner", title, subtitle, seconds) / ("clue", id)
function RoundService.notify(player, kind, ...)
	local remote = Net.get("Notify")
	if not remote then
		return
	end
	if player then
		remote:FireClient(player, kind, ...)
	else
		-- everyone who is hunting (people in the manor don't hear about the night)
		for _, p in ipairs(Players:GetPlayers()) do
			if p:GetAttribute("InMatch") == true then
				remote:FireClient(p, kind, ...)
			end
		end
	end
end

function RoundService.notifyNear(position, radius, kind, ...)
	for _, p in ipairs(services.PlayerService.getAlive()) do
		if (p.root.Position - position).Magnitude <= radius then
			RoundService.notify(p.player, kind, ...)
		end
	end
end

-- One more thing `player` did this night (GameConfig.STATS key). The HUD counts it up.
function RoundService.stat(player, key, amount)
	if typeof(player) ~= "Instance" or not player:IsA("Player") or not player.Parent then
		return
	end
	local name = "Stat_" .. key
	player:SetAttribute(name, (player:GetAttribute(name) or 0) + (amount or 1))
end

local function clearStats(player)
	for _, def in ipairs(GameConfig.STATS) do
		player:SetAttribute("Stat_" .. def.key, 0)
	end
	metBy[player] = nil
end

-- First time anyone meets a ghost, it goes in the journal.
function RoundService.ghostSeen(player, id)
	if player and GhostConfig.get(id) then
		local mine = metBy[player] or {}
		metBy[player] = mine
		if not mine[id] then
			mine[id] = true
			RoundService.stat(player, "Seen")
		end
	end
	local seen = state:FindFirstChild("Seen")
	if seen:FindFirstChild(id) then
		return
	end
	local def = GhostConfig.get(id)
	if not def then
		return
	end
	local v = Instance.new("StringValue")
	v.Name = id
	v.Value = def.name
	v:SetAttribute("By", player and (player.DisplayName or player.Name) or "")
	v.Parent = seen
	RoundService.notify(nil, "toast", "New journal entry: " .. def.name .. "  (J)")
end

function RoundService.addClue(id, finder)
	local clues = state:FindFirstChild("Clues")
	if clues:FindFirstChild(id) then
		return false
	end
	local def = ClueConfig.get(id)
	local v = Instance.new("StringValue")
	v.Name = id
	v.Value = def and def.title or id
	v:SetAttribute("By", finder and (finder.DisplayName or finder.Name) or "")
	v:SetAttribute("Order", #clues:GetChildren() + 1)
	v.Parent = clues
	local found = #clues:GetChildren()
	state:SetAttribute("CluesFound", found)
	local who = finder and (finder.DisplayName or finder.Name) or "Someone"
	RoundService.notify(nil, "toast", who .. " found a clue: " .. (def and def.title or id) .. "  (J to read)")
	if finder then
		RoundService.notify(finder, "clue", id)
		RoundService.stat(finder, "Clues")
	end
	if found == R.CLUES_FOR_RITUAL then
		RoundService.notify(nil, "banner", "YOU KNOW ENOUGH", "Take Lily's doll from flat 304 to the circle in the basement.", 6)
	end
	return true
end

function RoundService.captiveFreed(name)
	state:SetAttribute("CaptivesFreed", (state:GetAttribute("CaptivesFreed") or 0) + 1)
	RoundService.notify(nil, "toast", name .. " made it to the van.")
end

-- The doll -------------------------------------------------------------------------------------------------

local function dropDoll(cframe)
	if doll then
		doll:Destroy()
	end
	doll = ItemModels.build("Doll", { anchored = true, shadows = true })
	doll.Name = "LilysDoll"
	doll:PivotTo(cframe * CFrame.new(0, 1.05, 0))
	local prompt = Instance.new("ProximityPrompt")
	prompt.ObjectText = ClueConfig.RITUAL.dollTitle
	prompt.ActionText = "Take"
	prompt.HoldDuration = 1.2
	prompt.MaxActivationDistance = 7
	prompt.RequiresLineOfSight = false
	prompt.Parent = doll.PrimaryPart
	prompt.Triggered:Connect(function(player)
		if carrier or not doll then
			return
		end
		if services.ItemService.giveDoll(player, true) then
			carrier = player
			doll:Destroy()
			doll = nil
			state:SetAttribute("DollHolder", player.DisplayName or player.Name)
			services.GhostService.setDollCarrier(player)
			RoundService.notify(nil, "toast", (player.DisplayName or player.Name) .. " took Lily's doll. She knows.")
			Net.get("GhostFx"):FireAllClients("sound", "Scream", cframe.Position + Vector3.new(0, 30, 0))
			for _, p in ipairs(services.PlayerService.getAlive()) do
				services.SanityService.drain(p.player, 6)
			end
		end
	end)
	doll.Parent = Workspace:FindFirstChild("Pickups") or Workspace
	state:SetAttribute("DollHolder", "")
end

local function placeDollAtStart()
	carrier = nil
	local spot = CollectionService:GetTagged("DollSpot")[1]
	dropDoll(spot and spot.CFrame or CFrame.new(-11, 24, 25))
	services.GhostService.setDollCarrier(nil)
end

-- The ritual circle -------------------------------------------------------------------------------------------

local function lightCandles(on)
	for _, c in ipairs(candles) do
		local flame = c:FindFirstChild("Flame")
		if flame then
			flame.Transparency = on and 0 or 1
			local light = flame:FindFirstChildWhichIsA("PointLight")
			if light then
				light.Enabled = on
			end
		end
	end
end

local function finish(won)
	if RoundService.phase() == "won" or RoundService.phase() == "lost" then
		return
	end
	token = token + 1
	local myToken = token
	state:SetAttribute("Phase", won and "won" or "lost")
	state:SetAttribute("EndsAt", Workspace:GetServerTimeNow() + R.RESET_DELAY)
	if won then
		services.GhostService.layToRest(circle and circle.Position or nil)
		services.HouseService.setPower(true)
		RoundService.notify(nil, "banner", "SHE SLEEPS", ClueConfig.RITUAL.won, R.RESET_DELAY - 2)
		Net.get("GhostFx"):FireAllClients("calm")
	else
		RoundService.notify(nil, "banner", "THE NIGHT IS OVER", ClueConfig.RITUAL.lost, R.RESET_DELAY - 2)
	end
	task.delay(R.RESET_DELAY, function()
		if token == myToken then
			services.MatchService.endMatch(won and "won" or "lost")
		end
	end)
end

local function startRitual(player)
	if RoundService.phase() ~= "investigate" then
		return
	end
	if RoundService.cluesFound() < R.CLUES_FOR_RITUAL then
		RoundService.notify(player, "toast", ClueConfig.RITUAL.needMore .. " (" .. RoundService.cluesFound() .. "/" .. R.CLUES_FOR_RITUAL .. ")")
		return
	end
	if carrier ~= player then
		RoundService.notify(player, "toast", "The circle is empty. It needs Lily's doll.")
		return
	end
	local missing = services.ObjectiveService.sealMissing()
	if #missing > 0 then
		RoundService.notify(player, "toast", "The seal isn't complete. Still missing: " .. table.concat(missing, ", ") .. ".")
		return
	end
	services.ItemService.giveDoll(player, false)
	carrier = nil
	services.GhostService.setDollCarrier(nil)
	RoundService.stat(player, "Ritual")
	-- the doll sits in the middle of the circle
	local d = ItemModels.build("Doll", { anchored = true, shadows = true })
	d.Name = "RitualDoll"
	d:PivotTo(circle.CFrame * CFrame.new(0, 1.05, 0))
	d.Parent = Workspace:FindFirstChild("Pickups") or Workspace
	lightCandles(true)
	SoundConfig.play("Ignite", circle)
	state:SetAttribute("Phase", "ritual")
	state:SetAttribute("DollHolder", "")
	state:SetAttribute("FinalEndsAt", Workspace:GetServerTimeNow() + R.FINAL_HUNT)
	RoundService.notify(nil, "banner", "SURVIVE", ClueConfig.RITUAL.started, 5)
	services.HouseService.setPower(false)
	services.GhostService.finalHunt(R.FINAL_HUNT)
	token = token + 1
	local myToken = token
	task.delay(R.FINAL_HUNT, function()
		if token == myToken and RoundService.phase() == "ritual" then
			finish(true)
		end
	end)
end

local function setupCircle()
	circle = CollectionService:GetTagged("RitualCircle")[1]
	if not circle then
		warn("[Blackwood] no ritual circle in the map")
		return
	end
	candles = {}
	for _, c in ipairs(circle:GetChildren()) do
		if c:IsA("BasePart") and c.Name == "RitualCandle" then
			table.insert(candles, c)
		end
	end
	circlePrompt = Instance.new("ProximityPrompt")
	circlePrompt.ObjectText = "The circle"
	circlePrompt.ActionText = "Lay Lily to rest"
	circlePrompt.HoldDuration = R.RITUAL_HOLD
	circlePrompt.MaxActivationDistance = 9
	circlePrompt.RequiresLineOfSight = false
	circlePrompt.Parent = circle
	circlePrompt.Triggered:Connect(startRitual)
end

-- Nights -------------------------------------------------------------------------------------------------------

function RoundService.startNight()
	token = token + 1
	night = night + 1
	state:SetAttribute("Night", night)
	state:SetAttribute("Phase", "investigate")
	state:SetAttribute("CluesFound", 0)
	state:SetAttribute("CluesTotal", #ClueConfig.CLUES)
	state:SetAttribute("CluesNeeded", R.CLUES_FOR_RITUAL)
	state:SetAttribute("CaptivesFreed", 0)
	state:SetAttribute("CaptivesTotal", #ClueConfig.CAPTIVES)
	state:SetAttribute("FinalEndsAt", 0)
	state:SetAttribute("EndsAt", 0)
	state:FindFirstChild("Clues"):ClearAllChildren()
	metBy = {}
	for _, player in ipairs(Players:GetPlayers()) do
		clearStats(player)
	end
	for _, name in ipairs({ "RitualDoll" }) do
		local old = Workspace:FindFirstChild(name, true)
		if old then
			old:Destroy()
		end
	end
	for _, player in ipairs(Players:GetPlayers()) do
		local character = player.Character
		if character and character:GetAttribute("Held") == "Doll" then
			services.ItemService.giveDoll(player, false)
		end
	end
	lightCandles(false)
	local steps = {
		function() services.HouseService.reset() end,
		function() services.HauntService.reset() end,
		function() services.ObjectiveService.reset() end, -- before the pickups: it reserves some of their spots
		function() services.ItemService.resetPickups() end,
		function() services.GunService.resetPickups() end,
		function() services.ClueService.reset() end,
		function() services.CaptiveService.reset() end,
		function() placeDollAtStart() end,
		function() services.GhostService.reset() end,
		function() services.SanityService.reset() end,
	}
	for _, step in ipairs(steps) do
		local ok, err = pcall(step)
		if not ok then
			warn("[Blackwood] new night: " .. tostring(err))
		end
	end
	for _, player in ipairs(Players:GetPlayers()) do
		services.ItemService.refill(player)
		services.GunService.refill(player)
	end
	RoundService.notify(nil, "banner", "NIGHT " .. night, "Blackwood Apartments, 11:47 PM. The power is out.", 5)
end

-- Nobody is hunting any more: put the doll back, calm the ghosts, wait for the next match.
function RoundService.toLobby()
	token = token + 1
	state:SetAttribute("Phase", "lobby")
	state:SetAttribute("EndsAt", 0)
	state:SetAttribute("FinalEndsAt", 0)
	for _, player in ipairs(Players:GetPlayers()) do
		local character = player.Character
		if character and character:GetAttribute("Held") == "Doll" then
			services.ItemService.giveDoll(player, false)
		end
	end
	carrier = nil
	lightCandles(false)
	local ok, err = pcall(services.GhostService.reset)
	if not ok then
		warn("[Blackwood] calming the ghosts: " .. tostring(err))
	end
end

function RoundService.onDeath(player, character)
	if carrier == player then
		carrier = nil
		services.GhostService.setDollCarrier(nil)
		local root = character and character:FindFirstChild("HumanoidRootPart")
		local at = root and root.Position or Vector3.new(0, 0, 0)
		local floor = Workspace:Raycast(at, Vector3.new(0, -10, 0))
		dropDoll(CFrame.new(floor and floor.Position or at - Vector3.new(0, 3, 0)))
		RoundService.notify(nil, "toast", "Lily's doll fell where " .. (player.DisplayName or player.Name) .. " died.")
	end
	-- everyone dead at once: the night is lost
	task.wait(0.5)
	local phase = RoundService.phase()
	if (phase == "investigate" or phase == "ritual") and services.MatchService.count() > 0 and #services.PlayerService.getAlive() == 0 then
		finish(false)
	end
end

-- Dev tools
function RoundService.devGiveClues(n)
	local count = 0
	for _, c in ipairs(ClueConfig.CLUES) do
		if count >= n then
			break
		end
		if RoundService.addClue(c.id, nil) then
			count = count + 1
		end
	end
	services.ClueService.removeFound()
end

function RoundService.devWin()
	finish(true)
end

function RoundService.devDollTo(player)
	if carrier then
		return
	end
	if services.ItemService.giveDoll(player, true) then
		carrier = player
		if doll then
			doll:Destroy()
			doll = nil
		end
		state:SetAttribute("DollHolder", player.DisplayName or player.Name)
		services.GhostService.setDollCarrier(player)
	end
end

function RoundService.init(allServices)
	services = allServices
	ensureState()
end

function RoundService.start()
	setupCircle()
	state:SetAttribute("Phase", "lobby")
	Players.PlayerRemoving:Connect(function(player)
		metBy[player] = nil
		if carrier == player then
			carrier = nil
			placeDollAtStart()
		end
	end)
end

return RoundService
