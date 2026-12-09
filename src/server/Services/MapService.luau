-- ServerScriptService > Server > Services > MapService
-- Builds the map: Blackwood Apartments, a run-down three-storey block at night.
--
--   Building X -66..66, Z -34..34. Basement Y -12, floors at Y 0 / 12 / 24, roof at 36.
--   Every floor: a long corridor (Z -4..4) with flats on both sides (each 22 x 30),
--     the stairwell at the west end (north side), the elevator shaft (doors jammed) and the
--     janitor's closet (south side).
--   Each flat: kitchen + dining by the front door, bathroom, living room and bedroom,
--     furnished with the Blender props (PropLibrary) in one of several "stories":
--     family, nursery, elderly, hoarder, abandoned. One flat (304) is where it all began.
--   Ground floor: the lobby (mailboxes, front desk, missing posters) and the laundry room.
--   Basement: the boiler, storage cages, the fuse box, puddles and something drawn on the floor.
--   Basement: also the coal cellar (two captives) and the ritual circle (RitualCircle).
--   Outside: a rainy street with the team's van (where everyone spawns), street lamps,
--     parked cars, alleys; Map > Town (Town.lua) builds the rest of the town around it:
--     four houses, the church, cemetery and crypt, Joe's Market, the park and the woods.
--   Clue, captive and pickup spots live in Map > Spots; landmarks in Map > Landmarks.
--
-- Doors, light switches and the fuse box are built here and brought to life by
-- HouseService (tags "Door", "LightSwitch", "RoomLight", "FuseBox"). Every room also gets
-- an invisible zone part in Map > Rooms (for the ghost and the HUD).
-- Lights tagged "Flicker" stutter on each player's screen (HorrorController).

local Workspace = game:GetService("Workspace")
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local PropLibrary = require(ReplicatedStorage:WaitForChild("Modules"):WaitForChild("PropLibrary"))

local SPAWN_TAG = "SpawnPoint"
local KART_PAD_TAG = "KartPad"
local FLICKER_TAG = "Flicker"

local FH = 12                         -- storey height
local SLAB = 0.8
local CEIL = FH - SLAB                -- ceiling height above a floor
local BASEMENT = -12
local LEVELS = { 0, 12, 24 }          -- the three residential floors
local ROOF_Y = 36

local BX0, BX1, BZ0, BZ1 = -66, 66, -34, 34
local CORR = 4                        -- corridor half-width
local UNIT_X = { -33, -11, 11, 33, 55 }

-- Palette -------------------------------------------------------------------------------------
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

local MapService = {}

local MapFolder = script.Parent.Parent:WaitForChild("Map")
local K = require(MapFolder:WaitForChild("MapKit"))
local Town = require(MapFolder:WaitForChild("Town"))
local Ambulance = require(MapFolder:WaitForChild("Ambulance"))
local painting, sconce, candle = Town.painting, Town.sconce, Town.candle

-- Bump when the layout changes: a saved map with another version is rebuilt.
local MAP_VERSION = 3 -- 3: room zones carry a Home (the ghost houses)
local STONE = Color3.fromRGB(150, 144, 130)
local GOLD = Color3.fromRGB(150, 118, 56)
local part, decor, box, folder, pick, chance = K.part, K.decor, K.box, K.folder, K.pick, K.chance
local wallLine, slab, textPlate, scrawl = K.wallLine, K.slab, K.textPlate, K.scrawl
local bloodPool, puddle, trash, place = K.bloodPool, K.puddle, K.trash, K.place
local roomZone, ceilingBulb, tubeLight, lightSwitch, door, windowPane = K.roomZone, K.ceilingBulb, K.tubeLight, K.lightSwitch, K.door, K.windowPane
local spot, spotOn, clueSpot, landmark, throwable = K.spot, K.spotOn, K.clueSpot, K.landmark, K.throwable

local rng = K.rng
local roomsFolder


-- A flat -------------------------------------------------------------------------------------
--
-- Local frame (u across, v deep): u -11..11, v 0 (corridor) .. 30 (outside wall).
--   kitchen + dining u -11..3,  v 0..13      bathroom  u 3..11,  v 0..13
--   living room     u -11..1,  v 13..30     bedroom   u 1..11,  v 13..30

local THEMES = { "family", "family", "nursery", "elderly", "hoarder", "abandoned", "family", "elderly", "hoarder" }

local function buildUnit(parent, id, cf, theme)
	local unit = folder(parent, "Apt" .. id)
	unit:SetAttribute("Theme", theme)
	local paper = pick(WALLPAPERS)
	local paper2 = pick(WALLPAPERS)
	local abandoned = theme == "abandoned" or theme == "ritual"
	local function P(u, h, v)
		return cf * CFrame.new(u, h, v)
	end
	local function face(u, v, angle)
		return cf * CFrame.new(u, 0, v) * CFrame.Angles(0, angle or 0, 0)
	end
	local V2 = Vector2.new

	-- walls: corridor side (front door at u -2..2), side walls, outside wall with two windows
	wallLine(unit, cf, V2(-11, 0), V2(11, 0), 0, CEIL, 0.8, { { 8.9, 13.1, 0, 7.8 } }, HALL_PAPER, Enum.Material.Plaster)
	wallLine(unit, cf, V2(-10.75, 0.4), V2(-10.75, 29.4), 0, CEIL, 0.5, nil, paper)
	wallLine(unit, cf, V2(10.75, 0.4), V2(10.75, 29.4), 0, CEIL, 0.5, nil, paper2)
	local windows = { { 2, 6, 3.2, 8.6 }, { 13.5, 17.5, 3.2, 8.6 } } -- living u -9..-5, bedroom u 2.5..6.5
	wallLine(unit, cf, V2(-11, 30), V2(11, 30), 0, CEIL, 1.2, { { 2, 6, 3.2, 8.6 }, { 13.5, 17.5, 3.2, 8.6 } }, BRICK, Enum.Material.Brick, "OuterWall")
	wallLine(unit, cf, V2(-10.5, 29.25), V2(10.5, 29.25), 0, CEIL, 0.3, { { 1.5, 5.5, 3.2, 8.6 }, { 13, 17, 3.2, 8.6 } }, paper)
	for _, w in ipairs(windows) do
		local u = -11 + (w[1] + w[2]) / 2
		local style = abandoned and pick({ "boarded", "smashed", "boarded" }) or pick({ "curtain", "curtain", "plain", "boarded" })
		windowPane(unit, P(u, 5.9, 29.6), 4, 5.4, style)
	end
	-- interior partitions
	wallLine(unit, cf, V2(-10.5, 13), V2(10.5, 13), 0, CEIL, 0.5, { { 2.5, 8.5, 0, 8.6 } }, paper)        -- archway u -8..-2
	wallLine(unit, cf, V2(3, 0.4), V2(3, 12.75), 0, CEIL, 0.5, { { 5.6, 9.8, 0, 7.8 } }, paper2)           -- bathroom door v 6..10
	wallLine(unit, cf, V2(1, 13.25), V2(1, 29.1), 0, CEIL, 0.5, { { 11.35, 15.55, 0, 7.8 } }, paper2)      -- bedroom door v 24.6..28.8

	-- floors (coverings over the structural slab) and ceiling
	local function cover(u0, u1, v0, v1, color, material)
		local c = P((u0 + u1) / 2, 0.01, (v0 + v1) / 2)
		decor(unit, "FloorCover", Vector3.new(u1 - u0, 0.06, v1 - v0), c, color, material, { CastShadow = false })
	end
	cover(-10.5, 3, 0.4, 12.75, Color3.fromRGB(132, 126, 112), Enum.Material.Slate)
	cover(3.25, 10.5, 0.4, 12.75, TILE, Enum.Material.CeramicTiles)
	cover(-10.5, 10.5, 13.25, 29.1, WOOD_FLOOR, Enum.Material.WoodPlanks)
	decor(unit, "Ceiling", Vector3.new(21.5, 0.12, 29), P(0, CEIL - 0.07, 14.9), CEILING, Enum.Material.Plaster, { CastShadow = false })
	-- skirting boards for the living room/bedroom
	for _, s in ipairs({ { -10.45, 21.2, 0.1, 15.8 }, { 10.45, 21.2, 0.1, 15.8 } }) do
		decor(unit, "Skirting", Vector3.new(s[3], 0.5, s[4]), P(s[1], 0.25, s[2]), WOOD_DARK, Enum.Material.Wood)
	end

	-- room zones, switches and bulbs
	local rooms = {
		{ "Kitchen", -4, 6.5, 14, 12.4 }, { "Bathroom", 7, 6.5, 7.4, 12.4 },
		{ "Living room", -4.9, 21.2, 11.3, 16 }, { "Bedroom", 5.9, 21.2, 9.4, 16 },
	}
	for _, r in ipairs(rooms) do
		local roomId = id .. " " .. r[1]
		roomZone(roomId, "Apt " .. id .. " - " .. r[1], P(r[2], CEIL / 2, r[3]), Vector3.new(r[4], CEIL, r[5]))
		local broken = abandoned and chance(0.7) or chance(0.08)
		local bulb = ceilingBulb(unit, roomId, P(r[2], CEIL - 0.13, r[3]).Position, { broken = broken, flicker = chance(0.3) })
		bulb:SetAttribute("StartOn", (not abandoned) and chance(0.18))
	end
	lightSwitch(unit, id .. " Kitchen", P(2.6, 4.3, 0.46) * CFrame.Angles(0, math.pi, 0), "Kitchen")
	lightSwitch(unit, id .. " Bathroom", P(3.31, 4.3, 5.0) * CFrame.Angles(0, -math.pi / 2, 0), "Bathroom")
	lightSwitch(unit, id .. " Living room", P(-1.4, 4.3, 13.31) * CFrame.Angles(0, math.pi, 0), "Living room")
	lightSwitch(unit, id .. " Bedroom", P(1.31, 4.3, 23.8) * CFrame.Angles(0, -math.pi / 2, 0), "Bedroom")

	-- doors (the front door faces the corridor and opens into the flat)
	door(unit, P(0, 0, 0), false, id)
	if not abandoned or chance(0.5) then
		door(unit, P(3, 0, 8.1) * CFrame.Angles(0, math.pi / 2, 0), false)
	end
	if not abandoned or chance(0.5) then
		door(unit, P(1, 0, 26.7) * CFrame.Angles(0, math.pi / 2, 0), false)
	end

	-- kitchen and dining
	place("Fridge", face(-9.2, 2.9, -math.pi / 2), unit)
	place("KitchenCounter", face(-9.3, 7.4, -math.pi / 2), unit)
	place("UpperCabinet", face(-9.85, 6.2, -math.pi / 2) * CFrame.new(0, 5.6, 0), unit, { collide = false })
	place("Stove", face(-6.2, 1.75, math.pi), unit)
	if theme ~= "abandoned" then
		place("DiningTable", face(-4, 8.5), unit)
		for _, c in ipairs({ { -5.5, 5.9, math.pi }, { -2.5, 5.9, math.pi }, { -5.5, 11.1, 0 }, { -2.5, 11.1, 0 } }) do
			if chance(0.8) then
				local chairCF = face(c[1] + rng:NextNumber(-0.3, 0.3), c[2], c[3] + rng:NextNumber(-0.3, 0.3))
				if theme == "hoarder" or chance(0.15) then
					chairCF = chairCF * CFrame.new(0, 0.95, 0) * CFrame.Angles(math.pi / 2, 0, 0)
				end
				place("Chair", chairCF, unit)
			end
		end
	else
		place("Chair", face(-4, 8.5, 0.6) * CFrame.new(0, 0.95, 0) * CFrame.Angles(math.pi / 2, 0, 0), unit)
	end

	-- bathroom
	place("Bathtub", face(7, 2.0), unit)
	place("Toilet", face(9.0, 9.0, math.pi / 2), unit)
	place("BathroomSink", face(7.6, 11.85), unit)

	-- living room
	place("CRT_TV", face(-9.1, 21, -math.pi / 2), unit)
	place("Couch", face(-0.85, 21, math.pi / 2), unit)
	if theme ~= "ritual" then
		place("CoffeeTable", face(-5, 21, math.pi / 2), unit)
	end
	if theme == "elderly" then
		place("RockingChair", face(-8, 26.2, -0.5), unit)
		place("Piano", face(-2.1, 28.1), unit)
	else
		if theme ~= "ritual" then
			place("Armchair", face(-8.3, 26.2, -0.5), unit)
		end
		place("Bookshelf", face(-2.6, 28.6), unit)
	end
	place("FloorLamp", face(-9.8, 14.4), unit)
	place("Radiator", face(-7, 28.95), unit)

	-- bedroom
	if theme == "nursery" then
		place("Crib", face(8.6, 19.5, math.pi / 2), unit)
		place("RockingChair", face(4.2, 17, math.pi * 0.8), unit)
		place("Doll", face(5.2, 22.5, rng:NextNumber(0, 6.28)), unit)
	elseif theme == "abandoned" then
		place("Mattress_Floor", face(7, 19.5, math.pi / 2 + rng:NextNumber(-0.3, 0.3)), unit)
	else
		place("Bed", face(6.8, 19.5, math.pi / 2), unit)
	end
	place("Wardrobe", face(3.5, 14.45, math.pi), unit)
	place("Dresser", face(8.3, 28.4), unit)
	if theme == "elderly" then
		place("Wheelchair", face(3.8, 19.5, rng:NextNumber(0, 6.28)), unit)
	end

	-- clutter and stories
	if theme == "hoarder" then
		place("Boxes", face(-6, 16.5, rng:NextNumber(0, 6.28)), unit)
		place("Boxes", face(4.5, 9, rng:NextNumber(0, 6.28)), unit)
		place("TrashBags", face(-1.5, 3.5, rng:NextNumber(0, 6.28)), unit)
		place("TrashBags", face(9, 25, rng:NextNumber(0, 6.28)), unit)
		trash(unit, P(-4, 0, 18), 4, 14)
	elseif theme == "abandoned" then
		place("TrashBags", face(-7, 17, rng:NextNumber(0, 6.28)), unit)
		place("Boxes", face(-1.5, 9, rng:NextNumber(0, 6.28)), unit)
		trash(unit, P(0, 0, 12), 9, 18)
		if chance(0.6) then
			bloodPool(unit, P(rng:NextNumber(-6, 6), 0, rng:NextNumber(16, 26)).Position, rng:NextNumber(0.8, 1.6))
		end
	else
		trash(unit, P(-3, 0, 18), 6, rng:NextInteger(2, 6))
	end
	if chance(0.3) then
		scrawl(unit, P(-10.48, 6.5, 20) * CFrame.Angles(0, -math.pi / 2, 0), pick(SCRAWLS), 8)
	end

	-- clues, pickups and loose things a ghost can throw
	if theme == "nursery" then
		clueSpot("Nursery_Bedroom", P(8.3, 7.5, 28.2).Position)
	end
	if id == "207" then
		clueSpot("Apt207_Living", P(-0.85, 4.5, 21).Position)
	end
	if chance(0.3) then
		spotOn("PillsSpot", P(7.6, 7.5, 11.85).Position)
	end
	if chance(0.22) then
		spotOn("BatterySpot", P(-9.3, 5.5, 8.2).Position)
	end
	if theme ~= "abandoned" and theme ~= "ritual" then
		throwable(unit, "plate", P(-5.2, 3.7, 8.1))
		if chance(0.6) then
			throwable(unit, "cup", P(-2.6, 3.7, 9.2) * CFrame.Angles(0, rng:NextNumber(0, 6), 0))
		end
		throwable(unit, "bottle", P(-9.3, 4.06, 6.6) * CFrame.Angles(0, rng:NextNumber(0, 6), 0))
	end
	if theme ~= "ritual" and chance(0.6) then
		throwable(unit, "book", P(-5, 1.9, 21.3) * CFrame.Angles(0, rng:NextNumber(0, 6), 0))
	end
	return unit
