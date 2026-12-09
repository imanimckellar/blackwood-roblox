-- ReplicatedStorage > Modules > GhostRig
-- What each kind of ghost looks like and how it's jointed. The server only moves an invisible
-- root and a hitbox; every player's screen builds the visible body from this (GhostController),
-- glides it after the root and animates its joints.
--
--   GhostRig.build(kind, look) -> Model with PrimaryPart "Root" (at the feet) and Motor6Ds named in
--   PIECES (Waist, Neck, Hips, RShoulder, RElbow, LShoulder, LElbow, RHip, LHip).
-- Model space: y = 0 is the ground, the ghost faces -Z.
-- Meshes: ReplicatedStorage > Assets > Ghosts > <kind>_<Piece>[_<Material>] (from Blender, listed in
-- MeshConfig). Missing meshes are built from parts so the ghosts work before the import.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local MeshConfig = require(script.Parent:WaitForChild("MeshConfig"))

local GhostRig = {}

local SKIN = Color3.fromRGB(176, 182, 186)
local GOWN = Color3.fromRGB(150, 146, 134)
local HAIR = Color3.fromRGB(12, 11, 12)
local SHADOW = Color3.fromRGB(10, 10, 12)
local DRESS = Color3.fromRGB(196, 192, 180)
local VOID = Color3.fromRGB(4, 4, 5)

