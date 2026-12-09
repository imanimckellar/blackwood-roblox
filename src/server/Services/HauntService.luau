-- ServerScriptService > Server > Services > HauntService
-- The things a ghost does to the world when players are near (GhostService calls act()):
-- doors creak open or slam, lights die or come on by themselves, bulbs burst, knocks and
-- whispers, your name written on the wall, handprints on the glass, dolls that move when
-- nobody is looking, TVs switching on to static, rocking chairs rocking, swings swinging,
-- the piano, things thrown off shelves, and (rarely) the building's power cut.
-- Everything it adds to the map goes in Workspace > Haunts and is cleared each night.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Modules = ReplicatedStorage:WaitForChild("Modules")
local GhostConfig = require(Modules:WaitForChild("GhostConfig"))
local GameConfig = require(Modules:WaitForChild("GameConfig"))
local Net = require(script.Parent.Parent:WaitForChild("Net"))

local HauntService = {}

local services = nil
local rng = Random.new()
local folder = nil
local params = RaycastParams.new()
params.FilterType = Enum.RaycastFilterType.Exclude
local writtenFor = {}     -- player -> count this night
local busy = {}           -- prop -> os.clock() until free

local BLOOD = Color3.fromRGB(96, 8, 8)
local SOOT = Color3.fromRGB(34, 30, 28)

local function refreshParams()
	local exclude = {}
	for _, name in ipairs({ "Ghosts", "Pickups", "Captives", "Haunts" }) do
		local f = Workspace:FindFirstChild(name)
		if f then
			table.insert(exclude, f)
		end
	end
	for _, player in ipairs(Players:GetPlayers()) do
		if player.Character then
			table.insert(exclude, player.Character)
		end
	end
	params.FilterDescendantsInstances = exclude
end

local function fx(kind, ...)
	Net.get("GhostFx"):FireAllClients(kind, ...)
end

local function anyoneSees(position, ignoreDistance)
	for _, p in ipairs(services.PlayerService.getAlive()) do
		local d = (p.head.Position - position).Magnitude
		if d < (ignoreDistance or 10) then
			return true
		end
		if d < 90 and not Workspace:Raycast(p.head.Position, position - p.head.Position, params) then
			local aim = p.character:GetAttribute("Aim")
			local look = typeof(aim) == "Vector3" and aim or p.root.CFrame.LookVector
			if look:Dot((position - p.head.Position).Unit) > 0.35 then
				return true
			end
		end
	end
	return false
end

local function tagged(tag, near, radius)
	local list = {}
	for _, inst in ipairs(CollectionService:GetTagged(tag)) do
		if inst:IsDescendantOf(Workspace) then
			local pos = inst:IsA("Model") and inst:GetPivot().Position or inst.Position
			if (pos - near).Magnitude <= radius then
				table.insert(list, inst)
			end
		end
	end
	return list
end

local function free(inst)
	return (busy[inst] or 0) < os.clock()
end

local function hold(inst, seconds)
	busy[inst] = os.clock() + seconds
end

-- A wall within reach of a player: returns the hit point and the wall's normal.
local function wallNear(entry, minD, maxD)
	for _ = 1, 16 do
		local angle = rng:NextNumber(0, math.pi * 2)
		local dir = Vector3.new(math.cos(angle), 0, math.sin(angle))
		local from = entry.head.Position + Vector3.new(0, rng:NextNumber(-1.2, 1.2), 0)
		local r = Workspace:Raycast(from, dir * maxD, params)
		if r and r.Distance >= minD and math.abs(r.Normal.Y) < 0.2 and r.Instance.Size.Y > 4 then
			return r.Position, r.Normal, r.Instance
		end
	end
	return nil
end

-- Actions -------------------------------------------------------------------------------------------

local actions = {}

function actions.door(g, near)
	local best, bestD = nil, 16
	for _, info in ipairs(services.HouseService.getDoorInfo()) do
		local d = (info.center - g.pos).Magnitude
		if d < bestD and free(info.model) then
			best, bestD = info, d
		end
	end
	if not best then
		return false
	end
	hold(best.model, 8)
	local angle = services.HouseService.getDoorAngle(best.model)
	if angle > 20 and g.def.violent and rng:NextNumber() < 0.45 then
		services.HouseService.slamDoor(best.model)
	elseif angle > 20 then
		services.HouseService.moveDoor(best.model, 0, rng:NextNumber(1.8, 3))
	else
		services.HouseService.moveDoor(best.model, rng:NextNumber(30, 90), rng:NextNumber(1.6, 3.2))
	end
	return best.center