end

-- The cursed flat: furniture shoved to the walls, a circle of candles, the doll in the middle.
local function ritualise(unit, cf)
	local function P(u, h, v)
		return cf * CFrame.new(u, h, v)
	end
	local center = P(-5, 0, 21)
	for i = 1, 12 do
		local a = i / 12 * math.pi * 2
		local pos = (center * CFrame.new(math.cos(a) * 3.4, 0, math.sin(a) * 3.4)).Position
		local candle = decor(unit, "Candle", Vector3.new(0.3, rng:NextNumber(0.5, 1.1), 0.3), CFrame.new(pos + Vector3.new(0, 0.4, 0)), Color3.fromRGB(220, 210, 180))
		if i % 3 == 0 then
			local flame = decor(unit, "Flame", Vector3.new(0.14, 0.3, 0.14), CFrame.new(pos + Vector3.new(0, candle.Size.Y + 0.15, 0)), Color3.fromRGB(255, 170, 80), Enum.Material.Neon)
			local light = Instance.new("PointLight")
			light.Color = Color3.fromRGB(255, 150, 70)
			light.Brightness = 0.7
			light.Range = 10
			light.Parent = flame
			CollectionService:AddTag(flame, FLICKER_TAG)
			flame:SetAttribute("FlickerSpeed", 4)
			flame:SetAttribute("FlickerStyle", "fire")
		end
	end
	-- the circle and the lines, in old blood
	for i = 1, 20 do
		local a = i / 20 * math.pi * 2
		decor(unit, "Circle", Vector3.new(1.2, 0.05, 0.25), center * CFrame.Angles(0, -a, 0) * CFrame.new(2.7, 0.06, 0) * CFrame.Angles(0, math.pi / 2, 0), BLOOD, nil, { CastShadow = false })
	end
	for i = 0, 4 do
		local a1 = i * 4 * math.pi / 5
		local a2 = (i + 1) * 4 * math.pi / 5
		local p1 = (center * CFrame.new(math.cos(a1) * 2.6, 0.07, math.sin(a1) * 2.6)).Position
		local p2 = (center * CFrame.new(math.cos(a2) * 2.6, 0.07, math.sin(a2) * 2.6)).Position
		decor(unit, "Line", Vector3.new(0.2, 0.05, (p2 - p1).Magnitude), CFrame.lookAt((p1 + p2) / 2, p2), BLOOD, nil, { CastShadow = false })
	end
	-- Lily's doll sits in the middle of the circle at the start of every night (RoundService)
	spot("DollSpot", center * CFrame.Angles(0, math.pi, 0))
	clueSpot("Apt304_Kitchen", P(-4, 6, 8.5).Position)
	clueSpot("Apt304_Living", P(-0.85, 4.5, 21).Position)
	clueSpot("Apt304_Bedroom", P(8.3, 7.5, 28.2).Position)
	landmark("Flat 304", P(-2, 0, 5).Position)
	scrawl(unit, P(-10.48, 6.6, 21) * CFrame.Angles(0, -math.pi / 2, 0), "SHE IS STILL HERE", 10)
	scrawl(unit, P(0.5, 5, 18) * CFrame.Angles(0, math.pi / 2, 0), "LET HER SLEEP", 6)
	for _ = 1, 30 do
		decor(unit, "Tally", Vector3.new(0.08, 1.2, 0.05), P(rng:NextNumber(-10, -1), rng:NextNumber(2, 9), 29.08), BLOOD, nil, { CastShadow = false })
	end
	unit:SetAttribute("Cursed", true)
end

-- The building ---------------------------------------------------------------------------------

local function stairs(parent, start, direction, rise, run, width, color)
	local steps = math.max(4, math.floor(rise / 0.75 + 0.5))
	local stepRise = rise / steps
	local stepRun = run / steps
	local side = Vector3.new(direction.Z, 0, -direction.X)
	for i = 1, steps do
		local along = start + direction * (stepRun * (i - 0.5))
		local center = along + Vector3.new(0, stepRise * i - 0.4, 0)
		part(parent, "Step", Vector3.new(width, 0.8, stepRun + 0.05), CFrame.fromMatrix(center, side, Vector3.yAxis), color or CONCRETE, Enum.Material.Concrete)
		decor(parent, "Nosing", Vector3.new(width, 0.1, 0.25), CFrame.fromMatrix(center + direction * (-stepRun / 2 + 0.12) + Vector3.new(0, 0.42, 0), side, Vector3.yAxis), METAL_DARK, Enum.Material.DiamondPlate)
	end
	-- underside, so it reads as a solid flight from below
	local a = start + Vector3.new(0, -0.4, 0)
	local b = start + direction * run + Vector3.new(0, rise - 0.4, 0)
	decor(parent, "StairSoffit", Vector3.new(width, 0.5, (b - a).Magnitude), CFrame.lookAt((a + b) / 2, b) * CFrame.new(0, -0.6, 0), CONCRETE_DARK, Enum.Material.Concrete)
end

local function railing(parent, from, to, height)
	local delta = to - from
	local mid = (from + to) / 2
	decor(parent, "Rail", Vector3.new(0.25, 0.25, delta.Magnitude), CFrame.lookAt(mid, to) * CFrame.new(0, height, 0), METAL, Enum.Material.Metal)
	part(parent, "RailBarrier", Vector3.new(0.3, height, delta.Magnitude), CFrame.lookAt(mid, to) * CFrame.new(0, height / 2, 0), METAL, nil, { Transparency = 1 })
	local n = math.max(1, math.floor(delta.Magnitude / 1.2))
	for i = 0, n do
		local p = from + delta * (i / n)
		decor(parent, "Baluster", Vector3.new(0.12, height, 0.12), CFrame.new(p + Vector3.new(0, height / 2, 0)), METAL_DARK, Enum.Material.Metal)
	end
end

local function exitSign(parent, cframe)
	local sign = textPlate(parent, "EXIT", Vector3.new(2.4, 0.9, 0.3), cframe, Color3.fromRGB(10, 30, 15), EXIT_GREEN, Enum.Font.GothamBlack, true)
	local light = Instance.new("PointLight")
	light.Color = EXIT_GREEN
	light.Brightness = 0.6
	light.Range = 9
	light.Parent = sign
end

local function buildStairwell(map)
	local sw = folder(map, "Stairwell")
	-- flights: A (west half) rises north from Z 8 to the mid landing; B comes back south
	for _, y in ipairs({ BASEMENT, 0, 12 }) do
		stairs(sw, Vector3.new(-59.8, y, 8), Vector3.new(0, 0, 1), FH / 2, 12, 9.2)
		box(sw, "Landing", Vector3.new(-65.4, y + FH / 2 - SLAB, 20), Vector3.new(-44.6, y + FH / 2, 33.4), CONCRETE, Enum.Material.Concrete)
		stairs(sw, Vector3.new(-50.2, y + FH / 2, 20), Vector3.new(0, 0, -1), FH / 2, 12, 9.2)
		railing(sw, Vector3.new(-55, y, 8), Vector3.new(-55, y + FH / 2, 20), 3.2)
		railing(sw, Vector3.new(-55, y + FH / 2, 20), Vector3.new(-55, y + FH, 8), 3.2)
		if y < 12 then
			ceilingBulb(sw, "Stairwell", Vector3.new(-55, y + FH + FH / 2 - SLAB - 0.15, 27), { flicker = true, broken = y == 0, brightness = 1.0 }):SetAttribute("StartOn", true)
		end
	end
	ceilingBulb(sw, "Stairwell", Vector3.new(-55, ROOF_Y - SLAB - 0.15, 27), { flicker = true, brightness = 1.0 }):SetAttribute("StartOn", true)
	-- top floor: nothing goes up from here, so a railing stops you falling down the well
	railing(sw, Vector3.new(-64.4, 24, 8.2), Vector3.new(-55.2, 24, 8.2), 3.4)
	for i, y in ipairs({ BASEMENT, 0, 12, 24 }) do
		-- wall between the corridor and the stairwell, with the opening
		wallLine(sw, CFrame.new(0, y, 0), Vector2.new(-66, 4), Vector2.new(-44, 4), 0, CEIL, 0.8, { { 2, 20, 0, 9.5 } }, i == 1 and CONCRETE_DARK or HALL_PAPER,
			i == 1 and Enum.Material.Concrete or Enum.Material.Plaster)
		exitSign(sw, CFrame.new(-55, y + 10.2, 3.5))
		textPlate(sw, y == BASEMENT and "B" or tostring(i - 1), Vector3.new(1.4, 1.4, 0.1), CFrame.new(-43.95, y + 6, 6) * CFrame.Angles(0, math.pi / 2, 0),
			Color3.fromRGB(30, 30, 30), Color3.fromRGB(220, 210, 180), Enum.Font.GothamBlack)
	end
	roomZone("Stairwell", "Stairwell", CFrame.new(-55, 12, 19), Vector3.new(22, 48, 30))
	-- graffiti and a body-shaped stain on the landing
	scrawl(sw, CFrame.new(-65.2, 12 + 7.5, 26) * CFrame.Angles(0, -math.pi / 2, 0), "SHE FOLLOWS YOU UP", 9)
	bloodPool(sw, Vector3.new(-50, 6, 28), 1.4)
	place("Wheelchair", CFrame.new(-62, 18, 30) * CFrame.Angles(0, 2.4, 0), sw)
end

-- Pieces of a wall between openings: spans(-66, 66, { {a, b}, ... }) -> { {x0, x1}, ... }
local function spans(x0, x1, gaps)
	table.sort(gaps, function(a, b)
		return a[1] < b[1]
	end)
	local out, at = {}, x0
	for _, g in ipairs(gaps) do
		if g[1] > at then
			table.insert(out, { at, g[1] })
		end
		at = math.max(at, g[2])
	end
	if at < x1 then
		table.insert(out, { at, x1 })
	end
	return out
