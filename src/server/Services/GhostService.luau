-- ServerScriptService > Server > Services > GhostService
-- Runs the ghosts (GhostConfig). On the server a ghost is only an invisible root at its feet
-- and a hitbox; every player's screen builds and animates the body (GhostController) and
-- decides what it can see from the attributes set here:
--   State    roam / watch / behind / manifest / hunt / sealed / banished / rest
--   Action   detail for the animation (stand, walk, run, peek, warn, chase, stunned, rest)
--   Visible  "none", "all", or the UserId of the one player she's showing herself to
--   Teleport counter: bumped whenever she jumps somewhere (screens snap instead of gliding)
-- Haunting actions (doors, lights, writing, sounds...) are in HauntService.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local PathfindingService = game:GetService("PathfindingService")

local Modules = ReplicatedStorage:WaitForChild("Modules")
local GhostConfig = require(Modules:WaitForChild("GhostConfig"))
local GhostRig = require(Modules:WaitForChild("GhostRig"))
local GameConfig = require(Modules:WaitForChild("GameConfig"))
local Net = require(script.Parent.Parent:WaitForChild("Net"))

local C = GhostConfig
local S = GameConfig.SANITY
local AMMO = GameConfig.AMMO
local SPIRIT = GameConfig.SPIRIT
local LASER = GameConfig.LASER
local FLASH = GameConfig.FLASHBANG

local GhostService = {}

local services = nil
local ghosts = {}
local byId = {}
local folder = nil
local rng = Random.new()
local nightStart = os.clock()
local finalUntil = nil
local dollCarrier = nil
local huntGapUntil = 0       -- no ghost may start a hunt before this (a quiet spell after every hunt)
local beamOn = {}            -- player -> { [ghost] = seconds in their Spirit beam }
local beamCooldown = {}      -- player -> os.clock() when their Spirit beam can stagger again
local laserOn = {}           -- player -> { [ghost] = seconds in their laser }
local laserFxAt = {}         -- ghost -> when it last told the clients it was burning
local mapParams = RaycastParams.new()
mapParams.FilterType = Enum.RaycastFilterType.Exclude
local ghostFx = nil

local function now()
	return os.clock()
end

local function between(range)
	return rng:NextNumber(range[1], range[2])
end

local function flat(v)
	local f = Vector3.new(v.X, 0, v.Z)
	if f.Magnitude < 1e-3 then
		return Vector3.new(0, 0, -1)
	end
	return f.Unit
end

local function refreshParams()
	local exclude = { folder }
	local pickups = Workspace:FindFirstChild("Pickups")
	if pickups then
		table.insert(exclude, pickups)
	end
	for _, player in ipairs(Players:GetPlayers()) do
		if player.Character then
			table.insert(exclude, player.Character)
		end
	end
	local npcs = Workspace:FindFirstChild("Captives")
	if npcs then
		table.insert(exclude, npcs)
	end
	mapParams.FilterDescendantsInstances = exclude
end

local function groundAt(position, up)
	local r = Workspace:Raycast(position + Vector3.new(0, up or 3, 0), Vector3.new(0, -12, 0), mapParams)
	return r and r.Position or nil
end

-- Is `position` inside the home of ghost `def` (GhostConfig homes)? Outdoor zones only count for
-- a ghost that lives outdoors (the Girl on the playground). nil def = anywhere.
local function zoneInHome(def, zone)
	if not zone then
		return false
	end
	if zone:GetAttribute("Outdoor") and not def.outdoors then
		return false
	end
	local home = zone:GetAttribute("Home") or zone:GetAttribute("Area")
	for _, h in ipairs(def.homes) do
		if h == home then
			return true
		end
	end
	return false
end

local function inHome(def, position)
	if not def or not def.homes then
		return true
	end
	return zoneInHome(def, services.MapService.roomAt(position))
end

local function aliveEntry(player)
	for _, p in ipairs(services.PlayerService.getAlive()) do
		if p.player == player then
			return p
		end
	end
	return nil
end

