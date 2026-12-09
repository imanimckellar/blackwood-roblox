-- ServerScriptService > Server > Services > ObjectiveService
-- The night's jobs besides the clues and the captives (all reset by RoundService.startNight):
--
--   * Power: the building's fuses are gone. GameConfig.OBJECTIVES.FUSES fuses lie around the apartments;
--     carry them (player attribute Fuses) to the basement fuse box (HouseService fits them).
--   * The seal: four ingredients (Salt, HolyWater, Candles, Sage), each somewhere it belongs (a kitchen, the
--     church, ...), each with a trail of glowing footprints that only show under the UV light. The ritual
--     can't start until the team has all four (RoundService asks sealMissing()).
--   * The old safe in the basement: its 4-digit code is written in UV ink on a wall of one flat. Enter it on
--     the keypad (client KeypadController, remote "Objective") and everyone can take seal rounds and salt
--     shells from it.
--
-- UV-only things are tagged "UVOnly" (invisible until a UV beam finds them, UVController); things the UV
-- light makes glow (clues, ingredients) are tagged "UVGlow".
-- GameState attributes for the HUD: SealFound, SealNeeded, Seal_<id> (bool), SealHint_<id>, SafeOpen,
-- SafeFlat (+ FusesFitted / FusesNeeded / Power from HouseService).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")
local Workspace = game:GetService("Workspace")

local Modules = ReplicatedStorage:WaitForChild("Modules")
local GameConfig = require(Modules:WaitForChild("GameConfig"))
local ItemModels = require(Modules:WaitForChild("ItemModels"))
local SoundConfig = require(Modules:WaitForChild("SoundConfig"))
local Net = require(script.Parent.Parent:WaitForChild("Net"))

local OBJ = GameConfig.OBJECTIVES
local UV_INK = Color3.fromRGB(180, 110, 255)

local ObjectiveService = {}