end

-- Wood panelling, brass wall lamps and old paintings along a hallway (it was a fine building once).
local function dressHall(hall, level, y, room)
	local PANEL = Color3.fromRGB(58, 40, 28)
	local north = { { -64, -46 } }
	local south = { { -57.7, -52.3 }, { -48.8, -44.2 } }
	for i, x in ipairs(UNIT_X) do
		table.insert(north, { x - 2.3, x + 2.3 })
		if level > 1 or i >= 4 then
			table.insert(south, { x - 2.3, x + 2.3 })
		end
	end
	if level == 1 then
		table.insert(south, { -40.2, -3.8 })   -- the lobby opening
		table.insert(south, { 8.7, 13.3 })     -- the laundry door
	end
	for _, side in ipairs({ { 1, north }, { -1, south } }) do
		local sz = side[1]
		for _, sp in ipairs(spans(-66, 66, side[2])) do
			local len, mid = sp[2] - sp[1], (sp[1] + sp[2]) / 2
			if len > 0.4 then
				decor(hall, "Wainscot", Vector3.new(len, 3.4, 0.08), CFrame.new(mid, y + 1.7, sz * 3.56), PANEL, Enum.Material.Wood)
				decor(hall, "ChairRail", Vector3.new(len, 0.25, 0.22), CFrame.new(mid, y + 3.45, sz * 3.5), WOOD_DARK, Enum.Material.Wood)
			end
		end
		decor(hall, "Crown", Vector3.new(132, 0.5, 0.35), CFrame.new(0, y + CEIL - 0.35, sz * 3.42), STONE, Enum.Material.Plaster)
	end
	-- brass wall lamps between the doors (they belong to the hallway's lights)
	for _, x in ipairs({ -22, 0, 22, 44 }) do
		if not (level == 2 and x == 22) then
			sconce(hall, room, CFrame.new(x, y + 7.2, 3.6))
		end
		if level > 1 or x > 10 then
			sconce(hall, room, CFrame.new(x, y + 7.2, -3.6) * CFrame.Angles(0, math.pi, 0))
		end
	end
	-- paintings, a few of them portraits whose eyes catch your light
	for _, x in ipairs({ -27.5, 5.5, 38.5 }) do
		painting(hall, CFrame.new(x, y + 6.6, 3.6), 2.6, 2, chance(0.4))
	end
	for _, x in ipairs(level == 1 and { 17, 49.5 } or { -16.5, 16.5, 49.5 }) do
		painting(hall, CFrame.new(x, y + 6.6, -3.6) * CFrame.Angles(0, math.pi, 0), 2.6, 2, chance(0.4))
	end
end

local function buildCorridor(map, level, y, floorName)
	local hall = folder(map, "Hall" .. floorName)
	local room = floorName == "B" and "Basement" or ("Floor " .. floorName .. " hallway")
	if floorName ~= "B" then
		roomZone(room, "Floor " .. floorName .. " hallway", CFrame.new(0, y + CEIL / 2, 0), Vector3.new(132, CEIL, 8))
		decor(hall, "Runner", Vector3.new(124, 0.06, 4.6), CFrame.new(2, y + 0.02, 0), CARPET, Enum.Material.Carpet, { CastShadow = false })
		decor(hall, "Ceiling", Vector3.new(132, 0.12, 8), CFrame.new(0, y + CEIL - 0.07, 0), CEILING, Enum.Material.Plaster, { CastShadow = false })
		for _, x in ipairs({ -55, -33, -11, 11, 33, 55 }) do
			local state = rng:NextNumber()
			local t = tubeLight(hall, room, Vector3.new(x, y + CEIL, 0), { flicker = state < 0.45, broken = state > 0.85, turn = CFrame.Angles(0, math.pi / 2, 0) })
			t:SetAttribute("StartOn", true)
		end
		-- the end window, a radiator, an extinguisher, trash
		wallLine(hall, CFrame.new(0, y, 0), Vector2.new(66.4, -4), Vector2.new(66.4, 4), 0, CEIL, 0.8, { { 2, 6, 3, 9 } }, BRICK, Enum.Material.Brick)
		windowPane(hall, CFrame.new(66.2, y + 6, 0) * CFrame.Angles(0, math.pi / 2, 0), 4, 6, level == 3 and "smashed" or "curtain")
		wallLine(hall, CFrame.new(0, y, 0), Vector2.new(-66.4, -4), Vector2.new(-66.4, 4), 0, CEIL, 0.8, { { 2.5, 5.5, 4, 9 } }, BRICK, Enum.Material.Brick)
		windowPane(hall, CFrame.new(-66.2, y + 6.5, 0) * CFrame.Angles(0, -math.pi / 2, 0), 3, 5, "boarded")
		place("Radiator", CFrame.new(65.3, y, 0) * CFrame.Angles(0, math.pi / 2, 0), hall)
		decor(hall, "Extinguisher", Vector3.new(0.9, 2, 0.9), CFrame.new(-22, y + 3.5, 3.4), Color3.fromRGB(150, 20, 20), Enum.Material.SmoothPlastic)
		place("TrashBags", CFrame.new(rng:NextNumber(10, 50), y, -2.6) * CFrame.Angles(0, rng:NextNumber(0, 6), 0), hall)
		trash(hall, Vector3.new(0, y, 0), 60, 18, 3)
		if level == 2 then
			place("Wheelchair", CFrame.new(60, y, 0) * CFrame.Angles(0, -math.pi / 2, 0), hall)
			scrawl(hall, CFrame.new(20, y + 6, 3.55), "COUNT THE DOORS", 9)
		elseif level == 3 then
			-- the doll, sitting in the middle of the hallway, facing the stairs
			place("Doll", CFrame.new(-8, y, 0.4) * CFrame.Angles(0, math.pi / 2, 0), hall)
			bloodPool(hall, Vector3.new(22, y, -1.5), 1.6)
			for i = 1, 7 do
				-- drag marks into 304
				local a = Vector3.new(22, y + 0.08, -1.5):Lerp(Vector3.new(33, y + 0.08, 3.2), i / 7)
				decor(hall, "Drag", Vector3.new(1.6, 0.05, 0.3), CFrame.lookAt(a, Vector3.new(33, y + 0.08, 3.2)) * CFrame.Angles(0, math.pi / 2, 0), BLOOD, nil, { CastShadow = false })
			end
		end
		dressHall(hall, level, y, room)
	end
end

local function buildJanitorBlock(map, y, floorName)
	local j = folder(map, "Janitor" .. floorName)
	local cf = CFrame.new(0, y, 0)
	local V2 = Vector2.new
	-- corridor wall: jammed elevator doors (x -57.5..-52.5) and the closet door (x -48.6..-44.4)
	wallLine(j, cf, V2(-66, -4), V2(-44, -4), 0, CEIL, 0.8, { { 8.5, 13.5, 0, 8.4 }, { 17.4, 21.6, 0, 7.8 } }, HALL_PAPER)
	for s = -1, 1, 2 do
		part(j, "ElevatorDoor", Vector3.new(2.3, 8.4, 0.3), CFrame.new(-55 + s * 1.45, y + 4.2, -4), Color3.fromRGB(120, 116, 104), Enum.Material.Metal)
	end
	textPlate(j, "OUT OF ORDER", Vector3.new(3, 0.9, 0.05), CFrame.new(-55, y + 5, -3.8) * CFrame.Angles(0, math.pi, 0.08), Color3.fromRGB(230, 220, 170), Color3.fromRGB(20, 20, 20), Enum.Font.PermanentMarker)
	decor(j, "FloorIndicator", Vector3.new(3, 0.7, 0.2), CFrame.new(-55, y + 9.2, -3.55), Color3.fromRGB(30, 20, 10), Enum.Material.Neon, { Color = Color3.fromRGB(60, 20, 10) })
	-- shaft walls
	wallLine(j, cf, V2(-60.25, -14), V2(-60.25, -4.4), 0, FH, 0.5, nil, CONCRETE_DARK, Enum.Material.Concrete)
	wallLine(j, cf, V2(-49.75, -14), V2(-49.75, -4.4), 0, FH, 0.5, nil, CONCRETE_DARK, Enum.Material.Concrete)
	wallLine(j, cf, V2(-60.5, -14.25), V2(-49.5, -14.25), 0, FH, 0.5, nil, CONCRETE_DARK, Enum.Material.Concrete)
	-- the closet
	local id = "Janitor " .. floorName
	roomZone(id, "Janitor's closet (" .. floorName .. ")", CFrame.new(-55, y + CEIL / 2, -24), Vector3.new(21, CEIL, 19))
	decor(j, "Ceiling", Vector3.new(22, 0.12, 30), CFrame.new(-55, y + CEIL - 0.07, -19), CEILING, Enum.Material.Plaster, { CastShadow = false })
	ceilingBulb(j, id, Vector3.new(-56, y + CEIL - 0.13, -24), { flicker = true }):SetAttribute("StartOn", false)
	lightSwitch(j, id, CFrame.new(-44.06, y + 4.3, -6.2) * CFrame.Angles(0, math.pi / 2, 0), "Closet")
	door(j, CFrame.new(-46.5, y, -4) * CFrame.Angles(0, math.pi, 0), false)
	for i = 0, 2 do
		part(j, "Shelf", Vector3.new(8, 0.25, 2), CFrame.new(-60, y + 1.5 + i * 2.6, -32.6), METAL, Enum.Material.Metal)
	end
	for s = -1, 1, 2 do
		part(j, "ShelfPost", Vector3.new(0.25, 7.4, 2), CFrame.new(-60 + s * 4, y + 3.7, -32.6), METAL_DARK, Enum.Material.Metal)
	end
	part(j, "MopBucket", Vector3.new(1.6, 1.4, 1.6), CFrame.new(-47.5, y + 0.7, -12), Color3.fromRGB(180, 150, 30), Enum.Material.Plastic)
	decor(j, "Mop", Vector3.new(0.15, 5, 0.15), CFrame.new(-47.5, y + 2.6, -12) * CFrame.Angles(0.3, 0, 0.2), WOOD, Enum.Material.Wood)
	place("Boxes", CFrame.new(-64, y, -16) * CFrame.Angles(0, 0.3, 0), j)
	puddle(j, Vector3.new(-50, y, -20), 2)
end

local function buildLobby(map)
	local lobby = folder(map, "Lobby")
	local cf = CFrame.identity
	local V2 = Vector2.new
	roomZone("Lobby", "Lobby", CFrame.new(-22, CEIL / 2, -19), Vector3.new(44, CEIL, 30))
	wallLine(lobby, cf, V2(-44, -4), V2(0, -4), 0, CEIL, 0.8, { { 4, 40, 0, 9.5 } }, HALL_PAPER)
	wallLine(lobby, cf, V2(-43.75, -4.4), V2(-43.75, -33.4), 0, CEIL, 0.5, nil, Color3.fromRGB(120, 104, 84))
	wallLine(lobby, cf, V2(-0.25, -4.4), V2(-0.25, -33.4), 0, CEIL, 0.5, nil, Color3.fromRGB(120, 104, 84))
	-- the front wall: double doors, two big windows
	wallLine(lobby, cf, V2(-44, -34), V2(0, -34), 0, CEIL, 1.2, { { 4, 10, 2.5, 9 }, { 17.9, 26.1, 0, 7.8 }, { 34, 40, 2.5, 9 } }, BRICK, Enum.Material.Brick, "OuterWall")
	windowPane(lobby, CFrame.new(-37, 5.75, -33.6) * CFrame.Angles(0, math.pi, 0), 6, 6.5, "plain")
	windowPane(lobby, CFrame.new(-7, 5.75, -33.6) * CFrame.Angles(0, math.pi, 0), 6, 6.5, "smashed")
	door(lobby, CFrame.new(-24, 0, -34), false, nil, "glass")
	door(lobby, CFrame.new(-20, 0, -34) * CFrame.Angles(0, math.pi, 0), true, nil, "glass")
	decor(lobby, "Canopy", Vector3.new(14, 0.6, 6), CFrame.new(-22, 10, -37.5), METAL_DARK, Enum.Material.Metal)
	textPlate(lobby, "BLACKWOOD APARTMENTS", Vector3.new(16, 1.8, 0.3), CFrame.new(-22, 11.4, -34.8), Color3.fromRGB(30, 20, 16), Color3.fromRGB(200, 170, 110), Enum.Font.Fondamento)
	decor(lobby, "Floor", Vector3.new(43, 0.06, 29), CFrame.new(-22, 0.02, -19), Color3.fromRGB(110, 106, 98), Enum.Material.Marble, { CastShadow = false })
	decor(lobby, "Rug", Vector3.new(12, 0.08, 8), CFrame.new(-30, 0.05, -24), Color3.fromRGB(90, 30, 30), Enum.Material.Fabric, { CastShadow = false })
	decor(lobby, "Ceiling", Vector3.new(44, 0.12, 30), CFrame.new(-22, CEIL - 0.07, -19), CEILING, Enum.Material.Plaster, { CastShadow = false })
	-- mailboxes, the front desk, a seating corner
	place("Mailboxes", CFrame.new(-42.6, 0, -14) * CFrame.Angles(0, -math.pi / 2, 0), lobby)
	part(lobby, "Desk", Vector3.new(10, 3.6, 2.4), CFrame.new(-8, 1.8, -18), WOOD_DARK, Enum.Material.Wood)
	part(lobby, "DeskSide", Vector3.new(2.4, 3.6, 7), CFrame.new(-4.2, 1.8, -22.4), WOOD_DARK, Enum.Material.Wood)
	decor(lobby, "DeskTop", Vector3.new(10.4, 0.2, 2.8), CFrame.new(-8, 3.7, -18), WOOD, Enum.Material.Wood)
	decor(lobby, "Bell", Vector3.new(0.6, 0.4, 0.6), CFrame.new(-10, 4, -18), Color3.fromRGB(150, 118, 56), Enum.Material.Metal)
	decor(lobby, "Ledger", Vector3.new(1.6, 0.15, 1.2), CFrame.new(-7, 3.88, -18) * CFrame.Angles(0, 0.3, 0), Color3.fromRGB(80, 20, 20), Enum.Material.Fabric)
	place("Chair", CFrame.new(-8, 0, -15.5) * CFrame.Angles(0, math.pi, 0), lobby)
	place("Couch", CFrame.new(-36, 0, -30.6), lobby)
	place("Armchair", CFrame.new(-27, 0, -27) * CFrame.Angles(0, math.pi * 0.7, 0), lobby)
	place("CoffeeTable", CFrame.new(-34, 0, -25.5), lobby)
	place("FloorLamp", CFrame.new(-42, 0, -31.5), lobby)
	-- a fallen chandelier
	for i = 1, 8 do
		local a = i / 8 * math.pi * 2
		decor(lobby, "Crystal", Vector3.new(0.3, 0.9, 0.3), CFrame.new(-22 + math.cos(a) * 1.6, 0.5, -16 + math.sin(a) * 1.6) * CFrame.Angles(rng:NextNumber(0, 1.5), 0, rng:NextNumber(0, 1.5)),
			Color3.fromRGB(200, 210, 220), Enum.Material.Glass, { Transparency = 0.3 })
	end
	part(lobby, "ChandelierRing", Vector3.new(0.5, 4, 4), CFrame.new(-22, 0.4, -16) * CFrame.Angles(0, 0, math.pi / 2) * CFrame.Angles(0.15, 0, 0), Color3.fromRGB(150, 118, 56), Enum.Material.Metal,
		{ Shape = Enum.PartType.Cylinder })
	decor(lobby, "Chain", Vector3.new(0.15, 6, 0.15), CFrame.new(-22, CEIL - 3, -16), METAL_DARK, Enum.Material.Metal)
	-- the notice board with missing posters
	decor(lobby, "Board", Vector3.new(0.2, 4, 7), CFrame.new(-43.4, 5.5, -26), Color3.fromRGB(120, 90, 60), Enum.Material.Cardboard)
	local posters = { "MISSING\nEMILY HART\nAGE 7", "MISSING\nDANIEL ROSS", "NOTICE\nBOILER ROOM\nOFF LIMITS", "MISSING\nTHE WARDS\nAPT 304", "HAVE YOU\nSEEN HER?" }
	for i, text in ipairs(posters) do
		textPlate(lobby, text, Vector3.new(1.4, 1.9, 0.05), CFrame.new(-43.25, 5.2 + (i % 2) * 1.3, -29 + i * 1.25) * CFrame.Angles(0, -math.pi / 2, rng:NextNumber(-0.1, 0.1)),
			Color3.fromRGB(210, 200, 170), Color3.fromRGB(30, 20, 20), Enum.Font.SpecialElite)
	end
	tubeLight(lobby, "Lobby", Vector3.new(-30, CEIL, -12), { flicker = true }):SetAttribute("StartOn", true)
	tubeLight(lobby, "Lobby", Vector3.new(-12, CEIL, -26), { broken = true }):SetAttribute("StartOn", true)
	lightSwitch(lobby, "Lobby", CFrame.new(-17, 4.3, -33.36) * CFrame.Angles(0, math.pi, 0), "Lobby")
	trash(lobby, Vector3.new(-22, 0, -20), 18, 24)
	puddle(lobby, Vector3.new(-22, 0, -31), 2.4)
	-- the grand old lobby it used to be: panelling, sconces, the landlord's portrait, a clock
	local PANEL = Color3.fromRGB(58, 40, 28)
	for _, w in ipairs({ { -43.45, 1 }, { -0.55, -1 } }) do
		decor(lobby, "Wainscot", Vector3.new(0.1, 3.6, 28.8), CFrame.new(w[1], 1.8, -19), PANEL, Enum.Material.Wood)
		decor(lobby, "ChairRail", Vector3.new(0.3, 0.3, 28.8), CFrame.new(w[1] + w[2] * 0.1, 3.7, -19), WOOD_DARK, Enum.Material.Wood)
		decor(lobby, "Crown", Vector3.new(0.5, 0.6, 28.8), CFrame.new(w[1] + w[2] * 0.2, CEIL - 0.4, -19), STONE, Enum.Material.Plaster)
		for z = -31, -7, 6 do
			decor(lobby, "PanelTrim", Vector3.new(0.14, 2.6, 4.4), CFrame.new(w[1] + w[2] * 0.06, 1.8, z), Color3.fromRGB(72, 50, 34), Enum.Material.Wood)
		end
	end
	decor(lobby, "Crown", Vector3.new(43, 0.6, 0.5), CFrame.new(-22, CEIL - 0.4, -33.2), STONE, Enum.Material.Plaster)
	for _, z in ipairs({ -7, -31 }) do
		sconce(lobby, "Lobby", CFrame.new(-43.5, 7.2, z) * CFrame.Angles(0, -math.pi / 2, 0))
	end
	for _, z in ipairs({ -9, -19.5, -28.5 }) do
		sconce(lobby, "Lobby", CFrame.new(-0.5, 7.2, z) * CFrame.Angles(0, math.pi / 2, 0))
	end
	painting(lobby, CFrame.new(-0.5, 7.1, -24) * CFrame.Angles(0, math.pi / 2, 0), 3.2, 4.2, true)
	textPlate(lobby, "HAROLD BLACKWOOD\n1921 - 1982", Vector3.new(2.6, 0.7, 0.05), CFrame.new(-0.6, 4.3, -24) * CFrame.Angles(0, math.pi / 2, 0), GOLD, Color3.fromRGB(30, 20, 10),
		Enum.Font.Fondamento)
	painting(lobby, CFrame.new(-43.5, 7.4, -19.6) * CFrame.Angles(0, -math.pi / 2, 0), 4, 2.6, false)
	part(lobby, "GrandfatherClock", Vector3.new(1.8, 7.2, 1.2), CFrame.new(-2, 3.6, -32.6), WOOD_DARK, Enum.Material.Wood)
	textPlate(lobby, "III : XIII", Vector3.new(1.3, 0.9, 0.05), CFrame.new(-2, 6, -31.96) * CFrame.Angles(0, math.pi, 0), Color3.fromRGB(220, 210, 180), Color3.fromRGB(20, 20, 20), Enum.Font.Garamond)
	decor(lobby, "Pendulum", Vector3.new(0.5, 0.5, 0.05), CFrame.new(-2, 2.6, -31.97), GOLD, Enum.Material.Metal)
	-- marble pillars either side of the doors, dead plants in brass pots
	for _, x in ipairs({ -28.5, -15.5 }) do
		part(lobby, "Pillar", Vector3.new(1.6, CEIL - 1.2, 1.6), CFrame.new(x, (CEIL - 1.2) / 2 + 0.6, -31.6), Color3.fromRGB(170, 166, 156), Enum.Material.Marble)
		decor(lobby, "PillarBase", Vector3.new(2.2, 0.6, 2.2), CFrame.new(x, 0.3, -31.6), STONE, Enum.Material.Marble)
		decor(lobby, "PillarCap", Vector3.new(2.2, 0.6, 2.2), CFrame.new(x, CEIL - 0.3, -31.6), STONE, Enum.Material.Marble)
		part(lobby, "Pot", Vector3.new(1.6, 1.6, 1.6), CFrame.new(x + (x < -22 and -2.6 or 2.6), 0.8, -32.2), GOLD, Enum.Material.Metal)
		for k = 1, 4 do
			decor(lobby, "DeadLeaf", Vector3.new(0.15, 2.6, 0.5), CFrame.new(x + (x < -22 and -2.6 or 2.6), 2.6, -32.2) * CFrame.Angles(rng:NextNumber(-0.7, 0.7), k * 1.6, rng:NextNumber(-0.7, 0.7)),
				Color3.fromRGB(70, 56, 34), Enum.Material.Grass)
		end
	end
	-- the front desk: the clue on it, a battery in the drawer
	spot("ClueSpot", CFrame.new(-6.2, 3.8, -18.3) * CFrame.Angles(0, 0.5, 0), { Spot = "Lobby_Desk" })
	spot("BatterySpot", CFrame.new(-11.8, 3.8, -18.1))
	throwable(lobby, "cup", CFrame.new(-9.2, 3.8, -17.6))
	landmark("Lobby", Vector3.new(-22, 0, -24))
	return lobby
end

local function buildLaundry(map)
	local l = folder(map, "Laundry")
	local cf = CFrame.identity
	local V2 = Vector2.new
	roomZone("Laundry", "Laundry room", CFrame.new(11, CEIL / 2, -19), Vector3.new(22, CEIL, 30))
	wallLine(l, cf, V2(0, -4), V2(22, -4), 0, CEIL, 0.8, { { 8.9, 13.1, 0, 7.8 } }, HALL_PAPER)
	wallLine(l, cf, V2(21.75, -4.4), V2(21.75, -33.4), 0, CEIL, 0.5, nil, Color3.fromRGB(140, 140, 130))
	wallLine(l, cf, V2(0, -34), V2(22, -34), 0, CEIL, 1.2, { { 3, 8, 4, 9 }, { 14, 19, 4, 9 } }, BRICK, Enum.Material.Brick, "OuterWall")
	windowPane(l, CFrame.new(5.5, 6.5, -33.6) * CFrame.Angles(0, math.pi, 0), 5, 5, "plain")
	windowPane(l, CFrame.new(16.5, 6.5, -33.6) * CFrame.Angles(0, math.pi, 0), 5, 5, "boarded")
	door(l, CFrame.new(11, 0, -4) * CFrame.Angles(0, math.pi, 0), true)
	decor(l, "Floor", Vector3.new(21, 0.06, 29), CFrame.new(11, 0.02, -19), Color3.fromRGB(140, 140, 132), Enum.Material.CeramicTiles, { CastShadow = false })
	decor(l, "Ceiling", Vector3.new(22, 0.12, 30), CFrame.new(11, CEIL - 0.07, -19), CEILING, Enum.Material.Plaster, { CastShadow = false })
	for i = 0, 3 do
		place("WashingMachine", CFrame.new(20.2, 0, -10 - i * 3.2) * CFrame.Angles(0, math.pi / 2, 0), l)
	end
	part(l, "FoldingTable", Vector3.new(3, 0.3, 9), CFrame.new(8, 3, -20), Color3.fromRGB(170, 170, 160), Enum.Material.Plastic)
	for s = -1, 1, 2 do
		decor(l, "TableLeg", Vector3.new(0.2, 3, 0.2), CFrame.new(8 + s * 1.2, 1.5, -20 - s * 4), METAL)
		decor(l, "TableLeg", Vector3.new(0.2, 3, 0.2), CFrame.new(8 - s * 1.2, 1.5, -20 - s * 4), METAL)
	end
	part(l, "Basket", Vector3.new(2, 1.4, 1.4), CFrame.new(7.6, 3.85, -22), Color3.fromRGB(200, 200, 200), Enum.Material.Plastic)
	decor(l, "Clothes", Vector3.new(1.8, 0.4, 1.2), CFrame.new(7.6, 4.6, -22), Color3.fromRGB(90, 40, 40), Enum.Material.Fabric)
	place("Chair", CFrame.new(3, 0, -27) * CFrame.Angles(0, 0.8, 0), l)
	tubeLight(l, "Laundry", Vector3.new(11, CEIL, -19), { flicker = true }):SetAttribute("StartOn", false)
	lightSwitch(l, "Laundry", CFrame.new(13.6, 4.3, -4.46), "Laundry")
	scrawl(l, CFrame.new(0.05, 6, -20) * CFrame.Angles(0, -math.pi / 2, 0) * CFrame.Angles(0, math.pi, 0), "WHO KEEPS RUNNING THEM", 9)
	puddle(l, Vector3.new(16, 0, -14), 2)
	spot("ClueSpot", CFrame.new(8.4, 3.15, -17.6) * CFrame.Angles(0, -0.4, 0), { Spot = "Laundry_Table" })
	spot("PillsSpot", CFrame.new(7.6, 3.15, -24))
	throwable(l, "bottle", CFrame.new(20.2, 4, -13.2))
end

-- The coal cellar (south-east corner of the basement): where she keeps two of the missing.
local function buildCoalCellar(b, y)
	local cf = CFrame.new(0, y, 0)
	local V2 = Vector2.new
	local COAL = Color3.fromRGB(20, 20, 22)
	roomZone("Coal cellar", "Coal cellar", CFrame.new(48, y + CEIL / 2, -24), Vector3.new(36, CEIL, 20))
	wallLine(b, cf, V2(30, -14.3), V2(30, -33.9), 0, CEIL, 0.6, nil, CONCRETE_DARK, Enum.Material.Concrete, "CellarWall")
	wallLine(b, cf, V2(29.7, -14), V2(66, -14), 0, CEIL, 0.6, { { 6.2, 10.4, 0, 7.8 } }, CONCRETE_DARK, Enum.Material.Concrete, "CellarWall")
	door(b, CFrame.new(38, y, -14) * CFrame.Angles(0, math.pi, 0), false)
	textPlate(b, "COAL", Vector3.new(2.2, 0.7, 0.05), CFrame.new(38, y + 8.6, -13.66) * CFrame.Angles(0, math.pi, 0), Color3.fromRGB(60, 56, 48), Color3.fromRGB(200, 190, 160), Enum.Font.SpecialElite)
	decor(b, "CellarFloor", Vector3.new(35.4, 0.06, 19.4), CFrame.new(48.2, y + 0.03, -24), Color3.fromRGB(38, 36, 34), Enum.Material.Slate, { CastShadow = false })
	ceilingBulb(b, "Coal cellar", Vector3.new(48, y + CEIL - 0.13, -23), { flicker = true, brightness = 0.8 }):SetAttribute("StartOn", false)
	lightSwitch(b, "Coal cellar", CFrame.new(41.6, y + 4.3, -14.36), "Coal cellar")
	-- the coal heap under the chute
	for _ = 1, 9 do
		local r = rng:NextNumber(2.5, 5.5)
		part(b, "Coal", Vector3.new(r, r * 0.7, r), CFrame.new(rng:NextNumber(58, 64.5), y + r * 0.12, rng:NextNumber(-33, -26)) * CFrame.Angles(0, rng:NextNumber(0, 6), 0),
			COAL, Enum.Material.Slate, { Shape = Enum.PartType.Ball })
	end
	for _ = 1, 30 do
		decor(b, "CoalLump", Vector3.new(0.5, 0.4, 0.5), CFrame.new(rng:NextNumber(52, 65), y + 0.2, rng:NextNumber(-33.5, -22)) * CFrame.Angles(rng:NextNumber(0, 3), rng:NextNumber(0, 3), 0),
			COAL, Enum.Material.Slate)
	end
	local a, c = Vector3.new(64.6, y + 10.6, -33.4), Vector3.new(61, y + 4.5, -30)
	decor(b, "CoalChute", Vector3.new(3, 0.25, (c - a).Magnitude), CFrame.lookAt((a + c) / 2, c), Color3.fromRGB(60, 50, 40), Enum.Material.CorrodedMetal)
	decor(b, "Shovel", Vector3.new(0.15, 5, 0.15), CFrame.new(56, y + 2.4, -33.4) * CFrame.Angles(-0.25, 0, 0.1), WOOD, Enum.Material.Wood)
	decor(b, "ShovelBlade", Vector3.new(1, 1.2, 0.1), CFrame.new(56, y + 0.6, -33.0) * CFrame.Angles(-0.25, 0, 0.1), METAL_DARK, Enum.Material.CorrodedMetal)
	-- the captives (CaptiveService ties them to chairs here), both facing the door
	local door_ = Vector3.new(38, y, -14)
	for _, c2 in ipairs({ { "Dana", Vector3.new(50, y, -27) }, { "Rosa", Vector3.new(57, y, -20.5) } }) do
		spot("CaptiveSpot", CFrame.lookAt(c2[2], door_), { Captive = c2[1] })
		for k = 1, 5 do
			local ang = k / 5 * math.pi * 2
			candle(b, c2[2] + Vector3.new(math.cos(ang) * 3.2, 0, math.sin(ang) * 3.2), k % 2 == 0)
		end
		bloodPool(b, c2[2] + Vector3.new(rng:NextNumber(-1, 1), 0, rng:NextNumber(-1, 1)), 0.9)
	end
	-- chains from the ceiling, a dirty mattress, a bucket
	for _ = 1, 6 do
		local len = rng:NextNumber(3, 7)
		decor(b, "Chain", Vector3.new(0.15, len, 0.15), CFrame.new(rng:NextNumber(42, 62), y + CEIL - len / 2, rng:NextNumber(-32, -17)), METAL_DARK, Enum.Material.Metal)
	end
	place("Mattress_Floor", CFrame.new(40, y, -30.5) * CFrame.Angles(0, 0.2, 0), b)
	part(b, "Bucket", Vector3.new(1.3, 1.4, 1.3), CFrame.new(46, y + 0.7, -32.4), Color3.fromRGB(80, 76, 68), Enum.Material.CorrodedMetal)
	-- her table: an old lamp, scraps of paper, something to read
	part(b, "CellarTable", Vector3.new(4.4, 0.25, 2.6), CFrame.new(33.6, y + 3, -26), WOOD_DARK, Enum.Material.Wood)
	for sx = -1, 1, 2 do
		for sz = -1, 1, 2 do
			decor(b, "TableLeg", Vector3.new(0.25, 3, 0.25), CFrame.new(33.6 + sx * 1.9, y + 1.5, -26 + sz * 1.05), WOOD_DARK, Enum.Material.Wood)
		end
	end
	spot("ClueSpot", CFrame.new(33.2, y + 3.13, -26.2) * CFrame.Angles(0, 0.5, 0), { Spot = "Cellar_Table" })
	candle(b, Vector3.new(35.2, y + 3.13, -25.4), true, 0.6)
	place("Chair", CFrame.new(33.6, y, -23.8) * CFrame.Angles(0, math.pi + 0.3, 0), b)
	scrawl(b, CFrame.new(30.31, y + 6, -24) * CFrame.Angles(0, -math.pi / 2, 0), "SHE NEEDS THEM FOR THE GIRL", 10)
	scrawl(b, CFrame.new(48, y + 7, -33.95) * CFrame.Angles(0, math.pi, 0), "QUIET QUIET QUIET", 9)
	puddle(b, Vector3.new(44, y, -20), 1.6)
	landmark("Coal cellar", Vector3.new(40, y, -18))
end

-- The circle on the basement floor, where the hauntings started and where Lily is laid to rest.
-- RoundService looks for the part tagged RitualCircle and lights its RitualCandle children.
local function ritualCircle(b, center)
	local circle = Instance.new("Part")
	circle.Name = "RitualCircle"
	circle.Size = Vector3.new(9, 0.1, 9)
	circle.Transparency = 1
	circle.Anchored = true
	circle.CanCollide = false
	circle.CanQuery = false
	circle.CanTouch = false
	circle.CastShadow = false
	circle.CFrame = CFrame.new(center + Vector3.new(0, 0.06, 0))
	circle.Parent = b
	CollectionService:AddTag(circle, "RitualCircle")
	for i = 1, 8 do
		local ang = i / 8 * math.pi * 2
		local pos = center + Vector3.new(math.cos(ang) * 4.9, 0, math.sin(ang) * 4.9)
		local h = 0.6 + (i % 3) * 0.3
		local wax = decor(circle, "RitualCandle", Vector3.new(0.36, h, 0.36), CFrame.new(pos + Vector3.new(0, h / 2, 0)), Color3.fromRGB(226, 216, 186), Enum.Material.SmoothPlastic)
		decor(b, "Wax", Vector3.new(0.7, 0.05, 0.7), CFrame.new(pos + Vector3.new(0, 0.03, 0)), Color3.fromRGB(200, 190, 160), Enum.Material.SmoothPlastic, { CastShadow = false })
		local flame = decor(wax, "Flame", Vector3.new(0.16, 0.34, 0.16), CFrame.new(pos + Vector3.new(0, h + 0.17, 0)), Color3.fromRGB(255, 170, 80), Enum.Material.Neon,
			{ Transparency = 1 })
		local light = Instance.new("PointLight")
		light.Color = Color3.fromRGB(255, 150, 70)
		light.Brightness = 1.1
		light.Range = 12
		light.Enabled = false
		light.Parent = flame
		CollectionService:AddTag(flame, FLICKER_TAG)
		flame:SetAttribute("FlickerSpeed", 4)
		flame:SetAttribute("FlickerStyle", "fire")
	end
	return circle
end

local function buildBasement(map)
	local b = folder(map, "Basement")
	local y = BASEMENT
	local cf = CFrame.new(0, y, 0)
	local V2 = Vector2.new
	roomZone("Basement", "Basement", CFrame.new(11, y + CEIL / 2, 0), Vector3.new(110, CEIL, 68))
	roomZone("Boiler room", "Boiler room", CFrame.new(44, y + CEIL / 2, 20), Vector3.new(44, CEIL, 28))
	decor(b, "Ceiling", Vector3.new(132, 0.12, 68), CFrame.new(0, y + CEIL - 0.07, 0), Color3.fromRGB(70, 70, 68), Enum.Material.Concrete, { CastShadow = false })
	-- the west part mirrors the floors above: stairwell enclosure and the shaft
	wallLine(b, cf, V2(-43.75, 4.4), V2(-43.75, 33.4), 0, CEIL, 0.5, nil, CONCRETE_DARK, Enum.Material.Concrete)
	wallLine(b, cf, V2(-66, -4), V2(-44, -4), 0, CEIL, 0.8, { { 8.5, 13.5, 0, 8.4 } }, CONCRETE_DARK, Enum.Material.Concrete)
	wallLine(b, cf, V2(-43.75, -4.4), V2(-43.75, -33.4), 0, CEIL, 0.5, { { 10, 14, 0, 7.8 } }, CONCRETE_DARK, Enum.Material.Concrete)
	door(b, CFrame.new(-43.75, y, -16.4) * CFrame.Angles(0, -math.pi / 2, 0), false)
	wallLine(b, cf, V2(-60.25, -14), V2(-60.25, -4.4), 0, CEIL, 0.5, nil, CONCRETE_DARK, Enum.Material.Concrete)
	wallLine(b, cf, V2(-49.75, -14), V2(-49.75, -4.4), 0, CEIL, 0.5, nil, CONCRETE_DARK, Enum.Material.Concrete)
	wallLine(b, cf, V2(-60.5, -14.25), V2(-49.5, -14.25), 0, CEIL, 0.5, nil, CONCRETE_DARK, Enum.Material.Concrete)
	-- the elevator car, stuck at the bottom with its doors half open
	part(b, "ElevatorCar", Vector3.new(9, 0.6, 9), CFrame.new(-55, y + 0.3, -9.2), Color3.fromRGB(90, 80, 60), Enum.Material.DiamondPlate)
	for s = -1, 1, 2 do
		part(b, "ElevatorDoor", Vector3.new(1.8, 8.4, 0.3), CFrame.new(-55 + s * 2.2, y + 4.2, -4), Color3.fromRGB(120, 116, 104), Enum.Material.Metal)
	end
	bloodPool(b, Vector3.new(-55, y + 0.6, -9), 1.8)
	-- columns, pipes along the ceiling
	for _, x in ipairs({ -22, 0, 22, 44 }) do
		for _, z in ipairs({ -14, 14 }) do
			part(b, "Column", Vector3.new(2, CEIL, 2), CFrame.new(x, y + CEIL / 2, z), CONCRETE, Enum.Material.Concrete)
		end
	end
	for i, z in ipairs({ -30, -26, 30 }) do
		decor(b, "Pipe", Vector3.new(110, 0.8, 0.8), CFrame.new(11, y + CEIL - 1 - i * 0.4, z), Color3.fromRGB(90, 60, 40), Enum.Material.CorrodedMetal,
			{ Shape = Enum.PartType.Cylinder })
	end
	-- the boiler room (north-east), behind a cage wall
	place("Boiler", CFrame.new(50, y, 22) * CFrame.Angles(0, math.pi, 0), b)
	place("Boiler", CFrame.new(36, y, 26) * CFrame.Angles(0, math.pi * 0.8, 0), b)
	for x = 24, 64, 2 do
		if x < 40 or x > 44 then
			decor(b, "CageBar", Vector3.new(0.12, CEIL, 0.12), CFrame.new(x, y + CEIL / 2, 8), METAL_DARK, Enum.Material.Metal)
		end
	end
	part(b, "CageWall", Vector3.new(16, CEIL, 0.3), CFrame.new(32, y + CEIL / 2, 8), METAL_DARK, nil, { Transparency = 1 })
	part(b, "CageWall", Vector3.new(22, CEIL, 0.3), CFrame.new(55, y + CEIL / 2, 8), METAL_DARK, nil, { Transparency = 1 })
	door(b, CFrame.new(42, y, 8), true)
	ceilingBulb(b, "Boiler room", Vector3.new(44, y + CEIL - 0.13, 20), { flicker = true }):SetAttribute("StartOn", false)
	lightSwitch(b, "Boiler room", CFrame.new(39.4, y + 4.3, 8.2) * CFrame.Angles(0, math.pi, 0), "Boiler room")
	-- storage cages (south), each with junk inside
	for i = 0, 3 do
		local x0 = -40 + i * 10
		for x = x0, x0 + 9, 1.5 do
			decor(b, "CageBar", Vector3.new(0.1, 8, 0.1), CFrame.new(x, y + 4, -14), METAL, Enum.Material.Metal)
		end
		part(b, "CageFront", Vector3.new(9.6, 8, 0.2), CFrame.new(x0 + 4.8, y + 4, -14), METAL, nil, { Transparency = 1 })
		decor(b, "CageTop", Vector3.new(9.6, 0.2, 0.2), CFrame.new(x0 + 4.8, y + 8, -14), METAL, Enum.Material.Metal)
		place(pick({ "Boxes", "TrashBags", "Mattress_Floor", "Boxes" }), CFrame.new(x0 + 4.8, y, -24) * CFrame.Angles(0, rng:NextNumber(0, 6.28), 0), b)
		if i < 3 then
			wallLine(b, cf, V2(x0 + 9.7, -14), V2(x0 + 9.7, -33.4), 0, 8, 0.2, nil, METAL, Enum.Material.DiamondPlate)
		end
	end
	place("Crib", CFrame.new(-6, y, -29) * CFrame.Angles(0, 0.4, 0), b)
	place("Piano", CFrame.new(10, y, -31.6), b)
	place("RockingChair", CFrame.new(16, y, -22) * CFrame.Angles(0, 2.7, 0), b)
	-- the fuse box
	local fuse = part(b, "FuseBox", Vector3.new(0.6, 3, 2.4), CFrame.new(-43.2, y + 4.5, 14), Color3.fromRGB(110, 112, 104), Enum.Material.DiamondPlate)
	local lever = part(b, "FuseLever", Vector3.new(0.3, 1.4, 0.3), CFrame.new(-42.7, y + 4.6, 14.6), Color3.fromRGB(150, 30, 20), Enum.Material.SmoothPlastic,
		{ CanCollide = false })
	lever.Parent = fuse
	local lamp = decor(b, "PowerLamp", Vector3.new(0.3, 0.3, 0.3), CFrame.new(-42.8, y + 5.6, 13.4), Color3.fromRGB(40, 255, 90), Enum.Material.Neon)
	lamp.Parent = fuse
	textPlate(b, "MAIN POWER", Vector3.new(2, 0.5, 0.05), CFrame.new(-42.88, y + 6.4, 14) * CFrame.Angles(0, -math.pi / 2, 0), Color3.fromRGB(200, 190, 60), Color3.fromRGB(20, 20, 20), Enum.Font.GothamBlack)
	CollectionService:AddTag(fuse, "FuseBox")
	-- the drawing on the floor, where the hauntings started
	local center = CFrame.new(10, y, 10)
	for i = 1, 24 do
		local a = i / 24 * math.pi * 2
		decor(b, "Chalk", Vector3.new(1.1, 0.05, 0.2), center * CFrame.Angles(0, -a, 0) * CFrame.new(4.2, 0.05, 0) * CFrame.Angles(0, math.pi / 2, 0), Color3.fromRGB(190, 186, 170), nil, { CastShadow = false })
	end
	for i = 1, 6 do
		local a = i / 6 * math.pi * 2
		decor(b, "Chalk", Vector3.new(0.2, 0.05, 8.4), center * CFrame.Angles(0, a, 0) * CFrame.new(0, 0.05, 0), Color3.fromRGB(190, 186, 170), nil, { CastShadow = false })
	end
	ritualCircle(b, center.Position)
	scrawl(b, CFrame.new(10, y + 6, 33.95), "SHE WAS HERE FIRST", 12)
	buildCoalCellar(b, y)
	-- things to find down here
	part(b, "Workbench", Vector3.new(7, 0.3, 2.6), CFrame.new(58, y + 3, 32), WOOD_DARK, Enum.Material.Wood)
	for _, sx in ipairs({ -3.2, 3.2 }) do
		decor(b, "BenchLeg", Vector3.new(0.3, 3, 2.4), CFrame.new(58 + sx, y + 1.5, 32), WOOD_DARK, Enum.Material.Wood)
	end
	spot("ClueSpot", CFrame.new(57, y + 3.15, 31.8) * CFrame.Angles(0, 0.3, 0), { Spot = "Basement_Boiler" })
	spot("AmmoSpot", CFrame.new(60.6, y + 3.15, 32))
	clueSpot("Basement_Cage", Vector3.new(-25, y + 6, -28.5))
	spotOn("BatterySpot", Vector3.new(-35, y + 6, -27))
	spot("BatterySpot", CFrame.new(-42.4, y, 16.5))
	landmark("Basement", Vector3.new(10, y, -4))
	-- water, trash, the odd working bulb
	for _ = 1, 10 do
		puddle(b, Vector3.new(rng:NextNumber(-40, 60), y, rng:NextNumber(-30, 30)), rng:NextNumber(1, 3))
	end
	trash(b, Vector3.new(10, y, 0), 50, 30)
	for i, p in ipairs({ { -22, 0 }, { 10, 0 }, { -22, -26 }, { 30, -22 }, { 0, 24 } }) do
		local glass = ceilingBulb(b, "Basement", Vector3.new(p[1], y + CEIL - 0.13, p[2]), { flicker = i % 2 == 1, broken = i == 3, brightness = 0.9 })
		glass:SetAttribute("StartOn", true)
	end
end

-- Stone trim on the brick: sills, lintels and keystones on every window, corner stones, a base
-- course, a heavy cornice, and a columned porch with lamps at the front door.
local function buildFacade(map)
	local f = folder(map, "Facade")
	local LIME = Enum.Material.Limestone
	local function window(cx, w, y0, y1, side)
		local z = side * 34.6
		decor(f, "Sill", Vector3.new(w + 1, 0.35, 0.9), CFrame.new(cx, y0 - 0.17, z + side * 0.4), STONE, LIME)
		decor(f, "Lintel", Vector3.new(w + 1.4, 0.8, 0.5), CFrame.new(cx, y1 + 0.4, z + side * 0.2), STONE, LIME)
		decor(f, "Keystone", Vector3.new(0.8, 1.1, 0.6), CFrame.new(cx, y1 + 0.5, z + side * 0.28), STONE:Lerp(Color3.new(1, 1, 1), 0.08), LIME)
	end
	for li, y in ipairs(LEVELS) do
		for i, x in ipairs(UNIT_X) do
			window(x - 7, 4, y + 3.2, y + 8.6, 1)
			window(x + 4.5, 4, y + 3.2, y + 8.6, 1)
			if li > 1 or i >= 4 then
				window(x + 7, 4, y + 3.2, y + 8.6, -1)
				window(x - 4.5, 4, y + 3.2, y + 8.6, -1)
			end
		end
	end
	window(-37, 6, 2.5, 9, -1)
	window(-7, 6, 2.5, 9, -1)
	window(5.5, 5, 4, 9, -1)
	window(16.5, 5, 4, 9, -1)
	-- base course
	for _, sp in ipairs({ { -67.5, -26.4 }, { -17.6, 67.5 } }) do
		decor(f, "BaseCourse", Vector3.new(sp[2] - sp[1], 2.2, 0.4), CFrame.new((sp[1] + sp[2]) / 2, 1.1, -34.8), STONE, LIME)
	end
	decor(f, "BaseCourse", Vector3.new(135, 2.2, 0.4), CFrame.new(0, 1.1, 34.8), STONE, LIME)
	for _, sx in ipairs({ -1, 1 }) do
		decor(f, "BaseCourse", Vector3.new(0.4, 2.2, 70), CFrame.new(sx * 67.4, 1.1, 0), STONE, LIME)
	end
	-- corner stones
	for _, sx in ipairs({ -1, 1 }) do
		for _, sz in ipairs({ -1, 1 }) do
			for k = 0, 16 do
				local yy = 3 + k * 2
				local long = k % 2 == 0
				local lx, lz = long and 2.6 or 1.6, long and 1.6 or 2.6
				decor(f, "Quoin", Vector3.new(lx, 1.1, 0.3), CFrame.new(sx * (67.5 - lx / 2), yy, sz * 34.75), STONE, LIME)
				decor(f, "Quoin", Vector3.new(0.3, 1.1, lz), CFrame.new(sx * 67.35, yy, sz * (34.6 - lz / 2)), STONE, LIME)
			end
		end
	end
	-- the cornice under the parapet
	for _, sz in ipairs({ -1, 1 }) do
		decor(f, "Cornice", Vector3.new(136.4, 1.2, 1.4), CFrame.new(0, ROOF_Y - 0.3, sz * 35.3), STONE, LIME)
		decor(f, "CorniceLip", Vector3.new(136.8, 0.4, 1.9), CFrame.new(0, ROOF_Y + 0.4, sz * 35.5), STONE, LIME)
	end
	for _, sx in ipairs({ -1, 1 }) do
		decor(f, "Cornice", Vector3.new(1.4, 1.2, 70), CFrame.new(sx * 67.9, ROOF_Y - 0.3, 0), STONE, LIME)
	end
	-- the porch: columns holding the canopy, lamps either side of the doors, the number
	for _, x in ipairs({ -28.4, -15.6 }) do
		part(f, "PorchColumn", Vector3.new(1.2, 9.4, 1.2), CFrame.new(x, 4.9, -40), Color3.fromRGB(170, 166, 156), Enum.Material.Marble)
		decor(f, "ColumnBase", Vector3.new(1.8, 0.5, 1.8), CFrame.new(x, 0.25, -40), STONE, LIME)
		decor(f, "ColumnCap", Vector3.new(1.8, 0.5, 1.8), CFrame.new(x, 9.45, -40), STONE, LIME)
	end
	for _, x in ipairs({ -27.2, -16.8 }) do
		decor(f, "LampBracket", Vector3.new(0.3, 0.3, 0.8), CFrame.new(x, 6.6, -35), METAL_DARK, Enum.Material.Metal)
		local glass = decor(f, "PorchLamp", Vector3.new(0.6, 1, 0.6), CFrame.new(x, 6.9, -35.5), Color3.fromRGB(255, 206, 140), Enum.Material.Neon)
		decor(f, "LampCap", Vector3.new(0.8, 0.2, 0.8), CFrame.new(x, 7.5, -35.5), METAL_DARK, Enum.Material.Metal)
		local l = Instance.new("PointLight")
		l.Color = BULB
		l.Brightness = 1
		l.Range = 16
		l.Shadows = true
		l.Parent = glass
		K.streetLightTag(glass)
		if x > -22 then
			CollectionService:AddTag(glass, FLICKER_TAG)
			glass:SetAttribute("FlickerSpeed", 0.5)
		end
	end
	textPlate(f, "No. 13", Vector3.new(2, 0.8, 0.1), CFrame.new(-22, 8.9, -34.7), GOLD, Color3.fromRGB(30, 20, 10), Enum.Font.Fondamento)
	decor(f, "Doormat", Vector3.new(6, 0.06, 2.4), CFrame.new(-22, 0.06, -36.2), Color3.fromRGB(60, 40, 30), Enum.Material.Fabric, { CastShadow = false })
end

local function buildShell(map)
	local shell = folder(map, "Structure")
	local stairHole = { -65.4, -44.6, 8, 33.4 }
	local shaftHole = { -60, -50, -14, -4.4 }
	-- floors
	box(shell, "BasementFloor", Vector3.new(BX0 - 1, BASEMENT - SLAB, BZ0 - 1), Vector3.new(BX1 + 1, BASEMENT, BZ1 + 1), Color3.fromRGB(70, 70, 66), Enum.Material.Concrete)
	for _, y in ipairs(LEVELS) do
		slab(shell, BX0 - 0.6, BX1 + 0.6, BZ0 - 0.6, BZ1 + 0.6, y, SLAB, { stairHole, shaftHole }, CONCRETE, Enum.Material.Concrete)
	end
	slab(shell, BX0 - 1.2, BX1 + 1.2, BZ0 - 1.2, BZ1 + 1.2, ROOF_Y, SLAB, nil, CONCRETE_DARK, Enum.Material.Concrete, "Roof")
	slab(shell, -65.4, -44.6, 8, 33.4, ROOF_Y - SLAB - 0.06, 0.12, nil, CEILING, Enum.Material.Plaster, "Ceiling", true)
	-- outer walls of the basement (underground) and the facade corners
	local zero = CFrame.identity
	local V2 = Vector2.new
	for _, e in ipairs({ { V2(BX0 - 0.6, BZ0 - 0.6), V2(BX1 + 0.6, BZ0 - 0.6) }, { V2(BX0 - 0.6, BZ1 + 0.6), V2(BX1 + 0.6, BZ1 + 0.6) },
		{ V2(BX0 - 0.6, BZ0 - 0.6), V2(BX0 - 0.6, BZ1 + 0.6) }, { V2(BX1 + 0.6, BZ0 - 0.6), V2(BX1 + 0.6, BZ1 + 0.6) } }) do
		wallLine(shell, zero * CFrame.new(0, BASEMENT, 0), e[1], e[2], 0, FH, 1.2, nil, CONCRETE_DARK, Enum.Material.Concrete, "Foundation")
	end
	-- the west and east facades (brick, full height), with the stairwell windows
	for _, y in ipairs(LEVELS) do
		local base = CFrame.new(0, y, 0)
		wallLine(shell, base, V2(-66.6, -34.6), V2(-66.6, -4), 0, FH, 1.2, { { 12, 16, 4, 9 } }, BRICK, Enum.Material.Brick, "OuterWall")
		wallLine(shell, base, V2(-66.6, 4), V2(-66.6, 34.6), 0, FH, 1.2, { { 20, 24, 3, 9 } }, BRICK, Enum.Material.Brick, "OuterWall")
		wallLine(shell, base, V2(66.6, -34.6), V2(66.6, -4), 0, FH, 1.2, nil, BRICK, Enum.Material.Brick, "OuterWall")
		wallLine(shell, base, V2(66.6, 4), V2(66.6, 34.6), 0, FH, 1.2, nil, BRICK, Enum.Material.Brick, "OuterWall")
		windowPane(shell, CFrame.new(-66.2, y + 6.5, -20.6) * CFrame.Angles(0, -math.pi / 2, 0), 4, 5, "boarded")
		windowPane(shell, CFrame.new(-66.2, y + 6, 26) * CFrame.Angles(0, -math.pi / 2, 0), 4, 6, "plain")
		-- stairwell north wall and the janitor block's south wall
		wallLine(shell, base, V2(-66, 34), V2(-44, 34), 0, FH, 1.2, nil, BRICK, Enum.Material.Brick, "OuterWall")
		wallLine(shell, base, V2(-66, -34), V2(-44, -34), 0, FH, 1.2, nil, BRICK, Enum.Material.Brick, "OuterWall")
		-- the band between floors on the outside
		if y > 0 then
			decor(shell, "Cornice", Vector3.new(134.6, 0.8, 0.8), CFrame.new(0, y - 0.4, -35.4), CONCRETE, Enum.Material.Concrete)
			decor(shell, "Cornice", Vector3.new(134.6, 0.8, 0.8), CFrame.new(0, y - 0.4, 35.4), CONCRETE, Enum.Material.Concrete)
		end
	end
	-- parapet and rooftop water tank (seen from the street)
	for _, z in ipairs({ -35, 35 }) do
		decor(shell, "Parapet", Vector3.new(135, 2.4, 1), CFrame.new(0, ROOF_Y + 1.2, z), BRICK, Enum.Material.Brick)
	end
	for _, x in ipairs({ -67, 67 }) do
		decor(shell, "Parapet", Vector3.new(1, 2.4, 71), CFrame.new(x, ROOF_Y + 1.2, 0), BRICK, Enum.Material.Brick)
	end
	decor(shell, "WaterTank", Vector3.new(9, 8, 8), CFrame.new(40, ROOF_Y + 9, 12) * CFrame.Angles(0, 0, math.pi / 2), WOOD_DARK, Enum.Material.WoodPlanks, { Shape = Enum.PartType.Cylinder })
	for s = -1, 1, 2 do
		for t = -1, 1, 2 do
			decor(shell, "TankLeg", Vector3.new(0.6, 5, 0.6), CFrame.new(40 + s * 3, ROOF_Y + 2.5, 12 + t * 3), METAL_DARK, Enum.Material.Metal)
		end
	end
	-- fire escape on the west facade
	for _, y in ipairs({ 12, 24 }) do
		part(shell, "FireEscape", Vector3.new(4, 0.3, 12), CFrame.new(-69.4, y, -20.6), METAL_DARK, Enum.Material.DiamondPlate)
		for z = -26, -15, 1.5 do
			decor(shell, "FireEscapeBar", Vector3.new(0.1, 3, 0.1), CFrame.new(-71.3, y + 1.5, z), METAL_DARK, Enum.Material.Metal)
		end
		decor(shell, "FireEscapeRail", Vector3.new(0.2, 0.2, 12), CFrame.new(-71.3, y + 3, -20.6), METAL_DARK, Enum.Material.Metal)
		local a, b = Vector3.new(-69.4, y - 12 + 0.3, -26), Vector3.new(-69.4, y, -15)
		if y > 12 then
			decor(shell, "FireEscapeLadder", Vector3.new(3, 0.3, (b - a).Magnitude), CFrame.lookAt((a + b) / 2, b), METAL_DARK, Enum.Material.DiamondPlate)
		end
	end
end

-- Outside ---------------------------------------------------------------------------------------

local function car(parent, cf, color)
	part(parent, "Car", Vector3.new(7, 2.6, 15), cf * CFrame.new(0, 2.1, 0), color, Enum.Material.Metal, { Reflectance = 0.05 })
	part(parent, "CarCabin", Vector3.new(6.4, 2.2, 7.5), cf * CFrame.new(0, 4.5, -0.5), color:Lerp(Color3.new(0, 0, 0), 0.3), Enum.Material.Metal)
	decor(parent, "Windows", Vector3.new(6.5, 1.7, 7.6), cf * CFrame.new(0, 4.6, -0.5), Color3.fromRGB(16, 20, 24), Enum.Material.Glass, { Transparency = 0.25 })
	for sx = -1, 1, 2 do
		for sz = -1, 1, 2 do
			decor(parent, "Wheel", Vector3.new(1, 2.4, 2.4), cf * CFrame.new(sx * 3.3, 1.2, sz * 4.8), Color3.fromRGB(15, 15, 15), Enum.Material.Rubber,
				{ Shape = Enum.PartType.Cylinder })
		end
	end
end

local function streetLamp(parent, position, state)
	part(parent, "LampPost", Vector3.new(0.7, 18, 0.7), CFrame.new(position + Vector3.new(0, 9, 0)), METAL_DARK, Enum.Material.Metal)
	decor(parent, "LampArm", Vector3.new(0.5, 0.5, 4), CFrame.new(position + Vector3.new(0, 18, 2)), METAL_DARK, Enum.Material.Metal)
	if state ~= "dead" then
		local head = decor(parent, "LampHead", Vector3.new(1.4, 0.5, 2), CFrame.new(position + Vector3.new(0, 17.7, 3.6)), SODIUM, Enum.Material.Neon)
		local spot = Instance.new("SpotLight")
		spot.Face = Enum.NormalId.Bottom
		spot.Color = SODIUM
		spot.Brightness = 2.4
		spot.Range = 34
		spot.Angle = 110
		spot.Shadows = true
		spot.Parent = head
		K.streetLightTag(head)
		if state == "flicker" then
			CollectionService:AddTag(head, FLICKER_TAG)
			head:SetAttribute("FlickerSpeed", 0.4)
		end
	end
end

local function deadTree(parent, position)
	local h = rng:NextNumber(14, 22)
	part(parent, "DeadTree", Vector3.new(1.3, h, 1.3), CFrame.new(position + Vector3.new(0, h / 2, 0)) * CFrame.Angles(rng:NextNumber(-0.08, 0.08), 0, rng:NextNumber(-0.08, 0.08)),
		WOOD_DARK, Enum.Material.Wood)
	for k = 1, 4 do
		decor(parent, "Branch", Vector3.new(0.45, h * 0.35, 0.45), CFrame.new(position + Vector3.new(0, h * (0.45 + k * 0.12), 0)) * CFrame.Angles(rng:NextNumber(-1, 1), rng:NextNumber(0, 6), rng:NextNumber(0.4, 1)),
			WOOD_DARK, Enum.Material.Wood)
	end
end

local VAN_CF = CFrame.new(-22, 0, -62) * CFrame.Angles(0, -math.pi / 2, 0) -- parked facing east

local function buildOutside(map)
	local out = folder(map, "Outside")
	-- ground around the building (the basement sits in the hole, the Hart house cellar in another)
	local hx0, hx1, hz0, hz1 = BX0 - 1.2, BX1 + 1.2, BZ0 - 1.2, BZ1 + 1.2
	local G0, G1, GZ0, GZ1 = -345, 345, -232, 212
	slab(out, G0, G1, GZ0, hz0, 0, 6, Town.HOLES, Color3.fromRGB(90, 90, 86), Enum.Material.Concrete, "Ground")
	slab(out, G0, G1, hz1, GZ1, 0, 6, Town.HOLES, Color3.fromRGB(40, 44, 30), Enum.Material.Ground, "Ground")
	slab(out, G0, hx0, hz0, hz1, 0, 6, Town.HOLES, Color3.fromRGB(46, 50, 34), Enum.Material.Ground, "Ground")
	slab(out, hx1, G1, hz0, hz1, 0, 6, Town.HOLES, Color3.fromRGB(46, 50, 34), Enum.Material.Ground, "Ground")
	-- the alleys either side of the building stay asphalt
	for _, sx in ipairs({ -1, 1 }) do
		decor(out, "Alley", Vector3.new(30, 0.06, 70.4), CFrame.new(sx * 82.2, 0.03, 0), Color3.fromRGB(64, 62, 58), Enum.Material.Asphalt, { CastShadow = false })
	end
	-- the street
	decor(out, "Street", Vector3.new(690, 0.1, 34), CFrame.new(0, 0.02, -64), ASPHALT, Enum.Material.Asphalt, { CastShadow = false })
	for x = -330, 330, 14 do
		decor(out, "Lane", Vector3.new(6, 0.05, 0.4), CFrame.new(x, 0.09, -64), Color3.fromRGB(170, 150, 70), Enum.Material.SmoothPlastic, { CastShadow = false })
	end
	for _, z in ipairs({ -46.5, -81.5 }) do
		part(out, "Curb", Vector3.new(690, 0.5, 1), CFrame.new(0, 0.25, z), Color3.fromRGB(120, 118, 112), Enum.Material.Concrete)
	end
	-- the team's ambulance, where the team starts (Map/Ambulance: built from parts)
	local van = Ambulance.build(out, VAN_CF)
	if van then
		local inside = decor(out, "VanGlow", Vector3.new(0.4, 0.4, 0.4), VAN_CF * CFrame.new(0, 5.5, 2), Color3.fromRGB(120, 200, 255), Enum.Material.Neon)
		local glow = Instance.new("PointLight")
		glow.Color = Color3.fromRGB(140, 200, 255)
		glow.Brightness = 1.2
		glow.Range = 14
		glow.Parent = inside
		local tail = decor(out, "VanFlood", Vector3.new(0.4, 0.4, 0.4), VAN_CF * CFrame.new(0, 7, 9.5), Color3.fromRGB(255, 240, 210), Enum.Material.Neon)
		local spot = Instance.new("SpotLight")
		spot.Face = Enum.NormalId.Back
		spot.Brightness = 2
		spot.Range = 30
		spot.Angle = 70
		spot.Color = Color3.fromRGB(255, 236, 200)
		spot.Shadows = true
		spot.Parent = tail
		K.setArea("Van")
		-- big enough to take in the spawn points behind and beside the van
		roomZone("Van", "The van", VAN_CF * CFrame.new(0, 5, 5), Vector3.new(16, 10, 28))
		K.setArea("Street")
	end
	-- the team's ammo crate at the back of the van (never runs out)
	spot("AmmoSpot", VAN_CF * CFrame.new(-3.4, 0, 12.4) * CFrame.Angles(0, math.pi, 0), { Crate = true })
	landmark("Van", (VAN_CF * CFrame.new(0, 0, 15)).Position)
	-- parked cars, lamps, bins
	car(out, CFrame.new(30, 0, -54) * CFrame.Angles(0, math.pi / 2 + 0.05, 0), pick(CAR_COLORS))
	car(out, CFrame.new(70, 0, -75) * CFrame.Angles(0, -math.pi / 2, 0), pick(CAR_COLORS))
	car(out, CFrame.new(-80, 0, -54) * CFrame.Angles(0, math.pi / 2 - 0.08, 0), pick(CAR_COLORS))
	for i, x in ipairs({ -95, -45, 5, 55, 105 }) do
		streetLamp(out, Vector3.new(x, 0, -44), (i == 3 and "flicker") or (i == 5 and "dead") or "on")
	end
	for i, x in ipairs({ -70, 30 }) do
		streetLamp(out, Vector3.new(x, 0, -84), i == 1 and "dead" or "flicker")
	end
	for _, x in ipairs({ -50, 8, 46 }) do
		place("TrashBags", CFrame.new(x, 0, -44.5) * CFrame.Angles(0, rng:NextNumber(0, 6), 0), out)
	end
	-- alleys either side with dumpsters
	for _, x in ipairs({ -78, 78 }) do
		part(out, "Dumpster", Vector3.new(6, 5, 10), CFrame.new(x, 2.5, 10) * CFrame.Angles(0, rng:NextNumber(-0.2, 0.2), 0), Color3.fromRGB(30, 60, 40), Enum.Material.CorrodedMetal)
		place("TrashBags", CFrame.new(x + 2, 0, -6), out)
	end
	-- the buildings across the street: dark facades, a couple of lit windows
	for i, x in ipairs({ -60, 0 }) do
		local h = rng:NextNumber(30, 50)
		part(out, "Building", Vector3.new(56, h, 30), CFrame.new(x, h / 2, -103), pick({ Color3.fromRGB(70, 50, 44), Color3.fromRGB(60, 60, 64), Color3.fromRGB(82, 72, 60) }),
			Enum.Material.Brick)
		for wx = -24, 24, 8 do
			for wy = 6, h - 6, 10 do
				local lit = chance(0.06)
				local w = decor(out, "FarWindow", Vector3.new(3.4, 4.4, 0.2), CFrame.new(x + wx, wy, -87.9),
					lit and Color3.fromRGB(255, 196, 120) or Color3.fromRGB(16, 18, 22), lit and Enum.Material.Neon or Enum.Material.Glass)
				if lit and chance(0.5) then
					local l = Instance.new("SurfaceLight")
					l.Face = Enum.NormalId.Back
					l.Range = 12
					l.Brightness = 0.6
					l.Color = Color3.fromRGB(255, 190, 120)
					l.Parent = w
				end
			end
		end
		if i == 2 then
			textPlate(out, "PAWN  ·  OPEN 24H", Vector3.new(18, 2, 0.4), CFrame.new(x, 12, -87.6) * CFrame.Angles(0, math.pi, 0), Color3.fromRGB(20, 10, 10),
				Color3.fromRGB(255, 50, 60), Enum.Font.GothamBlack, true)
		end
	end
	-- the back yard: dead trees, a broken fence
	for _ = 1, 14 do
		deadTree(out, Vector3.new(rng:NextNumber(-150, 150), 0, rng:NextNumber(42, 100)))
	end
	for x = -150, 150, 6 do
		if chance(0.85) then
			decor(out, "Fence", Vector3.new(5.6, rng:NextNumber(5, 7), 0.3), CFrame.new(x, 3, 104) * CFrame.Angles(rng:NextNumber(-0.15, 0.15), 0, rng:NextNumber(-0.06, 0.06)),
				WOOD_DARK, Enum.Material.WoodPlanks)
		end
	end
	-- the boundary: invisible walls, and a fence across the street ends
	for _, e in ipairs({ { Vector3.new(-342, 0, -230), Vector3.new(-340, 200, 210) }, { Vector3.new(340, 0, -230), Vector3.new(342, 200, 210) },
		{ Vector3.new(-342, 0, 208), Vector3.new(342, 200, 210) }, { Vector3.new(-342, 0, -230), Vector3.new(342, 200, -228) } }) do
		box(out, "Boundary", e[1], e[2], Color3.new(1, 1, 1), nil, { Transparency = 1, CastShadow = false })
	end
	for _, x in ipairs({ -330, 330 }) do
		part(out, "Barrier", Vector3.new(1, 4, 40), CFrame.new(x, 2, -64), Color3.fromRGB(190, 120, 40), Enum.Material.Plastic)
		decor(out, "RoadClosed", Vector3.new(0.2, 1.6, 8), CFrame.new(x + (x > 0 and -0.6 or 0.6), 4.5, -64), Color3.fromRGB(220, 220, 210), Enum.Material.SmoothPlastic)
	end
	return out
end

-- Spawn points around the van ---------------------------------------------------------------

local function buildSpawns()
	local f = Workspace:FindFirstChild("SpawnLocations")
	if f then
		f:Destroy()
	end
	f = Instance.new("Folder")
	f.Name = "SpawnLocations"
	local building = Vector3.new(-22, 0, -34)
	for i = 1, 8 do
		local marker = Instance.new("Part")
		marker.Name = SPAWN_TAG .. i
		marker.Anchored = true
		marker.CanCollide = false
		marker.CanQuery = false
		marker.CanTouch = false
		marker.CastShadow = false
		marker.Transparency = 1
		marker.Size = Vector3.new(4, 0.2, 4)
		-- behind the van's open back doors and along its side
		local local_ = (i <= 4) and Vector3.new(-6 + (i - 1) * 4, 0.2, 16) or Vector3.new(6.5, 0.2, -6 + (i - 5) * 4)
		local position = (VAN_CF * CFrame.new(local_)).Position
		marker.CFrame = CFrame.lookAt(position, Vector3.new(building.X, position.Y, building.Z))
		marker.Parent = f
		CollectionService:AddTag(marker, SPAWN_TAG)
	end
	f.Parent = Workspace
end

local function tagged(tag)
	local list = {}
	for _, inst in ipairs(CollectionService:GetTagged(tag)) do
		if inst:IsA("BasePart") and inst:IsDescendantOf(Workspace) then
			table.insert(list, inst)
		end
	end
	return list
end

-- Public -------------------------------------------------------------------------------------

function MapService.init()
	for _, name in ipairs({ "Floor", "KartPads" }) do
		local old = Workspace:FindFirstChild(name)
		if old then
			old:Destroy()
		end
	end
	local saved = Workspace:FindFirstChild("Map")
	if saved and saved:GetAttribute("MapVersion") ~= MAP_VERSION then
		-- an older layout saved in the place file: build the new one instead
		saved:Destroy()
	end
	if not Workspace:FindFirstChild("Map") then
		local map = Instance.new("Folder")
		map.Name = "Map"
		map:SetAttribute("MapVersion", MAP_VERSION)
		roomsFolder = folder(map, "Rooms")
		K.setFolders(roomsFolder, folder(map, "Spots"))
		K.setArea("Street")
		local outside = buildOutside(map)
		K.setArea("Apartments")
		buildShell(map)
		buildFacade(map)
		buildStairwell(map)
		buildBasement(map)
		-- theme per flat; 304 is the cursed one
		local themeOrder = {}
		for i = 1, 40 do
			themeOrder[i] = pick(THEMES)
		end
		local n = 0
		for level, y in ipairs(LEVELS) do
			local floorFolder = folder(map, "Floor" .. level)
			buildCorridor(floorFolder, level, y, tostring(level))
			buildJanitorBlock(floorFolder, y, tostring(level))
			for i, x in ipairs(UNIT_X) do
				-- north side
				n = n + 1
				local id = tostring(level * 100 + i)
				local theme = themeOrder[n]
				local cf = CFrame.new(x, y, CORR)
				local unit = buildUnit(floorFolder, id, cf, (id == "304") and "ritual" or theme)
				if id == "304" then
					ritualise(unit, cf)
				end
				-- south side (ground floor: the lobby and the laundry take three of them)
				local southId = tostring(level * 100 + i + 5)
				if level > 1 or i >= 4 then
					n = n + 1
					buildUnit(floorFolder, southId, CFrame.new(x, y, -CORR) * CFrame.Angles(0, math.pi, 0), themeOrder[n])
				end
			end
		end
		buildLobby(map)
		buildLaundry(map)
		landmark("Roof", Vector3.new(0, ROOF_Y, 0))
		-- the rest of the town: houses, church, cemetery, store, park, woods
		Town.build(map, outside)
		K.setArea("Apartments")
		-- landmarks are saved with the map (the dev panel teleports to them)
		local marks = folder(map, "Landmarks")
		for name, position in pairs(K.getLandmarks()) do
			local v = Instance.new("Vector3Value")
			v.Name = name
			v.Value = position
			v.Parent = marks
		end
		map.Parent = Workspace
		-- now that everything exists: drop the spots onto tables and floors, tag the haunted props
		K.resolveSpots(map)
		K.tagHauntProps(map)
	end
	roomsFolder = roomsFolder or (Workspace.Map:FindFirstChild("Rooms"))
	buildSpawns()
end

function MapService.getSpawnPoints()
	return tagged(SPAWN_TAG)
end

function MapService.getKartPads()
	return tagged(KART_PAD_TAG)
end

function MapService.getFloor()
	return nil
end

function MapService.getStructures()
	return Workspace:FindFirstChild("Map")
end

-- Only the outdoor surfaces get the wet, rain-soaked look.
function MapService.getOutdoors()
	local map = Workspace:FindFirstChild("Map")
	return map and map:FindFirstChild("Outside")
end

-- Room zones (invisible parts with attributes Room and Label).
function MapService.getRooms()
	local map = Workspace:FindFirstChild("Map")
	local rooms = map and map:FindFirstChild("Rooms")
	return rooms and rooms:GetChildren() or {}
end

-- Every zone, smallest first, so the first one that contains a point is the most specific
-- (a flat's bedroom before the whole basement, the van before Elm Street). Zones never move.
local zoneCache = nil
local function zones()
	local map = Workspace:FindFirstChild("Map")
	local rooms = map and map:FindFirstChild("Rooms")
	if not rooms then
		return {}
	end
	if zoneCache and zoneCache.folder == rooms then
		return zoneCache.list
	end
	local list = {}
	for _, zone in ipairs(rooms:GetChildren()) do
		if zone:IsA("BasePart") then
			local s = zone.Size
			table.insert(list, { zone = zone, inverse = zone.CFrame:Inverse(), half = s / 2, volume = s.X * s.Y * s.Z })
		end
	end
	table.sort(list, function(a, b)
		return a.volume < b.volume
	end)
	zoneCache = { folder = rooms, list = list }
	return list
end

-- The room containing a point, or nil.
function MapService.roomAt(position)
	for _, e in ipairs(zones()) do
		local p = e.inverse * position
		local h = e.half
		if math.abs(p.X) <= h.X and math.abs(p.Y) <= h.Y and math.abs(p.Z) <= h.Z then
			return e.zone
		end
	end
	return nil
end

-- Which part of town a point is in: Apartments, Houses, Church, Cemetery, Store, Park, Woods,
-- Street (the default) or Van.
function MapService.areaAt(position)
	local zone = MapService.roomAt(position)
	return zone and zone:GetAttribute("Area") or "Street"
end

function MapService.inVan(position)
	local zone = MapService.roomAt(position)
	return zone ~= nil and zone.Name == "Van"
end

-- Where a freed captive runs to (just behind the van's back doors).
function MapService.getVanPoint()
	return (VAN_CF * CFrame.new(0, 0, 15)).Position
end

-- Named places (dev panel teleports): Van, Lobby, Flat 304, Basement, Coal cellar, Roof,
-- the houses, Church, Cemetery, Crypt, Store, Park, Woods, ...
function MapService.getLandmark(name)
	local map = Workspace:FindFirstChild("Map")
	local marks = map and map:FindFirstChild("Landmarks")
	local v = marks and marks:FindFirstChild(tostring(name))
	return v and v.Value or nil
end

-- Outdoors, standing under a working street lamp or porch light counts as being in the light.
local streetLights = nil
local function lampList()
	if not streetLights then
		streetLights = {}
		local function add(p)
			if p:IsA("BasePart") then
				local light = p:FindFirstChildWhichIsA("Light", true)
				if light then
					local reach = math.clamp(light.Range * 0.6, 12, 22)
					table.insert(streetLights, { part = p, light = light, reach2 = reach * reach })
				end
			end
		end
		for _, p in ipairs(CollectionService:GetTagged("StreetLight")) do
			add(p)
		end
		CollectionService:GetInstanceAddedSignal("StreetLight"):Connect(add)
	end
	return streetLights
end

function MapService.nearStreetLight(position)
	for _, e in ipairs(lampList()) do
		if e.light.Enabled and e.part.Parent then
			local d = e.part.Position - position
			if d.X * d.X + d.Z * d.Z <= e.reach2 and math.abs(d.Y) < 26 then
				return true
			end
		end
	end
	return false
end

return MapService