-- piece = { name, parent, joint (model-space point the piece turns around), center, size,
--           color, material, alpha (its transparency when visible), motor (joint name) }
GhostRig.PIECES = {
	woman = {
		height = 6.7,
		hitbox = { size = Vector3.new(2.2, 6.6, 1.6), center = Vector3.new(0, 3.3, 0) },
		{ name = "Torso", parent = "Root", motor = "Waist", joint = Vector3.new(0, 3.3, 0), center = Vector3.new(0, 4.35, 0), size = Vector3.new(1.45, 2.1, 0.75), color = GOWN, material = Enum.Material.Fabric, alpha = 0.12 },
		{ name = "Skirt", parent = "Torso", motor = "Hips", joint = Vector3.new(0, 3.3, 0), center = Vector3.new(0, 1.75, 0.05), size = Vector3.new(2.0, 3.1, 1.6), color = GOWN, material = Enum.Material.Fabric, alpha = 0.22 },
		{ name = "Head", parent = "Torso", motor = "Neck", joint = Vector3.new(0, 5.45, 0), center = Vector3.new(0, 6.0, -0.05), size = Vector3.new(0.9, 1.1, 0.95), color = SKIN, material = Enum.Material.SmoothPlastic, alpha = 0.05 },
		{ name = "Hair", parent = "Head", joint = Vector3.new(0, 5.45, 0), center = Vector3.new(0, 5.6, 0.1), size = Vector3.new(1.1, 2.1, 1.1), color = HAIR, material = Enum.Material.Fabric, alpha = 0 },
		{ name = "UpperArmR", parent = "Torso", motor = "RShoulder", joint = Vector3.new(0.85, 5.15, 0), center = Vector3.new(0.92, 4.35, 0), size = Vector3.new(0.32, 1.7, 0.32), color = SKIN, material = Enum.Material.SmoothPlastic, alpha = 0.08 },
		{ name = "LowerArmR", parent = "UpperArmR", motor = "RElbow", joint = Vector3.new(0.92, 3.5, 0), center = Vector3.new(0.92, 2.45, 0), size = Vector3.new(0.3, 2.1, 0.3), color = SKIN, material = Enum.Material.SmoothPlastic, alpha = 0.08 },
		{ name = "UpperArmL", parent = "Torso", motor = "LShoulder", joint = Vector3.new(-0.85, 5.15, 0), center = Vector3.new(-0.92, 4.35, 0), size = Vector3.new(0.32, 1.7, 0.32), color = SKIN, material = Enum.Material.SmoothPlastic, alpha = 0.08 },
		{ name = "LowerArmL", parent = "UpperArmL", motor = "LElbow", joint = Vector3.new(-0.92, 3.5, 0), center = Vector3.new(-0.92, 2.45, 0), size = Vector3.new(0.3, 2.1, 0.3), color = SKIN, material = Enum.Material.SmoothPlastic, alpha = 0.08 },
	},
	shade = {
		height = 8.4,
		hitbox = { size = Vector3.new(2.2, 8.2, 1.6), center = Vector3.new(0, 4.1, 0) },
		{ name = "Torso", parent = "Root", motor = "Waist", joint = Vector3.new(0, 4.2, 0), center = Vector3.new(0, 5.45, 0), size = Vector3.new(1.5, 2.6, 0.8), color = SHADOW, material = Enum.Material.Fabric, alpha = 0.04 },
		{ name = "Skirt", parent = "Torso", motor = "Hips", joint = Vector3.new(0, 4.2, 0), center = Vector3.new(0, 3.05, 0.05), size = Vector3.new(1.75, 2.4, 1.05), color = SHADOW, material = Enum.Material.Fabric, alpha = 0.04 },
		{ name = "LegR", parent = "Torso", motor = "RHip", joint = Vector3.new(0.4, 4.0, 0), center = Vector3.new(0.4, 2.0, 0), size = Vector3.new(0.36, 4.0, 0.36), color = SHADOW, material = Enum.Material.Fabric, alpha = 0.04 },
		{ name = "LegL", parent = "Torso", motor = "LHip", joint = Vector3.new(-0.4, 4.0, 0), center = Vector3.new(-0.4, 2.0, 0), size = Vector3.new(0.36, 4.0, 0.36), color = SHADOW, material = Enum.Material.Fabric, alpha = 0.04 },
		{ name = "Head", parent = "Torso", motor = "Neck", joint = Vector3.new(0, 6.8, 0), center = Vector3.new(0, 7.35, 0), size = Vector3.new(0.85, 1.15, 0.9), color = VOID, material = Enum.Material.SmoothPlastic, alpha = 0.02 },
		{ name = "Hat", parent = "Head", joint = Vector3.new(0, 6.8, 0), center = Vector3.new(0, 8.15, 0), size = Vector3.new(1.9, 0.85, 1.9), color = VOID, material = Enum.Material.Fabric, alpha = 0 },
		{ name = "UpperArmR", parent = "Torso", motor = "RShoulder", joint = Vector3.new(0.85, 6.5, 0), center = Vector3.new(0.9, 5.55, 0), size = Vector3.new(0.3, 1.9, 0.3), color = SHADOW, material = Enum.Material.Fabric, alpha = 0.04 },
		{ name = "LowerArmR", parent = "UpperArmR", motor = "RElbow", joint = Vector3.new(0.9, 4.6, 0), center = Vector3.new(0.9, 3.35, 0), size = Vector3.new(0.27, 2.5, 0.27), color = SHADOW, material = Enum.Material.Fabric, alpha = 0.04 },
		{ name = "UpperArmL", parent = "Torso", motor = "LShoulder", joint = Vector3.new(-0.85, 6.5, 0), center = Vector3.new(-0.9, 5.55, 0), size = Vector3.new(0.3, 1.9, 0.3), color = SHADOW, material = Enum.Material.Fabric, alpha = 0.04 },
		{ name = "LowerArmL", parent = "UpperArmL", motor = "LElbow", joint = Vector3.new(-0.9, 4.6, 0), center = Vector3.new(-0.9, 3.35, 0), size = Vector3.new(0.27, 2.5, 0.27), color = SHADOW, material = Enum.Material.Fabric, alpha = 0.04 },
	},
	child = {
		height = 3.9,
		hitbox = { size = Vector3.new(1.6, 3.9, 1.2), center = Vector3.new(0, 1.95, 0) },
		{ name = "Torso", parent = "Root", motor = "Waist", joint = Vector3.new(0, 1.9, 0), center = Vector3.new(0, 2.45, 0), size = Vector3.new(0.95, 1.1, 0.55), color = DRESS, material = Enum.Material.Fabric, alpha = 0.1 },
		{ name = "Skirt", parent = "Torso", motor = "Hips", joint = Vector3.new(0, 1.9, 0), center = Vector3.new(0, 1.35, 0), size = Vector3.new(1.2, 1.3, 0.9), color = DRESS, material = Enum.Material.Fabric, alpha = 0.16 },
		{ name = "LegR", parent = "Torso", motor = "RHip", joint = Vector3.new(0.22, 1.2, 0), center = Vector3.new(0.22, 0.65, 0), size = Vector3.new(0.24, 1.1, 0.24), color = SKIN, material = Enum.Material.SmoothPlastic, alpha = 0.08 },
		{ name = "LegL", parent = "Torso", motor = "LHip", joint = Vector3.new(-0.22, 1.2, 0), center = Vector3.new(-0.22, 0.65, 0), size = Vector3.new(0.24, 1.1, 0.24), color = SKIN, material = Enum.Material.SmoothPlastic, alpha = 0.08 },
		{ name = "Head", parent = "Torso", motor = "Neck", joint = Vector3.new(0, 3.0, 0), center = Vector3.new(0, 3.42, 0), size = Vector3.new(0.82, 0.88, 0.82), color = SKIN, material = Enum.Material.SmoothPlastic, alpha = 0.05 },
		{ name = "Hair", parent = "Head", joint = Vector3.new(0, 3.0, 0), center = Vector3.new(0, 3.12, -0.02), size = Vector3.new(0.95, 1.45, 0.95), color = HAIR, material = Enum.Material.Fabric, alpha = 0 },
		{ name = "UpperArmR", parent = "Torso", motor = "RShoulder", joint = Vector3.new(0.55, 2.85, 0), center = Vector3.new(0.58, 2.45, 0), size = Vector3.new(0.22, 0.8, 0.22), color = SKIN, material = Enum.Material.SmoothPlastic, alpha = 0.08 },
		{ name = "LowerArmR", parent = "UpperArmR", motor = "RElbow", joint = Vector3.new(0.58, 2.05, 0), center = Vector3.new(0.58, 1.65, 0), size = Vector3.new(0.2, 0.8, 0.2), color = SKIN, material = Enum.Material.SmoothPlastic, alpha = 0.08 },
		{ name = "UpperArmL", parent = "Torso", motor = "LShoulder", joint = Vector3.new(-0.55, 2.85, 0), center = Vector3.new(-0.58, 2.45, 0), size = Vector3.new(0.22, 0.8, 0.22), color = SKIN, material = Enum.Material.SmoothPlastic, alpha = 0.08 },
		{ name = "LowerArmL", parent = "UpperArmL", motor = "LElbow", joint = Vector3.new(-0.58, 2.05, 0), center = Vector3.new(-0.58, 1.65, 0), size = Vector3.new(0.2, 0.8, 0.2), color = SKIN, material = Enum.Material.SmoothPlastic, alpha = 0.08 },
	},
}

