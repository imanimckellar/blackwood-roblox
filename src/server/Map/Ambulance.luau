-- ServerScriptService > Server > Map > Ambulance
-- The team's vehicle on Elm Street: an old box ambulance turned into a ghost hunters' base.
-- Built from parts (no import needed): a cutaway cab, a square patient box with rounded edges,
-- dual rear wheels with rims and lug nuts, red stripes, the Star of Life, emergency lights,
-- mirrors, wipers, grille, bumpers, compartment doors, the side door slid open and both back
-- doors swung out. Inside: the monitor desk, a bench, cabinets, a gurney and a ceiling light.
--
-- Ambulance.build(parent, cf) -> Model "TeamVan". cf: the middle of the footprint on the road.
-- Local frame: X across (+X = the kerb side, with the side door), Y up, the cab at -Z, the back
-- doors at +Z (as the old van mesh, so the spawns, the ammo crate and the van zone still fit).

local K = require(script.Parent:WaitForChild("MapKit"))

local Ambulance = {}

local WHITE = Color3.fromRGB(214, 212, 204)
local WHITE_IN = Color3.fromRGB(196, 198, 196)
local RED = Color3.fromRGB(156, 22, 20)
local BLUE = Color3.fromRGB(28, 72, 160)
local CHROME = Color3.fromRGB(176, 178, 182)
local STEEL = Color3.fromRGB(96, 98, 104)
local BLACK = Color3.fromRGB(20, 20, 22)
local RUBBER = Color3.fromRGB(18, 18, 18)
local GLASS = Color3.fromRGB(22, 28, 34)
local SEAT = Color3.fromRGB(30, 40, 58)
local GRIME = Color3.fromRGB(92, 84, 70)
local RUST = Color3.fromRGB(96, 52, 30)
local AMBER = Color3.fromRGB(255, 150, 40)
local LAMP_RED = Color3.fromRGB(255, 40, 32)
local LAMP_WHITE = Color3.fromRGB(255, 244, 222)
local SCREEN = Color3.fromRGB(10, 26, 24)
local SCREEN_TEXT = Color3.fromRGB(90, 255, 200)

local DOOR_OPEN = math.rad(105)