-- Count something `player` did to a ghost (RoundService.stat: the HUD's YOUR NIGHT).
local function stat(player, key, amount)
	if player then
		services.RoundService.stat(player, key, amount)
	end
end

local function lookOf(entry)
	local aim = entry.character:GetAttribute("Aim")
	if typeof(aim) == "Vector3" then
		return flat(aim)
	end
	return flat(entry.root.CFrame.LookVector)
end

-- Model -------------------------------------------------------------------------------------------------

local function createGhost(def)
	local rig = GhostRig.PIECES[def.kind]
	local model = Instance.new("Model")
	model.Name = def.id
	local root = Instance.new("Part")
	root.Name = "Root"
	root.Size = Vector3.new(1, 0.2, 1)
	root.Transparency = 1
	root.Anchored = true
	root.CanCollide = false
	root.CanQuery = false
	root.CanTouch = false
	root.Parent = model
	local hitbox = Instance.new("Part")
	hitbox.Name = "Hitbox"
	hitbox.Size = rig.hitbox.size
	hitbox.CFrame = CFrame.new(rig.hitbox.center)
	hitbox.Transparency = 1
	hitbox.CanCollide = false
	hitbox.CanQuery = false
	hitbox.CanTouch = false
	hitbox.Massless = true
	hitbox:SetAttribute("GhostId", def.id)
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = root
	weld.Part1 = hitbox
	weld.Parent = hitbox
	hitbox.Parent = model
	model.PrimaryPart = root
	model:SetAttribute("GhostId", def.id)
	model:SetAttribute("Kind", def.kind)
	model:SetAttribute("Look", def.look or "")
	model:SetAttribute("DisplayName", def.name)
	model:SetAttribute("State", "roam")
	model:SetAttribute("Action", "")
	model:SetAttribute("Visible", "none")
	model:SetAttribute("Teleport", 0)
	model:SetAttribute("Presence", def.presence)
	model.Parent = folder
	local g = {
		def = def,
		id = def.id,
		model = model,
		root = root,
		hitbox = hitbox,
		height = rig.height,
		hover = def.kind == "woman" and 0.35 or 0.05,
		pos = Vector3.new(0, 0, 0),
		facing = Vector3.new(0, 0, -1),
		state = "roam",
		health = def.health,
		speed = def.roamSpeed,
		waypoints = nil,
		wp = 1,
		pathToken = 0,
		nextAction = 0,
		nextAppear = 0,
		nextHuntCheck = 0,
		cooldownUntil = 0,
		lingerUntil = 0,
		doorsTouched = {},
	}
	table.insert(ghosts, g)
	byId[def.id] = g
	return g
end

local function setState(g, state, action)
	g.state = state
	g.model:SetAttribute("State", state)
	g.model:SetAttribute("Action", action or "")
end

local function setAction(g, action)
	g.model:SetAttribute("Action", action or "")
end

local function setVisible(g, who)
	g.model:SetAttribute("Visible", who)
	g.hitbox.CanQuery = who ~= "none"
end

local function place(g)
	local p = g.pos + Vector3.new(0, g.hover, 0)
	g.root.CFrame = CFrame.lookAt(p, p + g.facing)
end

local function teleport(g, position, facing)
	g.pos = position
	if facing then
		g.facing = flat(facing)
	end
	g.waypoints = nil
	g.onArrive = nil
	g.pathToken = g.pathToken + 1
	g.lingerUntil = now() + 1
	g.model:SetAttribute("Teleport", (g.model:GetAttribute("Teleport") or 0) + 1)
	place(g)
end

-- Rooms --------------------------------------------------------------------------------------------------

local function roomsFor(g)
	local list = {}
	for _, zone in ipairs(services.MapService.getRooms()) do
		if g.def.homes == nil or zoneInHome(g.def, zone) then
			table.insert(list, zone)
		end
	end
	return list
end

local function pointIn(zone)
	local s = zone.Size
	local p = (zone.CFrame * CFrame.new(rng:NextNumber(-0.3, 0.3) * s.X, -s.Y / 2 + 1.5, rng:NextNumber(-0.3, 0.3) * s.Z)).Position
	return groundAt(p, 1) or (p - Vector3.new(0, 1.4, 0))
end

local function farRoomPoint(g, minDistance)
	local rooms = g.rooms or roomsFor(g)
	local alive = services.PlayerService.getAlive()
	for _ = 1, 12 do
		local zone = rooms[rng:NextInteger(1, math.max(1, #rooms))]
		if zone then
			local ok = true
			for _, p in ipairs(alive) do
				if (p.root.Position - zone.Position).Magnitude < (minDistance or 35) then
					ok = false
					break
				end
			end
			if ok then
				return pointIn(zone)
			end
		end
	end
	local zone = rooms[rng:NextInteger(1, math.max(1, #rooms))]
	return zone and pointIn(zone) or g.pos
end

-- Movement -----------------------------------------------------------------------------------------------

local function moveTo(g, goal, speed, onArrive)
	g.speed = speed or g.def.roamSpeed
	g.onArrive = onArrive
	g.pathToken = g.pathToken + 1
	local token = g.pathToken
	local start = g.pos
	task.spawn(function()
		local path = PathfindingService:CreatePath({
			AgentRadius = 1.4,
			AgentHeight = 6,
			AgentCanJump = false,
			AgentCanClimb = false,
			WaypointSpacing = 3,
		})
		local ok = pcall(function()
			path:ComputeAsync(start, goal)
		end)
		if token ~= g.pathToken then
			return
		end
		local list = {}
		if ok and path.Status == Enum.PathStatus.Success then
			for i, w in ipairs(path:GetWaypoints()) do
				if i > 1 then
					table.insert(list, w.Position)
				end
			end
		end
		if #list == 0 then
			table.insert(list, goal)
			g.direct = true
		else
			g.direct = false
		end
		g.waypoints = list
		g.wp = 1
	end)
end

local function stepMove(g, dt)
	local list = g.waypoints
	if not list then
		return false
	end
	if g.pauseUntil and now() < g.pauseUntil then
		return true
	end
	local target = list[g.wp]
	if not target then
		g.waypoints = nil
		local f = g.onArrive
		g.onArrive = nil
		if f then
			f()
		end
		return false
	end
	local delta = target - g.pos
	local d = delta.Magnitude
	local stepLength = g.speed * dt
	if d <= stepLength or d < 0.05 then
		g.pos = target
		g.wp = g.wp + 1
	else
		g.pos = g.pos + delta / d * stepLength
	end
	local f = Vector3.new(delta.X, 0, delta.Z)
	if f.Magnitude > 0.05 then
		g.facing = g.facing:Lerp(f.Unit, math.min(1, dt * 8))
		if g.facing.Magnitude < 1e-3 then
			g.facing = f.Unit
		else
			g.facing = g.facing.Unit
		end
	end
	return true
end

-- Doors open in front of her: slammed open in a hunt, creaked open while she roams.
local function handleDoors(g)
	for _, info in ipairs(services.HouseService.getDoorInfo()) do
		if (info.center - g.pos).Magnitude < 3.6 then
			local angle = services.HouseService.getDoorAngle(info.model)
			local last = g.doorsTouched[info.model]
			if math.abs(angle) < 20 and (not last or now() - last > 6) then
				g.doorsTouched[info.model] = now()
				if g.state == "hunt" then
					services.HouseService.moveDoor(info.model, 95, 0.2)
					g.pauseUntil = now() + 0.7
				elseif g.state == "roam" and rng:NextNumber() < 0.4 then
					services.HouseService.moveDoor(info.model, rng:NextNumber(35, 75), rng:NextNumber(1.4, 2.4))
				end
			end
		end
	end
end

-- Seeing -------------------------------------------------------------------------------------------------

local function eye(g)
	return g.pos + Vector3.new(0, g.height * 0.85, 0)
end

local function canSee(g, entry)
	local from = eye(g)
	return Workspace:Raycast(from, entry.head.Position - from, mapParams) == nil
end

local function playerCanSeePoint(entry, point)
	return Workspace:Raycast(entry.head.Position, point - entry.head.Position, mapParams) == nil
end

-- A spot in front of a player (within `fov` degrees of where they look), with a clear view.
local function spotInView(g, entry, minD, maxD, fov)
	local look = lookOf(entry)
	local head = entry.head.Position
	local floorY = entry.root.Position.Y - 3
	for _ = 1, 28 do
		local angle = math.rad(rng:NextNumber(-fov, fov))
		local dir = (CFrame.Angles(0, angle, 0) * CFrame.new(look)).Position
		dir = flat(dir)
		local dist = rng:NextNumber(minD, maxD)
		local hit = Workspace:Raycast(head, dir * dist, mapParams)
		local reach = hit and hit.Distance - 2.2 or dist
		if reach >= minD then
			local ground = groundAt(head + dir * reach, 2)
			if ground and math.abs(ground.Y - floorY) < 6 and inHome(g.def, ground + Vector3.new(0, 1, 0)) then
				return ground, -dir
			end
		end
	end
	return nil
end

-- A spot a little way off from a player, out of sight if possible (where a hunt starts).
local function spotAround(g, entry, minD, maxD)
	local head = entry.head.Position
	local floorY = entry.root.Position.Y - 3
	local fallback = nil
	for _ = 1, 30 do
		local angle = rng:NextNumber(0, math.pi * 2)
		local dir = Vector3.new(math.cos(angle), 0, math.sin(angle))
		local p = head + dir * rng:NextNumber(minD, maxD)
		local ground = groundAt(p, 2)
		if ground and math.abs(ground.Y - floorY) < 7 and inHome(g.def, ground + Vector3.new(0, 1, 0)) then
			if not playerCanSeePoint(entry, ground + Vector3.new(0, 4, 0)) then
				return ground
			end
			fallback = fallback or ground
		end
	end
	return fallback
end

-- The nearest living player (inside ghost `def`'s home when def is given).
local function nearestAlive(position, maxDistance, def)
	local best, bestD = nil, maxDistance or math.huge
	for _, p in ipairs(services.PlayerService.getAlive()) do
		local d = (p.root.Position - position).Magnitude
		if d < bestD and (not def or inHome(def, p.root.Position)) then
			best, bestD = p, d
		end
	end
	return best, bestD
end

local function playersNear(position, radius)
	local list = {}
	for _, p in ipairs(services.PlayerService.getAlive()) do
		if (p.root.Position - position).Magnitude <= radius then
			table.insert(list, p)
		end
	end
	return list
end

-- Appearing and vanishing --------------------------------------------------------------------------------------

local function fx(kind, ...)
	if ghostFx then
		ghostFx:FireAllClients(kind, ...)
	end
end

local function vanish(g, reason)
	if g.state == "banished" or g.state == "rest" then
		return
	end
	fx("vanish", g.id, g.pos, reason)
	setVisible(g, "none")
	setState(g, "roam")
	g.vanishAt = nil
	g.target = nil
	g.nextAppear = now() + between(C.APPEAR_GAP)
	local away = farRoomPoint(g, 30)
	task.delay(0.15, function()
		if g.state == "roam" then
			teleport(g, away)
			g.lingerUntil = now() + rng:NextNumber(2, 6)
		end
	end)
end

local function watch(g, entry)
	local spot, facing = spotInView(g, entry, g.def.kind == "shade" and 22 or 16, g.def.kind == "shade" and 60 or 38, 60)
	if not spot then
		return false
	end
	teleport(g, spot, facing)
	setState(g, "watch", g.def.kind == "child" and "peek" or "stand")
	setVisible(g, tostring(entry.player.UserId))
	g.target = entry.player
	g.stateEnds = now() + between(C.WATCH_TIME)
	return true
end

local function behind(g, entry)
	local look = lookOf(entry)
	local head = entry.head.Position
	for _, angle in ipairs({ 0, 0.5, -0.5, 0.9, -0.9 }) do
		local dir = -(CFrame.Angles(0, angle, 0) * CFrame.new(look)).Position
		dir = flat(dir)
		if not Workspace:Raycast(head, dir * 5.5, mapParams) then
			local ground = groundAt(head + dir * 4.2, 3)
			if ground and inHome(g.def, ground + Vector3.new(0, 1, 0)) then
				teleport(g, ground, -dir)
				setState(g, "behind", g.def.kind == "child" and "peek" or "stand")
				setVisible(g, tostring(entry.player.UserId))
				g.target = entry.player
				g.stateEnds = now() + C.BEHIND_TIME
				return true
			end
		end
	end
	return false
end

local function manifest(g, entry)
	local spot, facing = spotInView(g, entry, 14, 34, 50)
	if not spot then
		return false
	end
	teleport(g, spot, facing)
	local roll = rng:NextNumber()
	local action = "stand"
	if g.def.kind == "child" then
		action = roll < 0.65 and "run" or "peek"
	elseif roll < 0.5 then
		action = "walk"
	end
	setState(g, "manifest", action)
	setVisible(g, "all")
	g.target = entry.player
	g.stateEnds = now() + between(C.MANIFEST_TIME)
	if action == "walk" or action == "run" then
		-- cross the player's view
		local side = flat(facing:Cross(Vector3.yAxis)) * (rng:NextNumber() < 0.5 and 1 or -1)
		local goal = groundAt(spot + side * rng:NextNumber(9, 14), 3) or spot + side * 10
		g.facing = side
		g.waypoints = { goal }
		g.wp = 1
		g.speed = action == "run" and 12 or 4.5
		g.onArrive = function()
			if g.state == "manifest" then
				vanish(g, "done")
			end
		end
		g.stateEnds = now() + 6
	end
	if g.def.kind == "child" then
		fx("sound", "Giggle", spot + Vector3.new(0, 3, 0))
	end
	return true
end

-- Hunting ------------------------------------------------------------------------------------------------------

-- caught = she just got her target (attack); otherwise whoever she was after got away.
local function endHunt(g, caught)
	if g.state ~= "hunt" then
		return
	end
	if not caught and g.target and aliveEntry(g.target) then
		stat(g.target, "Escaped")
	end
	fx("huntEnd", g.id)
	setVisible(g, "none")
	setState(g, "roam")
	g.target = nil
	g.pauseUntil = nil
	g.cooldownUntil = now() + between(g.def.huntCooldown)
	huntGapUntil = math.max(huntGapUntil, now() + between(C.HUNT_GLOBAL_GAP))
	g.nextAppear = now() + between(C.APPEAR_GAP)
	teleport(g, farRoomPoint(g, 30))
end

local function anotherHunting(g)
	for _, other in ipairs(ghosts) do
		if other ~= g and (other.state == "hunt" or (other.state == "sealed" and other.wasHunting)) then
			return true
		end
	end
	return false
end

local function startHunt(g, entry)
	if not g.def.violent or g.state == "hunt" or g.state == "banished" or g.state == "rest" then
		return false
	end
	if not inHome(g.def, entry.root.Position) then
		return false -- she never comes out of her house for you
	end
	setState(g, "hunt", "warn")
	setVisible(g, "none")
	g.target = entry.player
	local final = finalUntil ~= nil
	g.huntEnds = now() + (final and 1e6 or between(g.def.huntLength))
	g.warnUntil = now() + C.HUNT_WARNING
	g.lastSeenTime = now()
	g.lastSeenPos = entry.root.Position
	g.seenSince = nil
	g.outsideSince = nil
	g.nextHome = 0
	g.nextRepath = 0
	g.nextLos = 0
	local spot = spotAround(g, entry, 14, 28)
	if spot then
		teleport(g, spot, entry.root.Position - spot)
	end
	fx("huntStart", g.id, g.pos)
	-- the nearest door to the player slams shut
	local nearestDoor, bestD = nil, 18
	for _, info in ipairs(services.HouseService.getDoorInfo()) do
		local d = (info.center - entry.root.Position).Magnitude
		if d < bestD then
			nearestDoor, bestD = info.model, d
		end
	end
	if nearestDoor and math.abs(services.HouseService.getDoorAngle(nearestDoor)) > 15 then
		services.HouseService.slamDoor(nearestDoor)
	end
	return true
end

local function attack(g, entry)
	if not inHome(g.def, entry.root.Position) then
		return -- outside her house you are safe
	end
	entry.humanoid:TakeDamage(g.def.damage)
	services.SanityService.drain(entry.player, S.HIT)
	if ghostFx then
		ghostFx:FireClient(entry.player, "jumpscare", g.id, g.facing)
	end
	for _, other in ipairs(playersNear(g.pos, 90)) do
		if other.player ~= entry.player and ghostFx then
			ghostFx:FireClient(other.player, "scream", g.id, g.pos)
		end
	end
	services.RoundService.ghostSeen(entry.player, g.id)
	if finalUntil then
		-- in the final hunt she never stops: gone for a breath, then back
		setVisible(g, "none")
		setAction(g, "warn")
		g.warnUntil = now() + 3
		g.target = nil
		local spot = spotAround(g, entry, 20, 32)
		if spot then
			teleport(g, spot)
		end
	else
		endHunt(g, true)
	end
end

local function banish(g, shooter)
	local wasHunting = g.state == "hunt" or (g.state == "sealed" and g.wasHunting)
	fx("banish", g.id, g.pos)
	if wasHunting then
		fx("huntEnd", g.id)
		huntGapUntil = math.max(huntGapUntil, now() + between(C.HUNT_GLOBAL_GAP))
	end
	g.sealedUntil = nil
	g.wasHunting = nil
	setVisible(g, "none")
	setState(g, "banished")
	g.target = nil
	g.health = g.def.health
	g.banishedUntil = now() + (finalUntil and 12 or C.BANISH_TIME)
	teleport(g, farRoomPoint(g, 40))
	if shooter then
		stat(shooter, "Banished")
		services.RoundService.notify(nil, "toast", (shooter.DisplayName or shooter.Name) .. " drove " .. g.def.name .. " back... for now.")
	end
end

local function huntChance(g, entry)
	if finalUntil then
		return 1
	end
	local sanity = entry.player:GetAttribute("Sanity") or 100
	local chance = 0
	if sanity < C.HUNT_SANITY then
		chance = (C.HUNT_SANITY - sanity) / C.HUNT_SANITY * C.HUNT_MAX_CHANCE
	end
	chance = chance + (services.RoundService.cluesFound() or 0) * 0.01
	-- standing in a lit room helps
	local okLit, lit = pcall(function()
		local zone = services.MapService.roomAt(entry.root.Position)
		return zone and services.HouseService.isRoomLit(zone.Name)
	end)
	if okLit and lit then
		chance = chance * C.HUNT_LIT_MULT
	end
	if dollCarrier and g.def.main and dollCarrier == entry.player then
		chance = chance + 0.3
	end
	return math.min(chance, 0.7)
end

-- The brain ----------------------------------------------------------------------------------------------------

local function updateRoam(g, dt)
	local t = now()
	if g.state == "banished" then
		if t >= (g.banishedUntil or 0) then
			setState(g, "roam")
			g.nextAppear = t + between(C.APPEAR_GAP)
		end
		return
	end
	local alive = services.PlayerService.getAlive()
	local inArea = {}
	local anyNear = false
	for _, p in ipairs(alive) do
		if (p.root.Position - g.pos).Magnitude < C.SLEEP_RADIUS then
			anyNear = true
			if inHome(g.def, p.root.Position) then
				table.insert(inArea, p)
			end
		end
	end
	if not anyNear then
		-- nobody anywhere near her house: she waits (no paths, no haunting)
		stepMove(g, dt)
		return
	end
	-- wander
	if not stepMove(g, dt) and not g.waypoints and t >= g.lingerUntil then
		local goal
		if #inArea > 0 and rng:NextNumber() < 0.65 then
			local p = inArea[rng:NextInteger(1, #inArea)]
			local spot = spotAround(g, p, 8, 26)
			goal = spot
		end
		goal = goal or farRoomPoint(g, 0)
		g.lingerUntil = t + 1e6
		moveTo(g, goal, g.def.roamSpeed, function()
			g.lingerUntil = now() + rng:NextNumber(2, 7)
		end)
	end
	-- only people inside her house notice her
	local near = {}
	for _, p in ipairs(inArea) do
		if (p.root.Position - g.pos).Magnitude <= 45 then
			table.insert(near, p)
		end
	end
	-- haunt
	if #near > 0 and t >= g.nextAction then
		g.nextAction = t + between(C.ACTION_GAP)
		local ok, err = pcall(services.HauntService.act, g, near)
		if not ok then
			warn("[Blackwood] haunt: " .. tostring(err))
		end
	end
	-- show herself
	if #inArea > 0 and t >= g.nextAppear then
		g.nextAppear = t + between(C.APPEAR_GAP)
		local closest = nearestAlive(g.pos, C.ACTIVE_RADIUS, g.def)
		if closest then
			local roll = rng:NextNumber()
			local done
			if roll < 0.45 then
				done = watch(g, closest)
			elseif roll < 0.72 then
				done = behind(g, closest)
			else
				done = manifest(g, closest)
			end
			if done then
				return
			end
		end
	end
	-- hunt
	if g.def.violent and t >= g.nextHuntCheck then
		g.nextHuntCheck = t + C.HUNT_CHECK
		local ready = finalUntil or (t - nightStart >= C.FIRST_HUNT_DELAY and t >= g.cooldownUntil
			and t >= huntGapUntil and not anotherHunting(g))
		if ready then
			local target = nil
			local lowest = math.huge
			for _, p in ipairs(inArea) do
				if (p.root.Position - g.pos).Magnitude < C.ACTIVE_RADIUS * 1.3 or finalUntil then
					local s = p.player:GetAttribute("Sanity") or 100
					if dollCarrier == p.player and g.def.main then
						s = s - 40
					end
					if s < lowest then
						target, lowest = p, s
					end
				end
			end
			if target and rng:NextNumber() < huntChance(g, target) then
				startHunt(g, target)
			end
		end
	end
end

local function updateShown(g, dt)
	local t = now()
	local entry = g.target and aliveEntry(g.target)
	if g.vanishAt and t >= g.vanishAt then
		vanish(g, "seen")
		return
	end
	if t >= (g.stateEnds or 0) or (g.state ~= "manifest" and not entry) then
		vanish(g, "timeout")
		return
	end
	-- you left her house: she doesn't follow
	if entry and t >= (g.nextHome or 0) then
		g.nextHome = t + 0.3
		if not inHome(g.def, entry.root.Position) then
			vanish(g, "left")
			return
		end
	end
	if g.state == "watch" then
		if entry then
			g.facing = flat(entry.root.Position - g.pos)
			if (entry.root.Position - g.pos).Magnitude < 9 then
				vanish(g, "close")
			end
		end
	elseif g.state == "behind" and entry then
		-- stays at your back
		local look = lookOf(entry)
		local want = entry.root.Position - look * 4.2
		local ground = groundAt(want, 2)
		if ground and not Workspace:Raycast(entry.head.Position, (ground + Vector3.new(0, 3, 0)) - entry.head.Position, mapParams) then
			g.pos = g.pos:Lerp(ground, math.min(1, dt * 6))
		end
		g.facing = flat(entry.root.Position - g.pos)
	elseif g.state == "manifest" then
		if not stepMove(g, dt) and entry and g.model:GetAttribute("Action") ~= "rest" then
			local want = flat(entry.root.Position - g.pos)
			local turned = g.facing:Lerp(want, math.min(1, dt * 3))
			g.facing = turned.Magnitude > 1e-3 and turned.Unit or want
		end
	end
end

local function updateHunt(g, dt)
	local t = now()
	if t < (g.warnUntil or 0) then
		return
	end
	if g.model:GetAttribute("Action") == "warn" then
		setAction(g, "chase")
		setVisible(g, "all")
	end
	if g.stunnedUntil and t < g.stunnedUntil then
		return
	elseif g.stunnedUntil then
		g.stunnedUntil = nil
		setAction(g, "chase")
	end
	if t >= g.huntEnds and not finalUntil then
		endHunt(g)
		return
	end
	local entry = g.target and aliveEntry(g.target)
	-- out of her house? she stops at the door and watches you go, then gives up
	if entry and t >= (g.nextHome or 0) then
		g.nextHome = t + 0.2
		if inHome(g.def, entry.root.Position) then
			g.outsideSince = nil
		else
			g.outsideSince = g.outsideSince or t
		end
	end
	if entry and g.outsideSince then
		g.waypoints = nil
		local away = flat(entry.root.Position - g.pos)
		if away.Magnitude > 1e-3 then
			g.facing = away.Unit
		end
		if t - g.outsideSince < C.LEAVE_GRACE then
			return
		end
		g.outsideSince = nil
		stat(g.target, "Escaped") -- got out of her house
		entry = nil
		g.target = nil
	end
	if not entry then
		local other = nearestAlive(g.pos, finalUntil and 400 or 60, g.def)
		if other then
			g.target = other.player
			g.lastSeenTime = t
			g.lastSeenPos = other.root.Position
			return
		end
		endHunt(g)
		return
	end
	if t >= (g.nextLos or 0) then
		g.nextLos = t + 0.2
		if canSee(g, entry) then
			g.lastSeenTime = t
			g.lastSeenPos = entry.root.Position
			g.seenSince = g.seenSince or t
		else
			g.seenSince = nil
			if t - g.lastSeenTime > C.LOSE_TARGET then
				-- lost you: anyone else in sight?
				for _, p in ipairs(playersNear(g.pos, 40)) do
					if p.player ~= g.target and canSee(g, p) and inHome(g.def, p.root.Position) then
						g.target = p.player
						g.lastSeenTime = t
						g.lastSeenPos = p.root.Position
						break
					end
				end
				if t - g.lastSeenTime > C.LOSE_TARGET * 2.5 and not finalUntil then
					endHunt(g)
					return
				end
			end
		end
	end
	local seen = t - g.lastSeenTime < 0.4
	local goalRoot = seen and entry.root.Position or g.lastSeenPos
	local speed = g.def.huntSpeed * ((g.seenSince and t - g.seenSince > 4) and 1.15 or 1)
	if t >= (g.nextRepath or 0) then
		g.nextRepath = t + 0.5
		local goal = groundAt(goalRoot, 0.5) or (goalRoot - Vector3.new(0, 3, 0))
		moveTo(g, goal, speed)
	else
		g.speed = speed
	end
	stepMove(g, dt)
	local d = entry.root.Position - g.pos
	if Vector3.new(d.X, 0, d.Z).Magnitude < g.def.attackRange and math.abs(d.Y - 3) < 4.5 and seen then
		attack(g, entry)
	end
end

-- Bound by a seal round: she can't move, hunt or hurt anyone until it wears off.
local function release(g)
	g.sealedUntil = nil
	local wasHunting = g.wasHunting
	g.wasHunting = nil
	fx("unsealed", g.id, g.pos)
	if finalUntil then
		setState(g, "roam")
		local target = nearestAlive(g.pos, 1e6, g.def)
		if target then
			startHunt(g, target)
			return
		end
	end
	setVisible(g, "none")
	setState(g, "roam")
	g.target = nil
	g.cooldownUntil = math.max(g.cooldownUntil, now() + 35)
	if wasHunting then
		huntGapUntil = math.max(huntGapUntil, now() + between(C.HUNT_GLOBAL_GAP))
	end
	g.nextAppear = now() + between(C.APPEAR_GAP)
	teleport(g, farRoomPoint(g, 30))
end

local function seal(g, seconds)
	if g.state == "sealed" then
		g.sealedUntil = math.max(g.sealedUntil or 0, now() + seconds)
		return
	end
	g.wasHunting = g.state == "hunt"
	if g.wasHunting then
		fx("huntEnd", g.id)
	end
	g.waypoints = nil
	g.stunnedUntil = nil
	g.vanishAt = nil
	g.sealedUntil = now() + seconds
	setState(g, "sealed", "sealed")
	setVisible(g, "all")
	fx("sealed", g.id, g.pos, seconds)
end

-- Knocked straight back from `from` (a shot or a beam), stopping short of walls.
local function pushBack(g, from, distance)
	local dir = flat(g.pos - from)
	local start = g.pos + Vector3.new(0, 3, 0)
	local hit = Workspace:Raycast(start, dir * (distance + 1.5), mapParams)
	local d = hit and math.max(0, hit.Distance - 1.5) or distance
	local ground = groundAt(g.pos + dir * d, 3)
	if ground then
		g.pos = ground
		g.facing = -dir
	end
	g.waypoints = nil
end

local function update(g, dt)
	if g.state == "rest" then
		return
	end
	if g.state == "sealed" then
		if now() >= (g.sealedUntil or 0) then
			release(g)
		end
		place(g)
		return
	end
	if g.state == "roam" or g.state == "banished" then
		updateRoam(g, dt)
	elseif g.state == "hunt" then
		updateHunt(g, dt)
	elseif g.state == "watch" or g.state == "behind" or g.state == "manifest" then
		updateShown(g, dt)
	end
	place(g)
end

-- Public -------------------------------------------------------------------------------------------------------

-- A bullet hit ghost `id`. kind = "Iron" (default) / "Salt" / "Seal" (GameConfig.AMMO).
-- Returns true if it counted.
function GhostService.hit(id, damage, shooter, position, kind)
	local g = byId[id]
	if not g or g.model:GetAttribute("Visible") == "none" or g.state == "rest" or g.state == "banished" then
		return false
	end
	local ammo = AMMO[kind or "Iron"] or AMMO.Iron
	kind = kind or "Iron"
	local sealed = g.state == "sealed"
	if sealed then
		damage = damage * GameConfig.SEALED_DAMAGE_MULT
	end
	g.health = g.health - damage
	fx("hit", g.id, position or g.pos, kind)
	if shooter then
		services.RoundService.ghostSeen(shooter, g.id)
		stat(shooter, "Hits")
	end
	if g.health <= 0 then
		banish(g, shooter)
		return true
	end
	local shooterRoot = shooter and shooter.Character and shooter.Character:FindFirstChild("HumanoidRootPart")
	if kind == "Seal" and g.def.violent then
		seal(g, ammo.seal or 8)
		stat(shooter, "Stuns")
		if shooter then
			services.RoundService.notify(nil, "toast", (shooter.DisplayName or shooter.Name) .. " bound " .. g.def.name .. " with a seal round!")
		end
	elseif sealed then
		-- bound: she just takes it
		return true
	elseif g.state == "hunt" then
		g.stunnedUntil = now() + (ammo.stun or C.STUN_TIME)
		setAction(g, "stunned")
		stat(shooter, "Stuns")
		g.waypoints = nil
		if ammo.knockback and shooterRoot then
			pushBack(g, shooterRoot.Position, ammo.knockback)
		end
	else
		vanish(g, kind == "Salt" and "salt" or "shot")
	end
	return true
end

-- Held in someone's Spirit (blue) beam long enough: she reels back.
local function stagger(g, player)
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	g.health = g.health - SPIRIT.DAMAGE
	fx("stagger", g.id, g.pos)
	services.RoundService.ghostSeen(player, g.id)
	if g.health <= 0 then
		banish(g, player)
		return
	end
	if g.state == "hunt" then
		g.stunnedUntil = now() + SPIRIT.STAGGER
		setAction(g, "stunned")
		stat(player, "Stuns")
		g.waypoints = nil
		if root then
			pushBack(g, root.Position, SPIRIT.PUSH)
		end
	elseif g.state ~= "sealed" then
		vanish(g, "light")
	end
end

local function spiritBeams(dt)
	local t = now()
	for _, entry in ipairs(services.PlayerService.getAlive()) do
		local player = entry.player
		local character = entry.character
		local aim = character:GetAttribute("Aim")
		local on = character:GetAttribute("Flashlight") == true and character:GetAttribute("LightMode") == "Spirit"
			and typeof(aim) == "Vector3" and (player:GetAttribute("Battery") or 0) > 0
		local timers = beamOn[player] or {}
		beamOn[player] = timers
		for _, g in ipairs(ghosts) do
			local hitNow = false
			local visible = g.model:GetAttribute("Visible")
			if on and (visible == "all" or visible == tostring(player.UserId)) and g.state ~= "banished" and g.state ~= "rest" then
				local center = g.pos + Vector3.new(0, (g.height or 5) * 0.6, 0)
				local to = center - entry.head.Position
				local dist = to.Magnitude
				if dist < SPIRIT.RANGE and dist > 0.1 and math.deg(math.acos(math.clamp(to.Unit:Dot(aim.Unit), -1, 1))) < SPIRIT.ANGLE then
					local block = Workspace:Raycast(entry.head.Position, to, mapParams)
					hitNow = block == nil or block.Instance:IsDescendantOf(g.model)
				end
			end
			if hitNow then
				timers[g] = (timers[g] or 0) + dt
				if timers[g] >= SPIRIT.HOLD and t >= (beamCooldown[player] or 0) then
					timers[g] = 0
					beamCooldown[player] = t + SPIRIT.COOLDOWN
					stagger(g, player)
				end
			else
				timers[g] = math.max(0, (timers[g] or 0) - dt * 2)
			end
		end
	end
end

-- The Ghost Laser (shop) ----------------------------------------------------------------------------------------

-- One tick of `player`'s laser from `origin` along the unit `direction`. Returns how far the beam
-- reaches (a wall or the ghost it hit) and the id of the ghost it's burning, if any.
-- On her she freezes (a hunt stands still) and burns; after LASER.BIND_HOLD seconds she's bound.
function GhostService.laser(player, origin, direction, range, dt)
	local reach = range
	local wall = Workspace:Raycast(origin, direction * range, mapParams)
	if wall then
		reach = wall.Distance
	end
	local flatDir = Vector3.new(direction.X, 0, direction.Z)
	local flat2 = flatDir:Dot(flatDir)
	local best, bestT = nil, nil
	local mine = tostring(player.UserId)
	for _, g in ipairs(ghosts) do
		local visible = g.model:GetAttribute("Visible")
		if (visible == "all" or visible == mine) and g.state ~= "banished" and g.state ~= "rest" then
			-- where the beam passes closest to her (seen from above), and is that inside her body?
			local t
			if flat2 > 1e-4 then
				local rel = g.pos - origin
				t = (rel.X * direction.X + rel.Z * direction.Z) / flat2
			else
				t = (g.pos.Y + (g.height or 5) * 0.5 - origin.Y) / direction.Y
			end
			if t > 0 and t < reach + 1 then
				local p = origin + direction * t
				local side = Vector3.new(p.X - g.pos.X, 0, p.Z - g.pos.Z).Magnitude
				if side < LASER.HIT_RADIUS and p.Y > g.pos.Y - 0.5 and p.Y < g.pos.Y + (g.height or 5) + 0.5 then
					if not bestT or t < bestT then
						best, bestT = g, t
					end
				end
			end
		end
	end
	local timers = laserOn[player] or {}
	laserOn[player] = timers
	for g in pairs(timers) do
		if g ~= best then
			timers[g] = nil
		end
	end
	if not best then
		return reach, nil
	end
	local g = best
	timers[g] = (timers[g] or 0) + dt
	local sealed = g.state == "sealed"
	g.health = g.health - LASER.DPS * dt * (sealed and GameConfig.SEALED_DAMAGE_MULT or 1)
	services.RoundService.ghostSeen(player, g.id)
	local t = now()
	if t - (laserFxAt[g] or 0) > 0.35 then
		laserFxAt[g] = t
		fx("lasered", g.id, origin + direction * bestT)
	end
	if g.health <= 0 then
		timers[g] = nil
		banish(g, player)
		return bestT, g.id
	end
	if sealed then
		return bestT, g.id
	end
	if timers[g] >= LASER.BIND_HOLD then
		timers[g] = nil
		if g.def.violent then
			seal(g, LASER.BIND_SECONDS)
			stat(player, "Stuns")
			services.RoundService.notify(nil, "toast", (player.DisplayName or player.Name) .. " pinned " .. g.def.name .. " with the laser!")
		else
			vanish(g, "light")
		end
	elseif g.state == "hunt" then
		-- frozen in the beam
		g.stunnedUntil = math.max(g.stunnedUntil or 0, t + 0.45)
		setAction(g, "stunned")
		g.waypoints = nil
	elseif g.vanishAt then
		-- she can't slip away while the beam is on her
		g.vanishAt = math.max(g.vanishAt, t + 0.3)
	end
	return bestT, g.id
end

-- A flashbang went off at `position`. Returns how many ghosts it caught.
function GhostService.flashbang(position, thrower)
	local caught = 0
	local t = now()
	for _, g in ipairs(ghosts) do
		if g.state ~= "banished" and g.state ~= "rest" then
			local center = g.pos + Vector3.new(0, (g.height or 5) * 0.6, 0)
			local to = center - position
			local d = to.Magnitude
			if d < FLASH.RADIUS then
				local block = d > 0.5 and Workspace:Raycast(position, to, mapParams) or nil
				if not block or block.Instance:IsDescendantOf(g.model) then
					local visible = g.model:GetAttribute("Visible") ~= "none"
					if g.state == "hunt" then
						g.health = g.health - FLASH.DAMAGE
						fx("hit", g.id, center, "Flash")
						if g.health <= 0 then
							banish(g, thrower)
						else
							g.stunnedUntil = math.max(g.stunnedUntil or 0, t + FLASH.STUN)
							setAction(g, "stunned")
							g.waypoints = nil
							stat(thrower, "Stuns")
						end
						caught = caught + 1
					elseif g.state == "sealed" then
						g.health = g.health - FLASH.DAMAGE * GameConfig.SEALED_DAMAGE_MULT
						fx("hit", g.id, center, "Flash")
						if g.health <= 0 then
							banish(g, thrower)
						end
						caught = caught + 1
					else
						-- watching you, or lurking unseen: driven off, and she won't hunt for a while
						if visible then
							vanish(g, "light")
						end
						g.cooldownUntil = math.max(g.cooldownUntil, t + FLASH.SCARE)
						g.nextAppear = math.max(g.nextAppear or 0, t + 8)
						caught = caught + 1
					end
					if thrower then
						services.RoundService.ghostSeen(thrower, g.id)
					end
				end
			end
		end
	end
	return caught
end

-- How strongly ghosts press on someone standing here (0 = nothing, ~1 = right next to one).
function GhostService.pressureAt(position)
	local total = 0
	for _, g in ipairs(ghosts) do
		if g.state ~= "banished" and g.state ~= "rest" then
			local d = (g.pos - position).Magnitude
			if d < C.NEAR_SOUND_RADIUS then
				local k = 1 - d / C.NEAR_SOUND_RADIUS
				local mult = g.state == "hunt" and 1.6 or (g.model:GetAttribute("Visible") ~= "none" and 1 or 0.45)
				if not g.def.violent then
					mult = mult * 0.5
				end
				total = total + k * mult
			end
		end
	end
	return math.min(total, 2)
end

-- A loud noise (a gunshot): roaming ghosts come to look.
function GhostService.heardNoise(position, radius)
	for _, g in ipairs(ghosts) do
		if g.state == "roam" and (g.pos - position).Magnitude < radius * 2 and inHome(g.def, position) then
			local goal = groundAt(position + Vector3.new(rng:NextNumber(-8, 8), 0, rng:NextNumber(-8, 8)), 2)
			if goal then
				g.lingerUntil = now() + 1e6
				moveTo(g, goal, g.def.roamSpeed * 1.4, function()
					g.lingerUntil = now() + rng:NextNumber(3, 6)
				end)
			end
		end
	end
end

function GhostService.getGhosts()
	return ghosts
end

function GhostService.get(id)
	return byId[id]
end

function GhostService.setDollCarrier(player)
	dollCarrier = player
end

-- The ritual has started: every violent ghost hunts (whoever is inside its home) until `seconds` are up.
function GhostService.finalHunt(seconds)
	finalUntil = now() + seconds
	huntGapUntil = 0
	for _, g in ipairs(ghosts) do
		if g.def.violent then
			g.cooldownUntil = 0
			g.nextHuntCheck = 0
			if g.state == "banished" then
				setState(g, "roam")
			end
			local target = nearestAlive(g.pos, 1e6, g.def) -- only someone inside her house
			if target and g.state ~= "hunt" and g.state ~= "sealed" then
				if g.state ~= "roam" then
					vanish(g, "final")
				end
				startHunt(g, target)
			end
		end
	end
end

-- The ritual worked: The Mother shows herself one last time at `position`, then they all rest.
function GhostService.layToRest(position)
	finalUntil = nil
	for _, g in ipairs(ghosts) do
		if g.state == "hunt" or (g.state == "sealed" and g.wasHunting) then
			fx("huntEnd", g.id)
		end
		g.sealedUntil = nil
		g.wasHunting = nil
		setVisible(g, "none")
		setState(g, "rest")
		g.waypoints = nil
	end
	local mother = nil
	for _, g in ipairs(ghosts) do
		if g.def.main then
			mother = g
		end
	end
	if mother and position then
		teleport(mother, position + Vector3.new(0, 0, 3), Vector3.new(0, 0, -1))
		setState(mother, "manifest", "rest")
		setVisible(mother, "all")
		task.delay(5, function()
			fx("banish", mother.id, mother.pos)
			setVisible(mother, "none")
			setState(mother, "rest")
		end)
	end
end

-- A new night: everyone back to their haunts.
function GhostService.reset()
	finalUntil = nil
	dollCarrier = nil
	nightStart = now()
	huntGapUntil = 0
	beamOn = {}
	beamCooldown = {}
	laserOn = {}
	for _, g in ipairs(ghosts) do
		if g.state == "hunt" then
			fx("huntEnd", g.id)
		end
		g.health = g.def.health
		g.rooms = roomsFor(g)
		setVisible(g, "none")
		setState(g, "roam")
		g.target = nil
		g.vanishAt = nil
		g.stunnedUntil = nil
		g.sealedUntil = nil
		g.wasHunting = nil
		g.nextAction = now() + rng:NextNumber(8, 16)
		g.nextAppear = now() + rng:NextNumber(25, 50)
		g.nextHuntCheck = now() + C.HUNT_CHECK
		g.cooldownUntil = 0
		g.lingerUntil = 0
		teleport(g, farRoomPoint(g, 40))
	end
end

-- Dev tools (Studio only): make a ghost do something to a player right now.
function GhostService.force(what, player, id)
	local entry = aliveEntry(player)
	if not entry then
		return
	end
	local g = id and byId[id]
	if not g then
		local best, bestD = nil, math.huge
		for _, c in ipairs(ghosts) do
			if (what ~= "hunt" or c.def.violent) and c.state ~= "rest" then
				local d = inHome(c.def, entry.root.Position) and 0 or (c.pos - entry.root.Position).Magnitude
				if d < bestD then
					best, bestD = c, d
				end
			end
		end
		g = best
	end
	if not g then
		return
	end
	if g.state ~= "roam" then
		if g.state == "sealed" then
			release(g)
		elseif g.state == "hunt" then
			endHunt(g)
		else
			vanish(g, "dev")
		end
		task.wait(0.3)
	end
	if g.state == "banished" then
		setState(g, "roam")
	end
	if what == "hunt" then
		g.cooldownUntil = 0
		huntGapUntil = 0
		startHunt(g, entry)
	elseif what == "seal" then
		if g.state == "roam" then
			manifest(g, entry)
		end
		seal(g, AMMO.Seal.seal or 8)
	elseif what == "watch" then
		watch(g, entry)
	elseif what == "behind" then
		behind(g, entry)
	elseif what == "manifest" then
		manifest(g, entry)
	elseif what == "haunt" then
		teleport(g, groundAt(entry.root.Position + lookOf(entry) * 6, 2) or g.pos)
		pcall(services.HauntService.act, g, { entry })
	end
end

function GhostService.init(allServices)
	services = allServices
	folder = Workspace:FindFirstChild("Ghosts")
	if folder then
		folder:Destroy()
	end
	folder = Instance.new("Folder")
	folder.Name = "Ghosts"
	folder.Parent = Workspace
	for _, def in ipairs(C.GHOSTS) do
		createGhost(def)
	end
end

function GhostService.start()
	ghostFx = Net.get("GhostFx")
	refreshParams()
	task.wait(1)
	GhostService.reset()
	Net.get("GhostSeen").OnServerEvent:Connect(function(player, id)
		local g = byId[id]
		if not g or g.vanishAt then
			return
		end
		local visible = g.model:GetAttribute("Visible")
		if visible ~= "all" and visible ~= tostring(player.UserId) then
			return
		end
		if g.state == "watch" or g.state == "behind" or (g.state == "manifest" and g.model:GetAttribute("Action") ~= "rest") then
			g.vanishAt = now() + (g.state == "behind" and 0.1 or rng:NextNumber(0.15, 0.4))
			services.SanityService.drain(player, S.SAW_GHOST)
			ghostFx:FireClient(player, "seen", g.id)
		end
		services.RoundService.ghostSeen(player, g.id)
	end)
	local sinceParams = 0
	local sinceBeams = 0
	RunService.Heartbeat:Connect(function(dt)
		if services.RoundService.phase() == "lobby" then
			return -- nobody is hunting: the ghosts wait, hidden, for the next night
		end
		sinceParams = sinceParams + dt
		if sinceParams > 1 then
			sinceParams = 0
			refreshParams()
			if finalUntil and now() >= finalUntil then
				finalUntil = nil
			end
		end
		for _, g in ipairs(ghosts) do
			local ok, err = pcall(update, g, dt)
			if not ok then
				warn("[Blackwood] ghost " .. g.id .. ": " .. tostring(err))
				g.waypoints = nil
			end
		end
		sinceBeams = sinceBeams + dt
		if sinceBeams >= 0.1 then
			local ok, err = pcall(spiritBeams, sinceBeams)
			sinceBeams = 0
			if not ok then
				warn("[Blackwood] spirit beam: " .. tostring(err))
			end
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		beamOn[player] = nil
		beamCooldown[player] = nil
		laserOn[player] = nil
	end)
	-- doors are checked a few times a second
	task.spawn(function()
		while true do
			task.wait(0.2)
			if services.RoundService.phase() ~= "lobby" then
				for _, g in ipairs(ghosts) do
					if g.state == "roam" or g.state == "hunt" then
						pcall(handleDoors, g)
					end
				end
			end
		end
	end)
end

return GhostService
