-- ServerScriptService > Server > Map > MapKit
-- The building blocks every part of the map is made of. MapService builds Blackwood Apartments,
-- Town builds the rest of the neighbourhood, both with these:
--   parts and boxes, walls with door/window gaps, floor slabs with holes, signs and scrawls,
--   doors, windows, ceiling bulbs, tube lights, light switches, room zones (Map > Rooms, with
--   attributes Room, Label, Area, Home and Outdoor) and the tagged spots the game looks for
--   (ClueSpot, CaptiveSpot, AmmoSpot, BatterySpot, PillsSpot, DollSpot ...).

local Workspace = game:GetService("Workspace")
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local PropLibrary = require(ReplicatedStorage:WaitForChild("Modules"):WaitForChild("PropLibrary"))

local K = {}

local FLICKER_TAG = "Flicker"
local FH = 12
local SLAB = 0.8
local CEIL = FH - SLAB

local CONCRETE = Color3.fromRGB(86, 86, 82)
local CONCRETE_DARK = Color3.fromRGB(54, 54, 52)
local BRICK = Color3.fromRGB(92, 52, 40)
local PLASTER = Color3.fromRGB(150, 144, 128)
local CEILING = Color3.fromRGB(128, 124, 112)
local WOOD_FLOOR = Color3.fromRGB(86, 62, 44)
local TILE = Color3.fromRGB(150, 150, 140)
local CARPET = Color3.fromRGB(78, 26, 28)
local METAL = Color3.fromRGB(82, 84, 88)
local METAL_DARK = Color3.fromRGB(42, 44, 46)
local GLASS = Color3.fromRGB(110, 126, 136)
local WOOD = Color3.fromRGB(78, 54, 38)
local WOOD_DARK = Color3.fromRGB(46, 34, 26)
local BLOOD = Color3.fromRGB(64, 6, 6)
local ASPHALT = Color3.fromRGB(32, 32, 34)
local BULB = Color3.fromRGB(255, 196, 130)
local FLUORESCENT = Color3.fromRGB(205, 225, 255)
local EMERGENCY = Color3.fromRGB(255, 40, 30)
local SODIUM = Color3.fromRGB(255, 160, 70)
local EXIT_GREEN = Color3.fromRGB(40, 255, 110)

local WALLPAPERS = {
	Color3.fromRGB(122, 112, 86), Color3.fromRGB(96, 110, 98), Color3.fromRGB(128, 100, 96),
	Color3.fromRGB(104, 104, 120), Color3.fromRGB(136, 126, 104), Color3.fromRGB(88, 82, 74),
}
local HALL_PAPER = Color3.fromRGB(104, 94, 70)
local CAR_COLORS = {
	Color3.fromRGB(70, 20, 20), Color3.fromRGB(30, 40, 60), Color3.fromRGB(80, 80, 80),
	Color3.fromRGB(110, 105, 95), Color3.fromRGB(30, 50, 35), Color3.fromRGB(25, 25, 28),
}
local SCRAWLS = {
	"GET OUT", "IT WATCHES", "DON'T TURN AROUND", "SHE NEVER LEFT", "HELP US", "IT'S IN THE WALLS",
	"NOT ALONE", "WHY WON'T SHE SLEEP", "LIGHTS ON", "I CAN HEAR HER", "COUNT THE DOORS",
}