function Ambulance.build(parent, cf)
	local model = Instance.new("Model")
	model.Name = "TeamVan"
	model.Parent = parent

	-- solid / decor parts in the vehicle's local frame
	local function S(name, size, at, color, material, props)
		return K.part(model, name, size, cf * at, color, material or Enum.Material.SmoothPlastic, props)
	end
	local function D(name, size, at, color, material, props)
		local p = K.decor(model, name, size, cf * at, color, material or Enum.Material.SmoothPlastic, props)
		p.CastShadow = false
		return p
	end
	local function T(x, y, z)
		return CFrame.new(x, y, z)
	end
	-- a cylinder along local X (wheels, rods across), Z (rails, edges) or Y (posts)
	local function rodX(name, d, len, at, color, material, solid)
		return (solid and S or D)(name, Vector3.new(len, d, d), at, color, material, { Shape = Enum.PartType.Cylinder })
	end
	local function rodZ(name, d, len, at, color, material, solid)
		return (solid and S or D)(name, Vector3.new(len, d, d), at * CFrame.Angles(0, math.pi / 2, 0), color, material, { Shape = Enum.PartType.Cylinder })
	end
	local function rodY(name, d, len, at, color, material, solid)
		return (solid and S or D)(name, Vector3.new(len, d, d), at * CFrame.Angles(0, 0, math.pi / 2), color, material, { Shape = Enum.PartType.Cylinder })
	end
	local function lamp(name, size, at, color, light)
		local p = D(name, size, at, color, Enum.Material.Neon)
		if light then
			local l = Instance.new(light.class or "PointLight")
			for k, v in pairs(light) do
				if k ~= "class" then
					l[k] = v
				end
			end
			l.Parent = p
		end
		return p
	end
	-- a side-facing text plate (side = 1 kerb side, -1 street side)
	local function sideText(text, size, side, y, z, color, font, out)
		local at = T(side * (out or 3.86), y, z) * CFrame.Angles(0, -side * math.pi / 2, 0)
		local plate, label = K.textPlate(model, text, size, cf * at, WHITE, color, font or Enum.Font.GothamBlack, false, true)
		plate.Name = "Lettering"
		return plate, label
	end

	-- Chassis -------------------------------------------------------------------------------------------------
	for _, x in ipairs({ -1.6, 1.6 }) do
		D("FrameRail", Vector3.new(0.5, 0.7, 17.6), T(x, 1.55, -0.4), BLACK, Enum.Material.Metal)
	end
	D("Axle", Vector3.new(5.2, 0.4, 0.4), T(0, 1.45, -6.6), BLACK, Enum.Material.Metal)
	D("Axle", Vector3.new(5.2, 0.5, 0.5), T(0, 1.45, 5.4), BLACK, Enum.Material.Metal)
	D("Differential", Vector3.new(1.2, 1.0, 1.1), T(0, 1.45, 5.4), BLACK, Enum.Material.Metal)
	rodZ("Exhaust", 0.36, 1.2, T(-2.7, 1.25, 8.2), STEEL, Enum.Material.Metal)
	D("FuelTank", Vector3.new(1.4, 1.0, 2.6), T(-2.2, 1.7, 1.2), BLACK, Enum.Material.Metal)

	-- Wheels (front singles, rear duals) --------------------------------------------------------------------
	local function wheel(x, z, width, side, dish)
		rodX("Tire", 2.9, width, T(x, 1.45, z), RUBBER, Enum.Material.Rubber, true)
		rodX("Sidewall", 2.5, width + 0.04, T(x, 1.45, z), Color3.fromRGB(30, 30, 30), Enum.Material.Rubber)
		local face = x + side * (width / 2 + 0.03)
		rodX("Rim", 1.7, 0.08, T(face - side * (dish or 0), 1.45, z), CHROME, Enum.Material.Metal, false)
		rodX("RimDish", 1.25, 0.1, T(face - side * ((dish or 0) + 0.03), 1.45, z), STEEL, Enum.Material.Metal)
		rodX("Hub", 0.62, 0.22, T(face - side * (dish or 0), 1.45, z), CHROME, Enum.Material.Metal)
		for i = 0, 7 do
			local a = i / 8 * math.pi * 2
			rodX("LugNut", 0.13, 0.26, T(face - side * (dish or 0), 1.45 + math.sin(a) * 0.45, z + math.cos(a) * 0.45), CHROME, Enum.Material.Metal)
		end
	end
	for _, side in ipairs({ -1, 1 }) do
		wheel(side * 3.05, -6.6, 1.0, side)
		wheel(side * 3.25, 5.4, 0.85, side, 0.25)
		wheel(side * 2.35, 5.4, 0.85, side)
		-- mud flap behind the rear wheels
		D("MudFlap", Vector3.new(1.8, 1.0, 0.08), T(side * 2.8, 1.05, 7.2), RUBBER, Enum.Material.Rubber)
	end

	-- The patient box (module) --------------------------------------------------------------------------------
	local MZ0, MZ1, MY0, MY1, MX = -1.8, 8.4, 2.9, 10.0, 3.8
	local MZC, ML, MH = (MZ0 + MZ1) / 2, MZ1 - MZ0, MY1 - MY0
	local MYC = (MY0 + MY1) / 2
	S("ModuleFloor", Vector3.new(MX * 2, 0.3, ML), T(0, MY0 + 0.15, MZC), WHITE, Enum.Material.SmoothPlastic)
	D("FloorPlate", Vector3.new(MX * 2 - 0.6, 0.05, ML - 0.4), T(0, MY0 + 0.32, MZC + 0.1), Color3.fromRGB(120, 122, 124), Enum.Material.DiamondPlate)
	S("ModuleRoof", Vector3.new(MX * 2, 0.3, ML), T(0, MY1 - 0.15, MZC), WHITE)
	S("Bulkhead", Vector3.new(MX * 2, MH, 0.25), T(0, MYC, MZ0 + 0.125), WHITE)
	S("WallStreet", Vector3.new(0.25, MH, ML), T(-MX + 0.125, MYC, MZC), WHITE)
	-- kerb side wall with the side door opening (z 0.2..3.2, up to y 9.0)
	local DZ0, DZ1, DTOP = 0.2, 3.2, 9.0
	S("WallKerb", Vector3.new(0.25, MH, DZ0 - MZ0), T(MX - 0.125, MYC, (MZ0 + DZ0) / 2), WHITE)
	S("WallKerb", Vector3.new(0.25, MH, MZ1 - DZ1), T(MX - 0.125, MYC, (DZ1 + MZ1) / 2), WHITE)
	S("WallKerb", Vector3.new(0.25, MY1 - DTOP, DZ1 - DZ0), T(MX - 0.125, (DTOP + MY1) / 2, (DZ0 + DZ1) / 2), WHITE)
	-- rounded edges: along the roof, down the corners
	for _, x in ipairs({ -MX + 0.15, MX - 0.15 }) do
		rodZ("Edge", 0.55, ML, T(x, MY1 - 0.15, MZC), WHITE)
		for _, z in ipairs({ MZ0 + 0.15, MZ1 - 0.15 }) do
			rodY("Edge", 0.55, MH, T(x, MYC, z), WHITE)
		end
	end
	rodX("Edge", 0.55, MX * 2 - 0.3, T(0, MY1 - 0.15, MZ0 + 0.15), WHITE)
	rodX("Edge", 0.55, MX * 2 - 0.3, T(0, MY1 - 0.15, MZ1 - 0.15), WHITE)
	-- the rubber seal round the back opening
	D("DoorSeal", Vector3.new(MX * 2 - 0.5, 0.18, 0.12), T(0, MY1 - 0.5, MZ1 + 0.02), BLACK, Enum.Material.Rubber)
	for _, x in ipairs({ -MX + 0.3, MX - 0.3 }) do
		D("DoorSeal", Vector3.new(0.14, MH - 0.8, 0.12), T(x, MYC - 0.1, MZ1 + 0.02), BLACK, Enum.Material.Rubber)
		D("Hinge", Vector3.new(0.3, 0.5, 0.25), T(x * 1.1, MY0 + 1.3, MZ1 + 0.25), CHROME, Enum.Material.Metal)
		D("Hinge", Vector3.new(0.3, 0.5, 0.25), T(x * 1.1, MY1 - 1.4, MZ1 + 0.25), CHROME, Enum.Material.Metal)
	end

	-- skirts with compartment doors under the box, open over the rear wheels (z 3.9..6.9)
	for _, side in ipairs({ -1, 1 }) do
		for _, seg in ipairs({ { MZ0, 3.9 }, { 6.9, MZ1 } }) do
			local z0, z1 = seg[1], seg[2]
			S("Skirt", Vector3.new(0.25, 1.3, z1 - z0), T(side * (MX - 0.125), 2.25, (z0 + z1) / 2), WHITE)
			D("SkirtShadow", Vector3.new(0.05, 0.08, z1 - z0), T(side * (MX + 0.02), 1.62, (z0 + z1) / 2), BLACK)
		end
		-- compartment doors: outlines and chrome latches
		for _, c in ipairs({ { -1.1, 1.2 }, { 1.4, 3.6 } }) do
			local z0, z1 = c[1], c[2]
			local x = side * (MX + 0.02)
			D("Seam", Vector3.new(0.04, 0.05, z1 - z0), T(x, 2.75, (z0 + z1) / 2), BLACK)
			D("Seam", Vector3.new(0.04, 0.05, z1 - z0), T(x, 1.8, (z0 + z1) / 2), BLACK)
			D("Seam", Vector3.new(0.04, 1.0, 0.05), T(x, 2.28, z0), BLACK)
			D("Seam", Vector3.new(0.04, 1.0, 0.05), T(x, 2.28, z1), BLACK)
			D("Latch", Vector3.new(0.08, 0.14, 0.45), T(x + side * 0.03, 2.5, (z0 + z1) / 2), CHROME, Enum.Material.Metal)
		end
		-- the black flare over the rear wheels
		D("Flare", Vector3.new(0.3, 0.28, 2.0), T(side * (MX + 0.05), 3.05, 5.4), BLACK, Enum.Material.Rubber)
		for _, s in ipairs({ -1, 1 }) do
			D("Flare", Vector3.new(0.3, 0.28, 1.0), T(side * (MX + 0.05), 2.65, 5.4 + s * 1.3) * CFrame.Angles(-s * math.rad(50), 0, 0), BLACK, Enum.Material.Rubber)
		end
		D("WheelWell", Vector3.new(1.9, 0.1, 3.2), T(side * 2.8, MY0 - 0.06, 5.4), BLACK)
	end

	-- livery: red stripes, the Star of Life, lettering, grime
	for _, side in ipairs({ -1, 1 }) do
		local x = side * (MX + 0.03)
		local spans = side < 0 and { { MZ0, MZ1 } } or { { MZ0, DZ0 }, { DZ1, MZ1 } }
		for _, sp in ipairs(spans) do
			local z0, z1 = sp[1], sp[2]
			D("Stripe", Vector3.new(0.05, 0.75, z1 - z0), T(x, 5.3, (z0 + z1) / 2), RED)
			D("Pinstripe", Vector3.new(0.05, 0.16, z1 - z0), T(x, 5.95, (z0 + z1) / 2), RED)
			D("RoofStripe", Vector3.new(0.05, 0.3, z1 - z0), T(x, 9.25, (z0 + z1) / 2), RED)
		end
		-- the Star of Life: three crossed blue bars and the white staff
		local sz = side < 0 and 5.9 or 7.4
		for i = 0, 2 do
			D("StarOfLife", Vector3.new(0.05, 1.9, 0.55), T(x + side * 0.01, 7.55, sz) * CFrame.Angles(i * math.pi / 3, 0, 0), BLUE)
		end
		D("StarStaff", Vector3.new(0.06, 1.3, 0.09), T(x + side * 0.03, 7.55, sz), WHITE)
		D("StarBorder", Vector3.new(0.04, 2.15, 0.75), T(x - side * 0.005, 7.55, sz), WHITE)
		-- lettering
		if side < 0 then
			sideText("BLACKWOOD", Vector3.new(4.8, 0.95, 0.05), side, 4.35, 1.8, RED)
			sideText("PARANORMAL RESPONSE UNIT", Vector3.new(5.4, 0.45, 0.05), side, 6.55, 2.6, Color3.fromRGB(40, 40, 44), Enum.Font.GothamBold)
		else
			-- the kerb side's lettering rides on the slid-back side door
			sideText("BLACKWOOD", Vector3.new(2.7, 0.6, 0.05), side, 4.35, 4.9, RED, nil, 4.12)
			sideText("PARANORMAL RESPONSE", Vector3.new(2.7, 0.4, 0.05), side, 6.5, 4.9, Color3.fromRGB(40, 40, 44), Enum.Font.GothamBold, 4.12)
		end
		-- lights along the box: white scene lights high up, amber and red markers low
		for _, z in ipairs({ -0.6, 7.4 }) do
			D("SceneLight", Vector3.new(0.12, 0.45, 1.2), T(x + side * 0.04, 9.55, z), Color3.fromRGB(200, 204, 206), Enum.Material.Glass)
		end
		lamp("Marker", Vector3.new(0.1, 0.18, 0.35), T(x + side * 0.03, 3.3, MZ0 + 0.4), AMBER)
		lamp("Marker", Vector3.new(0.1, 0.18, 0.35), T(x + side * 0.03, 3.3, MZ1 - 0.4), LAMP_RED)
		if side < 0 then
			lamp("Marker", Vector3.new(0.1, 0.18, 0.35), T(x + side * 0.03, 3.3, 2.0), AMBER)
		end
		-- grime running down from the roof and rust at the bottom
		for i = 1, 5 do
			local z = MZ0 + 0.8 + (i - 1) * (ML - 1.6) / 4 + (i % 2) * 0.4
			if side < 0 or z < DZ0 - 0.2 or z > DZ1 + 0.2 then
				D("Grime", Vector3.new(0.04, 0.9 + (i % 3) * 0.5, 0.12), T(x + side * 0.02, 8.6 - (i % 3) * 0.25, z), GRIME, Enum.Material.SmoothPlastic, { Transparency = 0.7 })
			end
		end
		D("Rust", Vector3.new(0.04, 0.35, 1.6), T(x + side * 0.02, MY0 + 0.25, 7.6), RUST, Enum.Material.CorrodedMetal, { Transparency = 0.25 })
	end
	-- the front of the box, above the cab: light bar and markers
	for i, x in ipairs({ -3.1, -1.6, 0, 1.6, 3.1 }) do
		local color = (i == 3) and LAMP_WHITE or LAMP_RED
		D("LightHousing", Vector3.new(1.25, 0.7, 0.14), T(x, 9.35, MZ0 - 0.04), BLACK)
		lamp("EmergencyLight", Vector3.new(1.05, 0.5, 0.1), T(x, 9.35, MZ0 - 0.1), color)
	end
	for _, x in ipairs({ -2.4, -0.8, 0.8, 2.4 }) do
		lamp("Clearance", Vector3.new(0.3, 0.14, 0.08), T(x, MY1 - 0.08, MZ0 - 0.08), AMBER)
	end
	D("Stripe", Vector3.new(MX * 2 - 0.3, 0.4, 0.05), T(0, 8.4, MZ0 - 0.03), RED)
	-- the back corners: tall red tail lamps, and the top lights
	for _, s in ipairs({ -1, 1 }) do
		D("TailHousing", Vector3.new(0.5, 2.0, 0.12), T(s * (MX - 0.32), 4.4, MZ1 + 0.3), BLACK)
		lamp("TailLight", Vector3.new(0.38, 0.6, 0.1), T(s * (MX - 0.32), 4.95, MZ1 + 0.36), LAMP_RED)
		lamp("TailLight", Vector3.new(0.38, 0.55, 0.1), T(s * (MX - 0.32), 4.3, MZ1 + 0.36), AMBER)
		lamp("TailLight", Vector3.new(0.38, 0.5, 0.1), T(s * (MX - 0.32), 3.7, MZ1 + 0.36), LAMP_WHITE)
		lamp("EmergencyLight", Vector3.new(0.9, 0.4, 0.1), T(s * 2.6, MY1 - 0.12, MZ1 + 0.18), LAMP_RED)
	end
	lamp("EmergencyLight", Vector3.new(1.2, 0.4, 0.1), T(0, MY1 - 0.12, MZ1 + 0.18), AMBER)
	-- the rear step bumper (diamond plate) and the grab handles
	S("RearStep", Vector3.new(MX * 2 - 0.2, 0.35, 1.1), T(0, 2.05, MZ1 + 0.5), Color3.fromRGB(150, 152, 156), Enum.Material.DiamondPlate)
	D("StepEdge", Vector3.new(MX * 2 - 0.2, 0.5, 0.12), T(0, 1.85, MZ1 + 1.05), BLACK, Enum.Material.Metal)
	for _, s in ipairs({ -1, 1 }) do
		rodY("GrabBar", 0.16, 2.2, T(s * (MX - 0.55), 6.6, MZ1 + 0.18), CHROME, Enum.Material.Metal)
	end

	-- the back doors, swung out against the sides
	for _, s in ipairs({ -1, 1 }) do
		local hinge = cf * T(s * MX, 6.45, MZ1 + 0.1) * CFrame.Angles(0, s * DOOR_OPEN, 0)
		-- door frame: x from the hinge toward the middle when closed
		local function dp(name, size, x, y, z, color, material, solid, props)
			local at = hinge * T(-s * x, y, z)
			if solid then
				return K.part(model, name, size, at, color, material or Enum.Material.SmoothPlastic, props)
			end
			local p = K.decor(model, name, size, at, color, material or Enum.Material.SmoothPlastic, props)
			p.CastShadow = false
			return p
		end
		local W2 = MX - 0.05
		dp("BackDoor", Vector3.new(W2, 6.5, 0.2), W2 / 2, 0, 0, WHITE, nil, true)
		dp("DoorInner", Vector3.new(W2 - 0.4, 6.0, 0.05), W2 / 2, 0, -0.12, WHITE_IN)
		dp("DoorWindowFrame", Vector3.new(2.3, 1.9, 0.05), W2 / 2 + 0.1, 1.85, 0.12, BLACK, Enum.Material.Rubber)
		dp("DoorWindow", Vector3.new(2.1, 1.7, 0.06), W2 / 2 + 0.1, 1.85, 0.13, GLASS, Enum.Material.Glass, false, { Transparency = 0.35 })
		dp("DoorStripe", Vector3.new(W2, 0.75, 0.05), W2 / 2, 5.3 - 6.45, 0.12, RED)
		dp("DoorPinstripe", Vector3.new(W2, 0.16, 0.05), W2 / 2, 5.95 - 6.45, 0.12, RED)
		dp("DoorHandle", Vector3.new(0.6, 0.16, 0.12), W2 - 0.4, -0.3, 0.16, CHROME, Enum.Material.Metal)
		dp("DoorReflector", Vector3.new(1.4, 0.3, 0.05), W2 / 2, -2.6, 0.12, LAMP_RED, Enum.Material.Neon)
		if s > 0 then
			-- someone dragged a hand down this one
			dp("Smear", Vector3.new(0.5, 1.6, 0.04), 1.2, 0.4, 0.13, Color3.fromRGB(70, 8, 6), Enum.Material.SmoothPlastic, false, { Transparency = 0.15 })
		end
	end

	-- the side door, slid back along the kerb side
	S("SideDoor", Vector3.new(0.2, DTOP - MY0 - 0.3, DZ1 - DZ0), T(MX + 0.18, (MY0 + 0.3 + DTOP) / 2, DZ1 + (DZ1 - DZ0) / 2 + 0.2), WHITE)
	D("SideDoorWindow", Vector3.new(0.06, 1.4, 2.0), T(MX + 0.3, 7.6, DZ1 + (DZ1 - DZ0) / 2 + 0.2), GLASS, Enum.Material.Glass, { Transparency = 0.35 })
	D("SideDoorStripe", Vector3.new(0.05, 0.75, DZ1 - DZ0), T(MX + 0.3, 5.3, DZ1 + (DZ1 - DZ0) / 2 + 0.2), RED)
	D("SideDoorTrack", Vector3.new(0.12, 0.12, 6.4), T(MX + 0.1, DTOP + 0.15, 3.4), BLACK, Enum.Material.Metal)
	D("SideStep", Vector3.new(0.9, 0.2, DZ1 - DZ0), T(MX - 0.1, MY0 - 0.15, (DZ0 + DZ1) / 2), Color3.fromRGB(150, 152, 156), Enum.Material.DiamondPlate)

	-- inside the box ------------------------------------------------------------------------------------------
	local FLOOR = MY0 + 0.32
	-- the monitor desk against the bulkhead, its screens looking out the back
	S("Desk", Vector3.new(6.6, 0.2, 1.5), T(0, FLOOR + 2.5, MZ0 + 1.0), Color3.fromRGB(46, 48, 52), Enum.Material.Metal)
	D("DeskFront", Vector3.new(6.6, 2.4, 0.1), T(0, FLOOR + 1.2, MZ0 + 1.6), Color3.fromRGB(36, 38, 42), Enum.Material.Metal)
	local readouts = { "EMF  0.4 mG", "THERMAL  -3°C", "EVP  ● REC" }
	for i, x in ipairs({ -2.2, 0, 2.2 }) do
		D("Monitor", Vector3.new(1.9, 1.3, 0.3), T(x, FLOOR + 3.4, MZ0 + 0.55), BLACK)
		local plate = K.textPlate(model, readouts[i], Vector3.new(1.7, 1.1, 0.05), cf * T(x, FLOOR + 3.4, MZ0 + 0.72) * CFrame.Angles(0, math.pi, 0), SCREEN, SCREEN_TEXT, Enum.Font.Code, true, false)
		plate.Name = "Screen"
		D("MonitorStand", Vector3.new(0.2, 0.5, 0.2), T(x, FLOOR + 2.75, MZ0 + 0.55), BLACK)
	end
	D("Keyboard", Vector3.new(1.6, 0.08, 0.55), T(-1.0, FLOOR + 2.64, MZ0 + 1.4), BLACK)
	D("RecorderBox", Vector3.new(1.1, 0.5, 0.8), T(2.4, FLOOR + 2.85, MZ0 + 1.3), Color3.fromRGB(60, 50, 40), Enum.Material.Metal)
	D("CableBundle", Vector3.new(0.25, 0.25, 2.6), T(-3.2, FLOOR + 0.2, 1.0), BLACK, Enum.Material.Rubber)
	-- the bench along the street side and the cabinets above it
	D("BenchBase", Vector3.new(1.5, 1.4, 5.2), T(-MX + 1.0, FLOOR + 0.7, 4.6), WHITE_IN)
	D("BenchCushion", Vector3.new(1.4, 0.35, 5.0), T(-MX + 1.0, FLOOR + 1.58, 4.6), SEAT, Enum.Material.Fabric)
	D("BenchBack", Vector3.new(0.3, 1.6, 5.0), T(-MX + 0.4, FLOOR + 2.6, 4.6), SEAT, Enum.Material.Fabric)
	D("Cabinets", Vector3.new(1.0, 1.6, 7.0), T(-MX + 0.75, MY1 - 1.35, 4.2), WHITE_IN)
	for i = 0, 3 do
		D("CabinetSeam", Vector3.new(0.04, 1.5, 0.04), T(-MX + 1.27, MY1 - 1.35, 0.7 + i * 1.75 + 0.875), Color3.fromRGB(120, 122, 124))
		D("CabinetPull", Vector3.new(0.06, 0.08, 0.4), T(-MX + 1.28, MY1 - 1.85, 1.15 + i * 1.75), CHROME, Enum.Material.Metal)
	end
	-- shelves on the kerb side behind the door, with equipment cases
	for k, y in ipairs({ FLOOR + 4.0, FLOOR + 5.4 }) do
		D("Shelf", Vector3.new(0.9, 0.1, 4.6), T(MX - 0.7, y, 5.9), STEEL, Enum.Material.Metal)
		for j = 0, 2 do
			local h = 0.5 + ((j + k) % 2) * 0.3
			D("Case", Vector3.new(0.75, h, 1.1), T(MX - 0.7, y + 0.05 + h / 2, 4.3 + j * 1.5),
				({ Color3.fromRGB(40, 40, 44), Color3.fromRGB(150, 120, 40), Color3.fromRGB(70, 20, 20) })[j + 1], Enum.Material.SmoothPlastic)
		end
	end
	-- the gurney down the middle
	D("GurneyFrame", Vector3.new(1.9, 0.15, 5.2), T(0.6, FLOOR + 1.6, 5.2), CHROME, Enum.Material.Metal)
	D("GurneyMattress", Vector3.new(1.7, 0.32, 4.9), T(0.6, FLOOR + 1.85, 5.2), Color3.fromRGB(170, 172, 168), Enum.Material.Fabric)
	D("GurneySheet", Vector3.new(1.75, 0.06, 2.6), T(0.6, FLOOR + 2.04, 6.1), Color3.fromRGB(210, 210, 204), Enum.Material.Fabric)
	D("GurneyStrap", Vector3.new(1.8, 0.08, 0.25), T(0.6, FLOOR + 2.06, 4.6), BLACK, Enum.Material.Fabric)
	for _, gx in ipairs({ -0.2, 1.4 }) do
		for _, gz in ipairs({ 3.0, 7.4 }) do
			rodY("GurneyLeg", 0.12, 1.5, T(0.6 + (gx - 0.6), FLOOR + 0.8, gz), CHROME, Enum.Material.Metal)
			D("Caster", Vector3.new(0.25, 0.25, 0.25), T(0.6 + (gx - 0.6), FLOOR + 0.12, gz), BLACK, Enum.Material.Rubber, { Shape = Enum.PartType.Ball })
		end
	end
	-- the ceiling light
	lamp("CeilingLight", Vector3.new(4.5, 0.1, 0.6), T(0, MY1 - 0.33, 3.6), Color3.fromRGB(200, 230, 255),
		{ class = "SurfaceLight", Face = Enum.NormalId.Bottom, Brightness = 0.8, Range = 9, Angle = 120, Color = Color3.fromRGB(190, 220, 255), Shadows = false })

	-- roof: air-con unit, roof rack, antenna, dish ---------------------------------------------------------
	D("AirCon", Vector3.new(2.6, 0.9, 2.2), T(0, MY1 + 0.45, 6.4), Color3.fromRGB(176, 176, 172), Enum.Material.Metal)
	for i = 0, 4 do
		D("AirConVent", Vector3.new(2.3, 0.05, 0.12), T(0, MY1 + 0.92, 5.6 + i * 0.4), BLACK)
	end
	for _, x in ipairs({ -3.0, 3.0 }) do
		D("RoofRail", Vector3.new(0.14, 0.14, 7.0), T(x, MY1 + 0.45, 2.6), BLACK, Enum.Material.Metal)
		for _, z in ipairs({ -0.6, 2.6, 5.8 }) do
			D("RailFoot", Vector3.new(0.14, 0.4, 0.14), T(x, MY1 + 0.2, z), BLACK, Enum.Material.Metal)
		end
	end
	rodY("Antenna", 0.08, 4.0, T(2.2, MY1 + 2.0, -0.9), STEEL, Enum.Material.Metal)
	D("AntennaBase", Vector3.new(0.35, 0.2, 0.35), T(2.2, MY1 + 0.1, -0.9), BLACK)
	rodY("DishMast", 0.18, 1.0, T(-1.4, MY1 + 0.5, 1.4), STEEL, Enum.Material.Metal)
	D("Dish", Vector3.new(0.18, 2.1, 2.1), T(-1.4, MY1 + 1.35, 1.4) * CFrame.Angles(0, math.rad(30), math.rad(-55)), Color3.fromRGB(200, 200, 196), Enum.Material.SmoothPlastic, { Shape = Enum.PartType.Cylinder })
	rodX("DishFeed", 0.08, 0.9, T(-1.4, MY1 + 1.35, 1.4) * CFrame.Angles(0, math.rad(30), math.rad(-55)) * T(0.45, 0, 0), STEEL, Enum.Material.Metal)

	-- The cab ---------------------------------------------------------------------------------------------------
	local CX = 3.35
	S("CabBody", Vector3.new(CX * 2, 2.9, 3.3), T(0, 3.35, -3.45), WHITE)             -- behind the front wheels (doors)
	S("CabArch", Vector3.new(CX * 2, 1.9, 3.0), T(0, 3.85, -6.6), WHITE)              -- over the front wheels
	S("Nose", Vector3.new(CX * 2 - 0.2, 2.7, 1.25), T(0, 3.25, -8.7), WHITE)          -- in front of them
	S("Hood", Vector3.new(CX * 2 - 0.3, 0.35, 4.2), T(0, 4.8, -7.25) * CFrame.Angles(math.rad(-3), 0, 0), WHITE)
	rodX("HoodNose", 0.7, CX * 2 - 0.3, T(0, 4.55, -9.15), WHITE)
	-- the upper cab is open inside: pillars, window frames and glass
	for _, side in ipairs({ -1, 1 }) do
		local x = side * (CX - 0.15)
		local pillar = S("APillar", Vector3.new(0.3, 2.6, 2.0), T(x, 6.1, -5.4), WHITE)
		pillar.Shape = Enum.PartType.Wedge
		S("BPillar", Vector3.new(0.3, 2.6, 0.35), T(x, 6.1, -1.98), WHITE)
		S("DoorFrame", Vector3.new(0.3, 2.6, 0.25), T(x, 6.1, -4.3), WHITE)
		S("WindowSill", Vector3.new(0.3, 0.2, 2.6), T(x, 4.9, -3.1), WHITE)
	end
	S("CabRoof", Vector3.new(CX * 2 - 0.1, 0.3, 2.9), T(0, 7.5, -3.25), WHITE)
	rodX("RoofEdge", 0.4, CX * 2 - 0.3, T(0, 7.45, -4.55), WHITE)
	-- the cab's light bar
	D("CabLightBar", Vector3.new(4.6, 0.35, 0.8), T(0, 7.82, -3.4), BLACK)
	for i, x in ipairs({ -1.8, -0.6, 0.6, 1.8 }) do
		lamp("CabLight", Vector3.new(1.0, 0.25, 0.65), T(x, 7.9, -3.4), (i == 2 or i == 3) and LAMP_WHITE or LAMP_RED)
	end
	-- windshield glass on the slope, its rubber surround and the wipers
	local slope = math.atan2(2.0, 2.6)
	local glassAt = T(0, 6.1, -5.4) * CFrame.Angles(slope, 0, 0)
	D("WindshieldSeal", Vector3.new(CX * 2 - 0.5, 3.05, 0.06), glassAt * T(0, 0, -0.03), BLACK, Enum.Material.Rubber)
	D("WindshieldGlass", Vector3.new(CX * 2 - 0.8, 2.8, 0.06), glassAt * T(0, 0, -0.06), GLASS, Enum.Material.Glass, { Transparency = 0.45, Reflectance = 0.15 })
	D("Cowl", Vector3.new(CX * 2 - 0.4, 0.25, 0.5), T(0, 4.95, -6.25), BLACK)
	for _, x in ipairs({ -1.4, 1.2 }) do
		D("Wiper", Vector3.new(0.08, 2.0, 0.08), glassAt * T(x, -0.4, -0.12) * CFrame.Angles(0, 0, math.rad(62)), BLACK, Enum.Material.Metal)
	end
	-- the dash, the wheel and the seats, seen through the glass
	D("Dash", Vector3.new(CX * 2 - 0.5, 0.8, 1.0), T(0, 5.2, -5.6), Color3.fromRGB(30, 30, 32))
	D("SteeringWheel", Vector3.new(0.12, 1.3, 1.3), T(-1.5, 5.6, -4.8) * CFrame.Angles(0, math.pi / 2, 0) * CFrame.Angles(0, 0, math.rad(-60)), BLACK, Enum.Material.SmoothPlastic, { Shape = Enum.PartType.Cylinder })
	for _, x in ipairs({ -1.5, 1.5 }) do
		D("Seat", Vector3.new(1.8, 0.5, 1.5), T(x, 5.1, -2.9), SEAT, Enum.Material.Fabric)
		D("SeatBack", Vector3.new(1.8, 2.0, 0.4), T(x, 6.2, -2.15) * CFrame.Angles(math.rad(-10), 0, 0), SEAT, Enum.Material.Fabric)
		D("Headrest", Vector3.new(1.0, 0.5, 0.35), T(x, 7.0, -2.0), SEAT, Enum.Material.Fabric)
	end
	D("Clipboard", Vector3.new(0.7, 0.06, 0.9), T(1.6, 5.63, -5.6), Color3.fromRGB(150, 110, 60))
	-- side windows, doors, handles, mirrors, steps
	for _, side in ipairs({ -1, 1 }) do
		local x = side * (CX + 0.02)
		D("SideWindowSeal", Vector3.new(0.05, 2.3, 0.1), T(x - side * 0.15, 6.1, -4.12), BLACK, Enum.Material.Rubber)
		D("SideWindowSeal", Vector3.new(0.05, 2.3, 0.1), T(x - side * 0.15, 6.1, -2.2), BLACK, Enum.Material.Rubber)
		D("SideWindow", Vector3.new(0.06, 2.25, 1.85), T(x - side * 0.15, 6.1, -3.15), GLASS, Enum.Material.Glass, { Transparency = 0.45, Reflectance = 0.1 })
		D("DoorSeam", Vector3.new(0.04, 5.0, 0.05), T(x, 5.0, -4.95), BLACK)
		D("DoorSeam", Vector3.new(0.04, 5.0, 0.05), T(x, 5.0, -1.95), BLACK)
		D("DoorSeam", Vector3.new(0.04, 0.05, 3.0), T(x, 2.55, -3.45), BLACK)
		D("DoorHandle", Vector3.new(0.12, 0.16, 0.55), T(x + side * 0.05, 4.65, -2.5), CHROME, Enum.Material.Metal)
		D("DoorStripe", Vector3.new(0.05, 0.75, 3.0), T(x, 5.3 - 1.2, -3.45), RED)
		D("CabStripe", Vector3.new(0.05, 0.75, 4.6), T(x, 4.1, -7.1), RED)
		D("Step", Vector3.new(0.8, 0.15, 2.4), T(side * (CX + 0.2), 2.1, -3.4), Color3.fromRGB(150, 152, 156), Enum.Material.DiamondPlate)
		-- the mirror on its arms
		D("MirrorArm", Vector3.new(1.1, 0.1, 0.1), T(side * (CX + 0.55), 5.3, -4.7), BLACK, Enum.Material.Metal)
		D("MirrorArm", Vector3.new(1.1, 0.1, 0.1), T(side * (CX + 0.55), 6.6, -4.7), BLACK, Enum.Material.Metal)
		D("Mirror", Vector3.new(0.3, 1.6, 0.75), T(side * (CX + 1.1), 5.95, -4.7), BLACK)
		D("MirrorGlass", Vector3.new(0.22, 1.45, 0.04), T(side * (CX + 1.1), 5.95, -4.33), Color3.fromRGB(150, 170, 180), Enum.Material.Glass, { Reflectance = 0.5 })
		-- the front wheel arch flare
		D("Flare", Vector3.new(0.3, 0.28, 2.0), T(side * (CX + 0.1), 3.0, -6.6), BLACK, Enum.Material.Rubber)
		for _, s in ipairs({ -1, 1 }) do
			D("Flare", Vector3.new(0.3, 0.28, 1.0), T(side * (CX + 0.1), 2.6, -6.6 + s * 1.3) * CFrame.Angles(-s * math.rad(50), 0, 0), BLACK, Enum.Material.Rubber)
		end
		D("Rust", Vector3.new(0.04, 0.3, 1.2), T(x + side * 0.02, 2.2, -2.6), RUST, Enum.Material.CorrodedMetal, { Transparency = 0.3 })
	end
	-- the front: grille, headlights, indicators, bumper, plate
	local FZ = -9.36
	D("GrilleSurround", Vector3.new(3.6, 1.45, 0.08), T(0, 3.75, FZ), CHROME, Enum.Material.Metal)
	D("Grille", Vector3.new(3.3, 1.2, 0.1), T(0, 3.75, FZ - 0.02), BLACK)
	for i = 0, 3 do
		D("GrilleBar", Vector3.new(3.2, 0.08, 0.06), T(0, 3.33 + i * 0.28, FZ - 0.08), CHROME, Enum.Material.Metal)
	end
	D("Badge", Vector3.new(0.6, 0.3, 0.06), T(0, 3.75, FZ - 0.12), CHROME, Enum.Material.Metal)
	for _, s in ipairs({ -1, 1 }) do
		D("HeadlightBezel", Vector3.new(1.35, 0.95, 0.08), T(s * 2.5, 3.8, FZ), CHROME, Enum.Material.Metal)
		lamp("Headlight", Vector3.new(1.15, 0.75, 0.08), T(s * 2.5, 3.8, FZ - 0.04), LAMP_WHITE,
			{ class = "SpotLight", Face = Enum.NormalId.Front, Brightness = 1.4, Range = 40, Angle = 55, Color = Color3.fromRGB(255, 238, 205), Shadows = false })
		lamp("Indicator", Vector3.new(0.4, 0.4, 0.08), T(s * 3.05, 3.1, FZ + 0.05), AMBER)
		lamp("FrontEmergency", Vector3.new(0.55, 0.3, 0.08), T(s * 1.4, 2.95, FZ - 0.04), LAMP_RED)
	end
	S("FrontBumper", Vector3.new(CX * 2 + 0.3, 0.7, 0.7), T(0, 2.3, FZ - 0.25), STEEL, Enum.Material.Metal)
	D("BumperGuard", Vector3.new(CX * 2 + 0.3, 0.12, 0.72), T(0, 2.55, FZ - 0.25), CHROME, Enum.Material.Metal)
	local plate = K.textPlate(model, "BPR 1031", Vector3.new(1.5, 0.6, 0.05), cf * T(0, 2.25, FZ - 0.62), Color3.fromRGB(230, 226, 210), Color3.fromRGB(20, 40, 120), Enum.Font.Arcade, false, false)
	plate.Name = "Plate"
	-- the back plate under the step
	local back = K.textPlate(model, "BPR 1031", Vector3.new(1.5, 0.6, 0.05), cf * T(0, 1.55, MZ1 + 1.12) * CFrame.Angles(0, math.pi, 0), Color3.fromRGB(230, 226, 210), Color3.fromRGB(20, 40, 120), Enum.Font.Arcade, false, false)
	back.Name = "Plate"

	-- tidy up: nothing on the van blocks bullets except the body, and everything is anchored
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") then
			d.Anchored = true
			d.TopSurface = Enum.SurfaceType.Smooth
			d.BottomSurface = Enum.SurfaceType.Smooth
		end
	end
	model.PrimaryPart = model:FindFirstChild("ModuleFloor")
	return model
end

return Ambulance
