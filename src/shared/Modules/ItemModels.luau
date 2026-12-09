-- ReplicatedStorage > Modules > ItemModels
-- Builds the things players hold (the revolver, the flashlight, Lily's doll), the pickups (bullet boxes,
-- the seal's four parts, fuses: ItemModels.PICKUPS) and the shop's gear (the flashbang, the laser module).
--   ItemModels.build("Revolver") -> Model (PrimaryPart "Handle" = where the hand grips it)
--   ItemModels.build("Revolver", { laser = true }) -> the same gun with the Ghost Laser clamped under the
--     barrel (attachment LaserEmitter at its lens)
-- The barrel / beam points along the model's -Z (LookVector). Attachments:
--   Muzzle (revolver), Beam (flashlight lens), Cylinder (the revolver's drum, for reloads).
-- Meshes come from ReplicatedStorage > Assets > Items > <Name>_<Part> (imported from Blender, listed
-- in MeshConfig) when they exist; otherwise the model is built from parts so the game works without them.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local MeshConfig = require(script.Parent:WaitForChild("MeshConfig"))

local ItemModels = {}

local GUN_METAL = Color3.fromRGB(46, 46, 50)
local STEEL = Color3.fromRGB(120, 122, 126)
local WALNUT = Color3.fromRGB(78, 44, 26)
local RUBBER = Color3.fromRGB(26, 26, 28)
local ALU = Color3.fromRGB(88, 92, 98)
local LENS = Color3.fromRGB(255, 244, 220)

local function newPart(model, name, size, cf, color, material, shape)
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	if shape then
		p.Shape = shape
	end
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = model
	return p
end

-- A cylinder lying along Z (Roblox cylinders lie along X).
local ALONG_Z = CFrame.Angles(0, math.pi / 2, 0)

local function attachment(parent, name, cf)
	local a = Instance.new("Attachment")
	a.Name = name
	a.CFrame = cf
	a.Parent = parent
	return a
end

local builders = {}

function builders.Revolver(model)
	local handle = newPart(model, "Handle", Vector3.new(0.26, 0.7, 0.4), CFrame.new(0, -0.32, 0.2) * CFrame.Angles(math.rad(-14), 0, 0), WALNUT, Enum.Material.Wood)
	newPart(model, "Frame", Vector3.new(0.26, 0.42, 0.78), CFrame.new(0, 0.06, -0.12), GUN_METAL, Enum.Material.Metal)
	local drum = newPart(model, "Cylinder", Vector3.new(0.5, 0.46, 0.46), CFrame.new(0, 0.1, -0.2) * ALONG_Z, STEEL, Enum.Material.Metal, Enum.PartType.Cylinder)
	newPart(model, "Barrel", Vector3.new(1.15, 0.17, 0.17), CFrame.new(0, 0.2, -0.95) * ALONG_Z, GUN_METAL, Enum.Material.Metal, Enum.PartType.Cylinder)
	newPart(model, "Rib", Vector3.new(0.1, 0.07, 1.1), CFrame.new(0, 0.31, -0.92), GUN_METAL, Enum.Material.Metal)
	newPart(model, "Ejector", Vector3.new(0.08, 0.08, 0.7), CFrame.new(0, 0.07, -0.85), STEEL, Enum.Material.Metal)
	newPart(model, "Sight", Vector3.new(0.05, 0.1, 0.12), CFrame.new(0, 0.36, -1.45), GUN_METAL, Enum.Material.Metal)
	newPart(model, "Hammer", Vector3.new(0.1, 0.2, 0.16), CFrame.new(0, 0.3, 0.3) * CFrame.Angles(math.rad(-30), 0, 0), GUN_METAL, Enum.Material.Metal)
	newPart(model, "Guard", Vector3.new(0.08, 0.05, 0.36), CFrame.new(0, -0.24, -0.08), GUN_METAL, Enum.Material.Metal)
	newPart(model, "Trigger", Vector3.new(0.05, 0.18, 0.05), CFrame.new(0, -0.15, -0.04) * CFrame.Angles(math.rad(15), 0, 0), STEEL, Enum.Material.Metal)
	attachment(handle, "Grip", CFrame.new())
	attachment(drum, "Spin", CFrame.new())
	local muzzle = newPart(model, "MuzzlePoint", Vector3.new(0.05, 0.05, 0.05), CFrame.new(0, 0.2, -1.55), GUN_METAL)
	muzzle.Transparency = 1
	attachment(muzzle, "Muzzle", CFrame.new())
	return handle
end

function builders.Flashlight(model)
	local handle = newPart(model, "Handle", Vector3.new(1.1, 0.26, 0.26), CFrame.new(0, 0, 0.1) * ALONG_Z, ALU, Enum.Material.Metal, Enum.PartType.Cylinder)
	newPart(model, "Grip", Vector3.new(0.6, 0.28, 0.28), CFrame.new(0, 0, 0.25) * ALONG_Z, RUBBER, Enum.Material.Rubber, Enum.PartType.Cylinder)
	newPart(model, "Head", Vector3.new(0.36, 0.4, 0.4), CFrame.new(0, 0, -0.58) * ALONG_Z, ALU, Enum.Material.Metal, Enum.PartType.Cylinder)
	newPart(model, "Bezel", Vector3.new(0.08, 0.44, 0.44), CFrame.new(0, 0, -0.78) * ALONG_Z, RUBBER, Enum.Material.Rubber, Enum.PartType.Cylinder)
	local lens = newPart(model, "Lens", Vector3.new(0.04, 0.34, 0.34), CFrame.new(0, 0, -0.81) * ALONG_Z, LENS, Enum.Material.Glass, Enum.PartType.Cylinder)
	lens.Transparency = 0.1
	newPart(model, "Switch", Vector3.new(0.1, 0.06, 0.16), CFrame.new(0, 0.14, -0.05), Color3.fromRGB(150, 30, 20), Enum.Material.Rubber)
	attachment(lens, "Beam", CFrame.new(0.03, 0, 0) * CFrame.Angles(0, -math.pi / 2, 0)) -- at the glass, looking out (the lens's +X is the front)
	return handle
end

function builders.Doll(model)
	-- a small porcelain doll in a stained white dress
	local handle = newPart(model, "Handle", Vector3.new(0.5, 0.7, 0.35), CFrame.new(0, 0, 0), Color3.fromRGB(200, 190, 170), Enum.Material.Fabric)
	newPart(model, "Skirt", Vector3.new(0.7, 0.55, 0.5), CFrame.new(0, -0.55, 0), Color3.fromRGB(190, 180, 160), Enum.Material.Fabric)
	local head = newPart(model, "Head", Vector3.new(0.5, 0.5, 0.5), CFrame.new(0, 0.62, 0), Color3.fromRGB(232, 220, 206), Enum.Material.SmoothPlastic, Enum.PartType.Ball)
	newPart(model, "Hair", Vector3.new(0.56, 0.38, 0.54), CFrame.new(0, 0.74, 0.04), Color3.fromRGB(70, 40, 24), Enum.Material.Fabric)
	for s = -1, 1, 2 do
		newPart(model, "Eye", Vector3.new(0.08, 0.08, 0.04), CFrame.new(s * 0.1, 0.64, -0.24), Color3.fromRGB(10, 10, 12), Enum.Material.SmoothPlastic)
		newPart(model, "Arm", Vector3.new(0.14, 0.5, 0.14), CFrame.new(s * 0.32, 0.02, 0) * CFrame.Angles(0, 0, s * 0.2), Color3.fromRGB(232, 220, 206))
		newPart(model, "Leg", Vector3.new(0.15, 0.4, 0.15), CFrame.new(s * 0.14, -0.95, 0), Color3.fromRGB(232, 220, 206))
	end
	newPart(model, "Crack", Vector3.new(0.02, 0.3, 0.02), CFrame.new(0.12, 0.7, -0.25) * CFrame.Angles(0, 0, 0.5), Color3.fromRGB(40, 30, 30))
	newPart(model, "Stain", Vector3.new(0.4, 0.3, 0.02), CFrame.new(0.05, -0.3, -0.26), Color3.fromRGB(90, 20, 18), Enum.Material.Fabric)
	attachment(head, "Face", CFrame.new(0, 0, -0.25))
	return handle
end

-- Pickups (lie on the floor: the model's origin is the floor point under its middle) ----------------------

local BRASS = Color3.fromRGB(176, 136, 62)
local LEAD = Color3.fromRGB(96, 98, 104)
local SILVER = Color3.fromRGB(196, 202, 210)
local SEAL_BLUE = Color3.fromRGB(110, 180, 255)
local CARD = Color3.fromRGB(150, 120, 80)
local OLIVE = Color3.fromRGB(70, 76, 50)
local CREAM = Color3.fromRGB(226, 220, 200)

local UPRIGHT = CFrame.Angles(0, 0, math.pi / 2) -- a cylinder standing up (cylinders lie along X)

-- a standing cartridge: case + tip, its base at `base`
local function round(model, base, caseColor, tipColor, tipMaterial, scale)
	scale = scale or 1
	newPart(model, "Case", Vector3.new(0.3, 0.11, 0.11) * scale, base * CFrame.new(0, 0.15 * scale, 0) * UPRIGHT, caseColor, Enum.Material.Metal, Enum.PartType.Cylinder)
	newPart(model, "Rim", Vector3.new(0.03, 0.13, 0.13) * scale, base * CFrame.new(0, 0.015 * scale, 0) * UPRIGHT, caseColor, Enum.Material.Metal, Enum.PartType.Cylinder)
	newPart(model, "Tip", Vector3.new(0.11, 0.1, 0.1) * scale, base * CFrame.new(0, 0.33 * scale, 0), tipColor, tipMaterial or Enum.Material.Metal, Enum.PartType.Ball)
end

-- an ammo box: body, walls left open on top, a hinged lid tipped back, six rounds standing in a row
local function ammoBox(model, body, lidColor, label, labelMaterial, caseColor, tipColor, tipMaterial)
	local handle = newPart(model, "Handle", Vector3.new(0.95, 0.08, 0.62), CFrame.new(0, 0.04, 0), body, Enum.Material.Metal)
	newPart(model, "WallF", Vector3.new(0.95, 0.42, 0.05), CFrame.new(0, 0.25, -0.285), body, Enum.Material.Metal)
	newPart(model, "WallB", Vector3.new(0.95, 0.42, 0.05), CFrame.new(0, 0.25, 0.285), body, Enum.Material.Metal)
	newPart(model, "WallL", Vector3.new(0.05, 0.42, 0.52), CFrame.new(-0.45, 0.25, 0), body, Enum.Material.Metal)
	newPart(model, "WallR", Vector3.new(0.05, 0.42, 0.52), CFrame.new(0.45, 0.25, 0), body, Enum.Material.Metal)
	newPart(model, "Label", Vector3.new(0.6, 0.2, 0.02), CFrame.new(0, 0.26, -0.315), label, labelMaterial or Enum.Material.SmoothPlastic)
	-- the lid hangs open on its back hinge, tipped past upright
	newPart(model, "Lid", Vector3.new(0.97, 0.05, 0.62), CFrame.new(0, 0.46, 0.31) * CFrame.Angles(math.rad(110), 0, 0) * CFrame.new(0, 0, -0.31), lidColor, Enum.Material.Metal)
	newPart(model, "Hinge", Vector3.new(0.9, 0.05, 0.05), CFrame.new(0, 0.46, 0.31), STEEL, Enum.Material.Metal, Enum.PartType.Cylinder)
	newPart(model, "Latch", Vector3.new(0.14, 0.1, 0.03), CFrame.new(0, 0.38, -0.32), STEEL, Enum.Material.Metal)
	newPart(model, "Tray", Vector3.new(0.85, 0.04, 0.52), CFrame.new(0, 0.3, 0), Color3.fromRGB(60, 44, 30), Enum.Material.Wood)
	for i = 0, 5 do
		local x = -0.3 + (i % 3) * 0.3
		local z = i < 3 and -0.12 or 0.12
		round(model, CFrame.new(x, 0.32, z), caseColor, tipColor, tipMaterial)
	end
	return handle
end

function builders.AmmoIron(model)
	return ammoBox(model, OLIVE, Color3.fromRGB(58, 62, 40), Color3.fromRGB(196, 170, 96), nil, BRASS, LEAD)
end

function builders.AmmoSalt(model)
	local handle = ammoBox(model, Color3.fromRGB(200, 196, 186), Color3.fromRGB(170, 166, 158), Color3.fromRGB(40, 70, 140), nil, Color3.fromRGB(150, 30, 26), CREAM, Enum.Material.Sand)
	-- a spill of coarse salt beside the box
	for i = 1, 5 do
		local a = i * 1.3
		newPart(model, "Salt", Vector3.new(0.12, 0.04, 0.1), CFrame.new(0.62 + math.cos(a) * 0.1, 0.02, math.sin(a) * 0.14) * CFrame.Angles(0, a, 0), Color3.fromRGB(240, 240, 236), Enum.Material.Sand)
	end
	return handle
end

function builders.AmmoSeal(model)
	-- a small dark wooden case with silver corners, blue-tipped silver rounds, a glowing sigil on the lid
	local handle = ammoBox(model, Color3.fromRGB(54, 34, 24), Color3.fromRGB(44, 28, 20), SEAL_BLUE, Enum.Material.Neon, SILVER, SEAL_BLUE, Enum.Material.Neon)
	for _, p in ipairs(model:GetChildren()) do
		if p:IsA("BasePart") and (p.Name:sub(1, 4) == "Wall" or p.Name == "Handle" or p.Name == "Lid" or p.Name == "Rib") then
			p.Material = Enum.Material.Wood
		end
	end
	for sx = -1, 1, 2 do
		for sz = -1, 1, 2 do
			newPart(model, "Corner", Vector3.new(0.08, 0.46, 0.08), CFrame.new(sx * 0.45, 0.23, sz * 0.29), SILVER, Enum.Material.Metal)
		end
	end
	local lid = model:FindFirstChild("Lid")
	if lid then
		newPart(model, "Sigil", Vector3.new(0.3, 0.012, 0.3), lid.CFrame * CFrame.new(0, -0.03, 0) * CFrame.Angles(0, math.rad(45), 0), SEAL_BLUE, Enum.Material.Neon)
		newPart(model, "SigilRing", Vector3.new(0.02, 0.42, 0.42), lid.CFrame * CFrame.new(0, -0.03, 0) * UPRIGHT, SEAL_BLUE, Enum.Material.Neon, Enum.PartType.Cylinder).Transparency = 0.4
	end
	local glow = Instance.new("PointLight")
	glow.Color = SEAL_BLUE
	glow.Range = 5
	glow.Brightness = 0.8
	glow.Shadows = false
	glow.Parent = handle
	return handle
end

function builders.Salt(model)
	-- a round blue salt canister with a metal spout, and a little heap of salt
	local handle = newPart(model, "Handle", Vector3.new(1.0, 0.62, 0.62), CFrame.new(0, 0.5, 0) * UPRIGHT, Color3.fromRGB(34, 66, 150), Enum.Material.SmoothPlastic, Enum.PartType.Cylinder)
	newPart(model, "Top", Vector3.new(0.04, 0.63, 0.63), CFrame.new(0, 1.01, 0) * UPRIGHT, Color3.fromRGB(236, 236, 232), Enum.Material.SmoothPlastic, Enum.PartType.Cylinder)
	newPart(model, "Bottom", Vector3.new(0.04, 0.63, 0.63), CFrame.new(0, 0.02, 0) * UPRIGHT, Color3.fromRGB(236, 236, 232), Enum.Material.SmoothPlastic, Enum.PartType.Cylinder)
	newPart(model, "Band", Vector3.new(0.3, 0.635, 0.635), CFrame.new(0, 0.55, 0) * UPRIGHT, Color3.fromRGB(236, 236, 232), Enum.Material.SmoothPlastic, Enum.PartType.Cylinder)
	newPart(model, "Spout", Vector3.new(0.2, 0.04, 0.14), CFrame.new(0.1, 1.04, 0), STEEL, Enum.Material.Metal)
	newPart(model, "Mark", Vector3.new(0.02, 0.2, 0.2), CFrame.new(0, 0.55, -0.316) * CFrame.Angles(0, math.pi / 2, 0), Color3.fromRGB(190, 40, 34), Enum.Material.SmoothPlastic, Enum.PartType.Cylinder)
	for i = 1, 4 do
		local a = i * 1.6
		newPart(model, "Heap", Vector3.new(0.3 - i * 0.04, 0.1, 0.26 - i * 0.03), CFrame.new(0.5 + math.cos(a) * 0.08, 0.03 + i * 0.015, -0.2 + math.sin(a) * 0.08) * CFrame.Angles(0, a, 0), Color3.fromRGB(244, 244, 240), Enum.Material.Sand)
	end
	return handle
end

function builders.HolyWater(model)
	-- a glass flask of blessed water with a cork, a silver cross and a rosary wound round its neck
	local handle = newPart(model, "Handle", Vector3.new(0.5, 0.5, 0.36), CFrame.new(0, 0.3, 0), Color3.fromRGB(200, 226, 240), Enum.Material.Glass)
	handle.Transparency = 0.45
	newPart(model, "Water", Vector3.new(0.44, 0.34, 0.3), CFrame.new(0, 0.22, 0), Color3.fromRGB(120, 180, 230), Enum.Material.Glass).Transparency = 0.35
	newPart(model, "Shoulder", Vector3.new(0.3, 0.16, 0.3), CFrame.new(0, 0.6, 0), Color3.fromRGB(200, 226, 240), Enum.Material.Glass, Enum.PartType.Ball).Transparency = 0.45
	newPart(model, "Neck", Vector3.new(0.26, 0.14, 0.14), CFrame.new(0, 0.74, 0) * UPRIGHT, Color3.fromRGB(200, 226, 240), Enum.Material.Glass, Enum.PartType.Cylinder).Transparency = 0.4
	newPart(model, "Cork", Vector3.new(0.14, 0.15, 0.15), CFrame.new(0, 0.92, 0) * UPRIGHT, Color3.fromRGB(150, 110, 70), Enum.Material.Wood, Enum.PartType.Cylinder)
	newPart(model, "CrossV", Vector3.new(0.05, 0.24, 0.02), CFrame.new(0, 0.32, -0.19), SILVER, Enum.Material.Metal)
	newPart(model, "CrossH", Vector3.new(0.16, 0.05, 0.02), CFrame.new(0, 0.37, -0.19), SILVER, Enum.Material.Metal)
	for i = 0, 9 do
		local a = i / 10 * math.pi * 2
		newPart(model, "Bead", Vector3.new(0.05, 0.05, 0.05), CFrame.new(math.cos(a) * 0.1, 0.78 - (i % 2) * 0.01, math.sin(a) * 0.1), Color3.fromRGB(60, 30, 26), Enum.Material.Wood, Enum.PartType.Ball)
	end
	newPart(model, "Pendant", Vector3.new(0.03, 0.12, 0.02), CFrame.new(0.1, 0.66, -0.06), SILVER, Enum.Material.Metal)
	local glow = Instance.new("PointLight")
	glow.Color = Color3.fromRGB(150, 200, 255)
	glow.Range = 4
	glow.Brightness = 0.5
	glow.Shadows = false
	glow.Parent = handle
	return handle
end

function builders.Candles(model)
	-- three church candles of different heights tied with twine, wax dripping down their sides
	local handle = newPart(model, "Handle", Vector3.new(0.4, 0.4, 0.4), CFrame.new(0, 0.2, 0) * UPRIGHT, CREAM, Enum.Material.SmoothPlastic, Enum.PartType.Cylinder)
	local spots = { { -0.18, 0.1, 0.9 }, { 0.2, 0.08, 0.7 }, { 0.02, -0.2, 0.55 } }
	for i, s in ipairs(spots) do
		local h = s[3]
		newPart(model, "Candle", Vector3.new(h, 0.22, 0.22), CFrame.new(s[1], h / 2, s[2]) * UPRIGHT, CREAM, Enum.Material.SmoothPlastic, Enum.PartType.Cylinder)
		newPart(model, "Wick", Vector3.new(0.02, 0.06, 0.02), CFrame.new(s[1], h + 0.03, s[2]), Color3.fromRGB(20, 18, 16))
		newPart(model, "Drip", Vector3.new(0.05, h * 0.4, 0.05), CFrame.new(s[1] + 0.1, h * 0.75, s[2] - 0.04), Color3.fromRGB(236, 230, 214), Enum.Material.SmoothPlastic)
		if i == 1 then
			newPart(model, "Drip", Vector3.new(0.05, h * 0.25, 0.05), CFrame.new(s[1] - 0.06, h * 0.82, s[2] - 0.09), Color3.fromRGB(236, 230, 214), Enum.Material.SmoothPlastic)
		end
	end
	handle.Transparency = 1
	newPart(model, "Twine", Vector3.new(0.06, 0.62, 0.62), CFrame.new(0, 0.3, -0.03) * UPRIGHT, Color3.fromRGB(150, 116, 70), Enum.Material.Fabric, Enum.PartType.Cylinder).Transparency = 0.1
	newPart(model, "Knot", Vector3.new(0.1, 0.1, 0.1), CFrame.new(0, 0.3, -0.33), Color3.fromRGB(150, 116, 70), Enum.Material.Fabric, Enum.PartType.Ball)
	return handle
end

function builders.Sage(model)
	-- a dried white-sage smudge stick bound in red thread, lying on its side, its tip charred
	local handle = newPart(model, "Handle", Vector3.new(0.95, 0.3, 0.3), CFrame.new(0, 0.15, 0) * ALONG_Z, Color3.fromRGB(122, 134, 112), Enum.Material.Grass, Enum.PartType.Cylinder)
	newPart(model, "Leaves", Vector3.new(0.4, 0.36, 0.36), CFrame.new(0, 0.17, -0.3) * ALONG_Z, Color3.fromRGB(140, 152, 128), Enum.Material.Grass, Enum.PartType.Cylinder)
	newPart(model, "Stems", Vector3.new(0.2, 0.18, 0.18), CFrame.new(0, 0.15, 0.55) * ALONG_Z, Color3.fromRGB(110, 90, 60), Enum.Material.Wood, Enum.PartType.Cylinder)
	newPart(model, "Char", Vector3.new(0.12, 0.3, 0.3), CFrame.new(0, 0.17, -0.53) * ALONG_Z, Color3.fromRGB(30, 26, 22), Enum.Material.Slate, Enum.PartType.Cylinder)
	for i = 0, 4 do
		local z = -0.35 + i * 0.18
		newPart(model, "Thread", Vector3.new(0.03, 0.33 + (i == 0 and 0.06 or 0), 0.33 + (i == 0 and 0.06 or 0)), CFrame.new(0, 0.16, z) * ALONG_Z * CFrame.Angles(math.rad(8 * (i % 2 == 0 and 1 or -1)), 0, 0), Color3.fromRGB(170, 30, 28), Enum.Material.Fabric, Enum.PartType.Cylinder)
	end
	for i = 1, 4 do
		local a = i * 1.7
		newPart(model, "Leaf", Vector3.new(0.05, 0.03, 0.22), CFrame.new(math.cos(a) * 0.16, 0.18 + math.sin(a) * 0.12, -0.2 + i * 0.1) * CFrame.Angles(0, 0, a) * CFrame.Angles(math.rad(20), 0, 0), Color3.fromRGB(150, 162, 140), Enum.Material.Grass)
	end
	return handle
end

function builders.Fuse(model)
	-- an old ceramic cartridge fuse with brass end caps and a mica window showing the wire
	local handle = newPart(model, "Handle", Vector3.new(0.7, 0.24, 0.24), CFrame.new(0, 0.13, 0), Color3.fromRGB(226, 222, 210), Enum.Material.Marble, Enum.PartType.Cylinder)
	for s = -1, 1, 2 do
		newPart(model, "Cap", Vector3.new(0.14, 0.27, 0.27), CFrame.new(s * 0.36, 0.13, 0), BRASS, Enum.Material.Metal, Enum.PartType.Cylinder)
		newPart(model, "Blade", Vector3.new(0.18, 0.14, 0.03), CFrame.new(s * 0.5, 0.13, 0), BRASS, Enum.Material.Metal)
	end
	newPart(model, "Window", Vector3.new(0.3, 0.06, 0.02), CFrame.new(0, 0.13, -0.12), Color3.fromRGB(200, 170, 110), Enum.Material.Glass).Transparency = 0.3
	newPart(model, "Wire", Vector3.new(0.3, 0.012, 0.012), CFrame.new(0, 0.13, -0.11), Color3.fromRGB(255, 150, 60), Enum.Material.Neon)
	newPart(model, "Stamp", Vector3.new(0.16, 0.02, 0.1), CFrame.new(0, 0.255, 0), Color3.fromRGB(150, 30, 26))
	return handle
end

-- The shop's gear -------------------------------------------------------------------------------------------

local OLIVE = Color3.fromRGB(70, 76, 50)
local LASER_RED = Color3.fromRGB(255, 46, 36)

-- A stun grenade standing on the origin: olive body with vent holes, a steel fuze, the spoon and the ring.
function builders.Flashbang(model)
	local handle = newPart(model, "Handle", Vector3.new(0.6, 0.256, 0.256), CFrame.new(0, 0.3, 0) * CFrame.Angles(0, 0, math.pi / 2), OLIVE, Enum.Material.Metal, Enum.PartType.Cylinder)
	for _, y in ipairs({ 0.09, 0.545 }) do
		newPart(model, "Rib", Vector3.new(0.03, 0.272, 0.272), CFrame.new(0, y, 0) * CFrame.Angles(0, 0, math.pi / 2), Color3.fromRGB(56, 60, 38), Enum.Material.Metal, Enum.PartType.Cylinder)
	end
	newPart(model, "Band", Vector3.new(0.04, 0.26, 0.26), CFrame.new(0, 0.29, 0) * CFrame.Angles(0, 0, math.pi / 2), Color3.fromRGB(206, 178, 100), Enum.Material.SmoothPlastic, Enum.PartType.Cylinder)
	for _, y in ipairs({ 0.165, 0.435 }) do
		for k = 0, 5 do
			local a = k / 6 * math.pi * 2
			newPart(model, "Vent", Vector3.new(0.02, 0.05, 0.05), CFrame.new(math.cos(a) * 0.125, y, math.sin(a) * 0.125) * CFrame.Angles(0, -a, 0), Color3.fromRGB(4, 4, 5), Enum.Material.SmoothPlastic, Enum.PartType.Cylinder)
		end
	end
	newPart(model, "Neck", Vector3.new(0.08, 0.15, 0.15), CFrame.new(0, 0.64, 0) * CFrame.Angles(0, 0, math.pi / 2), STEEL, Enum.Material.Metal, Enum.PartType.Cylinder)
	newPart(model, "Fuze", Vector3.new(0.16, 0.09, 0.13), CFrame.new(0, 0.725, 0), GUN_METAL, Enum.Material.Metal)
	newPart(model, "SpoonTop", Vector3.new(0.17, 0.014, 0.06), CFrame.new(0.06, 0.78, 0), STEEL, Enum.Material.Metal)
	newPart(model, "Spoon", Vector3.new(0.014, 0.5, 0.06), CFrame.new(0.146, 0.5, 0), STEEL, Enum.Material.Metal)
	newPart(model, "Ring", Vector3.new(0.02, 0.11, 0.11), CFrame.new(-0.165, 0.7, 0) * CFrame.Angles(0, math.pi / 2, 0), BRASS, Enum.Material.Metal, Enum.PartType.Cylinder)
	return handle
end

-- The Ghost Laser on its own (parts), laid out in the REVOLVER's space: it hangs under the barrel.
function builders.LaserModule(model)
	local body = newPart(model, "LaserBody", Vector3.new(0.78, 0.14, 0.14), CFrame.new(0, -0.075, -0.95) * ALONG_Z, GUN_METAL, Enum.Material.Metal, Enum.PartType.Cylinder)
	newPart(model, "LaserChamber", Vector3.new(0.3, 0.145, 0.145), CFrame.new(0, -0.075, -0.95) * ALONG_Z, Color3.fromRGB(210, 70, 60), Enum.Material.Glass, Enum.PartType.Cylinder).Transparency = 0.35
	newPart(model, "LaserCore", Vector3.new(0.28, 0.06, 0.06), CFrame.new(0, -0.075, -0.95) * ALONG_Z, LASER_RED, Enum.Material.Neon, Enum.PartType.Cylinder)
	for _, z in ipairs({ -0.6, -0.795, -1.105, -1.3 }) do
		newPart(model, "LaserRing", Vector3.new(0.03, 0.155, 0.155), CFrame.new(0, -0.075, z) * ALONG_Z, BRASS, Enum.Material.Metal, Enum.PartType.Cylinder)
	end
	newPart(model, "LaserBezel", Vector3.new(0.04, 0.168, 0.168), CFrame.new(0, -0.075, -1.352) * ALONG_Z, STEEL, Enum.Material.Metal, Enum.PartType.Cylinder)
	newPart(model, "LaserLens", Vector3.new(0.01, 0.1, 0.1), CFrame.new(0, -0.075, -1.375) * ALONG_Z, Color3.fromRGB(255, 84, 70), Enum.Material.Neon, Enum.PartType.Cylinder)
	for _, z in ipairs({ -0.92, -1.22 }) do
		for sx = -1, 1, 2 do
			newPart(model, "LaserClamp", Vector3.new(0.022, 0.4, 0.05), CFrame.new(sx * 0.1, 0.11, z), STEEL, Enum.Material.Metal)
		end
		newPart(model, "LaserClamp", Vector3.new(0.222, 0.018, 0.05), CFrame.new(0, -0.155, z), STEEL, Enum.Material.Metal)
		newPart(model, "LaserClamp", Vector3.new(0.222, 0.018, 0.05), CFrame.new(0, 0.322, z), STEEL, Enum.Material.Metal)
	end
	return body
end

-- Where the beam leaves the lens (revolver space).
local LASER_EMITTER = CFrame.new(0, -0.075, -1.39)

local PICKUPS = { "AmmoIron", "AmmoSalt", "AmmoSeal", "Salt", "HolyWater", "Candles", "Sage", "Fuse" }
local GLOWS = {
	AmmoSeal = { color = SEAL_BLUE, range = 5, brightness = 0.8 },
	HolyWater = { color = Color3.fromRGB(150, 200, 255), range = 4, brightness = 0.5 },
}
ItemModels.PICKUPS = PICKUPS

local function itemAsset(name)
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local items = assets and assets:FindFirstChild("Items")
	local found = items and items:FindFirstChild(name, true)
	if found and not found:IsA("BasePart") then
		found = found:FindFirstChildWhichIsA("BasePart", true)
	end
	return found
end

-- Every mesh in MeshConfig.ITEMS[name] placed in the item's own space, in `model`.
-- Returns the parts by piece (cores) and the Handle, or nil if any mesh is missing.
local function placeMeshes(name, model)
	local list = MeshConfig.ITEMS[name]
	if not list then
		return nil
	end
	for _, entry in ipairs(list) do
		if not itemAsset(entry.name) then
			return nil
		end
	end
	local handle
	local cores = {}
	for _, entry in ipairs(list) do
		local p = itemAsset(entry.name):Clone()
		for _, c in ipairs(p:GetChildren()) do
			if c:IsA("JointInstance") or c:IsA("Constraint") then
				c:Destroy()
			end
		end
		p.Size = entry.size
		p.CFrame = CFrame.new(entry.center) * MeshConfig.MESH_ROTATION
		local look = MeshConfig.MATERIALS[entry.material]
		if look then
			p.Color = look.color
			p.Material = look.material
			p.Transparency = look.transparency or 0
		end
		local core = entry.name == name .. "_" .. entry.piece
		p.Name = core and entry.piece or (entry.piece .. "_" .. entry.material)
		if core then
			cores[entry.piece] = p
			p.Parent = model
		end
		if p.Name == "Handle" then
			handle = p
		end
		table.insert(cores, p)
	end
	-- extras ride on their piece's core (the revolver's drum takes its chambers along when it spins)
	for _, p in ipairs(cores) do
		if not p.Parent then
			local piece = p.Name:match("^(%w+)_")
			p.Parent = (piece and cores[piece]) or model
		end
	end
	return cores, handle
end

-- The Blender version: placeMeshes plus the invisible helper parts the game looks for (Muzzle, the
-- flashlight's Lens/Beam). Nil if any mesh is missing.
local function fromMeshes(name, model)
	local cores, handle = placeMeshes(name, model)
	if not cores or not handle then
		return nil
	end
	if name == "Revolver" then
		attachment(handle, "Grip", CFrame.new())
		local drum = cores.Cylinder
		if drum then
			drum:SetAttribute("SpinAxis", "Z")
			attachment(drum, "Spin", CFrame.new())
		end
		local muzzle = newPart(model, "MuzzlePoint", Vector3.new(0.05, 0.05, 0.05), CFrame.new(0, 0.2, -1.56), GUN_METAL)
		muzzle.Transparency = 1
		attachment(muzzle, "Muzzle", CFrame.new())
	elseif name == "Flashlight" then
		local lens = newPart(model, "Lens", Vector3.new(0.02, 0.3, 0.3), CFrame.new(0, 0, -0.8) * ALONG_Z, LENS)
		lens.Transparency = 1
		attachment(lens, "Beam", CFrame.new(0.03, 0, 0) * CFrame.Angles(0, -math.pi / 2, 0))
	end
	-- the blessed things give off a faint light (as the part versions do)
	local glow = GLOWS[name]
	if glow then
		local light = Instance.new("PointLight")
		light.Color = glow.color
		light.Range = glow.range
		light.Brightness = glow.brightness
		light.Shadows = false
		light.Parent = handle
	end
	return handle, CFrame.new()
end

-- Build an item. options.anchored = true (viewmodels: moved with PivotTo every frame);
-- otherwise every part is welded to the Handle so the model can be welded into a hand.
function ItemModels.build(name, options)
	options = options or {}
	local builder = builders[name]
	if not builder then
		return nil
	end
	local model = Instance.new("Model")
	model.Name = name
	local handle, pivot = fromMeshes(name, model)
	if not handle then
		model:ClearAllChildren()
		handle = builder(model)
		pivot = CFrame.new()
	end
	-- the Ghost Laser under the revolver's barrel (Blender meshes if they're imported, else parts)
	if name == "Revolver" and options.laser then
		local extra = Instance.new("Model")
		local cores = placeMeshes("LaserModule", extra)
		if not cores then
			extra:ClearAllChildren()
			builders.LaserModule(extra)
		end
		for _, p in ipairs(extra:GetChildren()) do
			if p:IsA("BasePart") and not p.Name:match("^Laser") then
				p.Name = "Laser" .. p.Name
			end
			p.Parent = model
		end
		extra:Destroy()
		local point = newPart(model, "LaserPoint", Vector3.new(0.05, 0.05, 0.05), LASER_EMITTER, LASER_RED)
		point.Transparency = 1
		attachment(point, "LaserEmitter", CFrame.new())
	end
	model.PrimaryPart = handle
	-- the item's own frame (the builders lay items out around the origin, facing -Z),
	-- not the handle's, which can be turned (the flashlight's cylinders are)
	handle.PivotOffset = handle.CFrame:ToObjectSpace(pivot)
	for _, p in ipairs(model:GetDescendants()) do
		if p:IsA("BasePart") then
			p.CanCollide = false
			p.CanQuery = false
			p.CanTouch = false
			p.Massless = true
			p.CastShadow = options.shadows == true
			p.Anchored = options.anchored == true
			if not options.anchored and p ~= handle then
				local weld = Instance.new("WeldConstraint")
				weld.Part0 = handle
				weld.Part1 = p
				weld.Parent = p
			end
		end
	end
	return model
end

-- Where the hand holds each item, relative to the hand part (R15 RightHand / LeftHand).
ItemModels.HAND_OFFSET = {
	Revolver = CFrame.new(0, -0.15, -0.1) * CFrame.Angles(math.rad(-90), 0, 0),
	Flashlight = CFrame.new(0, -0.15, -0.15) * CFrame.Angles(math.rad(-90), 0, 0),
	Doll = CFrame.new(0, -0.3, -0.35) * CFrame.Angles(0, math.pi, 0),
}

return ItemModels