local rng = Random.new(1313) -- fixed seed: the map is the same in every server
local roomsFolder = nil
local spotsFolder = nil
local currentArea = "Apartments"
local currentHome = nil -- which ghost house the next zones belong to (nil = the area's name)
local pendingSpots = {}
local landmarks = {}

-- Part helpers --------------------------------------------------------------------------------

local function part(parent, name, size, cframe, color, material, props)
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.Size = size
	p.CFrame = typeof(cframe) == "Vector3" and CFrame.new(cframe) or cframe
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	if props then
		for key, value in pairs(props) do
			p[key] = value
		end
	end
	p.Parent = parent
	return p
end

-- Visible only: doesn't block players, bullets or the camera.
local function decor(parent, name, size, cframe, color, material, props)
	local p = part(parent, name, size, cframe, color, material, props)
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	return p
end

-- A solid box between two corners (any order).
local function box(parent, name, a, b, color, material, props)
	local lo = Vector3.new(math.min(a.X, b.X), math.min(a.Y, b.Y), math.min(a.Z, b.Z))
	local hi = Vector3.new(math.max(a.X, b.X), math.max(a.Y, b.Y), math.max(a.Z, b.Z))
	local size = hi - lo
	if size.X < 0.05 or size.Y < 0.05 or size.Z < 0.05 then
		return nil
	end
	return part(parent, name, size, CFrame.new((lo + hi) / 2), color, material, props)
end

local function folder(parent, name)
	local f = Instance.new("Folder")
	f.Name = name
	f.Parent = parent
	return f
end

local function pick(list)
	return list[rng:NextInteger(1, #list)]
end

local function chance(p)
	return rng:NextNumber() < p
end

-- A wall from local point a to b (Vector2 u,v, axis-aligned) in frame `cf`, between heights
-- h0..h1 (relative to cf), with gaps { {from, to, bottom, top} } measured from a along the wall.
local function wallLine(parent, cf, a, b, h0, h1, thick, gaps, color, material, name)
	local delta = b - a
	local length = delta.Magnitude
	if length < 0.05 then
		return
	end
	local dir = delta / length
	local alongX = math.abs(dir.X) > 0.5
	local turn = alongX and CFrame.identity or CFrame.Angles(0, math.pi / 2, 0)
	gaps = gaps or {}
	table.sort(gaps, function(g, h)
		return g[1] < h[1]
	end)
	local function seg(s0, s1, y0, y1)
		if s1 - s0 < 0.05 or y1 - y0 < 0.05 then
			return
		end
		local mid = a + dir * ((s0 + s1) / 2)
		part(parent, name or "Wall", Vector3.new(s1 - s0, y1 - y0, thick), cf * CFrame.new(mid.X, (y0 + y1) / 2, mid.Y) * turn,
			color, material or Enum.Material.Plaster)
	end
	local cursor = 0
	for _, g in ipairs(gaps) do
		seg(cursor, g[1], h0, h1)
		seg(g[1], g[2], h0, g[3] or h0)
		seg(g[1], g[2], g[4] or h1, h1)
		cursor = math.max(cursor, g[2])
	end
	seg(cursor, length, h0, h1)
end

-- A world-space slab (top at y, `thick` deep) over a rectangle, minus rectangular holes.
local function slab(parent, x0, x1, z0, z1, y, thick, holes, color, material, name, decorOnly)
	local rects = { { x0, x1, z0, z1 } }
	for _, h in ipairs(holes or {}) do
		local nextRects = {}
		for _, r in ipairs(rects) do
			local hx0, hx1 = math.max(r[1], h[1]), math.min(r[2], h[2])
			local hz0, hz1 = math.max(r[3], h[3]), math.min(r[4], h[4])
			if hx0 >= hx1 or hz0 >= hz1 then
				table.insert(nextRects, r)
			else
				table.insert(nextRects, { r[1], r[2], r[3], hz0 })
				table.insert(nextRects, { r[1], r[2], hz1, r[4] })
				table.insert(nextRects, { r[1], hx0, hz0, hz1 })
				table.insert(nextRects, { hx1, r[2], hz0, hz1 })
			end
		end
		rects = nextRects
	end
	for _, r in ipairs(rects) do
		local p = box(parent, name or "Floor", Vector3.new(r[1], y - thick, r[3]), Vector3.new(r[2], y, r[4]), color, material)
		if p and decorOnly then
			p.CanCollide = false
			p.CanQuery = false
			p.CanTouch = false
		end
	end
end

local function textPlate(parent, text, size, cframe, back, fore, font, lit, transparent)
	local plate = decor(parent, "Sign", size, cframe, back, lit and Enum.Material.Neon or Enum.Material.SmoothPlastic)
	plate.CastShadow = false
	if transparent then
		plate.Transparency = 1
	end
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 24
	gui.LightInfluence = lit and 0 or 1
	gui.Parent = plate
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Text = text
	label.TextScaled = true
	label.Font = font or Enum.Font.GothamBold
	label.TextColor3 = fore
	label.Parent = gui
	return plate, label
end

-- Words smeared on a wall. cf faces out of the wall.
local function scrawl(parent, cf, text, width)
	local _, label = textPlate(parent, text, Vector3.new(width or 7, 2.2, 0.05), cf, BLOOD, Color3.fromRGB(110, 8, 8), nil, false, true)
	local ok = pcall(function()
		label.Font = Enum.Font.Creepster
	end)
	if not ok then
		label.Font = Enum.Font.PermanentMarker
	end
	label.Rotation = rng:NextNumber(-6, 6)
end

local function bloodPool(parent, position, radius)
	if typeof(position) == "CFrame" then
		position = position.Position
	end
	decor(parent, "Blood", Vector3.new(0.06, radius * 2, radius * 2 * rng:NextNumber(0.6, 1)),
		CFrame.new(position + Vector3.new(0, 0.04, 0)) * CFrame.Angles(0, rng:NextNumber(0, 6.28), math.pi / 2), BLOOD, Enum.Material.SmoothPlastic,
		{ Shape = Enum.PartType.Cylinder, Reflectance = 0.12, CastShadow = false })
end

local function puddle(parent, position, radius)
	if typeof(position) == "CFrame" then
		position = position.Position
	end
	decor(parent, "Puddle", Vector3.new(0.05, radius * 2, radius * 2 * rng:NextNumber(0.6, 1)),
		CFrame.new(position + Vector3.new(0, 0.03, 0)) * CFrame.Angles(0, rng:NextNumber(0, 6.28), math.pi / 2), Color3.fromRGB(20, 24, 26), Enum.Material.Glass,
		{ Shape = Enum.PartType.Cylinder, Reflectance = 0.35, Transparency = 0.2, CastShadow = false })
end

local function trash(parent, position, radius, count, radiusZ)
	if typeof(position) == "CFrame" then
		position = position.Position
	end
	radiusZ = radiusZ or radius
	for _ = 1, count do
		local p = position + Vector3.new(rng:NextNumber(-radius, radius), 0.04, rng:NextNumber(-radiusZ, radiusZ))
		decor(parent, "Paper", Vector3.new(rng:NextNumber(0.5, 1.3), 0.04, rng:NextNumber(0.5, 1.1)),
			CFrame.new(p) * CFrame.Angles(0, rng:NextNumber(0, 6.28), 0),
			pick({ Color3.fromRGB(170, 165, 150), Color3.fromRGB(120, 110, 96), Color3.fromRGB(90, 96, 104) }), Enum.Material.Fabric, { CastShadow = false })
	end
end

local function place(name, cf, parent, options)
	return PropLibrary.place(name, cf, parent, options)
end

-- Rooms, lights, switches, doors ---------------------------------------------------------------

-- An invisible zone for a room (the ghost's haunts, the HUD's "you are in ...").
local function roomZone(id, label, cframe, size, outdoor)
	local zone = Instance.new("Part")
	zone.Name = id
	zone.Anchored = true
	zone.CanCollide = false
	zone.CanQuery = false
	zone.CanTouch = false
	zone.CastShadow = false
	zone.Transparency = 1
	zone.Size = size
	zone.CFrame = cframe
	zone:SetAttribute("Room", id)
	zone:SetAttribute("Label", label)
	zone:SetAttribute("Area", currentArea)
	zone:SetAttribute("Home", currentHome or currentArea)
	if outdoor then
		zone:SetAttribute("Outdoor", true)
	end
	zone.Parent = roomsFolder
	return zone
end

-- A bulb hanging from the ceiling. `ceiling` = world point on the ceiling.
local function ceilingBulb(parent, room, ceiling, opts)
	opts = opts or {}
	local model = place("CeilingBulb", CFrame.new(ceiling), parent, { collide = false })
	-- the fitting would throw a big black shadow of itself onto the ceiling
	for _, p in ipairs(model:GetDescendants()) do
		if p:IsA("BasePart") then
			p.CastShadow = false
		end
	end
	local glass = PropLibrary.partsOf(model, "Bulb")[1] or model.PrimaryPart
	local light = Instance.new("PointLight")
	light.Color = opts.color or BULB
	light.Brightness = opts.brightness or 1.15
	light.Range = opts.range or 22
	light.Shadows = true
	light.Parent = glass
	glass:SetAttribute("Room", room)
	glass:SetAttribute("LitColor", opts.color or BULB)
	if opts.broken then
		glass:SetAttribute("Broken", true)
	end
	CollectionService:AddTag(glass, "RoomLight")
	if opts.flicker then
		CollectionService:AddTag(glass, FLICKER_TAG)
		glass:SetAttribute("FlickerSpeed", rng:NextNumber(0.5, 1.4))
	end
	return glass
end

-- A fluorescent panel on the ceiling (hallways, laundry, lobby).
local function tubeLight(parent, room, ceiling, opts)
	opts = opts or {}
	local panel = decor(parent, "TubeLight", Vector3.new(1.2, 0.25, 6), CFrame.new(ceiling - Vector3.new(0, 0.15, 0)) * (opts.turn or CFrame.identity),
		FLUORESCENT, Enum.Material.Neon)
	local light = Instance.new("SurfaceLight")
	light.Face = Enum.NormalId.Bottom
	light.Color = FLUORESCENT
	light.Brightness = opts.brightness or 1.0
	light.Range = 20
	light.Angle = 120
	light.Shadows = true
	light.Parent = panel
	panel:SetAttribute("Room", room)
	panel:SetAttribute("LitColor", FLUORESCENT)
	if opts.broken then
		panel:SetAttribute("Broken", true)
	end
	CollectionService:AddTag(panel, "RoomLight")
	if opts.flicker then
		CollectionService:AddTag(panel, FLICKER_TAG)
		panel:SetAttribute("FlickerSpeed", rng:NextNumber(0.6, 1.6))
	end
	return panel
end

-- A light switch on a wall. cf: on the wall surface, facing into the room.
local function lightSwitch(parent, room, cf, label)
	local plate = part(parent, "LightSwitch", Vector3.new(0.5, 0.8, 0.1), cf, Color3.fromRGB(214, 206, 186), Enum.Material.SmoothPlastic)
	plate.CanCollide = false
	plate:SetAttribute("Room", room)
	plate:SetAttribute("Label", label or room)
	local nub = decor(parent, "Toggle", Vector3.new(0.14, 0.28, 0.14), cf * CFrame.new(0, 0, -0.08) * CFrame.Angles(0.3, 0, 0), Color3.fromRGB(230, 224, 206))
	nub.Name = "Toggle"
	nub.Parent = plate
	CollectionService:AddTag(plate, "LightSwitch")
	return plate
end

-- A door in a doorway. cf = bottom centre of the doorway, LookVector = the side the door's
-- front faces. The hinge is on the door's left (-X). intoFront: the door swings toward its front.
-- Doors are 4 wide and 7.6 tall; doorways are cut 4.2 x 7.8.
local function door(parent, cf, intoFront, plateText, kind)
	local model = Instance.new("Model")
	model.Name = "Door"
	local hingeCF = cf * CFrame.new(-2, 0, 0)
	local hinge = part(model, "Hinge", Vector3.new(0.2, 7.6, 0.2), hingeCF * CFrame.new(0, 3.8, 0), METAL_DARK, Enum.Material.Metal,
		{ Transparency = 1, CanCollide = false, CanQuery = false, CanTouch = false })
	model.PrimaryPart = hinge
	local props = place("Door", cf, model, { collide = false })
	if props then
		for _, p in ipairs(props:GetChildren()) do
			if p:IsA("BasePart") then
				p.Parent = model
			end
		end
		props:Destroy()
	end
	if kind == "glass" then
		decor(model, "DoorGlass", Vector3.new(2.6, 3.4, 0.45), cf * CFrame.new(0, 5.1, 0), Color3.fromRGB(30, 36, 40), Enum.Material.Glass, { Transparency = 0.4 })
	end
	local collider = part(model, "DoorCollider", Vector3.new(4, 7.6, 0.4), cf * CFrame.new(0, 3.8, 0), WOOD, nil,
		{ Transparency = 1, CastShadow = false })
	if plateText then
		textPlate(model, plateText, Vector3.new(0.7, 0.4, 0.05), cf * CFrame.new(0, 6.4, -0.22),
			Color3.fromRGB(150, 118, 56), Color3.fromRGB(30, 20, 10), Enum.Font.Fondamento, false, true)
	end
	model:SetAttribute("Closed", hinge.CFrame)
	model:SetAttribute("Swing", intoFront and 1 or -1)
	-- most doors start shut, some ajar, a few wide open
	local roll = rng:NextNumber()
	model:SetAttribute("StartAngle", roll < 0.55 and 0 or (roll < 0.8 and rng:NextNumber(12, 30) or rng:NextNumber(75, 100)))
	CollectionService:AddTag(model, "Door")
	model.Parent = parent
	-- frame trim
	for s = -1, 1, 2 do
		decor(parent, "DoorFrame", Vector3.new(0.3, 7.9, 0.95), cf * CFrame.new(s * 2.15, 3.95, 0), WOOD_DARK, Enum.Material.Wood)
	end
	decor(parent, "DoorFrame", Vector3.new(4.6, 0.3, 0.95), cf * CFrame.new(0, 7.95, 0), WOOD_DARK, Enum.Material.Wood)
	return model, collider
end

-- Windows: glass pane, maybe cracked, boarded, or with a torn curtain. cf faces INTO the room.
local function windowPane(parent, cf, width, height, style)
	if style ~= "smashed" then
		decor(parent, "WindowGlass", Vector3.new(width, height, 0.15), cf, GLASS, Enum.Material.Glass, { Transparency = 0.55, CanQuery = true })
	end
	decor(parent, "WindowSill", Vector3.new(width + 0.6, 0.25, 1.4), cf * CFrame.new(0, -height / 2 - 0.12, 0), WOOD_DARK, Enum.Material.Wood)
	decor(parent, "WindowBar", Vector3.new(0.18, height, 0.25), cf, WOOD_DARK, Enum.Material.Wood)
	decor(parent, "WindowBar", Vector3.new(width, 0.18, 0.25), cf, WOOD_DARK, Enum.Material.Wood)
	if style == "boarded" then
		for i = 1, 3 do
			part(parent, "Board", Vector3.new(width + 1, 0.7, 0.25), cf * CFrame.new(0, -height / 2 + i * height / 4, -0.35) * CFrame.Angles(0, 0, rng:NextNumber(-0.25, 0.25)),
				WOOD, Enum.Material.WoodPlanks)
		end
	elseif style == "curtain" then
		local w = width * rng:NextNumber(0.3, 0.5)
		decor(parent, "Curtain", Vector3.new(w, height + 1.2, 0.12), cf * CFrame.new(-width / 2 + w / 2, -0.2, -0.6),
			pick({ Color3.fromRGB(110, 34, 34), Color3.fromRGB(150, 140, 110), Color3.fromRGB(60, 70, 50) }), Enum.Material.Fabric, { Transparency = 0.1 })
	elseif style == "smashed" then
		for _ = 1, 4 do
			decor(parent, "Shard", Vector3.new(rng:NextNumber(0.3, 0.9), 0.06, rng:NextNumber(0.3, 0.9)),
				cf * CFrame.new(rng:NextNumber(-width / 2, width / 2), -height / 2 + 0.05, -rng:NextNumber(0.1, 0.6)) * CFrame.Angles(0, rng:NextNumber(0, 6), 0),
				GLASS, Enum.Material.Glass, { Transparency = 0.3 })
		end
	end
end

-- Spots, areas, landmarks ------------------------------------------------------------------------

-- A tagged marker the game looks for. cf = exactly where the thing sits (on a floor or a table).
local function spot(tag, cf, attrs)
	local p = Instance.new("Part")
	p.Name = tag
	p.Size = Vector3.new(1, 0.1, 1)
	p.Transparency = 1
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.CFrame = typeof(cf) == "Vector3" and CFrame.new(cf) or cf
	for k, v in pairs(attrs or {}) do
		p:SetAttribute(k, v)
	end
	p.Parent = spotsFolder
	CollectionService:AddTag(p, tag)
	return p
end

-- The same, dropped onto whatever is under `position` (a table, a shelf, the floor) once the
-- whole map exists (resolveSpots).
local function spotOn(tag, position, attrs, yaw)
	table.insert(pendingSpots, { tag = tag, position = position, attrs = attrs, yaw = yaw or rng:NextNumber(0, math.pi * 2) })
end

local function resolveSpots(map)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { map }
	for _, s in ipairs(pendingSpots) do
		local hit = Workspace:Raycast(s.position, Vector3.new(0, -9, 0), params)
		local at = hit and hit.Position or (s.position - Vector3.new(0, 4.5, 0))
		spot(s.tag, CFrame.new(at) * CFrame.Angles(0, s.yaw, 0), s.attrs)
	end
	pendingSpots = {}
end

local function clueSpot(name, position, yaw)
	spotOn("ClueSpot", position, { Spot = name }, yaw)
end

local function landmark(name, position)
	landmarks[name] = position
end

-- Small loose things a ghost can throw at you (tag HauntThrow).
local THROW_COLORS = {
	Color3.fromRGB(120, 40, 36), Color3.fromRGB(40, 60, 90), Color3.fromRGB(200, 196, 180), Color3.fromRGB(60, 90, 60), Color3.fromRGB(150, 120, 60),
}
local function throwable(parent, kind, cf)
	local p
	if kind == "book" then
		p = part(parent, "Book", Vector3.new(0.9, 0.25, 1.2), cf * CFrame.new(0, 0.13, 0), pick(THROW_COLORS), Enum.Material.Fabric)
	elseif kind == "bottle" then
		p = part(parent, "Bottle", Vector3.new(0.9, 0.35, 0.35), cf * CFrame.new(0, 0.45, 0) * CFrame.Angles(0, 0, math.pi / 2), Color3.fromRGB(40, 70, 40), Enum.Material.Glass,
			{ Shape = Enum.PartType.Cylinder, Transparency = 0.25 })
	elseif kind == "plate" then
		p = part(parent, "Plate", Vector3.new(0.08, 1, 1), cf * CFrame.new(0, 0.04, 0) * CFrame.Angles(0, 0, math.pi / 2), Color3.fromRGB(220, 216, 204), Enum.Material.SmoothPlastic,
			{ Shape = Enum.PartType.Cylinder })
	else
		p = part(parent, "Cup", Vector3.new(0.45, 0.5, 0.45), cf * CFrame.new(0, 0.25, 0), pick(THROW_COLORS), Enum.Material.SmoothPlastic)
	end
	p.CanCollide = false
	p.Massless = false
	CollectionService:AddTag(p, "HauntThrow")
	return p
end

-- Tag the props ghosts can play with (TVs, rocking chairs, dolls, pianos) under `root`.
local HAUNT_PROPS = { CRT_TV = "HauntTV", RockingChair = "HauntRocker", Doll = "HauntDoll", Piano = "HauntPiano" }
local function tagHauntProps(root)
	for _, d in ipairs(root:GetDescendants()) do
		if d:IsA("Model") then
			local tag = HAUNT_PROPS[d:GetAttribute("Prop") or ""]
			if tag then
				CollectionService:AddTag(d, tag)
			end
		end
	end
end

-- A lamp that counts as "light" outdoors (sanity), e.g. street lamps and porch lights.
local function streetLightTag(p)
	CollectionService:AddTag(p, "StreetLight")
end

-- Exports --------------------------------------------------------------------------------------

K.FLICKER_TAG = FLICKER_TAG
K.FH, K.SLAB, K.CEIL = FH, SLAB, CEIL
K.C = {
	CONCRETE = CONCRETE, CONCRETE_DARK = CONCRETE_DARK, BRICK = BRICK, PLASTER = PLASTER, CEILING = CEILING,
	WOOD_FLOOR = WOOD_FLOOR, TILE = TILE, CARPET = CARPET, METAL = METAL, METAL_DARK = METAL_DARK, GLASS = GLASS,
	WOOD = WOOD, WOOD_DARK = WOOD_DARK, BLOOD = BLOOD, ASPHALT = ASPHALT, BULB = BULB, FLUORESCENT = FLUORESCENT,
	EMERGENCY = EMERGENCY, SODIUM = SODIUM, EXIT_GREEN = EXIT_GREEN, HALL_PAPER = HALL_PAPER,
}
K.WALLPAPERS, K.CAR_COLORS, K.SCRAWLS = WALLPAPERS, CAR_COLORS, SCRAWLS
K.rng = rng
K.part, K.decor, K.box, K.folder, K.pick, K.chance = part, decor, box, folder, pick, chance
K.wallLine, K.slab, K.textPlate, K.scrawl = wallLine, slab, textPlate, scrawl
K.bloodPool, K.puddle, K.trash, K.place = bloodPool, puddle, trash, place
K.roomZone, K.ceilingBulb, K.tubeLight, K.lightSwitch, K.door, K.windowPane = roomZone, ceilingBulb, tubeLight, lightSwitch, door, windowPane
K.spot, K.spotOn, K.resolveSpots, K.clueSpot, K.landmark = spot, spotOn, resolveSpots, clueSpot, landmark
K.throwable, K.tagHauntProps, K.streetLightTag = throwable, tagHauntProps, streetLightTag

function K.setFolders(rooms, spots)
	roomsFolder = rooms
	spotsFolder = spots
end

-- Every room zone made from now on belongs to this area (Apartments, Houses, Church, ...).
function K.setArea(name)
	currentArea = name
	currentHome = nil
end

-- Every room zone made from now on (until the next setArea) is part of this ghost home (one house:
-- "Miller", "Ash", "Hart", "Blackwood"). Ghosts live in their homes and never hunt outside them.
function K.setHome(name)
	currentHome = name
end

function K.getLandmarks()
	return landmarks
end

return K
