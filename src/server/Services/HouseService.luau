-- ServerScriptService > Server > Services > HouseService
-- Brings the apartment building to life (the parts are built by MapService):
--   * Doors (tag "Door"): press E to open/close; they swing on their hinge with a creak.
--   * Light switches (tag "LightSwitch"): each room's bulbs (tag "RoomLight") turn on and off.
--   * The fuse box in the basement (tag "FuseBox"): cuts or restores power to the whole building.
--     Every night starts with the power out and the box missing its fuses: carry fuses here (player
--     attribute Fuses, picked up via ObjectiveService) and fit GameConfig.OBJECTIVES.FUSES of them to
--     bring the lights back. After that the lever cuts and restores power as before.
-- The ghost uses the API at the bottom (slam doors, kill lights, trip the breaker).

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local SoundConfig = require(ReplicatedStorage:WaitForChild("Modules"):WaitForChild("SoundConfig"))
local GameConfig = require(ReplicatedStorage:WaitForChild("Modules"):WaitForChild("GameConfig"))

local FUSES_NEEDED = GameConfig.OBJECTIVES.FUSES

local HouseService = {}

local OPEN_ANGLE = 95
local OPEN_TIME = 0.7
local DEAD_GLASS = Color3.fromRGB(74, 70, 62)

local doors = {}      -- model -> { angle, value, collider, prompt, closed, swing, center }
local doorList = {}   -- { model, center } for quick "doors near here" checks
local rooms = {}      -- room id -> { on = bool, bulbs = {}, switches = {} }
local power = true
local fuse = nil
local fusesIn = 0
local services = nil

-- Doors --------------------------------------------------------------------------------------

local function pivotDoor(model, state, angle)
	state.angle = angle
	model:PivotTo(state.closed * CFrame.Angles(0, math.rad(angle) * state.swing, 0))
end

local function setDoor(model, angle, duration, easing)
	local state = doors[model]
	if not state then
		return
	end
	if state.tween then
		state.tween:Cancel()
		state.tween = nil
	end
	state.value.Value = state.angle
	if duration <= 0 then
		state.value.Value = angle
		pivotDoor(model, state, angle)
	else
		local tween = TweenService:Create(state.value, TweenInfo.new(duration, easing or Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Value = angle })
		state.tween = tween
		tween:Play()
	end
	if state.prompt then
		state.prompt.ActionText = angle > 5 and "Close" or "Open"
	end
end

local function addDoor(model)
	if doors[model] or not model:IsA("Model") then
		return
	end
	local closed = model:GetAttribute("Closed")
	local collider = model:FindFirstChild("DoorCollider")
	if typeof(closed) ~= "CFrame" or not collider then
		return
	end
	local value = Instance.new("NumberValue")
	value.Name = "Angle"
	value.Parent = model
	local state = { angle = 0, value = value, collider = collider, closed = closed, swing = model:GetAttribute("Swing") or -1,
		center = (closed * CFrame.new(2, -3.8, 0)).Position }
	doors[model] = state
	table.insert(doorList, { model = model, center = state.center })
	-- ghosts (and the people you rescue) path straight through doors; they open them as they go
	local modifier = Instance.new("PathfindingModifier")
	modifier.PassThrough = true
	modifier.Parent = collider
	value.Changed:Connect(function(v)
		pivotDoor(model, state, v)
	end)

	local prompt = Instance.new("ProximityPrompt")
	prompt.ObjectText = "Door"
	prompt.ActionText = "Open"
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 7
	prompt.RequiresLineOfSight = true -- no opening doors through walls
	prompt.Style = Enum.ProximityPromptStyle.Default
	prompt.Parent = collider
	state.prompt = prompt
	prompt.Triggered:Connect(function()
		local opening = state.angle < 45
		setDoor(model, opening and OPEN_ANGLE or 0, OPEN_TIME)
		SoundConfig.play(opening and "DoorOpen" or "DoorClose", collider, 0.08)
	end)

	setDoor(model, model:GetAttribute("StartAngle") or 0, 0)