-- Looks: the same body in other colours, with its own extras (GhostConfig `look`). cloth / skin /
-- hair are the colours those parts are pulled toward (mix = how far), eyes = the glowing bits,
-- glow = the light she gives off. fx = particles that run while she's visible (BaseRate attribute;
-- GhostController drives them).
GhostRig.LOOKS = {
	widow = {
		cloth = Color3.fromRGB(20, 18, 22), skin = Color3.fromRGB(170, 178, 168), hair = Color3.fromRGB(26, 24, 26),
		mix = 0.85, skinMix = 0.45, eyes = Color3.fromRGB(205, 240, 215),
		glow = Color3.fromRGB(130, 200, 160), glowBrightness = 0.5, veil = true,
	},
	burnt = {
		cloth = Color3.fromRGB(24, 16, 12), skin = Color3.fromRGB(34, 22, 16), hair = Color3.fromRGB(14, 10, 8),
		mix = 0.85, skinMix = 0.85, eyes = Color3.fromRGB(255, 120, 40),
		glow = Color3.fromRGB(255, 110, 40), glowBrightness = 0.7, glowRange = 9, embers = true,
	},
	drowned = {
		cloth = Color3.fromRGB(92, 112, 118), skin = Color3.fromRGB(122, 150, 160), hair = Color3.fromRGB(14, 20, 24),
		mix = 0.7, skinMix = 0.6, eyes = Color3.fromRGB(180, 232, 240),
		glow = Color3.fromRGB(90, 170, 200), glowBrightness = 0.6, drip = true,
	},
}

local ROLE = {
	Hair = "hair", Hat = "hair",
	Torso = "cloth", Skirt = "cloth",
	Head = "skin", UpperArmR = "skin", LowerArmR = "skin", UpperArmL = "skin", LowerArmL = "skin",
	LegR = "skin", LegL = "skin",
}

-- Rotation the 3D importer applies to the Blender meshes (same exporter as the props).
GhostRig.MESH_ROTATION = MeshConfig.MESH_ROTATION