local services = nil
local folder = nil        -- Workspace > Objectives (this night's pickups and prints)
local rng = Random.new()
local found = {}          -- ingredient id -> true
local safe = nil          -- { model, door, hinge, closedCF, inside, prompt, takePrompt }
local code = "0000"
local safeOpen = false
local takenFromSafe = {}  -- Player -> true
local lastTry = {}        -- Player -> os.clock()
local spotParams = RaycastParams.new()
spotParams.FilterType = Enum.RaycastFilterType.Include

local NAMES = { Salt = "salt", HolyWater = "holy water", Candles = "church candles", Sage = "white sage" }

-- where each ingredient may turn up: areas (room zone attribute Area) and, optionally, room names
local WHERE = {
	Salt = { areas = { Apartments = true, Houses = true }, room = "Kitchen" },
	HolyWater = { areas = { Church = true, Cemetery = true } },
	Candles = { areas = { Church = true, Houses = true, Cemetery = true }, notRoom = "Kitchen" },
	Sage = { areas = { Store = true, Woods = true, Park = true, Houses = true } },
}

local function state()
	return services.RoundService.getState()
end

local function noCollide(p)
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
end

-- Spots -------------------------------------------------------------------------------------------------------

local function allSpots()
	local list = {}
	for _, tag in ipairs({ "BatterySpot", "PillsSpot", "AmmoSpot", "ClueSpot" }) do
		for _, s in ipairs(CollectionService:GetTagged(tag)) do
			if s:IsA("BasePart") and s:IsDescendantOf(Workspace) and not s:GetAttribute("Crate") then
				local zone = services.MapService.roomAt(s.Position)
				local area = zone and zone:GetAttribute("Area") or services.MapService.areaAt(s.Position)
				if area ~= "Van" then
					table.insert(list, { part = s, tag = tag, zone = zone, area = area, room = zone and zone.Name or "" })
				end
			end
		end
	end
	return list
end

local function free(entry, taken)
	return not entry.part:GetAttribute("Reserved") and not taken[entry.room .. "|" .. entry.area]
end

local function reserve(entry, taken)
	entry.part:SetAttribute("Reserved", true)
	taken[entry.room .. "|" .. entry.area] = true
end

local function hintFor(entry)
	local area = entry.area
	if area == "Houses" then
		local who = entry.room:match("^(%a+)")
		return who and ("the " .. who .. " house") or "one of the houses"
	elseif area == "Apartments" then
		local flat = entry.room:match("^(%d+)")
		return flat and ("flat " .. flat) or "the apartments"
	end
	return "the " .. string.lower(area)
end

-- Glowing prints (UV only) ------------------------------------------------------------------------------------

local function groundAt(position)
	local map = Workspace:FindFirstChild("Map")
	if not map then
		return nil
	end
	spotParams.FilterDescendantsInstances = { map }
	local hit = Workspace:Raycast(position + Vector3.new(0, 2.5, 0), Vector3.new(0, -8, 0), spotParams)
	return hit and hit.Position or nil
end

local function inkPart(model, name, size, cf, shape)
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cf
	p.Color = UV_INK
	p.Material = Enum.Material.Neon
	p.Transparency = 1
	if shape then
		p.Shape = shape
	end
	noCollide(p)
	p.Parent = model
	return p
end

-- One bare footprint on the floor at `cf` (pointing along its LookVector). left = mirror it.
local function footprint(cf, left)
	local model = Instance.new("Model")
	model.Name = "UVPrint"
	local m = left and -1 or 1
	local base = cf * CFrame.new(0, 0.03, 0)
	inkPart(model, "Sole", Vector3.new(0.42, 0.02, 0.62), base * CFrame.new(m * 0.03, 0, -0.08))
	inkPart(model, "Heel", Vector3.new(0.34, 0.02, 0.3), base * CFrame.new(0, 0, 0.36))
	for i = 0, 3 do
		inkPart(model, "Toe", Vector3.new(0.1, 0.02, 0.1), base * CFrame.new(m * (0.15 - i * 0.09), 0, -0.48 + math.abs(i - 1) * 0.03))
	end
	model.PrimaryPart = model:FindFirstChild("Sole")
	CollectionService:AddTag(model, "UVOnly")
	model.Parent = folder
	return model
end

-- A trail of footprints along `points` (Vector3 floor points), every ~3.2 studs, ending short of the goal.
local function trailAlong(points, maxPrints)
	local made = 0
	local left = false
	for i = 1, #points - 1 do
		local a, b = points[i], points[i + 1]
		local d = (b - a) * Vector3.new(1, 0, 1)
		local len = d.Magnitude
		if len > 0.5 then
			local dir = d.Unit
			local side = Vector3.new(-dir.Z, 0, dir.X)
			local steps = math.floor(len / 3.2)
			for k = 0, steps do
				if made >= maxPrints then
					return made
				end
				local at = a + dir * (k * 3.2) + side * (left and -0.35 or 0.35)
				local floor = groundAt(at)
				if floor then
					footprint(CFrame.lookAt(floor, floor + dir), left)
					made = made + 1
					left = not left
				end
			end
		end
	end
	return made
end

-- Footprints leading to `goal` from somewhere 18-45 studs away (along a real path when one exists).
local function trailTo(goal, count)
	local starts = {}
	for _, tag in ipairs({ "BatterySpot", "PillsSpot", "AmmoSpot", "ClueSpot", "CaptiveSpot" }) do
		for _, s in ipairs(CollectionService:GetTagged(tag)) do
			local d = (s.Position - goal).Magnitude
			if d > 18 and d < 45 and math.abs(s.Position.Y - goal.Y) < 8 then
				table.insert(starts, s.Position)
			end
		end
	end
	local points = nil
	if #starts > 0 then
		local start = starts[rng:NextInteger(1, #starts)]
		local ok, path = pcall(function()
			local p = game:GetService("PathfindingService"):CreatePath({ AgentRadius = 1.5, AgentHeight = 5, AgentCanJump = false })
			p:ComputeAsync(start, goal)
			return p
		end)
		if ok and path and path.Status == Enum.PathStatus.Success then
			points = {}
			for _, w in ipairs(path:GetWaypoints()) do
				table.insert(points, w.Position)
			end
		end
	end
	if not points or #points < 2 then
		-- no path: a short straight trail from an open direction
		local best, bestLen = nil, 0
		for i = 0, 7 do
			local a = i / 8 * math.pi * 2
			local dir = Vector3.new(math.cos(a), 0, math.sin(a))
			local map = Workspace:FindFirstChild("Map")
			spotParams.FilterDescendantsInstances = { map }
			local hit = map and Workspace:Raycast(goal + Vector3.new(0, 2, 0), dir * 16, spotParams)
			local len = hit and hit.Distance or 16
			if len > bestLen then
				best, bestLen = dir, len
			end
		end
		if not best then
			return
		end
		points = { goal + best * math.max(3, bestLen - 1.5), goal }
	end
	-- stop a little before the goal itself
	local last = points[#points]
	local before = points[#points - 1]
	if (last - before).Magnitude > 2.5 then
		points[#points] = last + (before - last).Unit * 2
	end
	trailAlong(points, count)
end

-- A few prints walking up to a spot (clues).
function ObjectiveService.printsAround(position, count)
	if not folder then
		return
	end
	local a = rng:NextNumber(0, math.pi * 2)
	local dir = Vector3.new(math.cos(a), 0, math.sin(a))
	local floor = groundAt(position) or position
	trailAlong({ floor + dir * (3 + (count or 3) * 3.2), floor + dir * 1.8 }, count or 3)
end

-- UV writing on a wall (the safe code). Returns the plate.
local function uvWriting(cf, text, width)
	local model = Instance.new("Model")
	model.Name = "UVWriting"
	local plate = Instance.new("Part")
	plate.Name = "Plate"
	plate.Size = Vector3.new(width or 5, 2.4, 0.05)
	plate.CFrame = cf
	plate.Transparency = 1
	plate:SetAttribute("UVPlate", true)
	noCollide(plate)
	plate.Parent = model
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 30
	gui.LightInfluence = 0
	gui.Parent = plate
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Text = text
	label.TextScaled = true
	label.TextColor3 = UV_INK
	label.TextTransparency = 1
	label.Font = Enum.Font.PermanentMarker
	label.Rotation = rng:NextNumber(-5, 5)
	label.Parent = gui
	model.PrimaryPart = plate
	CollectionService:AddTag(model, "UVOnly")
	model.Parent = folder
	return plate
end

-- Pickups -------------------------------------------------------------------------------------------------------

local function placeModel(name, entry, onTake, objectText, actionText)
	local model = ItemModels.build(name, { anchored = true, shadows = true })
	if not model then
		return nil
	end
	model:PivotTo(entry.part.CFrame * CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0))
	for _, p in ipairs(model:GetDescendants()) do
		if p:IsA("BasePart") then
			p.CanQuery = true
		end
	end
	local handle = model.PrimaryPart
	local prompt = Instance.new("ProximityPrompt")
	prompt.ObjectText = objectText
	prompt.ActionText = actionText or "Take"
	prompt.HoldDuration = 0.5
	prompt.MaxActivationDistance = 7
	prompt.RequiresLineOfSight = false
	prompt.Parent = handle
	prompt.Triggered:Connect(function(player)
		if not model.Parent or player:GetAttribute("InMatch") ~= true then
			return
		end
		if onTake(player) ~= false then
			SoundConfig.play("Pickup", handle)
			model:Destroy()
		end
	end)
	CollectionService:AddTag(handle, "UVGlow")
	model.Parent = folder
	return model
end

local function giveFuse(player)
	local have = player:GetAttribute("Fuses") or 0
	player:SetAttribute("Fuses", have + 1)
	services.RoundService.notify(player, "toast", string.format("Fuse (%d). Fit it in the fuse box in the basement.", have + 1))
end

local function spawnFuse(entry)
	return placeModel("Fuse", entry, function(player)
		giveFuse(player)
	end, "Fuse")
end

local function sealCount()
	local n = 0
	for _ in pairs(found) do
		n = n + 1
	end
	return n
end

local function takeIngredient(id, player)
	if found[id] then
		return
	end
	found[id] = true
	services.RoundService.stat(player, "Seal")
	local st = state()
	st:SetAttribute("Seal_" .. id, true)
	local n = sealCount()
	st:SetAttribute("SealFound", n)
	local who = player.DisplayName or player.Name
	if n >= #OBJ.INGREDIENTS then
		services.RoundService.notify(nil, "banner", "THE SEAL IS COMPLETE", "Now find enough clues and carry Lily's doll to the circle.", 5)
	else
		services.RoundService.notify(nil, "toast", string.format("%s found the %s (%d/%d)", who, NAMES[id] or id, n, #OBJ.INGREDIENTS))
	end
end

-- The safe ------------------------------------------------------------------------------------------------------

local function buildSafe()
	local landmark = services.MapService.getLandmark("Basement")
	if not landmark then
		warn("[Blackwood] no basement: the safe stays away")
		return
	end
	local floorY = landmark.Y
	local base = CFrame.new(-14, floorY, 31.6) -- its back against the north wall, front facing -Z
	local model = Instance.new("Model")
	model.Name = "OldSafe"
	local STEEL = Color3.fromRGB(52, 58, 54)
	local BRASS = Color3.fromRGB(176, 136, 62)
	local function piece(name, size, cf, color, material, solid)
		local p = Instance.new("Part")
		p.Name = name
		p.Size = size
		p.CFrame = base * cf
		p.Color = color
		p.Material = material or Enum.Material.Metal
		p.Anchored = true
		p.CanCollide = solid == true
		p.CanQuery = solid == true
		p.CanTouch = false
		p.Parent = model
		return p
	end
	-- the body: back, sides, top, bottom, a shelf (open at the front)
	local body = piece("Back", Vector3.new(3.4, 4.2, 0.3), CFrame.new(0, 2.5, 1.15), STEEL, nil, true)
	piece("Side", Vector3.new(0.3, 4.2, 2.6), CFrame.new(-1.55, 2.5, 0), STEEL, nil, true)
	piece("Side", Vector3.new(0.3, 4.2, 2.6), CFrame.new(1.55, 2.5, 0), STEEL, nil, true)
	piece("Top", Vector3.new(3.4, 0.3, 2.6), CFrame.new(0, 4.45, 0), STEEL, nil, true)
	piece("Bottom", Vector3.new(3.4, 0.3, 2.6), CFrame.new(0, 0.55, 0), STEEL, nil, true)
	piece("Plinth", Vector3.new(3.6, 0.4, 2.8), CFrame.new(0, 0.2, 0), Color3.fromRGB(30, 30, 30), nil, true)
	piece("Shelf", Vector3.new(2.8, 0.12, 2.2), CFrame.new(0, 2.5, 0.05), Color3.fromRGB(70, 70, 70))
	piece("Inside", Vector3.new(2.8, 3.6, 0.05), CFrame.new(0, 2.5, 0.98), Color3.fromRGB(110, 20, 24), Enum.Material.Fabric)
	-- the door, hinged on its left edge
	local hinge = piece("Hinge", Vector3.new(0.2, 4, 0.2), CFrame.new(-1.6, 2.5, -1.4), BRASS)
	local door = piece("Door", Vector3.new(3.2, 4, 0.35), CFrame.new(0, 2.5, -1.45), STEEL, nil, true)
	local function onDoor(name, size, cf, color, material)
		local p = piece(name, size, cf, color, material)
		local w = Instance.new("WeldConstraint")
		w.Part0 = door
		w.Part1 = p
		w.Parent = p
		return p
	end
	local dial = onDoor("Dial", Vector3.new(0.15, 0.9, 0.9), CFrame.new(0.3, 2.9, -1.68) * CFrame.Angles(0, math.pi / 2, 0), BRASS)
	dial.Shape = Enum.PartType.Cylinder
	onDoor("Keypad", Vector3.new(0.8, 1, 0.08), CFrame.new(0.3, 1.8, -1.66), Color3.fromRGB(20, 20, 22))
	onDoor("KeypadGlow", Vector3.new(0.6, 0.2, 0.03), CFrame.new(0.3, 2.15, -1.71), Color3.fromRGB(255, 60, 40), Enum.Material.Neon)
	onDoor("Handle", Vector3.new(0.18, 1.1, 0.18), CFrame.new(1.1, 2.5, -1.75), BRASS)
	onDoor("Plate", Vector3.new(1.6, 0.35, 0.04), CFrame.new(0, 3.95, -1.65), BRASS)
	-- the parts welded to the door ride along when it swings
	for _, p in ipairs(model:GetChildren()) do
		if p:IsA("BasePart") and p:FindFirstChildOfClass("WeldConstraint") then
			p.Anchored = false
		end
	end
	local prompt = Instance.new("ProximityPrompt")
	prompt.ObjectText = "The old safe"
	prompt.ActionText = "Enter the code"
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 9
	prompt.RequiresLineOfSight = false
	prompt.Parent = door
	prompt.Triggered:Connect(function(player)
		if player:GetAttribute("InMatch") ~= true or safeOpen then
			return
		end
		services.RoundService.notify(player, "keypad", state():GetAttribute("SafeFlat") or "")
	end)
	-- inside: the seal rounds and salt shells everyone can take once
	local inside = piece("Loot", Vector3.new(2.4, 1.6, 1.6), CFrame.new(0, 1.5, 0.1), Color3.fromRGB(0, 0, 0))
	inside.Transparency = 1
	inside.CanQuery = true
	local takePrompt = Instance.new("ProximityPrompt")
	takePrompt.ObjectText = "Inside the safe"
	takePrompt.ActionText = "Take seal rounds"
	takePrompt.HoldDuration = 0.6
	takePrompt.MaxActivationDistance = 9
	takePrompt.RequiresLineOfSight = false
	takePrompt.Enabled = false
	takePrompt.Parent = inside
	takePrompt.Triggered:Connect(function(player)
		if not safeOpen or player:GetAttribute("InMatch") ~= true then
			return
		end
		if takenFromSafe[player] then
			services.RoundService.notify(player, "toast", "You already took your share.")
			return
		end
		takenFromSafe[player] = true
		local seal = services.GunService.give(player, "Seal", OBJ.SAFE_SEAL_ROUNDS)
		local salt = services.GunService.give(player, "Salt", OBJ.SAFE_SALT_SHELLS)
		SoundConfig.play("Pickup", inside)
		services.RoundService.notify(player, "toast", string.format("+%d seal rounds, +%d salt shells. Q switches bullets.", seal, salt))
	end)
	local stock = {}
	for i, name in ipairs({ "AmmoSeal", "AmmoSeal", "AmmoSalt" }) do
		local box = ItemModels.build(name, { anchored = true })
		if box then
			box:PivotTo(base * CFrame.new(-0.9 + (i - 1) * 0.9, i < 3 and 2.56 or 0.7, 0.2) * CFrame.Angles(0, math.rad(rng:NextNumber(-15, 15)), 0))
			for _, p in ipairs(box:GetDescendants()) do
				if p:IsA("BasePart") then
					p.CanCollide = false
					p.CanQuery = false
				end
			end
			box.Parent = model
			table.insert(stock, box)
		end
	end
	model.PrimaryPart = body
	model.Parent = Workspace:FindFirstChild("Map") or Workspace
	safe = { model = model, door = door, hinge = hinge, closedCF = door.CFrame, hingeCF = hinge.CFrame, prompt = prompt, takePrompt = takePrompt, stock = stock }
end

local function setSafeDoor(open)
	if not safe then
		return
	end
	safeOpen = open
	-- swing the door (and everything welded to it) around the hinge
	local target = safe.hingeCF * CFrame.Angles(0, open and math.rad(110) or 0, 0) * safe.hingeCF:ToObjectSpace(safe.closedCF)
	safe.door.Anchored = true
	safe.door.CFrame = target
	safe.prompt.Enabled = not open
	safe.takePrompt.Enabled = open
	state():SetAttribute("SafeOpen", open)
end

local function writeCode()
	-- choose a flat (not 304, the cursed one) and a wall in it
	local candidates = {}
	for _, zone in ipairs(services.MapService.getRooms()) do
		local flat = zone.Name:match("^(%d+) ")
		if flat and flat ~= "304" and (zone.Name:find("Living") or zone.Name:find("Bedroom") or zone.Name:find("Kitchen")) then
			table.insert(candidates, { zone = zone, flat = flat })
		end
	end
	if #candidates == 0 then
		return ""
	end
	local map = Workspace:FindFirstChild("Map")
	for _ = 1, 12 do
		local c = candidates[rng:NextInteger(1, #candidates)]
		local center = c.zone.Position
		local floorY = center.Y - c.zone.Size.Y / 2
		local from = Vector3.new(center.X, floorY + 5, center.Z)
		spotParams.FilterDescendantsInstances = { map }
		local best = nil
		for i = 0, 3 do
			local a = i * math.pi / 2 + rng:NextNumber(-0.2, 0.2)
			local dir = Vector3.new(math.cos(a), 0, math.sin(a))
			local hit = Workspace:Raycast(from, dir * 14, spotParams)
			local wallish = hit and hit.Instance.ClassName == "Part" and hit.Instance.Size.Y >= 6
			if wallish and math.abs(hit.Normal.Y) < 0.2 and hit.Distance > 2 and (not best or hit.Distance < best.Distance) then
				best = hit
			end
		end
		if best then
			local at = best.Position + best.Normal * 0.06
			local cf = CFrame.lookAt(at, at - best.Normal) * CFrame.Angles(0, math.pi, 0) -- face out of the wall
			local spaced = code:sub(1, 1) .. " " .. code:sub(2, 2) .. " " .. code:sub(3, 3) .. " " .. code:sub(4, 4)
			uvWriting(cf, spaced, 5)
			-- and a few handprints smeared around it
			for _ = 1, 3 do
				local off = CFrame.new(rng:NextNumber(-3, 3), rng:NextNumber(-1.6, 1.6), 0.01)
				local hand = Instance.new("Model")
				hand.Name = "UVPrint"
				local palm = inkPart(hand, "Palm", Vector3.new(0.5, 0.55, 0.02), cf * off)
				for f = -1.5, 1.5 do
					inkPart(hand, "Finger", Vector3.new(0.09, 0.36, 0.02), cf * off * CFrame.new(f * 0.12, 0.42, 0))
				end
				inkPart(hand, "Thumb", Vector3.new(0.09, 0.28, 0.02), cf * off * CFrame.new(0.3, 0.05, 0) * CFrame.Angles(0, 0, -0.6))
				hand.PrimaryPart = palm
				CollectionService:AddTag(hand, "UVOnly")
				hand.Parent = folder
			end
			return c.flat
		end
	end
	return ""
end

local function tryCode(player, guess)
	if type(guess) ~= "string" or #guess ~= 4 or not guess:match("^%d%d%d%d$") then
		return
	end
	if player:GetAttribute("InMatch") ~= true or safeOpen or not safe then
		return
	end
	local phase = services.RoundService.phase()
	if phase ~= "investigate" and phase ~= "ritual" then
		return
	end
	local t = os.clock()
	if lastTry[player] and t - lastTry[player] < 1 then
		return
	end
	lastTry[player] = t
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if not root or (root.Position - safe.door.Position).Magnitude > 12 then
		return
	end
	if guess == code then
		setSafeDoor(true)
		services.RoundService.stat(player, "Safe")
		SoundConfig.play("DoorOpen", safe.door)
		services.RoundService.notify(nil, "toast", (player.DisplayName or player.Name) .. " cracked the old safe! Seal rounds inside for everyone.")
		services.RoundService.notify(player, "keypadResult", true)
	else
		SoundConfig.play("Switch", safe.door)
		services.RoundService.notify(player, "keypadResult", false)
	end
end

-- Night reset ------------------------------------------------------------------------------------------------------

function ObjectiveService.reset()
	if folder then
		folder:ClearAllChildren()
	end
	found = {}
	takenFromSafe = {}
	for _, tag in ipairs({ "BatterySpot", "PillsSpot", "AmmoSpot", "ClueSpot" }) do
		for _, s in ipairs(CollectionService:GetTagged(tag)) do
			s:SetAttribute("Reserved", nil)
		end
	end
	for _, player in ipairs(Players:GetPlayers()) do
		player:SetAttribute("Fuses", 0)
	end
	local st = state()
	local spots = allSpots()
	local taken = {}
	-- fuses: apartments only (not the basement, where the box is), spread out
	local fuseSpots = {}
	for _, e in ipairs(spots) do
		if e.area == "Apartments" and e.tag ~= "ClueSpot" and e.room ~= "Basement" and e.room ~= "Boiler room" then
			table.insert(fuseSpots, e)
		end
	end
	local chosen = {}
	for _ = 1, OBJ.FUSES do
		local best, bestScore = nil, -1
		for _, e in ipairs(fuseSpots) do
			if free(e, taken) then
				local nearest = 200
				for _, c in ipairs(chosen) do
					nearest = math.min(nearest, (c.part.Position - e.part.Position).Magnitude)
				end
				local score = nearest + rng:NextNumber(0, 25)
				if score > bestScore then
					best, bestScore = e, score
				end
			end
		end
		if best then
			reserve(best, taken)
			table.insert(chosen, best)
			spawnFuse(best)
		end
	end
	if #chosen < OBJ.FUSES then
		warn("[Blackwood] only " .. #chosen .. " fuse spots")
	end
	-- the seal
	st:SetAttribute("SealNeeded", #OBJ.INGREDIENTS)
	st:SetAttribute("SealFound", 0)
	for _, id in ipairs(OBJ.INGREDIENTS) do
		st:SetAttribute("Seal_" .. id, false)
		local rule = WHERE[id] or {}
		local options = {}
		for _, e in ipairs(spots) do
			if free(e, taken) and (not rule.areas or rule.areas[e.area])
				and (not rule.room or e.room:find(rule.room)) and (not rule.notRoom or not e.room:find(rule.notRoom)) then
				table.insert(options, e)
			end
		end
		if #options == 0 then
			for _, e in ipairs(spots) do
				if free(e, taken) and e.area ~= "Apartments" then
					table.insert(options, e)
				end
			end
		end
		local e = options[rng:NextInteger(1, math.max(1, #options))]
		if e then
			reserve(e, taken)
			st:SetAttribute("SealHint_" .. id, hintFor(e))
			local model = placeModel(id, e, function(player)
				takeIngredient(id, player)
			end, ({ Salt = "Salt", HolyWater = "Holy water", Candles = "Church candles", Sage = "White sage" })[id] or id)
			if model then
				trailTo(e.part.Position, OBJ.UV_TRAIL)
			end
		else
			warn("[Blackwood] nowhere to put the " .. id)
			found[id] = true -- don't lock the ritual behind a missing spot
		end
	end
	st:SetAttribute("SealFound", sealCount())
	-- the safe
	code = string.format("%04d", rng:NextInteger(0, 9999))
	setSafeDoor(false)
	st:SetAttribute("SafeFlat", writeCode())
end

-- What the ritual still needs, as names ("salt", "holy water"...).
function ObjectiveService.sealMissing()
	local list = {}
	for _, id in ipairs(OBJ.INGREDIENTS) do
		if not found[id] then
			table.insert(list, NAMES[id] or id)
		end
	end
	return list
end

-- Dev tools
function ObjectiveService.devSeal()
	for _, id in ipairs(OBJ.INGREDIENTS) do
		found[id] = true
		state():SetAttribute("Seal_" .. id, true)
	end
	state():SetAttribute("SealFound", #OBJ.INGREDIENTS)
	for _, m in ipairs(folder:GetChildren()) do
		if m:IsA("Model") and WHERE[m.Name] then
			m:Destroy()
		end
	end
end

function ObjectiveService.devFuses(player)
	player:SetAttribute("Fuses", OBJ.FUSES)
end

function ObjectiveService.devSafe()
	setSafeDoor(true)
end

function ObjectiveService.getCode()
	return code
end

function ObjectiveService.init(allServices)
	services = allServices
	folder = Workspace:FindFirstChild("Objectives")
	if folder then
		folder:Destroy()
	end
	folder = Instance.new("Folder")
	folder.Name = "Objectives"
	folder.Parent = Workspace
end

function ObjectiveService.start()
	local ok, err = pcall(buildSafe)
	if not ok then
		warn("[Blackwood] the safe: " .. tostring(err))
	end
	Net.get("Objective").OnServerEvent:Connect(function(player, action, arg)
		if action == "safe" then
			tryCode(player, arg)
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		lastTry[player] = nil
		takenFromSafe[player] = nil
		-- fuses in their pockets go back into the building
		local carried = player:GetAttribute("Fuses") or 0
		if carried > 0 and services.RoundService.phase() == "investigate" then
			local spots = allSpots()
			for _ = 1, carried do
				local options = {}
				for _, e in ipairs(spots) do
					if e.area == "Apartments" and not e.part:GetAttribute("Reserved") and e.tag ~= "ClueSpot" then
						table.insert(options, e)
					end
				end
				local e = options[rng:NextInteger(1, math.max(1, #options))]
				if e then
					e.part:SetAttribute("Reserved", true)
					spawnFuse(e)
				end
			end
		end
	end)
end

return ObjectiveService