end

-- Lights ---------------------------------------------------------------------------------------

local function room(id)
	local r = rooms[id]
	if not r then
		r = { on = false, bulbs = {}, switches = {} }
		rooms[id] = r
	end
	return r
end

local function applyBulb(bulb, on)
	local lit = on and power and not bulb:GetAttribute("Broken")
	local light = bulb:FindFirstChildWhichIsA("Light")
	if light then
		light.Enabled = lit
	end
	bulb:SetAttribute("Powered", lit)
	if not CollectionService:HasTag(bulb, "Flicker") then
		bulb.Material = lit and Enum.Material.Neon or Enum.Material.Glass
		bulb.Color = lit and (bulb:GetAttribute("LitColor") or bulb.Color) or DEAD_GLASS
	end
end

local function applyRoom(id)
	local r = rooms[id]
	if not r then
		return
	end
	for _, bulb in ipairs(r.bulbs) do
		applyBulb(bulb, r.on)
	end
	for _, switch in ipairs(r.switches) do
		local toggle = switch:FindFirstChild("Toggle")
		if toggle then
			toggle.CFrame = switch.CFrame * CFrame.new(0, 0, -0.08) * CFrame.Angles(r.on and -0.35 or 0.35, 0, 0)
		end
		local prompt = switch:FindFirstChildWhichIsA("ProximityPrompt", true)
		if prompt then
			prompt.ActionText = r.on and "Lights off" or "Lights on"
		end
	end
end

local function addBulb(bulb)
	local id = bulb:GetAttribute("Room")
	if not id then
		return
	end
	if bulb:GetAttribute("Broken") then
		bulb:SetAttribute("BrokenAtStart", true)
	end
	local r = room(id)
	table.insert(r.bulbs, bulb)
	if bulb:GetAttribute("StartOn") then
		r.on = true
	end
end

local function addSwitch(switch)
	local id = switch:GetAttribute("Room")
	if not id then
		return
	end
	local r = room(id)
	table.insert(r.switches, switch)
	-- The prompt sits just in front of the plate (room side) and needs line of sight,
	-- so a switch can't be flicked from the other side of the wall.
	local spot = Instance.new("Attachment")
	spot.Name = "PromptSpot"
	spot.Position = Vector3.new(0, 0, -0.45)
	spot.Parent = switch
	local prompt = Instance.new("ProximityPrompt")
	prompt.ObjectText = switch:GetAttribute("Label") or "Light switch"
	prompt.ActionText = "Lights on"
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 6
	prompt.RequiresLineOfSight = true
	prompt.Parent = spot
	prompt.Triggered:Connect(function()
		HouseService.setRoomLights(id, not r.on)
		SoundConfig.play("Switch", switch, 0.05)
	end)
end

-- The fuse box ----------------------------------------------------------------------------------

local function applyFuse()
	if not fuse then
		return
	end
	local lever = fuse:FindFirstChild("FuseLever")
	local lamp = fuse:FindFirstChild("PowerLamp")
	if lever then
		local base = fuse.CFrame * CFrame.new(0.5, 0.1, 0.6)
		lever.CFrame = base * CFrame.Angles(0, 0, power and 0 or math.rad(160)) * CFrame.new(0, 0.5, 0)
	end
	if lamp then
		lamp.Color = power and Color3.fromRGB(40, 255, 90) or Color3.fromRGB(255, 40, 30)
	end
	-- the fuse sockets: empty (dark) or holding a fuse (white with brass ends)
	for i = 1, FUSES_NEEDED do
		local slot = fuse:FindFirstChild("FuseSlot" .. i)
		if slot then
			local fitted = i <= fusesIn
			slot.Color = fitted and Color3.fromRGB(226, 222, 210) or Color3.fromRGB(20, 20, 22)
			slot.Material = fitted and Enum.Material.Marble or Enum.Material.SmoothPlastic
			local cap = slot:FindFirstChild("Cap")
			if cap then
				cap.Transparency = fitted and 0 or 1
			end
		end
	end
	local prompt = fuse:FindFirstChildOfClass("ProximityPrompt")
	if prompt then
		if fusesIn < FUSES_NEEDED then
			prompt.ActionText = string.format("Fit a fuse (%d/%d)", fusesIn, FUSES_NEEDED)
		else
			prompt.ActionText = power and "Cut the power" or "Restore power"
		end
	end
	local st = services and services.RoundService.getState()
	if st then
		st:SetAttribute("FusesFitted", fusesIn)
		st:SetAttribute("FusesNeeded", FUSES_NEEDED)
		st:SetAttribute("Power", power)
	end