local function detail(core, name, size, offset, color, material, shape, alpha)
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = core.CFrame * offset
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	if shape then
		p.Shape = shape
	end
	p:SetAttribute("Alpha", alpha or 0)
	p.Parent = core
	return p
end

-- Extra parts that make the stand-in bodies read as people (only used without meshes).
local function standIn(kind, piece, core)
	local name = piece.name
	if name == "Head" then
		core.Shape = Enum.PartType.Ball
		local mesh = Instance.new("SpecialMesh")
		mesh.MeshType = Enum.MeshType.Sphere
		mesh.Parent = core
		if kind == "shade" then
			for s = -1, 1, 2 do
				detail(core, "Eye", Vector3.new(0.09, 0.09, 0.05), CFrame.new(s * 0.18, 0.05, -0.43), Color3.fromRGB(255, 250, 235), Enum.Material.Neon, Enum.PartType.Ball, 0)
			end
		else
			for s = -1, 1, 2 do
				detail(core, "EyeSocket", Vector3.new(0.24, 0.2, 0.12), CFrame.new(s * 0.19, 0.06, -0.42), VOID, Enum.Material.SmoothPlastic, Enum.PartType.Ball, 0)
				detail(core, "Pupil", Vector3.new(0.05, 0.05, 0.03), CFrame.new(s * 0.19, 0.05, -0.48), Color3.fromRGB(235, 235, 225), Enum.Material.Neon, Enum.PartType.Ball, 0)
			end
			detail(core, "Mouth", Vector3.new(0.2, 0.36, 0.1), CFrame.new(0, -0.32, -0.42), VOID, Enum.Material.SmoothPlastic, Enum.PartType.Ball, 0)
		end
	elseif name == "Hair" then
		core.Transparency = 1
		core:SetAttribute("Alpha", 1)
		local h = piece.size
		-- long strands down the back and sides, a few hanging over the face
		for i = 1, 9 do
			local a = (i / 9) * math.pi * 1.4 - math.pi * 0.2
			local len = h.Y * (0.7 + math.random() * 0.3)
			detail(core, "Strand", Vector3.new(0.2, len, 0.12), CFrame.new(math.cos(a) * h.X * 0.42, h.Y / 2 - len / 2, math.sin(a) * h.Z * 0.42) * CFrame.Angles(0, -a, (math.random() - 0.5) * 0.1),
				HAIR, Enum.Material.Fabric, nil, 0)
		end
		detail(core, "Crown", Vector3.new(h.X * 0.95, h.X * 0.6, h.Z * 0.95), CFrame.new(0, h.Y / 2 - h.X * 0.15, 0.02), HAIR, Enum.Material.Fabric, Enum.PartType.Ball, 0)
		for i = 1, (kind == "child" and 5 or 3) do
			local x = (i - (kind == "child" and 3 or 2)) * 0.15
			detail(core, "FaceStrand", Vector3.new(0.12, h.Y * 0.55, 0.06), CFrame.new(x, h.Y * 0.18, -h.Z * 0.5) * CFrame.Angles(0, 0, (math.random() - 0.5) * 0.2), HAIR, Enum.Material.Fabric, nil, 0)
		end
	elseif name == "Hat" then
		core.Transparency = 1
		core:SetAttribute("Alpha", 1)
		detail(core, "Brim", Vector3.new(0.08, 1.9, 1.9), CFrame.new(0, -0.3, 0) * CFrame.Angles(0, 0, math.pi / 2), VOID, Enum.Material.Fabric, Enum.PartType.Cylinder, 0)
		detail(core, "Crown", Vector3.new(0.7, 0.95, 0.95), CFrame.new(0, 0.05, 0) * CFrame.Angles(0, 0, math.pi / 2), VOID, Enum.Material.Fabric, Enum.PartType.Cylinder, 0)
	elseif name == "Skirt" then
		-- a gown/coat that flares toward the hem, torn at the bottom
		core.Transparency = 1
		core:SetAttribute("Alpha", 1)
		local s = piece.size
		for i = 0, 2 do
			local w = s.X * (0.7 + i * 0.15)
			local d = s.Z * (0.7 + i * 0.15)
			detail(core, "Tier", Vector3.new(w, s.Y / 3 + 0.05, d), CFrame.new(0, s.Y / 2 - s.Y / 6 - i * s.Y / 3, 0), piece.color, piece.material, nil, piece.alpha)
		end
		for i = 1, 7 do
			local a = i / 7 * math.pi * 2
			detail(core, "Tatter", Vector3.new(0.3, 0.5 + math.random() * 0.5, 0.06), CFrame.new(math.cos(a) * s.X * 0.48, -s.Y / 2 - 0.15, math.sin(a) * s.Z * 0.48) * CFrame.Angles(0, -a + math.pi / 2, 0),
				piece.color, piece.material, nil, piece.alpha + 0.1)
		end
		if kind == "woman" then
			for _ = 1, 4 do
				detail(core, "Burn", Vector3.new(0.5 + math.random() * 0.5, 0.4 + math.random() * 0.6, 0.05),
					CFrame.new((math.random() - 0.5) * s.X * 0.6, (math.random() - 0.5) * s.Y * 0.7, -s.Z * 0.56), Color3.fromRGB(30, 24, 20), Enum.Material.Fabric, nil, 0.05)
			end
		end
	elseif name:sub(1, 8) == "LowerArm" then
		-- a long-fingered hand at the end of the forearm
		local s = piece.size
		local handY = -s.Y / 2 - 0.12
		detail(core, "Hand", Vector3.new(s.X * 1.1, 0.4, s.X * 0.55), CFrame.new(0, handY, 0), piece.color, piece.material, nil, piece.alpha)
		for f = -1.5, 1.5 do
			local len = (kind == "child") and 0.25 or (kind == "shade" and 0.75 or 0.6)
			detail(core, "Finger", Vector3.new(0.06, len, 0.06), CFrame.new(f * s.X * 0.25, handY - 0.2 - len / 2, 0) * CFrame.Angles(0.25, 0, f * 0.08),
				piece.color, piece.material, nil, piece.alpha)
		end
	elseif name == "Torso" and kind ~= "shade" then
		detail(core, "Collar", Vector3.new(piece.size.X * 0.6, 0.2, piece.size.Z * 1.05), CFrame.new(0, piece.size.Y / 2 - 0.1, 0), piece.color:Lerp(Color3.new(0, 0, 0), 0.2), piece.material, nil, piece.alpha)
	end