end

function actions.lights(g, near)
	local entry = near[rng:NextInteger(1, #near)]
	local zone = services.MapService.roomAt(entry.root.Position)
	if not zone or zone:GetAttribute("Outdoor") then
		return false
	end
	local id = zone:GetAttribute("Room")
	local lit = services.HouseService.isRoomLit(id)
	if lit then
		services.HouseService.setRoomLights(id, false)
	elseif rng:NextNumber() < 0.35 then
		services.HouseService.setRoomLights(id, true)
	else
		return false
	end
	fx("sound", "Switch", zone.Position)
	return entry.root.Position
end

function actions.bulb(g, near)
	local entry = near[rng:NextInteger(1, #near)]
	local zone = services.MapService.roomAt(entry.root.Position)
	if not zone then
		return false
	end
	local id = zone:GetAttribute("Room")
	local rooms = services.HouseService.getRooms()
	local r = rooms[id]
	if not r or not services.HouseService.isRoomLit(id) then
		return false
	end
	for _, bulb in ipairs(r.bulbs) do
		if not bulb:GetAttribute("Broken") then
			services.HouseService.burstBulb(bulb)
			return bulb.Position
		end
	end
	return false
end

local SOUNDS = {
	woman = { "Knock", "Whisper", "Footsteps", "Thud", "Creak", "MusicBox" },
	shade = { "Thud", "Knock", "Creak", "Footsteps", "Footsteps" },
	child = { "Giggle", "Giggle", "Footsteps", "MusicBox", "Knock" },
}

function actions.sound(g, near)
	local list = SOUNDS[g.def.kind] or SOUNDS.woman
	local name = list[rng:NextInteger(1, #list)]
	local at = g.pos + Vector3.new(rng:NextNumber(-4, 4), name == "Footsteps" and 9 or 3, rng:NextNumber(-4, 4))
	fx("sound", name, at)
	return at
end

local function personal(text, player)
	if text:find("%%s") then
		text = text:gsub("%%s", (player.DisplayName or player.Name):upper(), 1)
	end
	return text
end

function actions.whisper(g, near)
	local entry = near[rng:NextInteger(1, #near)]
	local text = personal(GhostConfig.WHISPERS[rng:NextInteger(1, #GhostConfig.WHISPERS)], entry.player)
	Net.get("GhostFx"):FireClient(entry.player, "whisper", text, g.pos)
	return entry.root.Position
end

function actions.write(g, near)
	local entry = near[rng:NextInteger(1, #near)]
	if (writtenFor[entry.player] or 0) >= 3 then
		return false
	end
	local point, normal = wallNear(entry, 3, 14)
	if not point then
		return false
	end
	writtenFor[entry.player] = (writtenFor[entry.player] or 0) + 1
	local text = GhostConfig.WRITINGS[rng:NextInteger(1, #GhostConfig.WRITINGS)]
	text = personal(text, entry.player):gsub("%%s", "YOU")
	local plate = Instance.new("Part")
	plate.Name = "Writing"
	plate.Size = Vector3.new(math.clamp(#text * 0.75, 4, 11), 2.4, 0.05)
	plate.CFrame = CFrame.lookAt(point + normal * 0.06, point + normal * 2)
	plate.Anchored = true
	plate.CanCollide = false
	plate.CanQuery = false
	plate.CanTouch = false
	plate.Transparency = 1
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 30
	gui.LightInfluence = 1
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Text = text
	label.TextScaled = true
	label.TextColor3 = BLOOD
	label.TextTransparency = 1
	label.Rotation = rng:NextNumber(-7, 7)
	local ok = pcall(function()
		label.Font = Enum.Font.Creepster
	end)
	if not ok then
		label.Font = Enum.Font.PermanentMarker
	end
	label.Parent = gui
	gui.Parent = plate
	plate.Parent = folder
	TweenService:Create(label, TweenInfo.new(4, Enum.EasingStyle.Sine), { TextTransparency = 0.05 }):Play()
	fx("sound", "Whisper", point)
	return point
end

local function handprint(parent, cf, color)
	local palm = Instance.new("Part")
	palm.Name = "Handprint"
	palm.Size = Vector3.new(0.55, 0.62, 0.03)
	palm.CFrame = cf
	palm.Color = color
	palm.Material = Enum.Material.SmoothPlastic
	palm.Anchored = true
	palm.CanCollide = false
	palm.CanQuery = false
	palm.CanTouch = false
	palm.CastShadow = false
	palm.Transparency = 0.25
	palm.Parent = parent
	for f = 1, 5 do
		local finger = palm:Clone()
		finger.Size = f == 1 and Vector3.new(0.12, 0.34, 0.03) or Vector3.new(0.11, 0.42 - math.abs(f - 3.2) * 0.06, 0.03)
		local x = f == 1 and -0.38 or (-0.24 + (f - 2) * 0.16)
		local y = f == 1 and 0.0 or 0.5
		finger.CFrame = cf * CFrame.new(x, y, 0) * CFrame.Angles(0, 0, f == 1 and 0.7 or (f - 3.5) * -0.08)
		finger.Parent = parent
	end
end

function actions.handprints(g, near)
	local entry = near[rng:NextInteger(1, #near)]
	local point, normal, wall = wallNear(entry, 2.5, 12)
	if not point then
		return false
	end
	local glass = wall and wall.Material == Enum.Material.Glass
	local color = glass and Color3.fromRGB(200, 205, 210) or (rng:NextNumber() < 0.5 and BLOOD or SOOT)
	local model = Instance.new("Model")
	model.Name = "Handprints"
	model.Parent = folder
	local base = CFrame.lookAt(point + normal * 0.05, point + normal * 2)
	task.spawn(function()
		for i = 1, rng:NextInteger(3, 6) do
			local offset = CFrame.new(rng:NextNumber(-1.6, 1.6), rng:NextNumber(-1.2, 1.4), 0) * CFrame.Angles(0, 0, rng:NextNumber(-0.5, 0.5))
			handprint(model, base * offset, color)
			fx("sound", i % 2 == 0 and "Knock" or "Thud", point)
			task.wait(rng:NextNumber(0.35, 0.8))
		end
	end)
	return point
end

function actions.doll(g, near)
	local dolls = tagged("HauntDoll", g.pos, 40)
	for _, doll in ipairs(dolls) do
		local pos = doll:GetPivot().Position
		if free(doll) and not anyoneSees(pos + Vector3.new(0, 1, 0), 10) then
			local zone = services.MapService.roomAt(pos + Vector3.new(0, 2, 0))
			local target
			if zone then
				local s = zone.Size
				target = (zone.CFrame * CFrame.new(rng:NextNumber(-0.35, 0.35) * s.X, -s.Y / 2 + 1, rng:NextNumber(-0.35, 0.35) * s.Z)).Position
			else
				target = pos + Vector3.new(rng:NextNumber(-6, 6), 1, rng:NextNumber(-6, 6))
			end
			local floor = Workspace:Raycast(target + Vector3.new(0, 2, 0), Vector3.new(0, -8, 0), params)
			if floor and not anyoneSees(floor.Position + Vector3.new(0, 1, 0), 10) then
				-- it ends up facing the nearest of you
				local face = near[1].root.Position
				local at = floor.Position
				doll:PivotTo(CFrame.lookAt(at, Vector3.new(face.X, at.Y, face.Z)))
				hold(doll, 20)
				return false -- silent: you only notice later
			end
		end
	end
	return false
end

function actions.tv(g, near)
	for _, tv in ipairs(tagged("HauntTV", g.pos, 30)) do
		if free(tv) then
			hold(tv, 25)
			fx("tv", tv, rng:NextNumber(6, 14))
			return tv:GetPivot().Position
		end
	end
	return false
end

function actions.rock(g, near)
	for _, chair in ipairs(tagged("HauntRocker", g.pos, 30)) do
		if free(chair) then
			hold(chair, 20)
			fx("rock", chair, rng:NextNumber(6, 12))
			return chair:GetPivot().Position
		end
	end
	return false
end

function actions.swing(g, near)
	local done = false
	for _, swing in ipairs(tagged("HauntSwing", g.pos, 60)) do
		if free(swing) then
			hold(swing, 20)
			fx("swing", swing, rng:NextNumber(8, 15))
			done = swing:GetPivot().Position
		end
	end
	for _, merry in ipairs(tagged("HauntMerry", g.pos, 60)) do
		if free(merry) then
			hold(merry, 25)
			fx("merry", merry, rng:NextNumber(10, 18))
			done = merry:GetPivot().Position
		end
	end
	return done
end

function actions.piano(g, near)
	for _, piano in ipairs(tagged("HauntPiano", g.pos, 35)) do
		if free(piano) then
			hold(piano, 15)
			fx("sound", "Piano", piano:GetPivot().Position + Vector3.new(0, 3, 0))
			return piano:GetPivot().Position
		end
	end
	return false
end

function actions.throw(g, near)
	for _, item in ipairs(tagged("HauntThrow", g.pos, 25)) do
		if free(item) and item:IsA("BasePart") then
			hold(item, 60)
			local home = item:GetAttribute("Home")
			if not home then
				item:SetAttribute("Home", item.CFrame)
			end
			local target = near[rng:NextInteger(1, #near)].root.Position
			item.Anchored = false
			item.CanCollide = true
			local dir = (target - item.Position)
			item.AssemblyLinearVelocity = Vector3.new(dir.X, 0, dir.Z).Unit * rng:NextNumber(25, 40) + Vector3.new(0, rng:NextNumber(10, 18), 0)
			item.AssemblyAngularVelocity = Vector3.new(rng:NextNumber(-12, 12), rng:NextNumber(-12, 12), rng:NextNumber(-12, 12))
			fx("sound", "Thud", item.Position)
			return item.Position
		end
	end
	return false
end

function actions.breaker(g, near)
	if not services.HouseService.hasPower() then
		return false
	end
	local inside = false
	for _, p in ipairs(near) do
		if services.MapService.areaAt(p.root.Position) == "Apartments" then
			inside = true
		end
	end
	if not inside then
		return false
	end
	services.HouseService.setPower(false)
	for _, p in ipairs(services.PlayerService.getAlive()) do
		if services.MapService.areaAt(p.root.Position) == "Apartments" then
			services.RoundService.notify(p.player, "toast", "The power's out. The fuse box is in the basement.")
		end
	end
	return near[1].root.Position
end

-- What each kind of ghost likes to do (name, weight).
local MENU = {
	woman = { { "door", 4 }, { "lights", 4 }, { "sound", 4 }, { "whisper", 2 }, { "write", 1.2 }, { "handprints", 1.2 }, { "doll", 1 }, { "tv", 1.5 },
		{ "rock", 1.5 }, { "piano", 1 }, { "throw", 1.5 }, { "bulb", 0.6 }, { "breaker", 0.35 } },
	shade = { { "door", 5 }, { "lights", 3 }, { "sound", 4 }, { "whisper", 1.5 }, { "write", 1 }, { "handprints", 1.5 }, { "tv", 1.5 },
		{ "throw", 2 }, { "bulb", 0.8 } },
	child = { { "sound", 4 }, { "doll", 3 }, { "swing", 4 }, { "rock", 1.5 }, { "door", 2 }, { "handprints", 1.5 }, { "piano", 1.5 }, { "tv", 1 } },
}

function HauntService.act(g, near)
	if #near == 0 then
		return
	end
	refreshParams()
	local menu = MENU[g.def.kind] or MENU.woman
	for _ = 1, 4 do
		local total = 0
		for _, item in ipairs(menu) do
			total = total + item[2]
		end
		local roll = rng:NextNumber() * total
		local choice = menu[1][1]
		for _, item in ipairs(menu) do
			roll = roll - item[2]
			if roll <= 0 then
				choice = item[1]
				break
			end
		end
		local at = actions[choice](g, near)
		if at then
			services.SanityService.event(at, 22, GameConfig.SANITY.EVENT)
			return choice
		end
	end
	return nil
end

-- A new night: wipe the writing and handprints, put thrown things back.
function HauntService.reset()
	if folder then
		folder:ClearAllChildren()
	end
	writtenFor = {}
	busy = {}
	for _, item in ipairs(CollectionService:GetTagged("HauntThrow")) do
		local home = item:GetAttribute("Home")
		if typeof(home) == "CFrame" then
			item.Anchored = true
			item.CanCollide = false
			item.CFrame = home
			item.AssemblyLinearVelocity = Vector3.zero
		end
	end
end

function HauntService.init(allServices)
	services = allServices
	folder = Workspace:FindFirstChild("Haunts")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "Haunts"
		folder.Parent = Workspace
	end
end

function HauntService.start()
	Players.PlayerRemoving:Connect(function(player)
		writtenFor[player] = nil
	end)
end

return HauntService
