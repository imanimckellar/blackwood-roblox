-- ServerScriptService > Server > Map > Town
-- Everything around Blackwood Apartments (MapService builds the apartments themselves):
--
--   Elm Street runs east-west in front of the apartments (Z -82..-46), now X -330..330.
--   North side of the street (fronts at Z -30):
--     the Miller house (X -178, abandoned)   the Ash house (X -118)
--     [Blackwood Apartments X -66..66]
--     the Hart house (X 118, with a cellar)  the Blackwood house (X 178, the landlord's)
--     the park (X 222..330): swings, a merry-go-round, a fountain and a gazebo
--   South side of the street:
--     the cemetery (X -300..-190) with the crypt, St. Agatha's church (X -175..-135),
--     two dead shop fronts, Joe's Market (X 70..110), a field and an abandoned police car
--   Behind everything (Z 110..205): the woods.
--
-- Area names (room zone attribute "Area", used by the ghosts): Houses, Church, Cemetery,
-- Store, Park, Street, Woods. Spots for clues, captives and pickups are tagged here too.

local CollectionService = game:GetService("CollectionService")

local K = require(script.Parent:WaitForChild("MapKit"))

local part, decor, box, folder, pick, chance = K.part, K.decor, K.box, K.folder, K.pick, K.chance
local wallLine, slab, textPlate, scrawl = K.wallLine, K.slab, K.textPlate, K.scrawl
local bloodPool, puddle, trash, place = K.bloodPool, K.puddle, K.trash, K.place
local roomZone, ceilingBulb, tubeLight, lightSwitch, door, windowPane = K.roomZone, K.ceilingBulb, K.tubeLight, K.lightSwitch, K.door, K.windowPane
local spot, spotOn, clueSpot, landmark, throwable = K.spot, K.spotOn, K.clueSpot, K.landmark, K.throwable

local C = K.C
local rng = K.rng
local FH, SLAB, CEIL = K.FH, K.SLAB, K.CEIL
local V2 = Vector2.new
local FLICKER_TAG = K.FLICKER_TAG

local GRASS = Color3.fromRGB(42, 48, 30)
local DEAD_GRASS = Color3.fromRGB(70, 64, 40)
local DIRT = Color3.fromRGB(56, 44, 32)
local STONE = Color3.fromRGB(112, 110, 104)
local STONE_DARK = Color3.fromRGB(70, 70, 68)
local MARBLE = Color3.fromRGB(176, 174, 166)
local IRON = Color3.fromRGB(24, 24, 26)
local WHITE_TRIM = Color3.fromRGB(196, 190, 176)
local GOLD = Color3.fromRGB(150, 118, 56)
local CANDLE = Color3.fromRGB(226, 216, 186)
local FLAME = Color3.fromRGB(255, 170, 80)

local Town = {}

-- The Hart house cellar needs a hole in the ground (MapService leaves it out of the ground slab).
Town.HOLES = { { 100, 136, -18, 4 } }

-- Small builders ----------------------------------------------------------------------------------------------

local function lawn(parent, x0, x1, z0, z1, color)
	return decor(parent, "Grass", Vector3.new(math.abs(x1 - x0), 0.1, math.abs(z1 - z0)), CFrame.new((x0 + x1) / 2, 0.03, (z0 + z1) / 2), color or GRASS, Enum.Material.Grass,
		{ CastShadow = false })
end

local function deadTree(parent, position, scale)
	scale = scale or 1
	local h = rng:NextNumber(14, 24) * scale
	part(parent, "DeadTree", Vector3.new(1.3 * scale, h, 1.3 * scale), CFrame.new(position + Vector3.new(0, h / 2, 0)) * CFrame.Angles(rng:NextNumber(-0.08, 0.08), 0, rng:NextNumber(-0.08, 0.08)),
		C.WOOD_DARK, Enum.Material.Wood)
	for k = 1, 4 do
		decor(parent, "Branch", Vector3.new(0.45 * scale, h * 0.35, 0.45 * scale), CFrame.new(position + Vector3.new(0, h * (0.45 + k * 0.12), 0)) * CFrame.Angles(rng:NextNumber(-1, 1), rng:NextNumber(0, 6), rng:NextNumber(0.4, 1)),
			C.WOOD_DARK, Enum.Material.Wood)
	end
end

local function pine(parent, position)
	local h = rng:NextNumber(26, 40)
	part(parent, "PineTrunk", Vector3.new(1.2, h, 1.2), CFrame.new(position + Vector3.new(0, h / 2, 0)), Color3.fromRGB(46, 34, 26), Enum.Material.Wood)
	for i = 0, 3 do
		local w = (4 - i) * 2.6
		decor(parent, "PineNeedles", Vector3.new(w, 4.5, w), CFrame.new(position + Vector3.new(0, h * 0.35 + i * h * 0.17, 0)) * CFrame.Angles(0, rng:NextNumber(0, 6), 0),
			Color3.fromRGB(18, 30, 20), Enum.Material.Grass, { Shape = Enum.PartType.Ball })
	end
end

local function rock(parent, position, size)
	part(parent, "Rock", Vector3.new(size, size * 0.6, size * rng:NextNumber(0.7, 1.2)), CFrame.new(position + Vector3.new(0, size * 0.2, 0)) * CFrame.Angles(rng:NextNumber(-0.3, 0.3), rng:NextNumber(0, 6), rng:NextNumber(-0.3, 0.3)),
		STONE_DARK, Enum.Material.Slate)
end

-- An iron fence from a to b (Vector3s on the ground), with spikes. Solid to walk into.
local function ironFence(parent, a, b, height, gap)
	height = height or 6
	local delta = b - a
	local length = delta.Magnitude
	if length < 0.5 then
		return
	end
	local mid = (a + b) / 2
	local cf = CFrame.lookAt(mid, b)
	part(parent, "FenceBarrier", Vector3.new(0.3, height, length), cf * CFrame.new(0, height / 2, 0), IRON, nil, { Transparency = 1, CastShadow = false })
	decor(parent, "FenceRail", Vector3.new(0.18, 0.18, length), cf * CFrame.new(0, height - 0.6, 0), IRON, Enum.Material.Metal)
	decor(parent, "FenceRail", Vector3.new(0.18, 0.18, length), cf * CFrame.new(0, 0.8, 0), IRON, Enum.Material.Metal)
	local n = math.floor(length / (gap or 1.4))
	for i = 0, n do
		local p = a + delta * (i / math.max(1, n))
		local lean = chance(0.08) and rng:NextNumber(-0.25, 0.25) or 0
		decor(parent, "FenceBar", Vector3.new(0.12, height, 0.12), CFrame.new(p + Vector3.new(0, height / 2, 0)) * CFrame.Angles(lean, 0, lean), IRON, Enum.Material.Metal)
	end
end

local function picketFence(parent, a, b)
	local delta = b - a
	local length = delta.Magnitude
	local mid = (a + b) / 2
	local cf = CFrame.lookAt(mid, b)
	part(parent, "FenceBarrier", Vector3.new(0.3, 3.4, length), cf * CFrame.new(0, 1.7, 0), WHITE_TRIM, nil, { Transparency = 1, CastShadow = false })
	decor(parent, "FenceRail", Vector3.new(0.15, 0.3, length), cf * CFrame.new(0, 2.4, 0), Color3.fromRGB(170, 164, 150), Enum.Material.Wood)
	for i = 0, math.floor(length / 0.9) do
		if chance(0.92) then
			local p = a + delta * (i / math.max(1, math.floor(length / 0.9)))
			decor(parent, "Picket", Vector3.new(0.5, 3.4, 0.12), CFrame.lookAt(p, p + delta) * CFrame.new(0, 1.7, 0) * CFrame.Angles(rng:NextNumber(-0.06, 0.06), math.pi / 2, 0),
				Color3.fromRGB(176, 170, 156):Lerp(Color3.fromRGB(110, 100, 86), rng:NextNumber(0, 0.6)), Enum.Material.Wood)
		end
	end
end

local function streetLamp(parent, position, state, armDirection)
	armDirection = armDirection or Vector3.new(0, 0, 1)
	part(parent, "LampPost", Vector3.new(0.7, 18, 0.7), CFrame.new(position + Vector3.new(0, 9, 0)), C.METAL_DARK, Enum.Material.Metal)
	decor(parent, "LampArm", Vector3.new(0.5, 0.5, 4), CFrame.lookAt(position + Vector3.new(0, 18, 0) + armDirection * 2, position + Vector3.new(0, 18, 0) + armDirection * 4), C.METAL_DARK, Enum.Material.Metal)
	if state ~= "dead" then
		local head = decor(parent, "LampHead", Vector3.new(1.4, 0.5, 2), CFrame.lookAt(position + Vector3.new(0, 17.7, 0) + armDirection * 3.6, position + Vector3.new(0, 17.7, 0) + armDirection * 5),
			C.SODIUM, Enum.Material.Neon)
		local spotLight = Instance.new("SpotLight")
		spotLight.Face = Enum.NormalId.Bottom
		spotLight.Color = C.SODIUM
		spotLight.Brightness = 2.4
		spotLight.Range = 34
		spotLight.Angle = 110
		spotLight.Shadows = true
		spotLight.Parent = head
		K.streetLightTag(head)
		if state == "flicker" then
			CollectionService:AddTag(head, FLICKER_TAG)
			head:SetAttribute("FlickerSpeed", 0.4)
		end
	end
end

-- An old park / churchyard lantern on a post.
local function lantern(parent, position, state, color)
	part(parent, "LanternPost", Vector3.new(0.5, 9, 0.5), CFrame.new(position + Vector3.new(0, 4.5, 0)), IRON, Enum.Material.Metal)
	decor(parent, "LanternCap", Vector3.new(1.6, 0.4, 1.6), CFrame.new(position + Vector3.new(0, 10.6, 0)), IRON, Enum.Material.Metal)
	local glass = decor(parent, "Lantern", Vector3.new(1.1, 1.5, 1.1), CFrame.new(position + Vector3.new(0, 9.7, 0)),
		state == "dead" and Color3.fromRGB(40, 40, 38) or (color or Color3.fromRGB(255, 200, 130)), state == "dead" and Enum.Material.Glass or Enum.Material.Neon)
	if state ~= "dead" then
		local l = Instance.new("PointLight")
		l.Color = color or Color3.fromRGB(255, 190, 120)
		l.Brightness = 1.3
		l.Range = 22
		l.Shadows = true
		l.Parent = glass
		K.streetLightTag(glass)
		if state == "flicker" then
			CollectionService:AddTag(glass, FLICKER_TAG)
			glass:SetAttribute("FlickerSpeed", 0.7)
		end
	end
	return glass
end

local function bench(parent, cf)
	part(parent, "BenchSeat", Vector3.new(6, 0.3, 1.8), cf * CFrame.new(0, 1.8, 0), C.WOOD, Enum.Material.WoodPlanks)
	decor(parent, "BenchBack", Vector3.new(6, 1.6, 0.25), cf * CFrame.new(0, 3, 0.85) * CFrame.Angles(-0.15, 0, 0), C.WOOD, Enum.Material.WoodPlanks)
	for s = -1, 1, 2 do
		decor(parent, "BenchLeg", Vector3.new(0.3, 1.8, 1.6), cf * CFrame.new(s * 2.6, 0.9, 0), IRON, Enum.Material.Metal)
	end
end

local function candle(parent, position, lit, height)
	height = height or rng:NextNumber(0.5, 1.2)
	local c = decor(parent, "Candle", Vector3.new(0.3, height, 0.3), CFrame.new(position + Vector3.new(0, height / 2, 0)), CANDLE, Enum.Material.SmoothPlastic)
	if lit then
		local flame = decor(parent, "Flame", Vector3.new(0.14, 0.3, 0.14), CFrame.new(position + Vector3.new(0, height + 0.15, 0)), FLAME, Enum.Material.Neon)
		local l = Instance.new("PointLight")
		l.Color = Color3.fromRGB(255, 150, 70)
		l.Brightness = 0.8
		l.Range = 9
		l.Parent = flame
		CollectionService:AddTag(flame, FLICKER_TAG)
		flame:SetAttribute("FlickerSpeed", 4)
		flame:SetAttribute("FlickerStyle", "fire")
	end
	return c
end

-- A straight flight of steps from `start` (bottom) going `direction` (flat unit vector).
local function stairs(parent, start, direction, rise, run, width, color, material)
	local steps = math.max(4, math.floor(rise / 0.75 + 0.5))
	local stepRise = rise / steps
	local stepRun = run / steps
	local side = Vector3.new(direction.Z, 0, -direction.X)
	for i = 1, steps do
		local along = start + direction * (stepRun * (i - 0.5))
		local center = along + Vector3.new(0, stepRise * i - 0.4, 0)
		part(parent, "Step", Vector3.new(width, 0.8, stepRun + 0.05), CFrame.fromMatrix(center, side, Vector3.yAxis), color or C.WOOD, material or Enum.Material.Wood)
	end
end

local function railing(parent, from, to, height, color)
	local delta = to - from
	local mid = (from + to) / 2
	decor(parent, "Rail", Vector3.new(0.3, 0.3, delta.Magnitude), CFrame.lookAt(mid, to) * CFrame.new(0, height, 0), color or C.WOOD_DARK, Enum.Material.Wood)
	part(parent, "RailBarrier", Vector3.new(0.3, height, delta.Magnitude), CFrame.lookAt(mid, to) * CFrame.new(0, height / 2, 0), C.WOOD_DARK, nil, { Transparency = 1 })
	local n = math.max(1, math.floor(delta.Magnitude / 1.1))
	for i = 0, n do
		local p = from + delta * (i / n)
		decor(parent, "Baluster", Vector3.new(0.18, height, 0.18), CFrame.new(p + Vector3.new(0, height / 2, 0)), color or C.WOOD_DARK, Enum.Material.Wood)
	end
end

-- A gable roof over a rectangle: ridge along local Z at u = 0. cf = floor centre-front corner frame.
local function gableRoof(parent, cf, halfWidth, depth, baseY, rise, color, material, endColor, endMaterial)
	local over = 1.2
	local hw = halfWidth + over
	local length = math.sqrt(hw * hw + rise * rise)
	local angle = math.atan2(rise, hw)
	for s = -1, 1, 2 do
		part(parent, "Roof", Vector3.new(length + 0.4, 0.6, depth + over * 2), cf * CFrame.new(s * hw / 2, baseY + rise / 2 + 0.3, depth / 2) * CFrame.Angles(0, 0, -s * angle), color, material or Enum.Material.Slate)
	end
	decor(parent, "Ridge", Vector3.new(0.8, 0.8, depth + over * 2), cf * CFrame.new(0, baseY + rise + 0.5, depth / 2), color:Lerp(Color3.new(0, 0, 0), 0.3), material or Enum.Material.Slate)
	for _, v in ipairs({ 0, depth }) do
		for s = -1, 1, 2 do
			local w = Instance.new("WedgePart")
			w.Name = "Gable"
			w.Anchored = true
			w.Size = Vector3.new(0.8, rise, halfWidth)
			w.CFrame = cf * CFrame.new(s * halfWidth / 2, baseY + rise / 2, v) * CFrame.Angles(0, -s * math.pi / 2, 0)
			w.Color = endColor or color
			w.Material = endMaterial or Enum.Material.WoodPlanks
			w.TopSurface = Enum.SurfaceType.Smooth
			w.BottomSurface = Enum.SurfaceType.Smooth
			w.Parent = parent
		end
	end
end

-- A picture on a wall. cf: on the wall surface, LookVector into the room.
local PAINTINGS = {
	Color3.fromRGB(60, 50, 40), Color3.fromRGB(40, 50, 60), Color3.fromRGB(70, 40, 40), Color3.fromRGB(46, 56, 40), Color3.fromRGB(30, 28, 26),
}
local function painting(parent, cf, w, h, portrait)
	decor(parent, "Frame", Vector3.new(w + 0.5, h + 0.5, 0.15), cf * CFrame.new(0, 0, -0.08), GOLD, Enum.Material.Metal)
	local canvas = decor(parent, "Canvas", Vector3.new(w, h, 0.05), cf * CFrame.new(0, 0, -0.18), pick(PAINTINGS), Enum.Material.Fabric)
	if portrait then
		-- a dark figure; the eyes catch your light
		decor(parent, "Portrait", Vector3.new(w * 0.45, h * 0.6, 0.04), cf * CFrame.new(0, -h * 0.05, -0.22), Color3.fromRGB(20, 18, 16), Enum.Material.Fabric)
		decor(parent, "PortraitFace", Vector3.new(w * 0.28, w * 0.34, 0.04), cf * CFrame.new(0, h * 0.18, -0.24), Color3.fromRGB(150, 130, 110), Enum.Material.SmoothPlastic)
		for s = -1, 1, 2 do
			decor(parent, "PortraitEye", Vector3.new(0.08, 0.06, 0.03), cf * CFrame.new(s * w * 0.06, h * 0.22, -0.27), Color3.fromRGB(240, 236, 220), Enum.Material.Neon)
		end
	end
	return canvas
end

-- A wall lamp that belongs to a room (its switch and the fuse box turn it on and off).
local function sconce(parent, room, cf)
	decor(parent, "SconcePlate", Vector3.new(0.5, 0.8, 0.12), cf * CFrame.new(0, 0, -0.06), GOLD, Enum.Material.Metal)
	decor(parent, "SconceArm", Vector3.new(0.12, 0.12, 0.7), cf * CFrame.new(0, -0.1, -0.4), GOLD, Enum.Material.Metal)
	local shade = decor(parent, "SconceShade", Vector3.new(0.7, 0.6, 0.7), cf * CFrame.new(0, 0.2, -0.75), Color3.fromRGB(255, 214, 160), Enum.Material.Neon)
	local l = Instance.new("PointLight")
	l.Color = C.BULB
	l.Brightness = 0.7
	l.Range = 12
	l.Shadows = false
	l.Parent = shade
	shade:SetAttribute("Room", room)
	shade:SetAttribute("LitColor", Color3.fromRGB(255, 214, 160))
	CollectionService:AddTag(shade, "RoomLight")
	return shade
end

local function chandelier(parent, room, ceiling, size, flicker)
	size = size or 1
	local glass = ceilingBulb(parent, room, ceiling, { flicker = flicker, brightness = 1.4, range = 28 })
	local hub = ceiling - Vector3.new(0, 3.2, 0)
	decor(parent, "ChandelierRing", Vector3.new(0.3, 3 * size, 3 * size), CFrame.new(hub) * CFrame.Angles(0, 0, math.pi / 2), GOLD, Enum.Material.Metal, { Shape = Enum.PartType.Cylinder })
	for i = 1, 8 do
		local a = i / 8 * math.pi * 2
		decor(parent, "Crystal", Vector3.new(0.18, 0.7, 0.18), CFrame.new(hub + Vector3.new(math.cos(a) * 1.4 * size, -0.5, math.sin(a) * 1.4 * size)), Color3.fromRGB(220, 226, 236), Enum.Material.Glass,
			{ Transparency = 0.25 })
		if i % 2 == 0 then
			decor(parent, "ChandelierCandle", Vector3.new(0.2, 0.5, 0.2), CFrame.new(hub + Vector3.new(math.cos(a) * 1.5 * size, 0.4, math.sin(a) * 1.5 * size)), CANDLE)
		end
	end
	return glass
end

local function zone(cf, id, label, u0, u1, v0, v1, y, height, outdoor)
	return roomZone(id, label, cf * CFrame.new((u0 + u1) / 2, y + height / 2, (v0 + v1) / 2), Vector3.new(u1 - u0, height, v1 - v0), outdoor)
end

-- Houses --------------------------------------------------------------------------------------------------------
--
-- Local frame: u across (-18..18), v from the front wall (0) to the back wall (34). The front
-- faces the street (-Z). Ground floor: hall (u -4..4) with the stairs, living room and den
-- (west), dining room and kitchen (east). Upper floor: landing, two bedrooms, a bathroom and a
-- small third bedroom. The Hart house also has a cellar under its back half.

local HOUSES = {
	{ name = "Miller", number = "9", x = -178, style = "abandoned", siding = Color3.fromRGB(88, 98, 82), trim = Color3.fromRGB(150, 146, 130), roof = Color3.fromRGB(40, 38, 36), porch = "dead" },
	{ name = "Ash", number = "11", x = -118, style = "lived", siding = Color3.fromRGB(132, 112, 90), trim = WHITE_TRIM, roof = Color3.fromRGB(56, 40, 34), porch = "on" },
	{ name = "Hart", number = "14", x = 118, style = "hart", siding = Color3.fromRGB(112, 126, 136), trim = WHITE_TRIM, roof = Color3.fromRGB(44, 46, 52), porch = "flicker", cellar = true },
	{ name = "Blackwood", number = "16", x = 178, style = "grand", siding = Color3.fromRGB(78, 42, 36), trim = Color3.fromRGB(170, 160, 140), roof = Color3.fromRGB(30, 30, 34), porch = "on" },
}

local function house(parent, out, def)
	local h = folder(parent, def.name .. "House")
	local cf = CFrame.new(def.x, 0, -30)
	local function P(u, y, v)
		return cf * CFrame.new(u, y, v)
	end
	local function face(u, v, angle, y)
		return cf * CFrame.new(u, y or 0, v) * CFrame.Angles(0, angle or 0, 0)
	end
	local name = def.name
	local abandoned = def.style == "abandoned"
	local grand = def.style == "grand"
	local hart = def.style == "hart"
	local sidingMat = grand and Enum.Material.Brick or Enum.Material.WoodPlanks
	local paper = pick(K.WALLPAPERS)
	local paper2 = pick(K.WALLPAPERS)
	local label = "The " .. name .. " house"
	local function winStyle()
		if abandoned then
			return pick({ "boarded", "smashed", "boarded", "plain" })
		end
		return pick({ "curtain", "curtain", "plain", grand and "curtain" or "boarded" })
	end
	K.setArea("Houses")
	K.setHome(name) -- this house's ghosts live here (GhostConfig homes)

	-- outer walls (siding outside, wallpaper inside) with windows, both floors
	local walls = {
		{ a = V2(-18, 0), b = V2(18, 0), inward = V2(0, 1), turn = math.pi,
			gaps = { { { 4, 10, 3, 8.6 }, { 15.9, 20.1, 0, 7.8 }, { 26, 32, 3, 8.6 } }, { { 4, 10, 3, 8.6 }, { 15, 21, 3, 8.6 }, { 26, 32, 3, 8.6 } } } },
		{ a = V2(-18, 34), b = V2(18, 34), inward = V2(0, -1), turn = 0,
			gaps = { { { 4, 9, 3.5, 8.6 }, { 15.9, 20.1, 0, 7.8 }, { 27, 32, 3.5, 8.6 } }, { { 5, 8, 5, 8.6 }, { 27, 32, 3.5, 8.6 } } } },
		{ a = V2(-18, 0), b = V2(-18, 34), inward = V2(1, 0), turn = -math.pi / 2,
			gaps = { { { 6, 10, 3, 8.6 }, { 24, 28, 3.5, 8.6 } }, { { 6, 11, 3, 8.6 }, { 26, 29, 5, 8.6 } } } },
		{ a = V2(18, 0), b = V2(18, 34), inward = V2(-1, 0), turn = math.pi / 2,
			gaps = { { { 5, 10, 3, 8.6 }, { 22, 26, 3.5, 8.6 } }, { { 6, 11, 3, 8.6 }, { 24, 29, 3.5, 8.6 } } } },
	}
	for level, y in ipairs({ 0, FH }) do
		local base = cf * CFrame.new(0, y, 0)
		for _, w in ipairs(walls) do
			local gaps = w.gaps[level]
			local copy = {}
			local inner = {}
			for i, g in ipairs(gaps) do
				copy[i] = { g[1], g[2], g[3], g[4] }
				inner[i] = { g[1] - 0.4, g[2] - 0.4, g[3], g[4] }
			end
			wallLine(h, base, w.a, w.b, 0, FH, 0.8, copy, def.siding, sidingMat, "OuterWall")
			local dir = (w.b - w.a).Unit
			wallLine(h, base, w.a + dir * 0.4 + w.inward * 0.5, w.b - dir * 0.4 + w.inward * 0.5, 0, CEIL, 0.2, inner, level == 1 and paper or paper2, Enum.Material.Plaster, "InnerWall")
			for _, g in ipairs(gaps) do
				local isDoor = g[3] == 0
				if not isDoor then
					local s = (g[1] + g[2]) / 2
					local p = w.a + dir * s
					local style = winStyle()
					windowPane(h, cf * CFrame.new(p.X, y + (g[3] + g[4]) / 2, p.Y) * CFrame.Angles(0, w.turn, 0), g[2] - g[1], g[4] - g[3], style)
					-- shutters and a sill outside
					local outward = -w.inward
					local o = p + outward * 0.55
					for side = -1, 1, 2 do
						local sp = o + dir * side * ((g[2] - g[1]) / 2 + 0.7)
						decor(h, "Shutter", Vector3.new(1.2, g[4] - g[3] + 0.4, 0.15), cf * CFrame.new(sp.X, y + (g[3] + g[4]) / 2, sp.Y) * CFrame.Angles(0, w.turn, 0) * CFrame.Angles(0, 0, (abandoned and chance(0.3)) and 0.3 or 0),
							def.trim:Lerp(Color3.new(0, 0, 0), 0.45), Enum.Material.WoodPlanks)
					end
					decor(h, "OuterSill", Vector3.new(g[2] - g[1] + 0.8, 0.3, 0.7), cf * CFrame.new(o.X, y + g[3] - 0.15, o.Y) * CFrame.Angles(0, w.turn, 0), def.trim, Enum.Material.Wood)
					decor(h, "Lintel", Vector3.new(g[2] - g[1] + 0.8, 0.45, 0.5), cf * CFrame.new(o.X, y + g[4] + 0.25, o.Y) * CFrame.Angles(0, w.turn, 0), def.trim, Enum.Material.Wood)
				end
			end
		end
		-- corner boards and the band between floors
		for _, c in ipairs({ V2(-18.45, -0.45), V2(18.45, -0.45), V2(-18.45, 34.45), V2(18.45, 34.45) }) do
			decor(h, "CornerBoard", Vector3.new(0.6, FH, 0.6), cf * CFrame.new(c.X, y + FH / 2, c.Y), def.trim, Enum.Material.Wood)
		end
	end
	decor(h, "Band", Vector3.new(37.6, 0.6, 0.3), P(0, FH, -0.55), def.trim, Enum.Material.Wood)
	decor(h, "Band", Vector3.new(37.6, 0.6, 0.3), P(0, FH, 34.55), def.trim, Enum.Material.Wood)

	-- floors, ceilings, the roof
	local x0, x1, z0, z1 = def.x - 18.4, def.x + 18.4, -30.4, 4.4
	local stairHole = { def.x - 4, def.x, -17, -1 }
	slab(h, x0, x1, z0, z1, FH, SLAB, { stairHole }, C.CONCRETE, Enum.Material.Concrete, "Floor")
	slab(h, x0 + 0.5, x1 - 0.5, z0 + 0.5, z1 - 0.5, FH - SLAB, 0.12, { stairHole }, C.CEILING, Enum.Material.Plaster, "Ceiling", true)
	slab(h, x0, x1, z0, z1, FH * 2, SLAB, nil, C.CONCRETE_DARK, Enum.Material.Concrete, "Attic")
	slab(h, x0 + 0.5, x1 - 0.5, z0 + 0.5, z1 - 0.5, FH * 2 - SLAB, 0.12, nil, C.CEILING, Enum.Material.Plaster, "Ceiling", true)
	gableRoof(h, cf, 18, 34, FH * 2, 9, def.roof, Enum.Material.Slate, def.siding, sidingMat)
	part(h, "Chimney", Vector3.new(3, 14, 3.6), P(-19.4, FH * 2 + 3, 13), grand and def.siding or C.BRICK, Enum.Material.Brick)
	decor(h, "ChimneyBase", Vector3.new(2.4, FH * 2 - 2, 3.4), P(-19.2, FH - 1, 13), grand and def.siding or C.BRICK, Enum.Material.Brick)
	if def.cellar then
		slab(h, def.x - 18, def.x + 18, -18, 4, 0, SLAB, { { def.x + 13.8, def.x + 17.4, -11.5, 2.5 } }, C.CONCRETE, Enum.Material.Concrete, "GroundFloor")
	end
	local function cover(u0, u1, v0, v1, y, color, material)
		decor(h, "FloorCover", Vector3.new(u1 - u0, 0.06, v1 - v0), P((u0 + u1) / 2, y + 0.03, (v0 + v1) / 2), color, material, { CastShadow = false })
	end
	local woodFloor = abandoned and Color3.fromRGB(70, 56, 44) or C.WOOD_FLOOR
	cover(-17.4, -4.25, 0.6, 33.4, 0, woodFloor, Enum.Material.WoodPlanks)
	cover(-4, 4, 0.6, 33.4, 0, woodFloor, Enum.Material.WoodPlanks)
	cover(4.25, 17.4, 0.6, 15.75, 0, woodFloor, Enum.Material.WoodPlanks)
	if def.cellar then
		cover(4.25, 13.25, 16.25, 33.4, 0, C.TILE, Enum.Material.CeramicTiles)
	else
		cover(4.25, 17.4, 16.25, 33.4, 0, C.TILE, Enum.Material.CeramicTiles)
	end
	cover(-17.4, -4.25, 0.6, 19.75, FH, grand and C.CARPET or Color3.fromRGB(96, 84, 70), Enum.Material.Carpet)
	cover(-17.4, -4.25, 20.25, 33.4, FH, C.TILE, Enum.Material.CeramicTiles)
	cover(4.25, 17.4, 0.6, 17.75, FH, woodFloor, Enum.Material.WoodPlanks)
	cover(4.25, 17.4, 18.25, 33.4, FH, Color3.fromRGB(110, 96, 110), Enum.Material.Carpet)
	cover(0, 4, 13, 29, FH, woodFloor, Enum.Material.WoodPlanks)
	cover(-4, 4, 0.6, 13, FH, woodFloor, Enum.Material.WoodPlanks)
	cover(-4, 4, 29, 33.4, FH, woodFloor, Enum.Material.WoodPlanks)

	-- inside walls: the hall, room dividers
	local ground = cf
	local upper = cf * CFrame.new(0, FH, 0)
	wallLine(h, ground, V2(-4, 0.4), V2(-4, 33.6), 0, CEIL, 0.5, { { 7.6, 11.8, 0, 7.8 }, { 29.2, 33.2, 0, 7.8 } }, paper)
	wallLine(h, ground, V2(4, 0.4), V2(4, 33.6), 0, CEIL, 0.5, { { 5.6, 9.8, 0, 7.8 }, { 21.6, 25.8, 0, 7.8 } }, paper2)
	wallLine(h, ground, V2(-17.6, 18), V2(-4.25, 18), 0, CEIL, 0.5, { { 9, 13, 0, 8.6 } }, paper)
	wallLine(h, ground, V2(4.25, 16), V2(17.6, 16), 0, CEIL, 0.5, { { 4.75, 9.75, 0, 8.6 } }, paper2)
	wallLine(h, upper, V2(-4, 0.4), V2(-4, 33.6), 0, CEIL, 0.5, { { 3.6, 7.8, 0, 7.8 }, { 29.2, 33.4, 0, 7.8 } }, paper2)
	wallLine(h, upper, V2(4, 0.4), V2(4, 33.6), 0, CEIL, 0.5, { { 5.6, 9.8, 0, 7.8 }, { 21.6, 25.8, 0, 7.8 } }, paper2)
	wallLine(h, upper, V2(-17.6, 20), V2(-4.25, 20), 0, CEIL, 0.5, nil, paper)
	wallLine(h, upper, V2(4.25, 18), V2(17.6, 18), 0, CEIL, 0.5, nil, paper)
	-- doors
	door(h, P(0, 0, 0), false, def.number)
	door(h, P(0, 0, 34) * CFrame.Angles(0, math.pi, 0), false)
	door(h, P(-4, 0, 9.7) * CFrame.Angles(0, math.pi / 2, 0), false)
	door(h, P(4, 0, 7.7) * CFrame.Angles(0, -math.pi / 2, 0), false)
	door(h, P(4, 0, 23.7) * CFrame.Angles(0, -math.pi / 2, 0), false)
	door(h, P(-4, FH, 5.7) * CFrame.Angles(0, math.pi / 2, 0), false)
	door(h, P(-4, FH, 31.3) * CFrame.Angles(0, math.pi / 2, 0), false)
	door(h, P(4, FH, 7.7) * CFrame.Angles(0, -math.pi / 2, 0), false)
	door(h, P(4, FH, 23.7) * CFrame.Angles(0, -math.pi / 2, 0), false)
	-- the stairs and the railing around the stairwell upstairs
	stairs(h, P(-2, 0, 13).Position, (cf.LookVector * -1), FH, 16, 3.6, grand and Color3.fromRGB(70, 40, 30) or C.WOOD, Enum.Material.Wood)
	railing(h, P(0, FH, 13).Position, P(0, FH, 29).Position, 3.2)
	railing(h, P(-4, FH, 13).Position, P(0, FH, 13).Position, 3.2)
	railing(h, P(-0.2, 0, 13).Position, P(-0.2, FH - 0.4, 29).Position, 3.2)

	-- rooms: zones, bulbs, switches
	local rooms = {
		{ "Hall", "Hallway", -4, 4, 0, 34, 0, true, P(3.2, 4.3, 0.66) * CFrame.Angles(0, math.pi, 0) },
		{ "Living", "Living room", -18, -4, 0, 18, 0, false, P(-4.31, 4.3, 12.6) * CFrame.Angles(0, math.pi / 2, 0) },
		{ "Den", grand and "Study" or "Den", -18, -4, 18, 34, 0, false, P(-4.31, 4.3, 28.6) * CFrame.Angles(0, math.pi / 2, 0) },
		{ "Dining", "Dining room", 4, 18, 0, 16, 0, false, P(4.31, 4.3, 10.6) * CFrame.Angles(0, -math.pi / 2, 0) },
		{ "Kitchen", "Kitchen", 4, 18, 16, 34, 0, false, P(4.31, 4.3, 26.6) * CFrame.Angles(0, -math.pi / 2, 0) },
		{ "Landing", "Upstairs", -4, 4, 0, 34, FH, false, P(3.69, FH + 4.3, 2.5) * CFrame.Angles(0, math.pi / 2, 0) },
		{ "Bedroom", "Bedroom", -18, -4, 0, 20, FH, false, P(-4.31, FH + 4.3, 8.6) * CFrame.Angles(0, math.pi / 2, 0) },
		{ "Bathroom", "Bathroom", -18, -4, 20, 34, FH, false, P(-4.31, FH + 4.3, 28.4) * CFrame.Angles(0, math.pi / 2, 0) },
		{ "Bedroom2", "Back bedroom", 4, 18, 0, 18, FH, false, P(4.31, FH + 4.3, 10.6) * CFrame.Angles(0, -math.pi / 2, 0) },
		{ "Bedroom3", hart and "Emily's room" or (grand and "Nursery" or "Spare room"), 4, 18, 18, 34, FH, false, P(4.31, FH + 4.3, 26.6) * CFrame.Angles(0, -math.pi / 2, 0) },
	}
	for _, r in ipairs(rooms) do
		local id = name .. " " .. r[1]
		zone(cf, id, label .. " - " .. r[2], r[3], r[4], r[5], r[6], r[7], CEIL)
		local cu, cv = (r[3] + r[4]) / 2, (r[5] + r[6]) / 2
		if r[1] == "Hall" or r[1] == "Landing" then
			cv = r[1] == "Hall" and 6 or 31
		end
		local broken = abandoned and chance(0.7) or chance(0.1)
		local bulb
		if (r[1] == "Dining" or r[1] == "Hall") and not abandoned then
			bulb = chandelier(h, id, P(cu, r[7] + CEIL - 0.13, cv).Position, 0.8, chance(0.4))
		else
			bulb = ceilingBulb(h, id, P(cu, r[7] + CEIL - 0.13, cv).Position, { broken = broken, flicker = chance(0.35) })
		end
		bulb:SetAttribute("StartOn", (not abandoned) and chance(r[8] and 0.6 or 0.15))
		lightSwitch(h, id, r[9], r[2])
	end
	if grand or hart then
		for _, v in ipairs({ 4, 20, 30 }) do
			sconce(h, name .. " Hall", P(-3.69, 5.6, v) * CFrame.Angles(0, -math.pi / 2, 0))
		end
	end

	-- furniture: living room
	local fire = part(h, "Fireplace", Vector3.new(1.8, 5, 6.4), P(-16.5, 2.5, 9.5), grand and STONE or C.BRICK, grand and Enum.Material.Marble or Enum.Material.Brick)
	decor(h, "Hearth", Vector3.new(0.1, 2.8, 3.4), P(-15.55, 1.5, 9.5), Color3.fromRGB(8, 8, 8))
	decor(h, "Mantel", Vector3.new(2.4, 0.3, 7), P(-16.3, 5.15, 9.5), C.WOOD_DARK, Enum.Material.Wood)
	decor(h, "Ash", Vector3.new(1.2, 0.2, 2.6), P(-15.2, 0.15, 9.5), Color3.fromRGB(40, 38, 36), Enum.Material.Slate)
	painting(h, P(-17.38, 7.6, 9.5) * CFrame.Angles(0, -math.pi / 2, 0), 3.2, 2.4, grand)
	place("Couch", face(-8.4, 9.5, math.pi / 2), h)
	place("CoffeeTable", face(-12.2, 9.5, math.pi / 2), h)
	place(abandoned and "Boxes" or "Armchair", face(-14, 3.2, math.pi * 0.8), h)
	place("CRT_TV", face(-14.8, 15.6, -math.pi * 0.75), h)
	place("FloorLamp", face(-6, 1.6), h)
	if not abandoned then
		decor(h, "Rug", Vector3.new(7, 0.05, 9), P(-11, 0.08, 9.5), pick({ Color3.fromRGB(90, 30, 30), Color3.fromRGB(40, 50, 70), Color3.fromRGB(80, 66, 40) }), Enum.Material.Fabric, { CastShadow = false })
	end
	throwable(h, "book", P(-12.2, 1.9, 9.5))
	throwable(h, "cup", P(-11.8, 1.9, 10.4))
	clueSpot(name .. "_Living", P(-12.2, 4.6, 8.8).Position)

	-- den / study
	local deskTop = part(h, "Desk", Vector3.new(5.4, 0.3, 2.6), P(-12, 3.1, 31.6), C.WOOD_DARK, Enum.Material.Wood)
	for sx = -1, 1, 2 do
		decor(h, "DeskSide", Vector3.new(0.3, 3, 2.4), P(-12 + sx * 2.5, 1.5, 31.6), C.WOOD_DARK, Enum.Material.Wood)
	end
	place("Chair", face(-12, 29.4, math.pi), h)
	place("Bookshelf", face(-16.4, 21.5, -math.pi / 2), h)
	place("Bookshelf", face(-16.4, 26, -math.pi / 2), h)
	place(abandoned and "TrashBags" or "Armchair", face(-7.5, 21.5, math.pi * 0.85), h)
	decor(h, "DeskLamp", Vector3.new(0.5, 1.2, 0.5), P(-14, 3.85, 32.2), Color3.fromRGB(40, 60, 40), Enum.Material.SmoothPlastic)
	throwable(h, "book", P(-10.4, 3.25, 31.4))
	if grand then
		painting(h, P(-11, 7, 33.38), 3.6, 4.6, true)
		textPlate(h, "HAROLD BLACKWOOD\n1921 - 1982", Vector3.new(2.6, 0.6, 0.05), P(-11, 4.2, 33.34), GOLD, Color3.fromRGB(30, 20, 10), Enum.Font.Fondamento)
		place("RockingChair", face(-7, 28, math.pi * 1.2), h)
	end
	spot("ClueSpot", P(-12.6, 3.25, 31.4) * CFrame.Angles(0, rng:NextNumber(-0.4, 0.4), 0), { Spot = (grand and "Landlord_Study") or (name .. "_Study") })

	-- dining room
	place("DiningTable", face(11, 8, math.pi / 2), h)
	for _, c in ipairs({ { 8.6, 6.4, -math.pi / 2 }, { 8.6, 9.6, -math.pi / 2 }, { 13.4, 6.4, math.pi / 2 }, { 13.4, 9.6, math.pi / 2 } }) do
		local chairCF = face(c[1], c[2], c[3] + rng:NextNumber(-0.2, 0.2))
		if abandoned and chance(0.5) then
			chairCF = chairCF * CFrame.new(0, 0.95, 0) * CFrame.Angles(math.pi / 2, 0, 0)
		end
		place("Chair", chairCF, h)
	end
	place("Dresser", face(16.6, 8, math.pi / 2), h)
	for i = 1, 3 do
		throwable(h, "plate", P(11 + rng:NextNumber(-0.8, 0.8), 3.7, 5.5 + i * 1.5))
	end
	if grand then
		painting(h, P(17.38, 7, 3.5) * CFrame.Angles(0, math.pi / 2, 0), 3, 2.2, false)
	end

	-- kitchen
	place("Fridge", face(5.8, 32.3), h)
	if def.cellar then
		place("KitchenCounter", face(9.8, 32.5), h)
		place("Stove", face(5.7, 19.4, -math.pi / 2), h)
	else
		place("KitchenCounter", face(10.2, 32.5), h)
		place("Stove", face(14.6, 32.3), h)
		place("KitchenCounter", face(16.4, 24, math.pi / 2), h)
		place("UpperCabinet", face(16.95, 24, math.pi / 2) * CFrame.new(0, 5.6, 0), h, { collide = false })
	end
	place("UpperCabinet", face(10, 33.1) * CFrame.new(0, 5.6, 0), h, { collide = false })
	local kt = part(h, "KitchenTable", Vector3.new(3.4, 0.25, 3.4), P(9, 3, 25), C.WOOD, Enum.Material.Wood)
	decor(h, "TableLeg", Vector3.new(0.4, 3, 0.4), P(9, 1.5, 25), C.WOOD_DARK, Enum.Material.Wood)
	place("Chair", face(9, 22.6, math.pi), h)
	if chance(0.6) then
		place("Chair", face(9, 27.4), h)
	end
	throwable(h, "cup", P(8.4, 3.12, 24.4))
	throwable(h, "bottle", P(10.4, 4.06, 32.4))
	spot("ClueSpot", P(9.4, 3.13, 25.4) * CFrame.Angles(0, rng:NextNumber(0, 6), 0), { Spot = name .. "_Kitchen" })
	spotOn("BatterySpot", P(10.6, 4.6, 32.4).Position)
	if chance(0.5) then
		spotOn("AmmoSpot", P(8.4, 4.6, 32.4).Position)
	end

	-- hall
	decor(h, "Runner", Vector3.new(2.6, 0.05, 12), P(1.6, 0.08, 6.5), C.CARPET, Enum.Material.Carpet, { CastShadow = false })
	local clock = part(h, "GrandfatherClock", Vector3.new(1.8, 7.2, 1.2), P(2.9, 3.6, 11), C.WOOD_DARK, Enum.Material.Wood)
	textPlate(h, "XI : XLVII", Vector3.new(1.3, 0.9, 0.05), P(2.9, 6, 10.36) * CFrame.Angles(0, math.pi, 0), Color3.fromRGB(220, 210, 180), Color3.fromRGB(20, 20, 20), Enum.Font.Garamond)
	part(h, "HallTable", Vector3.new(1.4, 0.2, 3), P(3.2, 3, 3.5), C.WOOD_DARK, Enum.Material.Wood)
	decor(h, "Phone", Vector3.new(0.8, 0.4, 0.6), P(3.2, 3.3, 3.2), Color3.fromRGB(20, 20, 20))

	-- upstairs: the front bedroom
	place(abandoned and "Mattress_Floor" or "Bed", face(-13.5, 10, -math.pi / 2, FH), h)
	place("Wardrobe", face(-7.5, 18.4, 0, FH), h)
	place("Dresser", face(-11, 1.9, math.pi, FH), h)
	if grand then
		clueSpot("Landlord_Bedroom", P(-11, FH + 7.5, 1.9).Position)
		painting(h, P(-17.38, FH + 7, 10) * CFrame.Angles(0, -math.pi / 2, 0), 2.6, 3.4, true)
	else
		clueSpot(name .. "_Bedroom", P(-11, FH + 7.5, 1.9).Position)
	end
	-- bathroom
	place("Bathtub", face(-11, 31.9, 0, FH), h)
	place("Toilet", face(-16.4, 24.6, -math.pi / 2, FH), h)
	place("BathroomSink", face(-8, 21.2, math.pi, FH), h)
	local shelf = part(h, "BathShelf", Vector3.new(0.9, 0.2, 2.2), P(-16.9, FH + 4, 29), C.WOOD, Enum.Material.Wood)
	spot("PillsSpot", CFrame.new(shelf.Position + Vector3.new(0, 0.1, 0)))
	-- back bedroom
	place(abandoned and "Mattress_Floor" or "Bed", face(13.5, 9, math.pi / 2, FH), h)
	place("Dresser", face(11, 16.4, 0, FH), h)
	place("Wardrobe", face(6.6, 2, math.pi, FH), h)
	-- the third bedroom
	if hart then
		place("Bed", face(13.5, 27, math.pi / 2, FH), h)
		place("Doll", face(13.6, 27.2, math.pi / 2, FH + 2.4), h)
		place("RockingChair", face(6.8, 31, math.pi * 0.8, FH), h)
		local desk = part(h, "KidsDesk", Vector3.new(2.6, 0.2, 1.6), P(16.6, FH + 2.5, 20.2), Color3.fromRGB(200, 170, 120), Enum.Material.Wood)
		decor(h, "KidsDeskLeg", Vector3.new(2.4, 2.4, 1.4), P(16.6, FH + 1.2, 20.2), Color3.fromRGB(170, 140, 100), Enum.Material.Wood)
		spot("ClueSpot", CFrame.new(desk.Position + Vector3.new(0, 0.1, 0)) * CFrame.Angles(0, 0.4, 0), { Spot = "Hart_Bedroom" })
		textPlate(h, "EMILY", Vector3.new(4, 1.4, 0.05), P(11, FH + 8.2, 33.36), Color3.fromRGB(230, 200, 210), Color3.fromRGB(200, 40, 80), Enum.Font.IndieFlower, false, true)
		for i = 1, 5 do
			local drawing = textPlate(h, pick({ "ME", "MOMMY", "LILY", "MY FRIEND", "THE LADY" }), Vector3.new(1.2, 0.9, 0.04),
				P(5 + i * 1.6, FH + 5 + (i % 2) * 1.1, 33.36) * CFrame.Angles(0, 0, rng:NextNumber(-0.15, 0.15)), Color3.fromRGB(236, 226, 190), Color3.fromRGB(180, 30, 30), Enum.Font.IndieFlower)
		end
		scrawl(h, P(4.32, FH + 6, 30) * CFrame.Angles(0, -math.pi / 2, 0), "COME PLAY", 6)
	elseif grand then
		place("Crib", face(13.6, 27, math.pi / 2, FH), h)
		place("RockingChair", face(7, 30, math.pi * 0.75, FH), h)
	elseif abandoned then
		place("Boxes", face(12, 26, rng:NextNumber(0, 6), FH), h)
		place("TrashBags", face(8, 30, rng:NextNumber(0, 6), FH), h)
		place("Wheelchair", face(14, 21, rng:NextNumber(0, 6), FH), h)
	else
		place("Boxes", face(12, 30, rng:NextNumber(0, 6), FH), h)
		place("Piano", face(13.6, 22, math.pi / 2, FH), h)
	end

	-- the story of each house
	if abandoned then
		trash(h, P(0, 0, 17), 16, 30, 16)
		trash(h, P(0, FH, 17), 16, 20, 16)
		textPlate(h, "CONDEMNED\nDO NOT ENTER", Vector3.new(3, 2, 0.05), P(3, 5, -0.46) * CFrame.Angles(0, 0, 0.05), Color3.fromRGB(230, 220, 170), Color3.fromRGB(150, 20, 20), Enum.Font.GothamBlack)
		scrawl(h, P(-4.3, 6, 22) * CFrame.Angles(0, math.pi / 2, 0), "THEY TOOK HER", 7)
		bloodPool(h, P(-10, 0, 25).Position, 1.6)
		for _ = 1, 6 do
			puddle(h, P(rng:NextNumber(-15, 15), 0, rng:NextNumber(2, 32)).Position, rng:NextNumber(0.8, 1.8))
		end
	elseif hart then
		textPlate(h, "HAVE YOU SEEN OUR DAUGHTER?", Vector3.new(3.4, 1.4, 0.05), P(-6, 5.2, -0.46) * CFrame.Angles(0, math.pi, 0), Color3.fromRGB(230, 226, 210), Color3.fromRGB(150, 20, 20), Enum.Font.GothamBlack)
		trash(h, P(0, 0, 17), 14, 8, 14)
	else
		trash(h, P(0, 0, 17), 14, 5, 14)
	end
	if grand then
		decor(h, "Monogram", Vector3.new(1.6, 1.6, 0.2), P(0, 9.4, -0.55), GOLD, Enum.Material.Metal)
		textPlate(h, "B", Vector3.new(1.4, 1.4, 0.05), P(0, 9.4, -0.68) * CFrame.Angles(0, math.pi, 0), GOLD, Color3.fromRGB(30, 20, 10), Enum.Font.Fondamento, false, true)
	end

	-- the cellar (Hart house)
	if def.cellar then
		local cy = -10
		local cellar = cf * CFrame.new(0, cy, 0)
		box(h, "CellarFloor", Vector3.new(def.x - 18.4, cy - SLAB, -18.4), Vector3.new(def.x + 18.4, cy, 4.4), C.CONCRETE_DARK, Enum.Material.Concrete)
		wallLine(h, cellar, V2(-18, 12), V2(18, 12), 0, -cy, 0.8, nil, C.CONCRETE_DARK, Enum.Material.Concrete)
		wallLine(h, cellar, V2(-18, 34), V2(18, 34), 0, -cy, 0.8, nil, C.CONCRETE_DARK, Enum.Material.Concrete)
		wallLine(h, cellar, V2(-18, 12), V2(-18, 34), 0, -cy, 0.8, nil, C.CONCRETE_DARK, Enum.Material.Concrete)
		wallLine(h, cellar, V2(18, 12), V2(18, 34), 0, -cy, 0.8, nil, C.CONCRETE_DARK, Enum.Material.Concrete)
		decor(h, "CellarCeiling", Vector3.new(36, 0.12, 22), P(0, -SLAB - 0.07, 23), Color3.fromRGB(60, 56, 50), Enum.Material.WoodPlanks, { CastShadow = false })
		stairs(h, P(15.6, cy, 32.5).Position, -cf.LookVector * -1, -cy, 14, 3.6, C.WOOD_DARK, Enum.Material.Wood)
		-- the enclosure at the top, in the kitchen
		wallLine(h, ground, V2(13.5, 17.5), V2(13.5, 33.6), 0, CEIL, 0.4, nil, paper2)
		wallLine(h, ground, V2(13.5, 17.5), V2(17.6, 17.5), 0, CEIL, 0.4, { { 0.0, 4.1, 0, 7.8 } }, paper2)
		door(h, P(15.55, 0, 17.5), false)
		railing(h, P(13.6, cy, 18.5).Position, P(13.6, cy, 32.5).Position, 3.2)
		zone(cf, "Hart Cellar", label .. " - Cellar", -18, 18, 12, 34, cy, -cy)
		ceilingBulb(h, "Hart Cellar", P(-2, -SLAB - 0.15, 23).Position, { flicker = true, brightness = 0.9 }):SetAttribute("StartOn", false)
		lightSwitch(h, "Hart Cellar", P(11.6, cy + 4.3, 33.54), "Cellar")
		-- what's down here
		spot("CaptiveSpot", P(-2, cy, 22) * CFrame.Angles(0, -math.pi / 2, 0), { Captive = "Theo" })
		local bench = part(h, "Workbench", Vector3.new(6, 0.3, 2.4), P(-13, cy + 3.2, 32.4), C.WOOD, Enum.Material.WoodPlanks)
		for sx = -1, 1, 2 do
			decor(h, "BenchLeg", Vector3.new(0.4, 3.1, 2.2), P(-13 + sx * 2.7, cy + 1.55, 32.4), C.WOOD_DARK, Enum.Material.Wood)
		end
		spot("ClueSpot", CFrame.new(bench.Position + Vector3.new(-1, 0.15, 0)) * CFrame.Angles(0, 0.3, 0), { Spot = "Hart_Cellar" })
		spot("BatterySpot", CFrame.new(bench.Position + Vector3.new(1.6, 0.15, 0.3)))
		for i = 0, 2 do
			part(h, "JarShelf", Vector3.new(8, 0.25, 1.6), P(-12, cy + 1.6 + i * 2.2, 13.2), C.WOOD, Enum.Material.Wood)
			for j = 1, 6 do
				decor(h, "Jar", Vector3.new(0.6, 0.8, 0.6), P(-15.5 + j * 1.15, cy + 2.15 + i * 2.2, 13.2), pick({ Color3.fromRGB(120, 60, 30), Color3.fromRGB(80, 90, 40), Color3.fromRGB(110, 20, 20) }),
					Enum.Material.Glass, { Transparency = 0.2 })
			end
		end
		place("Mattress_Floor", face(-12, 22, 0.3, cy), h)
		place("Doll", face(-9.6, 21, 2.2, cy), h)
		place("Boxes", face(8, 14, 0.4, cy), h)
		for i = 1, 4 do
			decor(h, "Chain", Vector3.new(0.18, 3.2, 0.18), P(-17.5, cy + 5.6, 18 + i * 1.4) * CFrame.Angles(0, 0, rng:NextNumber(-0.1, 0.1)), C.METAL_DARK, Enum.Material.Metal)
		end
		scrawl(h, P(0, cy + 5.5, 33.55), "LILY'S FRIENDS", 10)
		scrawl(h, P(-17.55, cy + 6, 26) * CFrame.Angles(0, -math.pi / 2, 0), "EMILY EMILY EMILY", 9)
		bloodPool(h, P(-2, cy, 23.5).Position, 1.4)
		trash(h, P(0, cy, 23), 14, 10, 8)
		for _ = 1, 4 do
			puddle(h, P(rng:NextNumber(-14, 10), cy, rng:NextNumber(14, 32)).Position, rng:NextNumber(0.8, 1.6))
		end
		landmark("Hart cellar", P(0, cy + 0.5, 26).Position)
	end

	-- outside: porch, path, fence, mailbox, yard
	part(h, "Porch", Vector3.new(16, 0.4, 4.2), P(0, 0.2, -2.1), def.trim:Lerp(Color3.new(0, 0, 0), 0.35), Enum.Material.WoodPlanks)
	for s = -1, 1, 2 do
		part(h, "PorchPost", Vector3.new(0.7, 9, 0.7), P(s * 7.4, 4.6, -3.8), grand and MARBLE or def.trim, grand and Enum.Material.Marble or Enum.Material.Wood)
	end
	part(h, "PorchRoof", Vector3.new(17.2, 0.5, 5), P(0, 9.3, -2.3) * CFrame.Angles(-0.12, 0, 0), def.roof, Enum.Material.Slate)
	local light = decor(h, "PorchLight", Vector3.new(0.5, 0.8, 0.5), P(2.9, 6.8, -0.55), def.porch == "dead" and Color3.fromRGB(40, 40, 38) or Color3.fromRGB(255, 210, 150),
		def.porch == "dead" and Enum.Material.Glass or Enum.Material.Neon)
	if def.porch ~= "dead" then
		local l = Instance.new("PointLight")
		l.Color = Color3.fromRGB(255, 196, 130)
		l.Brightness = 1.1
		l.Range = 16
		l.Shadows = true
		l.Parent = light
		K.streetLightTag(light)
		if def.porch == "flicker" then
			CollectionService:AddTag(light, FLICKER_TAG)
			light:SetAttribute("FlickerSpeed", 0.8)
		end
	end
	decor(out, "Path", Vector3.new(3, 0.08, 12.4), P(0, 0.06, -10.3), STONE, Enum.Material.Slate, { CastShadow = false })
	lawn(out, def.x - 22, def.x + 22, -40.5, -34.4, abandoned and DEAD_GRASS or GRASS)
	lawn(out, def.x - 22, def.x - 18.6, -34.4, 4.6, abandoned and DEAD_GRASS or GRASS)
	lawn(out, def.x + 18.6, def.x + 22, -34.4, 4.6, abandoned and DEAD_GRASS or GRASS)
	lawn(out, def.x - 22, def.x + 22, 4.6, 40, abandoned and DEAD_GRASS or GRASS)
	if grand then
		ironFence(out, P(-22, 0, -10.6).Position, P(-2.2, 0, -10.6).Position, 5)
		ironFence(out, P(2.2, 0, -10.6).Position, P(22, 0, -10.6).Position, 5)
		for s = -1, 1, 2 do
			part(out, "GatePillar", Vector3.new(1.4, 6, 1.4), P(s * 2.6, 3, -10.6), STONE, Enum.Material.Slate)
			decor(out, "GateLamp", Vector3.new(0.8, 0.8, 0.8), P(s * 2.6, 6.6, -10.6), Color3.fromRGB(255, 200, 140), Enum.Material.Neon)
		end
	else
		picketFence(out, P(-22, 0, -10.6).Position, P(-2.2, 0, -10.6).Position)
		picketFence(out, P(2.2, 0, -10.6).Position, P(22, 0, -10.6).Position)
	end
	part(out, "MailboxPost", Vector3.new(0.4, 3.6, 0.4), P(5, 1.8, -11.6), C.WOOD_DARK, Enum.Material.Wood)
	part(out, "Mailbox", Vector3.new(1, 1, 1.8), P(5, 4, -11.6), Color3.fromRGB(40, 40, 44), Enum.Material.Metal)
	textPlate(out, string.upper(name), Vector3.new(1.7, 0.5, 0.05), P(5.52, 4, -11.6) * CFrame.Angles(0, -math.pi / 2, 0), Color3.fromRGB(40, 40, 44), Color3.fromRGB(220, 210, 180), Enum.Font.GothamBold, false, true)
	deadTree(out, P(-13, 0, -7).Position, 0.8)
	deadTree(out, P(rng:NextNumber(-14, 14), 0, rng:NextNumber(44, 56)).Position)
	if hart then
		-- a tyre swing on the front tree, a child's bike on the lawn
		decor(out, "SwingRope", Vector3.new(0.12, 6, 0.12), P(-11, 6, -7), Color3.fromRGB(150, 130, 90), Enum.Material.Fabric)
		decor(out, "Tyre", Vector3.new(0.8, 2.6, 2.6), P(-11, 2.7, -7) * CFrame.Angles(0, 0, math.pi / 2), Color3.fromRGB(20, 20, 20), Enum.Material.Rubber, { Shape = Enum.PartType.Cylinder })
		decor(out, "Bike", Vector3.new(0.3, 1.4, 3), P(8, 0.4, -6) * CFrame.Angles(math.pi / 2 - 0.15, 0.6, 0), Color3.fromRGB(190, 40, 40), Enum.Material.Metal)
	elseif def.style == "lived" then
		part(out, "Shed", Vector3.new(8, 7, 6), P(10, 3.5, 50), Color3.fromRGB(90, 80, 70), Enum.Material.WoodPlanks)
	elseif abandoned then
		part(out, "Doghouse", Vector3.new(3, 3, 4), P(10, 1.5, 44), C.WOOD_DARK, Enum.Material.WoodPlanks)
		decor(out, "DogChain", Vector3.new(0.15, 0.15, 5), P(10, 0.1, 40), C.METAL_DARK, Enum.Material.Metal)
		textPlate(out, "SOLD", Vector3.new(2, 1.2, 0.1), P(-8, 3, -9) * CFrame.Angles(0, math.pi, 0.2), Color3.fromRGB(150, 20, 20), Color3.fromRGB(240, 240, 230), Enum.Font.GothamBlack)
	end
	landmark(name == "Blackwood" and "Blackwood house" or (name .. " house"), P(0, 0.5, -6).Position)
	return h
end

-- St. Agatha's church -----------------------------------------------------------------------------------------------
--
-- Local frame (rotated): u across (-20..20), v from the front doors (0) to the back wall (70).
-- The front faces the street (+Z). Nave v 0..46, raised chancel v 46..60, vestry v 60..70.

local function church(parent, out)
	local ch = folder(parent, "Church")
	local cf = CFrame.new(-155, 0, -96) * CFrame.Angles(0, math.pi, 0)
	local function P(u, y, v)
		return cf * CFrame.new(u, y, v)
	end
	local function face(u, v, angle, y)
		return cf * CFrame.new(u, y or 0, v) * CFrame.Angles(0, angle or 0, 0)
	end
	K.setArea("Church")
	local H = 22
	local wallColor = Color3.fromRGB(120, 116, 108)
	local inside = Color3.fromRGB(150, 140, 120)
	local windows = { { 6, 9, 6, 15 }, { 15, 18, 6, 15 }, { 24, 27, 6, 15 }, { 33, 36, 6, 15 }, { 50, 53, 8, 16 } }
	wallLine(ch, cf, V2(-20, 0), V2(20, 0), 0, H, 1.4, { { 15.9, 24.1, 0, 7.8 } }, wallColor, Enum.Material.Slate, "OuterWall")
	wallLine(ch, cf, V2(-20, 70), V2(20, 70), 0, H, 1.4, nil, wallColor, Enum.Material.Slate, "OuterWall")
	local sideGaps = {}
	for i, w in ipairs(windows) do
		sideGaps[i] = { w[1], w[2], w[3], w[4] }
	end
	local copy = {}
	for i, w in ipairs(windows) do
		copy[i] = { w[1], w[2], w[3], w[4] }
	end
	wallLine(ch, cf, V2(-20, 0), V2(-20, 70), 0, H, 1.4, sideGaps, wallColor, Enum.Material.Slate, "OuterWall")
	wallLine(ch, cf, V2(20, 0), V2(20, 70), 0, H, 1.4, copy, wallColor, Enum.Material.Slate, "OuterWall")
	-- stained glass
	local glassColors = { Color3.fromRGB(150, 30, 30), Color3.fromRGB(30, 60, 150), Color3.fromRGB(170, 140, 40), Color3.fromRGB(40, 110, 60) }
	for _, w in ipairs(windows) do
		for s = -1, 1, 2 do
			local v = (w[1] + w[2]) / 2
			local g = decor(ch, "StainedGlass", Vector3.new(w[2] - w[1], w[4] - w[3], 0.2), P(s * 20, (w[3] + w[4]) / 2, v) * CFrame.Angles(0, math.pi / 2, 0), pick(glassColors), Enum.Material.Glass,
				{ Transparency = 0.15, CanQuery = true })
			decor(ch, "Tracery", Vector3.new(0.25, w[4] - w[3], 0.3), P(s * 20, (w[3] + w[4]) / 2, v), C.METAL_DARK, Enum.Material.Metal)
			decor(ch, "Tracery", Vector3.new(0.3, 0.25, w[2] - w[1]), P(s * 20, (w[3] + w[4]) / 2 + 1.5, v), C.METAL_DARK, Enum.Material.Metal)
		end
	end
	-- rose window over the doors
	decor(ch, "RoseWindow", Vector3.new(0.3, 7, 7), P(0, 15, 0.1) * CFrame.Angles(0, math.pi / 2, 0), Color3.fromRGB(120, 30, 40), Enum.Material.Glass, { Shape = Enum.PartType.Cylinder, Transparency = 0.2 })
	decor(ch, "RoseFrame", Vector3.new(0.4, 7.8, 7.8), P(0, 15, -0.5) * CFrame.Angles(0, math.pi / 2, 0), STONE_DARK, Enum.Material.Slate, { Shape = Enum.PartType.Cylinder, Transparency = 0.5 })
	-- doors and the tower over them
	door(ch, P(-2, 0, 0) * CFrame.Angles(0, math.pi, 0), true)
	door(ch, P(2, 0, 0), false)
	for s = -1, 1, 2 do
		part(ch, "Buttress", Vector3.new(2.4, H - 2, 3), P(s * 21, (H - 2) / 2, 12), STONE_DARK, Enum.Material.Slate)
		part(ch, "Buttress", Vector3.new(2.4, H - 2, 3), P(s * 21, (H - 2) / 2, 30), STONE_DARK, Enum.Material.Slate)
		part(ch, "Buttress", Vector3.new(2.4, H - 2, 3), P(s * 21, (H - 2) / 2, 48), STONE_DARK, Enum.Material.Slate)
	end
	local towerTop = 48
	for _, side in ipairs({ { V2(-6, -8), V2(6, -8) }, { V2(-6, -8), V2(-6, 0) }, { V2(6, -8), V2(6, 0) } }) do
		wallLine(ch, cf, side[1], side[2], 0, towerTop, 1, side[1].Y == side[2].Y and { { 3.9, 8.1, 0, 9 } } or nil, wallColor, Enum.Material.Slate, "Tower")
	end
	box(ch, "TowerFloor", P(-6, towerTop - 1, -8).Position, P(6, towerTop, 0).Position, STONE_DARK, Enum.Material.Slate)
	for i = 0, 5 do
		local w = 12 - i * 2
		decor(ch, "Spire", Vector3.new(w, 4, w), P(0, towerTop + 2 + i * 4, -4) * CFrame.Angles(0, math.pi / 4 * (i % 2), 0), Color3.fromRGB(40, 44, 48), Enum.Material.Slate)
	end
	decor(ch, "Cross", Vector3.new(0.5, 5, 0.5), P(0, towerTop + 28.5, -4), C.METAL_DARK, Enum.Material.Metal)
	decor(ch, "Cross", Vector3.new(3, 0.5, 0.5), P(0, towerTop + 29.5, -4), C.METAL_DARK, Enum.Material.Metal)
	decor(ch, "Bell", Vector3.new(3.4, 3.4, 3.4), P(0, towerTop - 4, -4), Color3.fromRGB(120, 96, 50), Enum.Material.Metal, { Shape = Enum.PartType.Ball })
	part(ch, "TowerPorchFloor", Vector3.new(12, 0.3, 8), P(0, 0.15, -4), STONE, Enum.Material.Slate)
	gableRoof(ch, cf, 20, 70, H, 14, Color3.fromRGB(46, 48, 52), Enum.Material.Slate, wallColor, Enum.Material.Slate)
	slab(ch, -175.2, -134.8, -166.4, -95.6, H, 0.8, nil, STONE_DARK, Enum.Material.Slate, "Vault")
	decor(ch, "Ceiling", Vector3.new(38.6, 0.12, 68.6), P(0, H - 0.87, 35), Color3.fromRGB(70, 56, 44), Enum.Material.WoodPlanks, { CastShadow = false })
	decor(ch, "Floor", Vector3.new(38.6, 0.06, 45.6), P(0, 0.04, 23.2), Color3.fromRGB(100, 96, 90), Enum.Material.Slate, { CastShadow = false })
	decor(ch, "Aisle", Vector3.new(4, 0.06, 44), P(0, 0.08, 23), Color3.fromRGB(100, 26, 26), Enum.Material.Carpet, { CastShadow = false })
	-- the raised chancel and the vestry behind it
	box(ch, "Chancel", P(-19.3, 0, 46).Position, P(19.3, 1.2, 69.3).Position, Color3.fromRGB(110, 104, 96), Enum.Material.Marble)
	part(ch, "ChancelStep", Vector3.new(38.6, 0.6, 1), P(0, 0.3, 45.5), Color3.fromRGB(110, 104, 96), Enum.Material.Marble)
	wallLine(ch, cf * CFrame.new(0, 1.2, 0), V2(-19.3, 60), V2(19.3, 60), 0, H - 2, 0.6, { { 27.3, 31.5, 0, 7.8 } }, inside, Enum.Material.Plaster)
	door(ch, P(10, 1.2, 60) * CFrame.Angles(0, math.pi, 0), false)
	-- pews
	for row = 0, 9 do
		local v = 6 + row * 3.6
		for s = -1, 1, 2 do
			local fallen = chance(0.12)
			local pewCF = P(s * 10, 0, v) * (fallen and CFrame.new(0, 0.6, 0) * CFrame.Angles(math.pi / 2.3, 0, 0) or CFrame.identity)
			part(ch, "Pew", Vector3.new(14, 0.35, 1.6), pewCF * CFrame.new(0, 1.7, 0), C.WOOD_DARK, Enum.Material.Wood)
			part(ch, "PewBack", Vector3.new(14, 2.4, 0.3), pewCF * CFrame.new(0, 2.6, 0.9), C.WOOD_DARK, Enum.Material.Wood)
			decor(ch, "PewEnd", Vector3.new(0.3, 3.4, 1.8), pewCF * CFrame.new(s * -7, 1.7, 0.1), C.WOOD_DARK, Enum.Material.Wood)
			decor(ch, "PewEnd", Vector3.new(0.3, 3.4, 1.8), pewCF * CFrame.new(s * 7, 1.7, 0.1), C.WOOD_DARK, Enum.Material.Wood)
			if chance(0.15) then
				throwable(ch, "book", P(s * 10 + rng:NextNumber(-5, 5), 2.05, v))
			end
		end
	end
	-- the altar
	local altar = part(ch, "Altar", Vector3.new(9, 3.4, 3.4), P(0, 1.2 + 1.7, 52), Color3.fromRGB(170, 166, 156), Enum.Material.Marble)
	decor(ch, "AltarCloth", Vector3.new(9.2, 0.1, 3.6), P(0, 1.2 + 3.45, 52), Color3.fromRGB(200, 196, 186), Enum.Material.Fabric)
	decor(ch, "AltarRunner", Vector3.new(1.6, 3.5, 3.62), P(0, 1.2 + 1.75, 52), Color3.fromRGB(120, 20, 20), Enum.Material.Fabric)
	for i = -3, 3 do
		candle(ch, P(i * 1.2, 1.2 + 3.5, 52.9).Position, i % 2 == 0, 0.8 + math.abs(i) * 0.1)
	end
	clueSpot("Church_Altar", P(-1.5, 1.2 + 6, 51.6).Position, 0)
	local lectern = part(ch, "Lectern", Vector3.new(1.6, 4, 1.4), P(-8, 1.2 + 2, 47.5) * CFrame.Angles(0, math.pi, 0), C.WOOD_DARK, Enum.Material.Wood)
	decor(ch, "BigCross", Vector3.new(1, 12, 0.6), P(0, 1.2 + 10, 59.4), C.WOOD_DARK, Enum.Material.Wood)
	decor(ch, "BigCross", Vector3.new(6, 1, 0.6), P(0, 1.2 + 13, 59.4), C.WOOD_DARK, Enum.Material.Wood)
	-- an upside-down cross scratched into the wall behind it, and the organ
	scrawl(ch, P(12, 9, 59.65) * CFrame.Angles(0, math.pi, 0), "SHE IS NOT IN HEAVEN", 10)
	place("Piano", face(15.5, 53, -math.pi / 2, 1.2), ch)
	for _, p in ipairs({ { -16, 49 }, { 16, 58 }, { -16, 58 } }) do
		local stand = part(ch, "CandleStand", Vector3.new(0.6, 4.4, 0.6), P(p[1], 1.2 + 2.2, p[2]), GOLD, Enum.Material.Metal)
		candle(ch, P(p[1], 1.2 + 4.4, p[2]).Position, true, 1)
	end
	-- the confessional
	part(ch, "Confessional", Vector3.new(6, 8, 3.4), P(-17.6, 4, 40), C.WOOD_DARK, Enum.Material.Wood)
	decor(ch, "ConfessionalCurtain", Vector3.new(0.1, 6, 2.2), P(-14.55, 3.6, 40), Color3.fromRGB(90, 20, 20), Enum.Material.Fabric)
	-- lights
	for i, v in ipairs({ 10, 24, 38 }) do
		chandelier(ch, "Church", P(0, H - 0.9, v).Position, 1.3, i == 2):SetAttribute("StartOn", i == 1)
	end
	lightSwitch(ch, "Church", P(5.5, 4.3, 0.76) * CFrame.Angles(0, math.pi, 0), "Church")
	zone(cf, "Church", "St. Agatha's church", -20, 20, 0, 60, 0, H)
	-- the vestry
	zone(cf, "Vestry", "St. Agatha's - Vestry", -20, 20, 60, 70, 1.2, H - 2)
	ceilingBulb(ch, "Vestry", P(0, H - 1, 65).Position, { flicker = true }):SetAttribute("StartOn", false)
	lightSwitch(ch, "Vestry", P(7, 1.2 + 4.3, 60.36), "Vestry")
	local desk = part(ch, "VestryDesk", Vector3.new(5, 0.3, 2.4), P(-12, 1.2 + 3.1, 68), C.WOOD_DARK, Enum.Material.Wood)
	decor(ch, "VestryDeskBody", Vector3.new(4.8, 2.9, 2.2), P(-12, 1.2 + 1.45, 68), C.WOOD_DARK, Enum.Material.Wood)
	spot("ClueSpot", CFrame.new(desk.Position + Vector3.new(0, 0.15, 0)) * CFrame.Angles(0, 0.2, 0), { Spot = "Church_Vestry" })
	place("Chair", face(-12, 65.8, math.pi, 1.2), ch)
	place("Wardrobe", face(-4, 68.6, 0, 1.2), ch)
	place("Bookshelf", face(4, 68.5, 0, 1.2), ch)
	place("Boxes", face(15, 66, 0.4, 1.2), ch)
	spotOn("AmmoSpot", P(15, 1.2 + 6, 66).Position)
	spot("BatterySpot", CFrame.new(desk.Position + Vector3.new(1.8, 0.15, 0.4)))
	textPlate(ch, "FR. DOYLE", Vector3.new(1.6, 0.5, 0.05), P(10, 1.2 + 8.3, 59.66) * CFrame.Angles(0, math.pi, 0), GOLD, Color3.fromRGB(30, 20, 10), Enum.Font.Fondamento, false, true)
	-- outside: steps, the noticeboard
	textPlate(out, "ST. AGATHA'S\nPARISH CHURCH", Vector3.new(6, 2.4, 0.3), CFrame.new(-140, 3.4, -90) * CFrame.Angles(0, 0, 0), Color3.fromRGB(40, 30, 24), Color3.fromRGB(210, 200, 170), Enum.Font.Fondamento)
	part(out, "SignPost", Vector3.new(0.4, 2.4, 0.4), CFrame.new(-142.6, 1.2, -90), C.WOOD_DARK, Enum.Material.Wood)
	part(out, "SignPost", Vector3.new(0.4, 2.4, 0.4), CFrame.new(-137.4, 1.2, -90), C.WOOD_DARK, Enum.Material.Wood)
	decor(out, "ChurchPath", Vector3.new(6, 0.08, 6), CFrame.new(-155, 0.06, -88), STONE, Enum.Material.Slate, { CastShadow = false })
	landmark("Church", P(0, 0.5, 8).Position)
end

-- The cemetery and the crypt ---------------------------------------------------------------------------------------------

local EPITAPHS = { "REST IN PEACE", "BELOVED MOTHER", "GONE TOO SOON", "IN GOD'S CARE", "FATHER", "SLEEP NOW", "R.I.P.", "AT REST", "1899 - 1951", "1913 - 1978" }

local function headstone(parent, position, yaw, epitaph)
	local cf = CFrame.new(position) * CFrame.Angles(0, yaw, 0) * CFrame.Angles(rng:NextNumber(-0.12, 0.12), 0, rng:NextNumber(-0.12, 0.12))
	local kind = rng:NextInteger(1, 3)
	local stoneColor = STONE:Lerp(STONE_DARK, rng:NextNumber(0, 1))
	if kind == 1 then
		part(parent, "Headstone", Vector3.new(2.4, 3, 0.5), cf * CFrame.new(0, 1.5, 0), stoneColor, Enum.Material.Slate)
		decor(parent, "HeadstoneTop", Vector3.new(0.5, 2.4, 2.4), cf * CFrame.new(0, 3, 0) * CFrame.Angles(0, math.pi / 2, 0), stoneColor, Enum.Material.Slate, { Shape = Enum.PartType.Cylinder })
	elseif kind == 2 then
		part(parent, "GraveCross", Vector3.new(0.5, 4.2, 0.5), cf * CFrame.new(0, 2.1, 0), stoneColor, Enum.Material.Slate)
		decor(parent, "GraveCrossArm", Vector3.new(2.2, 0.5, 0.5), cf * CFrame.new(0, 3.1, 0), stoneColor, Enum.Material.Slate)
	else
		part(parent, "Headstone", Vector3.new(2, 2.2, 0.6), cf * CFrame.new(0, 1.1, 0), stoneColor, Enum.Material.Slate)
	end
	if epitaph and chance(0.5) then
		textPlate(parent, epitaph, Vector3.new(1.8, 0.8, 0.05), cf * CFrame.new(0, 1.6, -0.33) * CFrame.Angles(0, 0, 0), stoneColor, Color3.fromRGB(40, 40, 38), Enum.Font.Garamond, false, true)
	end
	decor(parent, "GraveMound", Vector3.new(2.6, 0.4, 5), cf * CFrame.new(0, 0.1, -3), DIRT, Enum.Material.Ground, { CastShadow = false })
end

local function angel(parent, cf)
	part(parent, "Plinth", Vector3.new(3.6, 3, 3.6), cf * CFrame.new(0, 1.5, 0), STONE_DARK, Enum.Material.Slate)
	part(parent, "AngelRobe", Vector3.new(2, 5.4, 1.6), cf * CFrame.new(0, 5.7, 0), MARBLE, Enum.Material.Marble)
	decor(parent, "AngelHead", Vector3.new(1.1, 1.2, 1.1), cf * CFrame.new(0, 9, -0.3) * CFrame.Angles(0.5, 0, 0), MARBLE, Enum.Material.Marble, { Shape = Enum.PartType.Ball })
	for s = -1, 1, 2 do
		decor(parent, "AngelWing", Vector3.new(0.3, 4.8, 2.6), cf * CFrame.new(s * 1.3, 7.2, 1) * CFrame.Angles(0.3, s * 0.5, s * 0.2), MARBLE, Enum.Material.Marble)
		decor(parent, "AngelArm", Vector3.new(0.4, 2.2, 0.4), cf * CFrame.new(s * 0.45, 8, -0.7) * CFrame.Angles(-1.2, 0, s * 0.3), MARBLE, Enum.Material.Marble)
	end
end

local function cemetery(parent, out)
	local cem = folder(parent, "Cemetery")
	K.setArea("Cemetery")
	local x0, x1, z0, z1 = -300, -188, -216, -92
	lawn(out, x0, x1, z0, z1, Color3.fromRGB(36, 42, 28))
	-- the fence, with the gate on the street
	ironFence(cem, Vector3.new(x0, 0, z1), Vector3.new(-250, 0, z1), 7)
	ironFence(cem, Vector3.new(-240, 0, z1), Vector3.new(x1, 0, z1), 7)
	ironFence(cem, Vector3.new(x0, 0, z0), Vector3.new(x1, 0, z0), 7)
	ironFence(cem, Vector3.new(x0, 0, z0), Vector3.new(x0, 0, z1), 7)
	ironFence(cem, Vector3.new(x1, 0, z0), Vector3.new(x1, 0, -168), 7)
	for s = -1, 1, 2 do
		part(cem, "GatePillar", Vector3.new(2, 9, 2), CFrame.new(-245 + s * 5.6, 4.5, z1), STONE_DARK, Enum.Material.Slate)
		lantern(cem, Vector3.new(-245 + s * 5.6, 9, z1), s < 0 and "flicker" or "dead")
	end
	decor(cem, "GateArch", Vector3.new(12, 0.6, 0.6), CFrame.new(-245, 9.6, z1), IRON, Enum.Material.Metal)
	textPlate(cem, "ST. AGATHA'S CEMETERY", Vector3.new(10, 1, 0.1), CFrame.new(-245, 10.6, z1 - 0.1), IRON, Color3.fromRGB(190, 180, 150), Enum.Font.Fondamento, false, true)
	decor(cem, "Path", Vector3.new(6, 0.09, 110), CFrame.new(-245, 0.07, -150), Color3.fromRGB(70, 64, 54), Enum.Material.Ground, { CastShadow = false })
	-- rows of graves (leaving room for the path, the crypt and the angel)
	for x = -292, -196, 7 do
		for z = -104, -208, -8.5 do
			local onPath = math.abs(x - (-245)) < 6
			local nearCrypt = x < -262 and z < -180
			local nearAngel = x > -212 and z < -140 and z > -164
			if not onPath and not nearCrypt and not nearAngel and chance(0.72) then
				headstone(cem, Vector3.new(x + rng:NextNumber(-0.8, 0.8), 0, z + rng:NextNumber(-0.6, 0.6)), math.pi, pick(EPITAPHS))
			end
		end
	end
	-- two open graves
	for i, p in ipairs({ Vector3.new(-224, 0, -128), Vector3.new(-266, 0, -142) }) do
		decor(cem, "OpenGrave", Vector3.new(3.4, 0.1, 6.5), CFrame.new(p + Vector3.new(0, 0.08, 0)), Color3.fromRGB(8, 6, 4), Enum.Material.Ground, { CastShadow = false })
		part(cem, "DirtPile", Vector3.new(3.4, 2.2, 5), CFrame.new(p + Vector3.new(4, 0.6, 0)) * CFrame.Angles(0, 0, 0.3), DIRT, Enum.Material.Ground)
		decor(cem, "Shovel", Vector3.new(0.2, 4.4, 0.2), CFrame.new(p + Vector3.new(4.2, 2.6, 1.6)) * CFrame.Angles(0.3, 0, -0.4), C.WOOD, Enum.Material.Wood)
		headstone(cem, p + Vector3.new(0, 0, -4), math.pi, i == 1 and "WAITING" or nil)
	end
	-- the angel, and Lily beside her
	local angelCF = CFrame.new(-200, 0, -152) * CFrame.Angles(0, math.pi / 2, 0)
	angel(cem, angelCF)
	local lily = CFrame.new(-205, 0, -146) * CFrame.Angles(0, math.pi / 2, 0)
	part(cem, "LilyStone", Vector3.new(1.8, 2.4, 0.5), lily * CFrame.new(0, 1.2, 0), MARBLE, Enum.Material.Marble)
	textPlate(cem, "LILY MARGARET WARD\n1972 - 1979\nour little angel", Vector3.new(1.6, 1.4, 0.05), lily * CFrame.new(0, 1.4, -0.28), MARBLE, Color3.fromRGB(50, 46, 40), Enum.Font.Garamond, false, true)
	decor(cem, "LilyMound", Vector3.new(2, 0.3, 3.4), lily * CFrame.new(0, 0.1, -2.2), DIRT, Enum.Material.Ground, { CastShadow = false })
	for i = 1, 5 do
		candle(cem, (lily * CFrame.new(-1 + i * 0.4, 0, -0.9)).Position, i % 2 == 1, 0.5)
	end
	decor(cem, "Teddy", Vector3.new(0.9, 1.1, 0.8), lily * CFrame.new(0.7, 0.55, -0.9), Color3.fromRGB(130, 90, 60), Enum.Material.Fabric, { Shape = Enum.PartType.Ball })
	for i = 1, 4 do
		decor(cem, "DeadFlower", Vector3.new(0.1, 1, 0.1), lily * CFrame.new(-0.8 + i * 0.3, 0.5, -1.8) * CFrame.Angles(rng:NextNumber(-0.4, 0.4), 0, rng:NextNumber(-0.4, 0.4)), Color3.fromRGB(60, 40, 40))
	end
	spot("ClueSpot", lily * CFrame.new(-0.5, 0.02, -3.6), { Spot = "Cemetery_Grave" })
	-- the crypt (a mausoleum you can walk into)
	local cc = CFrame.new(-280, 0, -188) * CFrame.Angles(0, math.pi, 0)
	local function Q(u, y, v)
		return cc * CFrame.new(u, y, v)
	end
	box(cem, "CryptPlinth", Q(-11, 0, -2).Position, Q(11, 0.6, 18).Position, STONE_DARK, Enum.Material.Slate)
	local base = cc * CFrame.new(0, 0.6, 0)
	wallLine(cem, base, V2(-10, 0), V2(10, 0), 0, 11, 1.2, { { 7.9, 12.1, 0, 7.8 } }, STONE, Enum.Material.Slate, "CryptWall")
	wallLine(cem, base, V2(-10, 16), V2(10, 16), 0, 11, 1.2, nil, STONE, Enum.Material.Slate, "CryptWall")
	wallLine(cem, base, V2(-10, 0), V2(-10, 16), 0, 11, 1.2, nil, STONE, Enum.Material.Slate, "CryptWall")
	wallLine(cem, base, V2(10, 0), V2(10, 16), 0, 11, 1.2, nil, STONE, Enum.Material.Slate, "CryptWall")
	box(cem, "CryptRoof", Q(-11, 11.6, -1.5).Position, Q(11, 12.6, 17).Position, STONE_DARK, Enum.Material.Slate)
	gableRoof(cem, cc * CFrame.new(0, 0, -1), 10.5, 18, 12.6, 3, STONE_DARK, Enum.Material.Slate, STONE, Enum.Material.Slate)
	for s = -1, 1, 2 do
		part(cem, "CryptColumn", Vector3.new(1.2, 11, 1.2), Q(s * 4.2, 6.1, -1.3), MARBLE, Enum.Material.Marble)
	end
	textPlate(cem, "WARD", Vector3.new(5, 1.2, 0.1), Q(0, 10, -0.66) * CFrame.Angles(0, math.pi, 0), STONE, Color3.fromRGB(30, 30, 28), Enum.Font.Fondamento, false, true)
	door(cem, Q(0, 0.6, 0), false)
	decor(cem, "CryptFloor", Vector3.new(18.6, 0.06, 14.6), Q(0, 0.64, 8), Color3.fromRGB(60, 58, 54), Enum.Material.Slate, { CastShadow = false })
	K.setArea("Cemetery")
	zone(cc, "Crypt", "The Ward crypt", -10, 10, 0, 16, 0.6, 11)
	for i, p in ipairs({ { -7, 5 }, { -7, 11 }, { 7, 5 }, { 7, 11 } }) do
		part(cem, "Ledge", Vector3.new(4, 2.6, 4.8), Q(p[1], 0.6 + 1.3, p[2]), STONE_DARK, Enum.Material.Slate)
		local coffin = part(cem, "Coffin", Vector3.new(2.6, 1.4, 4.6), Q(p[1], 0.6 + 3.3, p[2]), C.WOOD_DARK, Enum.Material.Wood)
		if i == 4 then
			coffin.Color = Color3.fromRGB(90, 70, 60)
			decor(cem, "CoffinLid", Vector3.new(2.6, 0.3, 4.6), Q(p[1] - 1.2, 0.6 + 4.6, p[2]) * CFrame.Angles(0, 0, 0.9), C.WOOD_DARK, Enum.Material.Wood)
			spot("ClueSpot", Q(p[1], 0.6 + 4.0, p[2]) * CFrame.Angles(0, 0.3, 0), { Spot = "Crypt_Coffin" })
		end
	end
	decor(cem, "Sarcophagus", Vector3.new(3.4, 3, 6), Q(0, 0.6 + 1.5, 12), MARBLE, Enum.Material.Marble)
	for i = 1, 6 do
		candle(cem, Q(-1.2 + (i % 3) * 1.2, 0.6 + 3, 10.5 + math.floor(i / 4) * 3).Position, i % 2 == 0, 0.6)
	end
	scrawl(cem, Q(0, 7, 15.35), "MOTHER WILL NOT LET ME SLEEP", 12)
	landmark("Crypt", Q(0, 1.2, 6).Position)
	-- dead trees, a groundskeeper's shed, lanterns
	for _ = 1, 12 do
		deadTree(cem, Vector3.new(rng:NextNumber(x0 + 4, x1 - 4), 0, rng:NextNumber(z0 + 4, z1 - 6)), rng:NextNumber(0.8, 1.3))
	end
	part(cem, "Shed", Vector3.new(8, 7, 7), CFrame.new(-206, 3.5, -205), Color3.fromRGB(70, 60, 50), Enum.Material.WoodPlanks)
	part(cem, "ShedRoof", Vector3.new(9, 0.5, 8), CFrame.new(-206, 7.2, -205) * CFrame.Angles(0.15, 0, 0), C.METAL_DARK, Enum.Material.CorrodedMetal)
	part(cem, "Wheelbarrow", Vector3.new(2.4, 1.4, 4), CFrame.new(-213, 1.2, -200) * CFrame.Angles(0, 0.7, 0.1), C.METAL_DARK, Enum.Material.CorrodedMetal)
	lantern(cem, Vector3.new(-245, 0, -130), "on")
	lantern(cem, Vector3.new(-245, 0, -180), "flicker")
	lantern(cem, Vector3.new(-214, 0, -152), "dead")
	zone(CFrame.identity, "Cemetery", "St. Agatha's cemetery", x0, x1, z0, z1, 0, 14, true)
	landmark("Cemetery", Vector3.new(-245, 0.5, -105))
end

-- Joe's Market ---------------------------------------------------------------------------------------------------------------

local PRODUCT = {
	Color3.fromRGB(170, 40, 30), Color3.fromRGB(220, 190, 60), Color3.fromRGB(40, 90, 150), Color3.fromRGB(230, 230, 220), Color3.fromRGB(60, 130, 60),
	Color3.fromRGB(150, 90, 40), Color3.fromRGB(200, 120, 160),
}

local function store(parent, out)
	local st = folder(parent, "Store")
	local cf = CFrame.new(90, 0, -92) * CFrame.Angles(0, math.pi, 0)
	local function P(u, y, v)
		return cf * CFrame.new(u, y, v)
	end
	local function face(u, v, angle)
		return cf * CFrame.new(u, 0, v) * CFrame.Angles(0, angle or 0, 0)
	end
	K.setArea("Store")
	local wall = Color3.fromRGB(120, 110, 96)
	wallLine(st, cf, V2(-20, 0), V2(20, 0), 0, FH, 1, { { 2, 16, 2.4, 9 }, { 17.9, 22.1, 0, 7.8 }, { 24, 38, 2.4, 9 } }, Color3.fromRGB(80, 70, 60), Enum.Material.Brick, "OuterWall")
	wallLine(st, cf, V2(-20, 34), V2(20, 34), 0, FH, 1, { { 31, 35, 0, 7.8 } }, wall, Enum.Material.Brick, "OuterWall")
	wallLine(st, cf, V2(-20, 0), V2(-20, 34), 0, FH, 1, nil, wall, Enum.Material.Brick, "OuterWall")
	wallLine(st, cf, V2(20, 0), V2(20, 34), 0, FH, 1, nil, wall, Enum.Material.Brick, "OuterWall")
	slab(st, 69.4, 110.6, -126.6, -91.4, FH, SLAB, nil, C.CONCRETE_DARK, Enum.Material.Concrete, "Roof")
	decor(st, "Ceiling", Vector3.new(39, 0.12, 33), P(0, CEIL - 0.07, 17), Color3.fromRGB(150, 150, 140), Enum.Material.Plaster, { CastShadow = false })
	decor(st, "Floor", Vector3.new(39, 0.06, 33), P(0, 0.03, 17), Color3.fromRGB(170, 166, 154), Enum.Material.CeramicTiles, { CastShadow = false })
	-- the shop window, one pane smashed
	windowPane(st, P(-11, 5.7, 0) * CFrame.Angles(0, math.pi, 0), 14, 6.6, "plain")
	windowPane(st, P(11, 5.7, 0) * CFrame.Angles(0, math.pi, 0), 14, 6.6, "smashed")
	door(st, P(0, 0, 0), false, nil, "glass")
	door(st, P(13, 0, 34) * CFrame.Angles(0, math.pi, 0), false)
	local sign = textPlate(st, "JOE'S MARKET", Vector3.new(16, 2.6, 0.4), P(0, 10.4, -0.75) * CFrame.Angles(0, math.pi, 0), Color3.fromRGB(20, 20, 24), Color3.fromRGB(255, 70, 60), Enum.Font.GothamBlack, true)
	local signLight = Instance.new("SurfaceLight")
	signLight.Face = Enum.NormalId.Front
	signLight.Color = Color3.fromRGB(255, 80, 60)
	signLight.Brightness = 1.4
	signLight.Range = 18
	signLight.Parent = sign
	CollectionService:AddTag(sign, FLICKER_TAG)
	sign:SetAttribute("FlickerSpeed", 0.6)
	K.streetLightTag(sign)
	local open = textPlate(st, "OPEN", Vector3.new(2.6, 1.2, 0.2), P(-6, 7.4, 0.3) * CFrame.Angles(0, math.pi, 0), Color3.fromRGB(10, 10, 10), Color3.fromRGB(255, 40, 80), Enum.Font.GothamBlack, true)
	CollectionService:AddTag(open, FLICKER_TAG)
	open:SetAttribute("FlickerSpeed", 1.5)
	decor(st, "Awning", Vector3.new(40, 0.3, 4), P(0, 9, -2) * CFrame.Angles(-0.25, 0, 0), Color3.fromRGB(110, 30, 26), Enum.Material.Fabric)
	-- aisles
	for i, u in ipairs({ -14, -6, 2 }) do
		local rack = folder(st, "Aisle" .. i)
		part(rack, "RackBase", Vector3.new(2.4, 0.5, 16), P(u, 0.25, 18), C.METAL, Enum.Material.Metal)
		part(rack, "RackBack", Vector3.new(0.2, 7, 16), P(u, 3.5, 18), C.METAL, Enum.Material.Metal)
		for level = 0, 2 do
			local y = 1.6 + level * 2.2
			part(rack, "Shelf", Vector3.new(2.4, 0.15, 16), P(u, y, 18), C.METAL, Enum.Material.Metal)
			for side = -1, 1, 2 do
				for k = 0, 7 do
					if chance(0.75) then
						local size = Vector3.new(0.8, rng:NextNumber(0.6, 1.4), rng:NextNumber(0.6, 1.4))
						decor(rack, "Product", size, P(u + side * 0.65, y + 0.08 + size.Y / 2, 11 + k * 1.9) * CFrame.Angles(0, rng:NextNumber(-0.2, 0.2), 0), pick(PRODUCT), Enum.Material.SmoothPlastic)
					end
				end
			end
			if chance(0.6) then
				throwable(rack, "bottle", P(u + 0.6, y + 0.08, 12 + level * 3))
			end
		end
	end
	for _ = 1, 14 do
		decor(st, "FallenProduct", Vector3.new(0.8, 0.8, 1), P(rng:NextNumber(-16, 6), 0.4, rng:NextNumber(10, 27)) * CFrame.Angles(rng:NextNumber(0, 3), rng:NextNumber(0, 6), 0), pick(PRODUCT))
	end
	spotOn("BatterySpot", P(-6, 6, 14).Position)
	spotOn("PillsSpot", P(2, 4, 22).Position)
	-- the freezers along the back
	for i = 0, 5 do
		local u = -17 + i * 4
		part(st, "Freezer", Vector3.new(3.8, 7.6, 2.4), P(u, 3.8, 32.4), Color3.fromRGB(200, 204, 206), Enum.Material.SmoothPlastic)
		local glass = decor(st, "FreezerGlass", Vector3.new(3.4, 6.4, 0.1), P(u, 4, 31.15), Color3.fromRGB(150, 200, 230), Enum.Material.Neon, { Transparency = 0.6 })
		if i % 2 == 0 then
			local l = Instance.new("SurfaceLight")
			l.Face = Enum.NormalId.Back
			l.Color = Color3.fromRGB(160, 210, 255)
			l.Brightness = 0.8
			l.Range = 10
			l.Parent = glass
			CollectionService:AddTag(glass, FLICKER_TAG)
			glass:SetAttribute("FlickerSpeed", 1.2)
		end
	end
	bloodPool(st, P(-4, 0, 29).Position, 1.6)
	for i = 1, 8 do
		local a = P(-4, 0.07, 29):Lerp(P(-10, 0.07, 6), i / 8)
		decor(st, "Drag", Vector3.new(1.4, 0.05, 0.3), a * CFrame.Angles(0, rng:NextNumber(-0.3, 0.3), 0), C.BLOOD, nil, { CastShadow = false })
	end
	-- the counter
	part(st, "Counter", Vector3.new(8, 3.6, 2.6), P(12, 1.8, 6), C.WOOD_DARK, Enum.Material.Wood)
	decor(st, "CounterTop", Vector3.new(8.4, 0.2, 3), P(12, 3.7, 6), Color3.fromRGB(150, 140, 120), Enum.Material.Marble)
	part(st, "Register", Vector3.new(1.6, 1.2, 1.4), P(14, 4.4, 6), Color3.fromRGB(40, 40, 44), Enum.Material.Metal)
	spot("ClueSpot", P(10.6, 3.8, 6) * CFrame.Angles(0, 0.6, 0), { Spot = "Store_Counter" })
	spot("PillsSpot", P(8.8, 3.8, 6.4))
	place("Chair", face(12, 8.4, math.pi), st)
	decor(st, "CigaretteRack", Vector3.new(6, 3, 0.8), P(12, 6.5, 9.2), Color3.fromRGB(60, 50, 40), Enum.Material.Wood)
	tubeLight(st, "Store", P(-6, CEIL, 12).Position, { flicker = true, turn = CFrame.Angles(0, math.pi / 2, 0) }):SetAttribute("StartOn", true)
	tubeLight(st, "Store", P(-6, CEIL, 24).Position, { broken = true, turn = CFrame.Angles(0, math.pi / 2, 0) }):SetAttribute("StartOn", true)
	tubeLight(st, "Store", P(10, CEIL, 12).Position, { flicker = true, turn = CFrame.Angles(0, math.pi / 2, 0) })
	lightSwitch(st, "Store", P(17.5, 4.3, 0.56) * CFrame.Angles(0, math.pi, 0), "Store")
	zone(cf, "Store", "Joe's Market", -20, 20, 0, 34, 0, CEIL)
	-- the office at the back
	wallLine(st, cf, V2(6, 24), V2(6, 33.5), 0, CEIL, 0.5, { { 1.4, 5.6, 0, 7.8 } }, Color3.fromRGB(140, 130, 110))
	wallLine(st, cf, V2(6, 24), V2(19.5, 24), 0, CEIL, 0.5, nil, Color3.fromRGB(140, 130, 110))
	door(st, P(6, 0, 27.5) * CFrame.Angles(0, -math.pi / 2, 0), false)
	zone(cf, "Store office", "Joe's Market - Office", 6, 20, 24, 34, 0, CEIL)
	ceilingBulb(st, "Store office", P(13, CEIL - 0.13, 29).Position, { flicker = true }):SetAttribute("StartOn", false)
	lightSwitch(st, "Store office", P(6.31, 4.3, 25.6) * CFrame.Angles(0, -math.pi / 2, 0), "Office")
	local desk = part(st, "OfficeDesk", Vector3.new(5, 0.3, 2.4), P(14, 3.1, 32), Color3.fromRGB(90, 80, 70), Enum.Material.Wood)
	decor(st, "OfficeDeskBody", Vector3.new(4.8, 2.9, 2.2), P(14, 1.45, 32), Color3.fromRGB(70, 60, 50), Enum.Material.Wood)
	place("CRT_TV", face(17.6, 26, math.pi / 2) * CFrame.new(0, 0, 0), st)
	place("Chair", face(14, 29.8, math.pi), st)
	part(st, "Safe", Vector3.new(2.4, 3, 2.4), P(8.4, 1.5, 32.2), Color3.fromRGB(50, 52, 56), Enum.Material.DiamondPlate)
	spot("ClueSpot", CFrame.new(desk.Position + Vector3.new(-1, 0.15, 0)) * CFrame.Angles(0, -0.3, 0), { Spot = "Store_Office" })
	spot("AmmoSpot", CFrame.new(desk.Position + Vector3.new(1.4, 0.15, 0)))
	spotOn("BatterySpot", P(8.4, 5, 32.2).Position)
	textPlate(st, "EMPLOYEES ONLY", Vector3.new(2.6, 0.6, 0.05), P(5.7, 8.4, 27.5) * CFrame.Angles(0, math.pi / 2, 0), Color3.fromRGB(200, 190, 60), Color3.fromRGB(20, 20, 20), Enum.Font.GothamBlack)
	scrawl(st, P(-19.45, 6, 18) * CFrame.Angles(0, -math.pi / 2, 0), "SHE BUYS CANDY HERE", 10)
	landmark("Store", P(0, 0.5, 6).Position)
	-- outside: posters on the window, a phone box
	for i = 1, 3 do
		textPlate(st, pick({ "MISSING\nEMILY HART", "MISSING\nMARK  DANA\nROSA  THEO", "HAVE YOU\nSEEN THEM?" }), Vector3.new(1.4, 1.8, 0.04),
			P(-16 + i * 3, 5.6, -0.12) * CFrame.Angles(0, math.pi, rng:NextNumber(-0.1, 0.1)), Color3.fromRGB(230, 226, 210), Color3.fromRGB(30, 20, 20), Enum.Font.SpecialElite)
	end
	part(out, "PhoneBox", Vector3.new(3, 8, 3), CFrame.new(116, 4, -87), Color3.fromRGB(120, 20, 20), Enum.Material.Metal)
	decor(out, "PhoneBoxGlass", Vector3.new(3.1, 5, 3.1), CFrame.new(116, 5, -87), Color3.fromRGB(30, 40, 46), Enum.Material.Glass, { Transparency = 0.4 })
end

-- The park ------------------------------------------------------------------------------------------------------------------

local function swingSet(parent, cf)
	local frameColor = Color3.fromRGB(110, 40, 30)
	for s = -1, 1, 2 do
		for t = -1, 1, 2 do
			decor(parent, "SwingLeg", Vector3.new(0.4, 10.4, 0.4), cf * CFrame.new(s * 7, 4.9, t * 2.2) * CFrame.Angles(t * 0.22, 0, 0), frameColor, Enum.Material.Metal)
		end
		part(parent, "SwingFoot", Vector3.new(0.6, 9, 4.8), cf * CFrame.new(s * 7, 4.5, 0), frameColor, nil, { Transparency = 1 })
	end
	decor(parent, "SwingBar", Vector3.new(14.4, 0.45, 0.45), cf * CFrame.new(0, 9.9, 0), frameColor, Enum.Material.Metal)
	for i, u in ipairs({ -4, 0, 4 }) do
		local seat = Instance.new("Model")
		seat.Name = "Swing" .. i
		local pivot = cf * CFrame.new(u, 9.9, 0)
		for s = -1, 1, 2 do
			decor(seat, "SwingChain", Vector3.new(0.1, 7.6, 0.1), pivot * CFrame.new(s * 0.9, -3.8, 0), C.METAL, Enum.Material.Metal)
		end
		decor(seat, "SwingSeat", Vector3.new(2.2, 0.25, 0.9), pivot * CFrame.new(0, -7.7, 0), Color3.fromRGB(30, 30, 30), Enum.Material.Rubber)
		seat.WorldPivot = pivot
		seat.Parent = parent
		CollectionService:AddTag(seat, "HauntSwing")
	end
end

local function merryGoRound(parent, cf)
	local m = Instance.new("Model")
	m.Name = "MerryGoRound"
	part(m, "Platform", Vector3.new(0.5, 10, 10), cf * CFrame.new(0, 0.8, 0) * CFrame.Angles(0, 0, math.pi / 2), Color3.fromRGB(150, 50, 40), Enum.Material.DiamondPlate, { Shape = Enum.PartType.Cylinder })
	decor(m, "Hub", Vector3.new(0.8, 3.2, 0.8), cf * CFrame.new(0, 2.6, 0), C.METAL, Enum.Material.Metal)
	for i = 1, 4 do
		local a = i / 4 * math.pi * 2
		decor(m, "Handle", Vector3.new(0.2, 0.2, 4.4), cf * CFrame.Angles(0, a, 0) * CFrame.new(0, 3.6, -2.2), C.METAL, Enum.Material.Metal)
		decor(m, "HandlePost", Vector3.new(0.2, 2.6, 0.2), cf * CFrame.Angles(0, a, 0) * CFrame.new(0, 2.3, -4.2), C.METAL, Enum.Material.Metal)
	end
	m.WorldPivot = cf
	m.Parent = parent
	CollectionService:AddTag(m, "HauntMerry")
	return m
end

local function park(parent, out)
	local pk = folder(parent, "Park")
	K.setArea("Park")
	local x0, x1, z0, z1 = 222, 330, -40, 96
	lawn(out, x0, x1, z0, z1, Color3.fromRGB(38, 46, 28))
	ironFence(pk, Vector3.new(x0, 0, z0), Vector3.new(270, 0, z0), 4)
	ironFence(pk, Vector3.new(282, 0, z0), Vector3.new(x1, 0, z0), 4)
	ironFence(pk, Vector3.new(x0, 0, z1), Vector3.new(x1, 0, z1), 4)
	ironFence(pk, Vector3.new(x0, 0, z0), Vector3.new(x0, 0, 20), 4)
	ironFence(pk, Vector3.new(x0, 0, 32), Vector3.new(x0, 0, z1), 4)
	ironFence(pk, Vector3.new(x1, 0, z0), Vector3.new(x1, 0, z1), 4)
	textPlate(pk, "ELM STREET PARK", Vector3.new(8, 1.2, 0.2), CFrame.new(276, 5, z0) * CFrame.Angles(0, math.pi, 0), Color3.fromRGB(30, 50, 30), Color3.fromRGB(210, 200, 160), Enum.Font.Fondamento)
	for s = -1, 1, 2 do
		part(pk, "GatePost", Vector3.new(1, 5.6, 1), CFrame.new(276 + s * 6, 2.8, z0), IRON, Enum.Material.Metal)
	end
	-- paths
	decor(pk, "Path", Vector3.new(6, 0.09, 136), CFrame.new(276, 0.07, 28), Color3.fromRGB(96, 90, 80), Enum.Material.Slate, { CastShadow = false })
	decor(pk, "Path", Vector3.new(108, 0.09, 6), CFrame.new(276, 0.07, 26), Color3.fromRGB(96, 90, 80), Enum.Material.Slate, { CastShadow = false })
	-- the fountain, with a child on top
	local fountain = CFrame.new(276, 0, 26)
	part(pk, "FountainBasin", Vector3.new(1.6, 18, 18), fountain * CFrame.new(0, 0.8, 0) * CFrame.Angles(0, 0, math.pi / 2), STONE, Enum.Material.Slate, { Shape = Enum.PartType.Cylinder })
	decor(pk, "FountainWater", Vector3.new(0.2, 16.4, 16.4), fountain * CFrame.new(0, 1.62, 0) * CFrame.Angles(0, 0, math.pi / 2), Color3.fromRGB(16, 24, 22), Enum.Material.Glass,
		{ Shape = Enum.PartType.Cylinder, Reflectance = 0.4 })
	part(pk, "FountainPillar", Vector3.new(2, 6, 2), fountain * CFrame.new(0, 4.6, 0), STONE, Enum.Material.Slate)
	decor(pk, "StatueBody", Vector3.new(1.2, 2.4, 0.9), fountain * CFrame.new(0, 8.8, 0), MARBLE, Enum.Material.Marble)
	decor(pk, "StatueHead", Vector3.new(1, 1, 1), fountain * CFrame.new(0, 10.5, 0), MARBLE, Enum.Material.Marble, { Shape = Enum.PartType.Ball })
	decor(pk, "StatueStain", Vector3.new(0.3, 1.4, 0.05), fountain * CFrame.new(0.25, 10.1, -0.52), C.BLOOD)
	decor(pk, "StatueStain", Vector3.new(0.3, 1.4, 0.05), fountain * CFrame.new(-0.25, 10.1, -0.52), C.BLOOD)
	-- the playground
	swingSet(pk, CFrame.new(248, 0, 70))
	merryGoRound(pk, CFrame.new(246, 0, 44))
	part(pk, "SlideLadder", Vector3.new(2.4, 7, 0.5), CFrame.new(306, 3.5, 44) * CFrame.Angles(-0.2, 0, 0), Color3.fromRGB(40, 70, 120), Enum.Material.Metal)
	part(pk, "SlideTop", Vector3.new(3, 0.4, 3), CFrame.new(306, 6.8, 46), Color3.fromRGB(40, 70, 120), Enum.Material.Metal)
	part(pk, "Slide", Vector3.new(2.4, 0.3, 11), CFrame.new(306, 3.6, 52.2) * CFrame.Angles(-0.6, 0, 0), Color3.fromRGB(200, 170, 40), Enum.Material.Metal)
	part(pk, "Sandbox", Vector3.new(10, 0.8, 10), CFrame.new(236, 0.4, 82), Color3.fromRGB(150, 130, 90), Enum.Material.Sand)
	decor(pk, "Bucket", Vector3.new(0.9, 1, 0.9), CFrame.new(237, 1.2, 81), Color3.fromRGB(200, 40, 40), Enum.Material.Plastic)
	-- the gazebo
	local gz = CFrame.new(304, 0, 76)
	part(pk, "GazeboFloor", Vector3.new(0.8, 18, 18), gz * CFrame.new(0, 0.4, 0) * CFrame.Angles(0, 0, math.pi / 2), C.WOOD, Enum.Material.WoodPlanks, { Shape = Enum.PartType.Cylinder })
	for i = 1, 8 do
		local a = i / 8 * math.pi * 2
		part(pk, "GazeboPost", Vector3.new(0.6, 9, 0.6), gz * CFrame.new(math.cos(a) * 8.2, 5.2, math.sin(a) * 8.2), WHITE_TRIM, Enum.Material.Wood)
		if i ~= 6 then
			decor(pk, "GazeboRail", Vector3.new(0.3, 0.3, 6.2), gz * CFrame.Angles(0, -a - math.pi / 8 + math.pi / 2, 0) * CFrame.new(0, 3.4, -7.6), WHITE_TRIM, Enum.Material.Wood)
			part(pk, "GazeboBarrier", Vector3.new(0.3, 3.2, 6.2), gz * CFrame.Angles(0, -a - math.pi / 8 + math.pi / 2, 0) * CFrame.new(0, 2.4, -7.6), WHITE_TRIM, nil, { Transparency = 1 })
		end
	end
	for i = 0, 3 do
		local w = 19 - i * 4.5
		decor(pk, "GazeboRoof", Vector3.new(1, w, w), gz * CFrame.new(0, 9.9 + i * 0.9, 0) * CFrame.Angles(0, 0, math.pi / 2), Color3.fromRGB(60, 40, 36), Enum.Material.Slate, { Shape = Enum.PartType.Cylinder })
	end
	local table_ = part(pk, "GazeboTable", Vector3.new(0.3, 4, 4), gz * CFrame.new(0, 3, 0) * CFrame.Angles(0, 0, math.pi / 2), C.WOOD_DARK, Enum.Material.Wood, { Shape = Enum.PartType.Cylinder })
	decor(pk, "GazeboTableLeg", Vector3.new(0.6, 2.6, 0.6), gz * CFrame.new(0, 1.5, 0), C.WOOD_DARK, Enum.Material.Wood)
	spot("ClueSpot", gz * CFrame.new(0.4, 3.16, 0.2), { Spot = "Park_Gazebo" })
	lantern(pk, Vector3.new(304, 0.8, 76), "flicker")
	-- benches, lamps, trees, a doll waiting on a bench with a balloon
	bench(pk, CFrame.new(262, 0, 18) * CFrame.Angles(0, math.pi / 2, 0))
	bench(pk, CFrame.new(290, 0, 34) * CFrame.Angles(0, -math.pi / 2, 0))
	bench(pk, CFrame.new(268, 0, -20) * CFrame.Angles(0, math.pi / 2, 0))
	place("Doll", CFrame.new(262, 2, 18) * CFrame.Angles(0, -math.pi / 2, 0), pk)
	decor(pk, "BalloonString", Vector3.new(0.05, 7, 0.05), CFrame.new(262.4, 5.6, 19), Color3.fromRGB(220, 220, 220))
	decor(pk, "Balloon", Vector3.new(1.6, 1.9, 1.6), CFrame.new(262.4, 9.6, 19), Color3.fromRGB(190, 20, 20), Enum.Material.SmoothPlastic, { Shape = Enum.PartType.Ball })
	lantern(pk, Vector3.new(270, 0, 0), "on")
	lantern(pk, Vector3.new(282, 0, 56), "flicker")
	lantern(pk, Vector3.new(240, 0, 26), "dead")
	lantern(pk, Vector3.new(316, 0, 26), "on")
	for _ = 1, 16 do
		local p = Vector3.new(rng:NextNumber(x0 + 4, x1 - 4), 0, rng:NextNumber(z0 + 4, z1 - 4))
		if math.abs(p.X - 276) > 6 and math.abs(p.Z - 26) > 6 and (p - Vector3.new(304, 0, 76)).Magnitude > 12 and (p - Vector3.new(248, 0, 70)).Magnitude > 10 then
			deadTree(pk, p, rng:NextNumber(0.9, 1.3))
		end
	end
	zone(CFrame.identity, "Park", "Elm Street park", x0, x1, z0, z1, 0, 14, true)
	landmark("Park", Vector3.new(276, 0.5, -30))
end

-- The street, the field, the police car, the woods ---------------------------------------------------------------------------

local function policeCar(parent, cf)
	part(parent, "PoliceCar", Vector3.new(7, 2.6, 15), cf * CFrame.new(0, 2.1, 0), Color3.fromRGB(20, 20, 24), Enum.Material.Metal)
	decor(parent, "PoliceDoorPanel", Vector3.new(7.05, 1.4, 6), cf * CFrame.new(0, 2.3, -0.5), Color3.fromRGB(220, 220, 220), Enum.Material.Metal)
	part(parent, "PoliceCabin", Vector3.new(6.4, 2.2, 7.5), cf * CFrame.new(0, 4.5, -0.5), Color3.fromRGB(14, 14, 16), Enum.Material.Metal)
	decor(parent, "PoliceWindows", Vector3.new(6.5, 1.7, 7.6), cf * CFrame.new(0, 4.6, -0.5), Color3.fromRGB(16, 20, 24), Enum.Material.Glass, { Transparency = 0.25 })
	for s = -1, 1, 2 do
		local bar = decor(parent, "LightBar", Vector3.new(2.4, 0.5, 1), cf * CFrame.new(s * 1.3, 5.85, -0.5), s < 0 and Color3.fromRGB(255, 30, 30) or Color3.fromRGB(40, 80, 255), Enum.Material.Neon)
		local l = Instance.new("PointLight")
		l.Color = bar.Color
		l.Brightness = 2.2
		l.Range = 26
		l.Parent = bar
		CollectionService:AddTag(bar, FLICKER_TAG)
		bar:SetAttribute("FlickerSpeed", 6)
		K.streetLightTag(bar)
	end
	for sx = -1, 1, 2 do
		for sz = -1, 1, 2 do
			decor(parent, "Wheel", Vector3.new(1, 2.4, 2.4), cf * CFrame.new(sx * 3.3, 1.2, sz * 4.8), Color3.fromRGB(15, 15, 15), Enum.Material.Rubber, { Shape = Enum.PartType.Cylinder })
		end
	end
	decor(parent, "OpenDoor", Vector3.new(0.3, 2.6, 3.6), cf * CFrame.new(4.6, 3, -1.2) * CFrame.Angles(0, -0.9, 0), Color3.fromRGB(220, 220, 220), Enum.Material.Metal)
	-- tape around it, a chalk outline, the radio
	local corners = { Vector3.new(-9, 0, -12), Vector3.new(9, 0, -12), Vector3.new(9, 0, 12), Vector3.new(-9, 0, 12) }
	for i = 1, 4 do
		local a = (cf * CFrame.new(corners[i])).Position
		local b = (cf * CFrame.new(corners[i % 4 + 1])).Position
		part(parent, "TapePost", Vector3.new(0.3, 3.4, 0.3), CFrame.new(a + Vector3.new(0, 1.7, 0)), Color3.fromRGB(200, 120, 30), Enum.Material.Plastic)
		if i ~= 2 then
			decor(parent, "PoliceTape", Vector3.new(0.05, 0.4, (b - a).Magnitude), CFrame.lookAt((a + b) / 2, b) * CFrame.new(0, 3, 0), Color3.fromRGB(240, 210, 30), Enum.Material.SmoothPlastic)
		end
	end
	for i = 1, 10 do
		local a = i / 10 * math.pi * 2
		decor(parent, "Chalk", Vector3.new(0.15, 0.04, 1), cf * CFrame.new(6.5 + math.cos(a) * 1.2, 0.05, 6 + math.sin(a) * 2.6) * CFrame.Angles(0, -a, 0), Color3.fromRGB(220, 220, 210), nil, { CastShadow = false })
	end
	bloodPool(parent, (cf * CFrame.new(6.5, 0, 6)).Position, 1.4)
	spotOn("AmmoSpot", (cf * CFrame.new(0, 6, 9)).Position)
	landmark("Police car", (cf * CFrame.new(-6, 0.5, 0)).Position)
end

local function woods(parent, out)
	local wd = folder(parent, "Woods")
	K.setArea("Woods")
	lawn(out, -340, 340, 108, 208, Color3.fromRGB(30, 36, 24))
	-- the back fence along the yards (gaps where paths go into the trees)
	for _, seg in ipairs({ { -330, -152 }, { 152, 330 } }) do
		for x = seg[1], seg[2], 6 do
			if chance(0.8) and not (x > -48 and x < -32) and not (x > 232 and x < 250) then
				decor(wd, "Fence", Vector3.new(5.6, rng:NextNumber(5, 7), 0.3), CFrame.new(x, 3, 104) * CFrame.Angles(rng:NextNumber(-0.15, 0.15), 0, rng:NextNumber(-0.06, 0.06)),
					C.WOOD_DARK, Enum.Material.WoodPlanks)
			end
		end
	end
	-- trees, thicker the further back you go
	for _ = 1, 150 do
		local p = Vector3.new(rng:NextNumber(-335, 335), 0, rng:NextNumber(112, 204))
		local nearSomething = (p - Vector3.new(-60, 0, 150)).Magnitude < 10 or (p - Vector3.new(120, 0, 168)).Magnitude < 12 or (p - Vector3.new(-150, 0, 140)).Magnitude < 12
		if not nearSomething then
			if chance(0.45) then
				pine(wd, p)
			else
				deadTree(wd, p, rng:NextNumber(0.9, 1.5))
			end
		end
	end
	for _ = 1, 30 do
		rock(wd, Vector3.new(rng:NextNumber(-330, 330), 0, rng:NextNumber(110, 204)), rng:NextNumber(1.5, 4))
	end
	for _ = 1, 10 do
		local p = Vector3.new(rng:NextNumber(-320, 320), 0, rng:NextNumber(115, 200))
		part(wd, "FallenLog", Vector3.new(rng:NextNumber(10, 18), 1.6, 1.6), CFrame.new(p + Vector3.new(0, 0.8, 0)) * CFrame.Angles(0, rng:NextNumber(0, 6), 0) * CFrame.Angles(math.pi / 2, 0, math.pi / 2),
			C.WOOD_DARK, Enum.Material.Wood, { Shape = Enum.PartType.Cylinder })
	end
	-- the old well
	local well = Vector3.new(-60, 0, 150)
	part(wd, "Well", Vector3.new(3, 7, 7), CFrame.new(well + Vector3.new(0, 1.5, 0)) * CFrame.Angles(0, 0, math.pi / 2), STONE_DARK, Enum.Material.Slate, { Shape = Enum.PartType.Cylinder })
	decor(wd, "WellDark", Vector3.new(0.1, 5.6, 5.6), CFrame.new(well + Vector3.new(0, 3.02, 0)) * CFrame.Angles(0, 0, math.pi / 2), Color3.fromRGB(2, 2, 2), nil, { Shape = Enum.PartType.Cylinder })
	for s = -1, 1, 2 do
		decor(wd, "WellPost", Vector3.new(0.5, 6, 0.5), CFrame.new(well + Vector3.new(s * 3.2, 6, 0)), C.WOOD_DARK, Enum.Material.Wood)
	end
	decor(wd, "WellRoof", Vector3.new(8, 0.4, 5), CFrame.new(well + Vector3.new(0, 9.2, 0)), C.WOOD_DARK, Enum.Material.WoodPlanks)
	decor(wd, "WellRope", Vector3.new(0.12, 5, 0.12), CFrame.new(well + Vector3.new(0, 6.5, 0)), Color3.fromRGB(150, 130, 90), Enum.Material.Fabric)
	scrawl(wd, CFrame.new(well + Vector3.new(0, 2, -3.55)) * CFrame.Angles(0, math.pi, 0), "SHE CRIES DOWN THERE", 6)
	landmark("Woods", well + Vector3.new(0, 0.5, -10))
	-- a ring of stones and candles
	local ring = Vector3.new(120, 0, 168)
	for i = 1, 9 do
		local a = i / 9 * math.pi * 2
		part(wd, "RingStone", Vector3.new(1.4, rng:NextNumber(2.5, 4.5), 1.2), CFrame.new(ring + Vector3.new(math.cos(a) * 7, 1.5, math.sin(a) * 7)) * CFrame.Angles(0, -a, rng:NextNumber(-0.1, 0.1)), STONE_DARK, Enum.Material.Slate)
		candle(wd, ring + Vector3.new(math.cos(a + 0.3) * 5.4, 0, math.sin(a + 0.3) * 5.4), i % 3 ~= 0, 0.7)
	end
	part(wd, "AltarStone", Vector3.new(4, 1.6, 2.4), CFrame.new(ring + Vector3.new(0, 0.8, 0)), STONE_DARK, Enum.Material.Slate)
	place("Doll", CFrame.new(ring + Vector3.new(0, 1.6, 0)) * CFrame.Angles(0, 2, 0), wd)
	bloodPool(wd, ring + Vector3.new(0.5, 0, 2), 1.2)
	-- the explorers' camp: a tent, a cold fire, their stuff
	local camp = Vector3.new(-150, 0, 140)
	local tent = Instance.new("WedgePart")
	tent.Name = "Tent"
	tent.Anchored = true
	tent.Size = Vector3.new(6, 4.5, 4)
	tent.CFrame = CFrame.new(camp + Vector3.new(0, 2.25, -2))
	tent.Color = Color3.fromRGB(60, 90, 60)
	tent.Material = Enum.Material.Fabric
	tent.Parent = wd
	local tent2 = tent:Clone()
	tent2.CFrame = CFrame.new(camp + Vector3.new(0, 2.25, 2)) * CFrame.Angles(0, math.pi, 0)
	tent2.Parent = wd
	for i = 1, 6 do
		local a = i / 6 * math.pi * 2
		decor(wd, "FireStone", Vector3.new(0.8, 0.6, 0.8), CFrame.new(camp + Vector3.new(8 + math.cos(a) * 1.6, 0.3, math.sin(a) * 1.6)), STONE_DARK, Enum.Material.Slate)
	end
	decor(wd, "Ashes", Vector3.new(2.4, 0.2, 2.4), CFrame.new(camp + Vector3.new(8, 0.1, 0)), Color3.fromRGB(30, 28, 26), Enum.Material.Slate)
	decor(wd, "Backpack", Vector3.new(1.6, 2, 1), CFrame.new(camp + Vector3.new(4, 1, 3)) * CFrame.Angles(0.3, 0.4, 0), Color3.fromRGB(150, 60, 30), Enum.Material.Fabric)
	decor(wd, "SleepingBag", Vector3.new(2, 0.5, 6), CFrame.new(camp + Vector3.new(-5, 0.25, 0)) * CFrame.Angles(0, 0.3, 0), Color3.fromRGB(40, 50, 100), Enum.Material.Fabric)
	textPlate(wd, "MARK + DANA + ROSA + THEO\nBLACKWOOD OR BUST", Vector3.new(3.4, 1.2, 0.05), CFrame.new(camp + Vector3.new(4, 1.2, 3.55)), Color3.fromRGB(150, 60, 30), Color3.fromRGB(240, 230, 200), Enum.Font.PermanentMarker, false, true)
	spot("BatterySpot", CFrame.new(camp + Vector3.new(4.6, 0.05, 1.4)))
	spot("AmmoSpot", CFrame.new(camp + Vector3.new(-5, 0.55, -2)))
	-- a noose in a tree
	deadTree(wd, Vector3.new(40, 0, 136), 1.4)
	decor(wd, "NooseBranch", Vector3.new(8, 0.6, 0.6), CFrame.new(43, 16, 136), C.WOOD_DARK, Enum.Material.Wood)
	decor(wd, "Noose", Vector3.new(0.15, 6, 0.15), CFrame.new(45, 13, 136), Color3.fromRGB(150, 130, 90), Enum.Material.Fabric)
	decor(wd, "NooseLoop", Vector3.new(0.15, 1.4, 1.4), CFrame.new(45, 9.6, 136) * CFrame.Angles(0, 0, math.pi / 2), Color3.fromRGB(150, 130, 90), Enum.Material.Fabric, { Shape = Enum.PartType.Cylinder, Transparency = 0.2 })
	-- crosses made of sticks
	for _ = 1, 6 do
		local p = Vector3.new(rng:NextNumber(-300, 300), 0, rng:NextNumber(150, 200))
		decor(wd, "StickCross", Vector3.new(0.3, 3.4, 0.3), CFrame.new(p + Vector3.new(0, 1.7, 0)) * CFrame.Angles(0, 0, rng:NextNumber(-0.2, 0.2)), C.WOOD_DARK, Enum.Material.Wood)
		decor(wd, "StickCross", Vector3.new(1.6, 0.25, 0.25), CFrame.new(p + Vector3.new(0, 2.6, 0)), C.WOOD_DARK, Enum.Material.Wood)
	end
	for i, seg in ipairs({ { -340, -110 }, { -110, 110 }, { 110, 340 } }) do
		zone(CFrame.identity, "Woods" .. i, "The woods", seg[1], seg[2], 104, 208, 0, 16, true)
	end
end

local function street(parent, out)
	local sf = folder(parent, "Street")
	K.setArea("Street")
	-- more lamps along the longer street
	for i, x in ipairs({ -320, -265, -210, -160, 160, 215, 265, 320 }) do
		streetLamp(sf, Vector3.new(x, 0, -44), (i % 3 == 0) and "flicker" or ((i == 4 or i == 7) and "dead" or "on"), Vector3.new(0, 0, -1))
	end
	for i, x in ipairs({ -300, -220, -120, 60, 130, 200, 270 }) do
		streetLamp(sf, Vector3.new(x, 0, -84), (i % 2 == 0) and "flicker" or (i == 5 and "dead" or "on"), Vector3.new(0, 0, 1))
	end
	-- cars, one burned out
	local cars = { { -200, -54, 0.06 }, { 140, -75, math.pi + 0.1 }, { 240, -54, -0.05 }, { -280, -75, math.pi } }
	for i, c in ipairs(cars) do
		local cf = CFrame.new(c[1], 0, c[2]) * CFrame.Angles(0, math.pi / 2 + c[3], 0)
		local color = i == 3 and Color3.fromRGB(26, 24, 22) or pick(K.CAR_COLORS)
		part(sf, "Car", Vector3.new(7, 2.6, 15), cf * CFrame.new(0, 2.1, 0), color, i == 3 and Enum.Material.CorrodedMetal or Enum.Material.Metal)
		part(sf, "CarCabin", Vector3.new(6.4, 2.2, 7.5), cf * CFrame.new(0, 4.5, -0.5), color:Lerp(Color3.new(0, 0, 0), 0.3), Enum.Material.Metal)
		for sx = -1, 1, 2 do
			for sz = -1, 1, 2 do
				decor(sf, "Wheel", Vector3.new(1, 2.4, 2.4), cf * CFrame.new(sx * 3.3, 1.2, sz * 4.8), Color3.fromRGB(15, 15, 15), Enum.Material.Rubber, { Shape = Enum.PartType.Cylinder })
			end
		end
	end
	policeCar(sf, CFrame.new(168, 0, -62) * CFrame.Angles(0, math.pi / 2 + 0.35, 0))
	-- a bus stop and a billboard
	part(sf, "BusShelter", Vector3.new(10, 0.3, 4), CFrame.new(-100, 8, -86), C.METAL_DARK, Enum.Material.Metal)
	part(sf, "BusShelterBack", Vector3.new(10, 7, 0.2), CFrame.new(-100, 4, -88), Color3.fromRGB(30, 40, 46), Enum.Material.Glass, { Transparency = 0.4 })
	bench(sf, CFrame.new(-100, 0, -87.2))
	textPlate(sf, "BUS STOP", Vector3.new(2, 0.8, 0.1), CFrame.new(-94, 7, -84), Color3.fromRGB(20, 60, 120), Color3.fromRGB(240, 240, 240), Enum.Font.GothamBold)
	part(sf, "BillboardPost", Vector3.new(1, 16, 1), CFrame.new(220, 8, -130), C.METAL_DARK, Enum.Material.Metal)
	textPlate(sf, "BLACKWOOD\nA GOOD PLACE TO LIVE", Vector3.new(24, 9, 0.5), CFrame.new(220, 20, -130) * CFrame.Angles(0, math.pi, 0), Color3.fromRGB(200, 190, 160), Color3.fromRGB(60, 50, 40), Enum.Font.Fondamento)
	scrawl(sf, CFrame.new(220, 18, -129.7), "NO IT ISN'T", 12)
	-- the field south of the street
	lawn(out, 115, 340, -228, -90, DEAD_GRASS)
	lawn(out, -188, -125, -228, -168, DEAD_GRASS)
	for _ = 1, 26 do
		local p = Vector3.new(rng:NextNumber(118, 335), 0, rng:NextNumber(-225, -100))
		if (p - Vector3.new(220, 0, -130)).Magnitude > 8 then
			deadTree(sf, p, rng:NextNumber(0.9, 1.4))
		end
	end
	for _ = 1, 14 do
		pine(sf, Vector3.new(rng:NextNumber(-335, 335), 0, rng:NextNumber(-226, -218)))
	end
	for _ = 1, 8 do
		pine(sf, Vector3.new(rng:NextNumber(-335, -305), 0, rng:NextNumber(-210, -95)))
	end
	-- the back yards and the street (outdoor zones for the ghosts)
	zone(CFrame.identity, "Elm Street", "Elm Street", -340, 340, -90, -40, 0, 16, true)
	zone(CFrame.identity, "South field", "The field", 112, 340, -228, -90, 0, 16, true)
	K.setArea("Houses")
	zone(CFrame.identity, "West yards", "Back yards", -330, -80, -40, 104, 0, 16, true)
	zone(CFrame.identity, "East yards", "Back yards", 80, 222, -40, 104, 0, 16, true)
	K.setArea("Apartments")
	zone(CFrame.identity, "Apartment yard", "Behind Blackwood Apartments", -80, 80, 35.2, 104, 0, 16, true)
end

-- Public ------------------------------------------------------------------------------------------------------------------------

-- Build everything outside the apartments. map: Workspace.Map (in the making); out: its Outside folder.
function Town.build(map, out)
	local town = folder(map, "Town")
	for _, def in ipairs(HOUSES) do
		house(town, out, def)
	end
	church(town, out)
	cemetery(town, out)
	store(town, out)
	park(town, out)
	street(town, out)
	woods(town, out)
	K.setArea("Apartments")
	return town
end

-- Shared with MapService (the apartments get the same lamps, paintings and candles).
Town.painting, Town.sconce, Town.chandelier, Town.candle, Town.lantern = painting, sconce, chandelier, candle, lantern

return Town