end

local function fuseSlots(part)
	for i = 1, FUSES_NEEDED do
		if not part:FindFirstChild("FuseSlot" .. i) then
			local dz = (i - (FUSES_NEEDED + 1) / 2) * 0.6
			local slot = Instance.new("Part")
			slot.Name = "FuseSlot" .. i
			slot.Size = Vector3.new(0.5, 0.2, 0.2)
			slot.Shape = Enum.PartType.Cylinder
			slot.CFrame = part.CFrame * CFrame.new(0.38, -0.85, dz) * CFrame.Angles(0, 0, math.pi / 2)
			slot.Anchored = true
			slot.CanCollide = false
			slot.CanQuery = false
			slot.CanTouch = false
			slot.Parent = part
			local cap = Instance.new("Part")
			cap.Name = "Cap"
			cap.Size = Vector3.new(0.62, 0.12, 0.12)
			cap.Shape = Enum.PartType.Cylinder
			cap.CFrame = slot.CFrame
			cap.Color = Color3.fromRGB(176, 136, 62)
			cap.Material = Enum.Material.Metal
			cap.Anchored = true
			cap.CanCollide = false
			cap.CanQuery = false
			cap.CanTouch = false
			cap.Parent = slot
		end
	end
end

local function fitFuse(player)
	local have = player:GetAttribute("Fuses") or 0
	local missing = FUSES_NEEDED - fusesIn
	if have <= 0 then
		services.RoundService.notify(player, "toast", string.format("The box is missing %d fuse%s. Search the building for them.", missing, missing == 1 and "" or "s"))
		return
	end
	player:SetAttribute("Fuses", have - 1)
	fusesIn = fusesIn + 1
	services.RoundService.stat(player, "Fuses")
	SoundConfig.play("Switch", fuse, 0.1)
	if fusesIn >= FUSES_NEEDED then
		HouseService.setPower(true)
		services.RoundService.notify(nil, "banner", "POWER RESTORED", "Switch the lights on: ghosts hunt less in lit rooms.", 5)
	else
		services.RoundService.notify(nil, "toast", string.format("%s fitted a fuse (%d/%d)", player.DisplayName or player.Name, fusesIn, FUSES_NEEDED))
	end
	applyFuse()
end

local function addFuse(part)
	fuse = part
	fuseSlots(part)
	local prompt = Instance.new("ProximityPrompt")
	prompt.ObjectText = "Fuse box"
	prompt.ActionText = "Cut the power"
	prompt.HoldDuration = 0.6
	prompt.MaxActivationDistance = 7
	prompt.RequiresLineOfSight = true
	prompt.Parent = part
	prompt.Triggered:Connect(function(player)
		if player:GetAttribute("InMatch") ~= true then
			return
		end
		if fusesIn < FUSES_NEEDED then
			fitFuse(player)
		else
			HouseService.setPower(not power)
		end
	end)
	applyFuse()
end

-- Lifecycle ------------------------------------------------------------------------------------

function HouseService.init(allServices)
	services = allServices
end