end

local function meshAsset(name)
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local ghosts = assets and assets:FindFirstChild("Ghosts")
	local found = ghosts and ghosts:FindFirstChild(name, true)
	if found and not found:IsA("BasePart") then
		found = found:FindFirstChildWhichIsA("BasePart", true)
	end
	return found
end

-- A copy of an imported mesh, sized, placed (model space) and coloured from MeshConfig.
local function meshPiece(source, entry, alpha)
	local p = source:Clone()
	for _, c in ipairs(p:GetChildren()) do
		if c:IsA("JointInstance") or c:IsA("Constraint") or c:IsA("SurfaceAppearance") then
			c:Destroy()
		end
	end
	p.Size = entry.size
	p.CFrame = CFrame.new(entry.center) * MeshConfig.MESH_ROTATION
	local look = MeshConfig.MATERIALS[entry.material]
	if look then
		p.Color = look.color
		p.Material = look.material
	end
	p:SetAttribute("Alpha", alpha)
	return p
end

-- The piece's meshes (core first), or nil when the core hasn't been imported.
local function meshesFor(kind, pieceName)
	local list = MeshConfig.GHOSTS[kind] and MeshConfig.GHOSTS[kind][pieceName]
	if not list or not meshAsset(list[1].name) then
		return nil
	end
	return list
end

local function lookFx(parent, name, props)
	local e = Instance.new("ParticleEmitter")
	e.Name = name
	e.Rate = 0
	for k, v in pairs(props) do
		e[k] = v
	end
	e:SetAttribute("BaseRate", props.Rate or 10)
	e.Rate = 0
	e.Parent = parent
	return e
end

local function applyLook(kind, look, cores, glow)
	for pieceName, core in pairs(cores) do
		if pieceName ~= "Root" then
			local role = kind == "shade" and (ROLE[pieceName] == "hair" and "hair" or "cloth") or (ROLE[pieceName] or "cloth")
			local list = { core }
			for _, d in ipairs(core:GetDescendants()) do
				if d:IsA("BasePart") and not cores[d.Name] then
					table.insert(list, d)
				end
			end
			for _, p in ipairs(list) do
				if p.Material == Enum.Material.Neon then
					p.Color = look.eyes or p.Color
				else
					local c = p.Color
					local dark = (c.R + c.G + c.B) / 3 < 0.05
					if not dark or role == "hair" then
						p.Color = c:Lerp(look[role] or c, role == "skin" and (look.skinMix or look.mix) or look.mix)
					end
				end
			end
		end
	end
	if glow then
		glow.Color = look.glow or glow.Color
		glow.Brightness = look.glowBrightness or glow.Brightness
		glow.Range = look.glowRange or glow.Range
	end
	local head, torso, skirt = cores.Head, cores.Torso, cores.Skirt
	if look.veil and head then
		-- a black lace veil over the face and down the back
		detail(head, "Veil", Vector3.new(head.Size.X * 1.25, head.Size.Y * 1.05, 0.05), CFrame.new(0, head.Size.Y * 0.02, -head.Size.Z * 0.56), Color3.fromRGB(10, 9, 11), Enum.Material.Fabric, nil, 0.3)
		detail(head, "VeilBack", Vector3.new(head.Size.X * 1.3, head.Size.Y * 2.2, 0.05), CFrame.new(0, -head.Size.Y * 0.45, head.Size.Z * 0.55), Color3.fromRGB(10, 9, 11), Enum.Material.Fabric, nil, 0.25)
	end
	if look.embers and torso then
		-- cracks of fire in his chest and arms, and sparks drifting up
		for i = 1, 6 do
			local w = 0.08 + math.random() * 0.06
			local h = 0.35 + math.random() * 0.5
			detail(torso, "Ember", Vector3.new(w, h, 0.05), CFrame.new((math.random() - 0.5) * torso.Size.X * 0.7, (math.random() - 0.5) * torso.Size.Y * 0.6, -torso.Size.Z * 0.52) * CFrame.Angles(0, 0, (math.random() - 0.5) * 1.2),
				Color3.fromRGB(255, 110 + i * 8, 30), Enum.Material.Neon, nil, 0.1)
		end
		local a = Instance.new("Attachment")
		a.Name = "EmberFx"
		a.Parent = torso
		lookFx(a, "Embers", {
			Rate = 14,
			Lifetime = NumberRange.new(0.8, 1.6),
			Speed = NumberRange.new(1, 3),
			SpreadAngle = Vector2.new(35, 35),
			Acceleration = Vector3.new(0, 3, 0),
			Color = ColorSequence.new(Color3.fromRGB(255, 160, 60), Color3.fromRGB(255, 60, 20)),
			LightEmission = 1,
			Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.12), NumberSequenceKeypoint.new(1, 0) }),
			Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.1), NumberSequenceKeypoint.new(1, 1) }),
		})
		lookFx(a, "Smoke", {
			Rate = 4,
			Lifetime = NumberRange.new(1.5, 2.5),
			Speed = NumberRange.new(0.5, 1.2),
			SpreadAngle = Vector2.new(25, 25),
			Acceleration = Vector3.new(0, 1.5, 0),
			Color = ColorSequence.new(Color3.fromRGB(30, 26, 24)),
			LightInfluence = 0.3,
			Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.6), NumberSequenceKeypoint.new(1, 2.2) }),
			Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.6), NumberSequenceKeypoint.new(1, 1) }),
		})
	end
	if look.drip and (skirt or torso) then
		-- water running off her
		local at = skirt or torso
		local a = Instance.new("Attachment")
		a.Name = "DripFx"
		a.Position = Vector3.new(0, -at.Size.Y * 0.45, 0)
		a.Parent = at
		lookFx(a, "Drips", {
			Rate = 18,
			Lifetime = NumberRange.new(0.5, 0.8),
			Speed = NumberRange.new(0, 0.4),
			SpreadAngle = Vector2.new(180, 180),
			Acceleration = Vector3.new(0, -30, 0),
			Color = ColorSequence.new(Color3.fromRGB(160, 200, 215)),
			LightEmission = 0.3,
			Size = NumberSequence.new(0.06),
			Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(1, 0.7) }),
		})
		if head then
			for i = 1, 3 do
				detail(head, "Wet", Vector3.new(0.06, 0.5 + i * 0.12, 0.04), CFrame.new((i - 2) * 0.22, -head.Size.Y * 0.35, -head.Size.Z * 0.5), Color3.fromRGB(70, 96, 104), Enum.Material.Glass, nil, 0.2)
			end
		end
	end