function HouseService.start()
	for _, model in ipairs(CollectionService:GetTagged("Door")) do
		addDoor(model)
	end
	CollectionService:GetInstanceAddedSignal("Door"):Connect(addDoor)
	for _, bulb in ipairs(CollectionService:GetTagged("RoomLight")) do
		addBulb(bulb)
	end
	for _, switch in ipairs(CollectionService:GetTagged("LightSwitch")) do
		addSwitch(switch)
	end
	for id in pairs(rooms) do
		applyRoom(id)
	end
	local fuses = CollectionService:GetTagged("FuseBox")
	if fuses[1] then
		addFuse(fuses[1])
	end
end

-- API (for the ghost and other services) ---------------------------------------------------------

function HouseService.getDoors()
	local list = {}
	for model in pairs(doors) do
		table.insert(list, model)
	end
	return list
end

-- Every door with the middle of its doorway at floor level.
function HouseService.getDoorInfo()
	return doorList
end

-- The door nearest to a point (within maxDistance), or nil.
function HouseService.doorNear(position, maxDistance)
	local best, bestD = nil, maxDistance or 6
	for _, info in ipairs(doorList) do
		local d = (info.center - position).Magnitude
		if d < bestD then
			best, bestD = info.model, d
		end
	end
	return best
end

-- A new night: doors back where they started, lights back to how they were, the power out and the
-- fuse box empty.
function HouseService.reset()
	for model in pairs(doors) do
		setDoor(model, model:GetAttribute("StartAngle") or 0, 0)
	end
	for _, r in pairs(rooms) do
		r.on = false
		for _, bulb in ipairs(r.bulbs) do
			if bulb:GetAttribute("StartOn") then
				r.on = true
			end
			if not bulb:GetAttribute("BrokenAtStart") then
				bulb:SetAttribute("Broken", nil)
			end
		end
	end
	power = false
	fusesIn = 0
	for id in pairs(rooms) do
		applyRoom(id)
	end
	applyFuse()
end

function HouseService.fusesFitted()
	return fusesIn, FUSES_NEEDED
end

-- Dev: every fuse in, lights on.
function HouseService.devFuses()
	fusesIn = FUSES_NEEDED
	HouseService.setPower(true)
	applyFuse()
end

function HouseService.getDoorAngle(model)
	local state = doors[model]
	return state and state.angle or 0
end

-- Open or close a door (degrees, 0 = shut) over `duration` seconds, with its creak.
function HouseService.moveDoor(model, angle, duration)
	local state = doors[model]
	if not state then
		return
	end
	setDoor(model, angle, duration or OPEN_TIME, Enum.EasingStyle.Sine)
	SoundConfig.play(angle > state.angle and "DoorOpen" or "DoorClose", state.collider, 0.15)
end

-- Bang a door shut.
function HouseService.slamDoor(model)
	local state = doors[model]
	if not state then
		return
	end
	setDoor(model, 0, 0.14, Enum.EasingStyle.Quad)
	SoundConfig.play("DoorSlam", state.collider, 0.1)
end

function HouseService.getRooms()
	return rooms
end

function HouseService.isRoomLit(id)
	local r = rooms[id]
	return r ~= nil and r.on and power
end

function HouseService.setRoomLights(id, on)
	local r = rooms[id]
	if not r then
		return
	end
	r.on = on
	applyRoom(id)
end

-- Pop one bulb for good (with a burst sound).
function HouseService.burstBulb(bulb)
	bulb:SetAttribute("Broken", true)
	applyBulb(bulb, false)
	SoundConfig.play("BulbBurst", bulb, 0.1)
end

function HouseService.hasPower()
	return power
end

function HouseService.setPower(on)
	if power == on then
		return
	end
	power = on
	for id in pairs(rooms) do
		applyRoom(id)
	end
	applyFuse()
	if fuse then
		SoundConfig.play(on and "FuseOn" or "FuseOff", fuse)
	end
end

return HouseService