end

function GhostRig.build(kind, look)
	local def = GhostRig.PIECES[kind] or GhostRig.PIECES.woman
	local model = Instance.new("Model")
	model.Name = "GhostBody"
	local root = Instance.new("Part")
	root.Name = "Root"
	root.Size = Vector3.new(1, 0.2, 1)
	root.Transparency = 1
	root.Anchored = true
	root.CanCollide = false
	root.CanQuery = false
	root.CanTouch = false
	root.CFrame = CFrame.new()
	root.Parent = model
	model.PrimaryPart = root
	local cores = { Root = root }
	local motors = {}
	for _, piece in ipairs(def) do
		local parent = cores[piece.parent]
		local meshes = meshesFor(kind, piece.name)
		local core
		if meshes then
			core = meshPiece(meshAsset(meshes[1].name), meshes[1], piece.alpha)
			for i = 2, #meshes do
				local entry = meshes[i]
				local source = meshAsset(entry.name)
				if source then
					-- eyes and the darkness in the sockets stay solid while the body is see-through
					local solid = entry.material == "Eyes" or entry.material == "Dark" or entry.material == "Void"
					local e = meshPiece(source, entry, solid and 0 or piece.alpha)
					e.Parent = core
				end
			end
		else
			core = Instance.new("Part")
			core.Size = piece.size
			core.CFrame = CFrame.new(piece.center)
			core.Color = piece.color
			core.Material = piece.material
			core:SetAttribute("Alpha", piece.alpha)
			standIn(kind, piece, core)
		end
		core.Name = piece.name
		core.Parent = model
		cores[piece.name] = core
		if piece.motor then
			local m = Instance.new("Motor6D")
			m.Name = piece.motor
			m.Part0 = parent
			m.Part1 = core
			m.C0 = parent.CFrame:Inverse() * CFrame.new(piece.joint)
			m.C1 = core.CFrame:Inverse() * CFrame.new(piece.joint)
			m.Parent = core
			motors[piece.motor] = m
		else
			local w = Instance.new("WeldConstraint")
			w.Part0 = parent
			w.Part1 = core
			w.Parent = core
		end
	end
	-- everything else rides on its piece
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") then
			d.Anchored = d == root
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
			d.Massless = true
			d.CastShadow = false
			d.TopSurface = Enum.SurfaceType.Smooth
			d.BottomSurface = Enum.SurfaceType.Smooth
			if d.Parent ~= model and d.Parent:IsA("BasePart") and not d:FindFirstChildWhichIsA("WeldConstraint") then
				local w = Instance.new("WeldConstraint")
				w.Part0 = d.Parent
				w.Part1 = d
				w.Parent = d
			end
		end
	end
	-- a faint cold glow so she shows up in the dark (enabled only while visible)
	local torso = cores.Torso
	local glow = Instance.new("PointLight")
	glow.Name = "Glow"
	glow.Color = kind == "shade" and Color3.fromRGB(90, 100, 140) or Color3.fromRGB(150, 175, 200)
	glow.Brightness = kind == "shade" and 0.25 or 0.6
	glow.Range = kind == "shade" and 6 or 9
	glow.Shadows = false
	glow.Enabled = false
	glow.Parent = torso
	local lookDef = look and GhostRig.LOOKS[look]
	if lookDef then
		applyLook(kind, lookDef, cores, glow)
		-- the new extras ride on their piece too
		for _, d in ipairs(model:GetDescendants()) do
			if d:IsA("BasePart") and d.Parent ~= model and d.Parent:IsA("BasePart") and not d:FindFirstChildWhichIsA("WeldConstraint") and d ~= root then
				d.Anchored = false
				d.CanCollide = false
				d.CanQuery = false
				d.CanTouch = false
				d.Massless = true
				d.CastShadow = false
				local w = Instance.new("WeldConstraint")
				w.Part0 = d.Parent
				w.Part1 = d
				w.Parent = d
			end
		end
	end
	model:SetAttribute("Kind", kind)
	model:SetAttribute("Look", look or "")
	return model, motors
end

return GhostRig
