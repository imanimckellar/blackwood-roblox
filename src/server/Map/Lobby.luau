-- ServerScriptService > Server > Map > Lobby
-- Blackwood Manor: the lobby every player arrives in (LobbyConfig). Built once by MatchService, in
-- Workspace > Lobby, far away from the town.
--
--   Grand hall     checkered marble, a double staircase up to a balcony, columns, three chandeliers
--   Armory (west)  the hunter's tools on pedestals in glass cases, a fireplace, a gun rack
--   Gallery (east) the three ghosts in glass vitrines, and the seal laid out around a copy of the circle
--   Departures     the teleporter pads (north, through the arch under the balcony)
--
-- Every display has an "Inspect" prompt (attribute Inspect = "armory:<id>" / "relic:<id>" / "ghost:<id>")
-- that LobbyController turns into a card. Display models are tagged LobbySpin (the client turns them).
-- Its lights are plain lights, not RoomLights: the town's power and the ghosts never touch them.
--
-- Lobby.build() -> { folder, spawns = { CFrame }, pads = { [id] = pad } }
--   pad = { def, center (Vector3, top of the disc), radius, status (TextLabel), count (TextLabel),
--           ring, disc, motes (ParticleEmitter), light }

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")
local Workspace = game:GetService("Workspace")

local Modules = ReplicatedStorage:WaitForChild("Modules")
local LobbyConfig = require(Modules:WaitForChild("LobbyConfig"))
local ItemModels = require(Modules:WaitForChild("ItemModels"))
local GhostRig = require(Modules:WaitForChild("GhostRig"))
local K = require(script.Parent:WaitForChild("MapKit"))

local Lobby = {}

-- ORIGIN must be a plain translation (the slabs and boxes below are axis aligned).
local O = CFrame.new(LobbyConfig.ORIGIN.Position)
local OP = O.Position
local rng = Random.new(1888) -- its own seed, so the town's layout never changes because of the manor

-- Palette -----------------------------------------------------------------------------------------------
local MARBLE_W = Color3.fromRGB(226, 222, 212)
local MARBLE_B = Color3.fromRGB(28, 28, 32)
local MARBLE_GREEN = Color3.fromRGB(30, 52, 44)
local GOLD = Color3.fromRGB(184, 148, 74)
local WALNUT = Color3.fromRGB(64, 38, 24)
local WALNUT_DARK = Color3.fromRGB(40, 24, 16)
local CREAM = Color3.fromRGB(226, 216, 192)
local STONE = Color3.fromRGB(96, 92, 86)
local STONE_DARK = Color3.fromRGB(58, 56, 54)
local VELVET = Color3.fromRGB(110, 16, 24)
local VELVET_GREEN = Color3.fromRGB(26, 60, 44)
local PAPER_HALL = Color3.fromRGB(92, 30, 34)      -- deep red damask
local PAPER_ARMORY = Color3.fromRGB(38, 62, 50)    -- hunter green
local PAPER_GALLERY = Color3.fromRGB(44, 40, 62)   -- dusk violet
local PAPER_DEPART = Color3.fromRGB(30, 40, 58)    -- midnight blue
local FLAME = Color3.fromRGB(255, 196, 120)
local WARM = Color3.fromRGB(255, 200, 140)
local COLD = Color3.fromRGB(150, 180, 255)
local GLASS = Color3.fromRGB(200, 220, 230)

local UPRIGHT = CFrame.Angles(0, 0, math.pi / 2) -- a cylinder standing up

local root, fin = nil, nil

-- Helpers (local coordinates: x across, z from the front door (-45) to the back (+45), y up) -------------

local function L(x, y, z)
	return O * CFrame.new(x, y, z)
end

local function part(parent, name, size, cf, color, material, props)
	return K.part(parent, name, size, cf, color, material, props)
end

local function decor(parent, name, size, cf, color, material, props)
	local p = K.decor(parent, name, size, cf, color, material, props)
	return p
end

-- an axis-aligned box between two local corners
local function boxL(parent, name, a, b, color, material, props)
	return K.box(parent, name, OP + a, OP + b, color, material, props)
end

local function light(parent, kind, props)
	local l = Instance.new(kind)
	for k, v in pairs(props) do
		l[k] = v
	end
	l.Parent = parent
	return l
end

-- gaps given as absolute positions along the wall -> relative to the wall's start
local function rel(gaps, start)
	local out = {}
	for _, g in ipairs(gaps or {}) do
		table.insert(out, { g[1] - start, g[2] - start, g[3], g[4] })
	end
	return out
end

-- A structural wall from (x0,z0) to (x1,z1), 2 thick.
local function wall(x0, z0, x1, z1, h, gaps, color)
	local start = (z0 == z1) and x0 or z0
	K.wallLine(root, O, Vector2.new(x0, z0), Vector2.new(x1, z1), 0, h, 2, rel(gaps, start), color or STONE, Enum.Material.Plaster, "Wall")
end

-- The finished face of a wall: baseboard, wainscot, chair rail, wallpaper and crown molding.
-- (x0,z0)-(x1,z1) runs along the wall's centre line, trimmed to the room's inside corners.
-- side = +1/-1: which way the face looks (along the wall's normal axis).
local function finish(x0, z0, x1, z1, side, ceil, gaps, paper)
	local alongX = z0 == z1
	local start = alongX and x0 or z0
	local g = rel(gaps, start)
	local function layer(d, y0, y1, thick, color, material, name)
		local a, b
		if alongX then
			a, b = Vector2.new(x0, z0 + side * d), Vector2.new(x1, z1 + side * d)
		else
			a, b = Vector2.new(x0 + side * d, z0), Vector2.new(x1 + side * d, z1)
		end
		local copy = {}
		for _, e in ipairs(g) do
			table.insert(copy, { e[1], e[2], e[3], e[4] })
		end
		K.wallLine(fin, O, a, b, y0, y1, thick, copy, color, material, name)
	end
	layer(1.1, 4.4, ceil - 1.3, 0.2, paper, Enum.Material.Fabric, "Wallpaper")
	layer(1.2, 0.9, 4.1, 0.4, WALNUT, Enum.Material.Wood, "Wainscot")
	layer(1.3, 4.1, 4.4, 0.6, GOLD, Enum.Material.Metal, "ChairRail")
	layer(1.25, 0.2, 0.9, 0.5, WALNUT_DARK, Enum.Material.Wood, "Baseboard")
	layer(1.25, ceil - 1.3, ceil, 0.5, CREAM, Enum.Material.SmoothPlastic, "Crown")
	layer(1.45, ceil - 1.0, ceil - 0.8, 0.3, GOLD, Enum.Material.Metal, "CrownGilt")
end

-- A square column with a base and a gilded capital.
local function column(parent, x, z, h, r)
	r = r or 1.2
	decor(parent, "ColumnBase", Vector3.new(r * 2 + 0.8, 1, r * 2 + 0.8), L(x, 0.7, z), MARBLE_B, Enum.Material.Marble)
	part(parent, "Column", Vector3.new(h - 2.2, r * 2, r * 2), L(x, h / 2, z) * UPRIGHT, MARBLE_W, Enum.Material.Marble, { Shape = Enum.PartType.Cylinder })
	for i = 0, 5 do
		local a = i / 6 * math.pi * 2
		decor(parent, "Flute", Vector3.new(0.18, h - 3, 0.18), L(x + math.cos(a) * r * 0.98, h / 2, z + math.sin(a) * r * 0.98), CREAM, Enum.Material.Marble)
	end
	decor(parent, "Capital", Vector3.new(r * 2 + 0.6, 0.6, r * 2 + 0.6), L(x, h - 1.4, z), GOLD, Enum.Material.Metal)
	decor(parent, "Abacus", Vector3.new(r * 2 + 1, 0.6, r * 2 + 1), L(x, h - 0.8, z), MARBLE_W, Enum.Material.Marble)
end

-- A candle (cream with a flame) standing on `base`.
local function candle(parent, base, height, lit)
	decor(parent, "Candle", Vector3.new(height, 0.26, 0.26), base * CFrame.new(0, height / 2, 0) * UPRIGHT, CREAM, Enum.Material.SmoothPlastic, { Shape = Enum.PartType.Cylinder, CastShadow = false })
	if lit then
		decor(parent, "Flame", Vector3.new(0.16, 0.34, 0.16), base * CFrame.new(0, height + 0.2, 0), FLAME, Enum.Material.Neon, { Shape = Enum.PartType.Ball, CastShadow = false })
	end
end

-- A crystal chandelier hanging from `top` (a local CFrame on the ceiling).
local function chandelier(parent, top, drop, radius, arms, brightness, range, color)
	local center = top * CFrame.new(0, -drop, 0)
	decor(parent, "Chain", Vector3.new(drop, 0.14, 0.14), top * CFrame.new(0, -drop / 2, 0) * UPRIGHT, GOLD, Enum.Material.Metal, { Shape = Enum.PartType.Cylinder, CastShadow = false })
	decor(parent, "CeilingRose", Vector3.new(0.3, radius * 0.9, radius * 0.9), top * CFrame.new(0, -0.15, 0) * UPRIGHT, CREAM, Enum.Material.SmoothPlastic, { Shape = Enum.PartType.Cylinder, CastShadow = false })
	local body = decor(parent, "ChandelierBody", Vector3.new(1.4, 1.1, 1.1), center * UPRIGHT, GOLD, Enum.Material.Metal, { Shape = Enum.PartType.Cylinder, CastShadow = false })
	decor(parent, "Finial", Vector3.new(0.7, 0.7, 0.7), center * CFrame.new(0, -1, 0), GOLD, Enum.Material.Metal, { Shape = Enum.PartType.Ball, CastShadow = false })
	for tier = 1, 2 do
		local r = tier == 1 and radius or radius * 0.6
		local y = tier == 1 and -0.2 or 0.9
		local n = tier == 1 and arms or math.max(4, math.floor(arms * 0.6))
		for i = 1, n do
			local a = (i + tier * 0.5) / n * math.pi * 2
			local dir = Vector3.new(math.cos(a), 0, math.sin(a))
			local tip = center * CFrame.new(dir * r + Vector3.new(0, y, 0))
			decor(parent, "Arm", Vector3.new(r, 0.14, 0.14), center * CFrame.new(dir * r / 2 + Vector3.new(0, y - 0.15, 0)) * CFrame.Angles(0, -a, 0), GOLD, Enum.Material.Metal, { CastShadow = false })
			decor(parent, "Cup", Vector3.new(0.18, 0.5, 0.5), tip * UPRIGHT, GOLD, Enum.Material.Metal, { Shape = Enum.PartType.Cylinder, CastShadow = false })
			candle(parent, tip * CFrame.new(0, 0.1, 0), 0.8, true)
			decor(parent, "Crystal", Vector3.new(0.16, 0.6, 0.16), tip * CFrame.new(0, -0.55, 0), GLASS, Enum.Material.Glass, { Transparency = 0.25, Reflectance = 0.35, CastShadow = false })
			decor(parent, "Crystal", Vector3.new(0.12, 0.35, 0.12), center * CFrame.new(dir * r * 0.5 + Vector3.new(0, y - 0.6, 0)), GLASS, Enum.Material.Glass, { Transparency = 0.25, Reflectance = 0.35, CastShadow = false })
		end
	end
	light(body, "PointLight", { Color = color or WARM, Brightness = brightness or 1.6, Range = range or 40, Shadows = true })
	return body
end

-- A brass wall sconce with a candle. cf: on the wall surface, facing into the room.
local function sconce(parent, cf, color)
	decor(parent, "SconcePlate", Vector3.new(0.6, 1, 0.12), cf * CFrame.new(0, 0, -0.06), GOLD, Enum.Material.Metal)
	decor(parent, "SconceArm", Vector3.new(0.14, 0.14, 0.8), cf * CFrame.new(0, -0.15, -0.45), GOLD, Enum.Material.Metal)
	decor(parent, "SconceCup", Vector3.new(0.12, 0.5, 0.5), cf * CFrame.new(0, -0.1, -0.85) * UPRIGHT, GOLD, Enum.Material.Metal, { Shape = Enum.PartType.Cylinder })
	candle(parent, cf * CFrame.new(0, -0.05, -0.85), 0.7, true)
	local glass = decor(parent, "SconceGlass", Vector3.new(1.1, 0.7, 0.7), cf * CFrame.new(0, 0.45, -0.85) * UPRIGHT, Color3.fromRGB(255, 236, 200), Enum.Material.Glass,
		{ Shape = Enum.PartType.Cylinder, Transparency = 0.6, CastShadow = false })
	light(glass, "PointLight", { Color = color or WARM, Brightness = 0.9, Range = 14, Shadows = false })
end

-- A framed painting. cf: on the wall surface, facing into the room. portrait = a dim figure in it.
local function painting(parent, cf, w, h, canvas, portrait)
	decor(parent, "Frame", Vector3.new(w + 0.8, h + 0.8, 0.2), cf * CFrame.new(0, 0, -0.1), GOLD, Enum.Material.Metal)
	decor(parent, "FrameInner", Vector3.new(w + 0.3, h + 0.3, 0.24), cf * CFrame.new(0, 0, -0.12), WALNUT_DARK, Enum.Material.Wood)
	decor(parent, "Canvas", Vector3.new(w, h, 0.05), cf * CFrame.new(0, 0, -0.26), canvas, Enum.Material.Fabric)
	if portrait then
		decor(parent, "Sitter", Vector3.new(w * 0.5, h * 0.45, 0.04), cf * CFrame.new(0, -h * 0.25, -0.3), Color3.fromRGB(24, 20, 18), Enum.Material.Fabric)
		decor(parent, "SitterFace", Vector3.new(w * 0.22, h * 0.2, 0.04), cf * CFrame.new(0, h * 0.12, -0.3), Color3.fromRGB(170, 150, 128), Enum.Material.Fabric)
	end
	decor(parent, "PictureLight", Vector3.new(w * 0.6, 0.2, 0.3), cf * CFrame.new(0, h / 2 + 0.7, -0.4), GOLD, Enum.Material.Metal)
end

-- Tall window with mullions and velvet drapes. cf: centre of the opening on the inner wall face, facing in.
local function window(parent, cf, w, h, drape)
	decor(parent, "WindowGlass", Vector3.new(w, h, 0.15), cf * CFrame.new(0, 0, 1), Color3.fromRGB(70, 84, 96), Enum.Material.Glass, { Transparency = 0.55, CanQuery = true, CanCollide = true })
	for i = -1, 1 do
		decor(parent, "Mullion", Vector3.new(0.2, h, 0.3), cf * CFrame.new(i * w / 3, 0, 0.9), WALNUT_DARK, Enum.Material.Wood)
	end
	for i = 1, 3 do
		decor(parent, "Transom", Vector3.new(w, 0.2, 0.3), cf * CFrame.new(0, -h / 2 + i * h / 4, 0.9), WALNUT_DARK, Enum.Material.Wood)
	end
	decor(parent, "Sill", Vector3.new(w + 1, 0.35, 1.2), cf * CFrame.new(0, -h / 2 - 0.15, -0.2), MARBLE_W, Enum.Material.Marble)
	for s = -1, 1, 2 do
		decor(parent, "Drape", Vector3.new(2.2, h + 3, 0.4), cf * CFrame.new(s * (w / 2 + 0.6), -0.3, -0.5), drape, Enum.Material.Fabric)
		decor(parent, "Tieback", Vector3.new(2.4, 0.3, 0.5), cf * CFrame.new(s * (w / 2 + 0.6), -h * 0.15, -0.55), GOLD, Enum.Material.Metal)
	end
	decor(parent, "Valance", Vector3.new(w + 5, 1.4, 0.6), cf * CFrame.new(0, h / 2 + 1.2, -0.55), drape, Enum.Material.Fabric)
	decor(parent, "Rod", Vector3.new(w + 6, 0.2, 0.2), cf * CFrame.new(0, h / 2 + 2, -0.5), GOLD, Enum.Material.Metal)
end

-- A stone fireplace with a real fire. cf: on the wall face, facing into the room.
local function fireplace(parent, cf)
	part(parent, "Hearth", Vector3.new(11, 0.5, 4), cf * CFrame.new(0, 0.45, -1.6), STONE_DARK, Enum.Material.Slate)
	part(parent, "Jamb", Vector3.new(2, 6, 1.6), cf * CFrame.new(-4, 3.2, -0.8), MARBLE_W, Enum.Material.Marble)
	part(parent, "Jamb", Vector3.new(2, 6, 1.6), cf * CFrame.new(4, 3.2, -0.8), MARBLE_W, Enum.Material.Marble)
	part(parent, "Lintel", Vector3.new(10, 1.4, 1.8), cf * CFrame.new(0, 6.8, -0.9), MARBLE_W, Enum.Material.Marble)
	decor(parent, "Mantel", Vector3.new(12, 0.5, 2.4), cf * CFrame.new(0, 7.7, -1.2), WALNUT, Enum.Material.Wood)
	decor(parent, "MantelGilt", Vector3.new(12.1, 0.15, 2.5), cf * CFrame.new(0, 7.4, -1.2), GOLD, Enum.Material.Metal)
	decor(parent, "Firebox", Vector3.new(6, 5.6, 0.4), cf * CFrame.new(0, 3, -0.2), Color3.fromRGB(14, 12, 12), Enum.Material.Slate)
	decor(parent, "Grate", Vector3.new(4.4, 0.3, 1.4), cf * CFrame.new(0, 1.0, -0.9), Color3.fromRGB(30, 30, 32), Enum.Material.Metal)
	for i = -1, 1 do
		decor(parent, "Log", Vector3.new(3.4, 0.55, 0.55), cf * CFrame.new(i * 0.3, 1.35 + (i == 0 and 0.4 or 0), -0.9 + i * 0.25) * CFrame.Angles(0, i * 0.25, 0),
			Color3.fromRGB(60, 36, 22), Enum.Material.Wood, { Shape = Enum.PartType.Cylinder })
	end
	local embers = decor(parent, "Embers", Vector3.new(3.4, 0.2, 1), cf * CFrame.new(0, 1.2, -0.9), Color3.fromRGB(255, 90, 30), Enum.Material.Neon, { CastShadow = false })
	local fire = Instance.new("Fire")
	fire.Size = 5
	fire.Heat = 7
	fire.Color = Color3.fromRGB(255, 140, 50)
	fire.SecondaryColor = Color3.fromRGB(255, 60, 20)
	fire.Parent = embers
	light(embers, "PointLight", { Color = Color3.fromRGB(255, 150, 80), Brightness = 2, Range = 22, Shadows = true })
	CollectionService:AddTag(embers, "LobbyFire")
	for s = -1, 1, 2 do
		local base = cf * CFrame.new(s * 4.8, 7.95, -1.2)
		decor(parent, "Candlestick", Vector3.new(1, 0.25, 0.25), base * CFrame.new(0, 0.5, 0) * UPRIGHT, GOLD, Enum.Material.Metal, { Shape = Enum.PartType.Cylinder })
		candle(parent, base * CFrame.new(0, 1, 0), 0.9, true)
	end
	decor(parent, "Clock", Vector3.new(1.6, 1.8, 0.8), cf * CFrame.new(0, 8.9, -1.2), WALNUT_DARK, Enum.Material.Wood)
	decor(parent, "ClockFace", Vector3.new(1.1, 1.1, 0.05), cf * CFrame.new(0, 9, -1.62), CREAM, Enum.Material.SmoothPlastic)
	-- fender and tools
	decor(parent, "Fender", Vector3.new(8, 0.6, 0.15), cf * CFrame.new(0, 1, -3.4), GOLD, Enum.Material.Metal)
	decor(parent, "Poker", Vector3.new(0.12, 3, 0.12), cf * CFrame.new(5.3, 2, -2.6) * CFrame.Angles(0, 0, 0.12), Color3.fromRGB(30, 30, 32), Enum.Material.Metal)
end

-- A Persian rug: a field, a border and corner medallions.
local function rug(parent, center, w, d, field, border)
	decor(parent, "Rug", Vector3.new(w, 0.06, d), center * CFrame.new(0, 0.23, 0), border, Enum.Material.Fabric, { CastShadow = false })
	decor(parent, "RugField", Vector3.new(w - 1.6, 0.07, d - 1.6), center * CFrame.new(0, 0.24, 0), field, Enum.Material.Fabric, { CastShadow = false })
	decor(parent, "RugMedallion", Vector3.new(0.08, math.min(w, d) * 0.45, math.min(w, d) * 0.45), center * CFrame.new(0, 0.25, 0) * UPRIGHT, border, Enum.Material.Fabric, { Shape = Enum.PartType.Cylinder, CastShadow = false })
	decor(parent, "RugMedallionIn", Vector3.new(0.09, math.min(w, d) * 0.25, math.min(w, d) * 0.25), center * CFrame.new(0, 0.26, 0) * UPRIGHT, GOLD, Enum.Material.Fabric, { Shape = Enum.PartType.Cylinder, CastShadow = false })
end

local function sign(parent, text, size, cf, font)
	local plate = decor(parent, "SignPlate", Vector3.new(size.X + 0.5, size.Y + 0.4, 0.2), cf * CFrame.new(0, 0, 0.12), GOLD, Enum.Material.Metal)
	local _, label = K.textPlate(parent, text, size, cf, WALNUT_DARK, Color3.fromRGB(236, 206, 140), font or Enum.Font.Fondamento, false, false)
	return plate, label
end

local function inspectPrompt(part_, key, title)
	local prompt = Instance.new("ProximityPrompt")
	prompt.ObjectText = title
	prompt.ActionText = "Inspect"
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 9
	prompt.RequiresLineOfSight = false
	prompt:SetAttribute("Inspect", key)
	prompt.Parent = part_
	return prompt
end

-- Centre a display model on `at` (its bounding box), scaled.
local function showModel(model, at, scale)
	if scale and scale ~= 1 then
		pcall(function()
			model:ScaleTo(scale)
		end)
	end
	local ok, box = pcall(function()
		return model:GetBoundingBox()
	end)
	if ok and box then
		model:PivotTo(at * box:ToObjectSpace(model:GetPivot()))
	else
		model:PivotTo(at)
	end
	for _, p in ipairs(model:GetDescendants()) do
		if p:IsA("BasePart") then
			p.Anchored = true
			p.CanCollide = false
			p.CanQuery = false
		end
	end
	model:SetAttribute("SpinCenter", at.Position)
	CollectionService:AddTag(model, "LobbySpin")
end

-- A marble pedestal with a glass case and a brass plaque; the item floats inside.
local function pedestal(parent, cf, def, key)
	local p = part(parent, "Pedestal", Vector3.new(3.2, 3.4, 3.2), cf * CFrame.new(0, 1.9, 0), MARBLE_W, Enum.Material.Marble)
	decor(parent, "PedestalBase", Vector3.new(3.8, 0.5, 3.8), cf * CFrame.new(0, 0.45, 0), MARBLE_B, Enum.Material.Marble)
	decor(parent, "PedestalTop", Vector3.new(3.8, 0.4, 3.8), cf * CFrame.new(0, 3.7, 0), MARBLE_B, Enum.Material.Marble)
	decor(parent, "PedestalGilt", Vector3.new(3.3, 0.2, 3.3), cf * CFrame.new(0, 3.1, 0), GOLD, Enum.Material.Metal)
	local case = part(parent, "Case", Vector3.new(3.2, 3.2, 3.2), cf * CFrame.new(0, 5.5, 0), GLASS, Enum.Material.Glass, { Transparency = 0.82, Reflectance = 0.1 })
	for sx = -1, 1, 2 do
		for sz = -1, 1, 2 do
			decor(parent, "CaseEdge", Vector3.new(0.12, 3.2, 0.12), cf * CFrame.new(sx * 1.6, 5.5, sz * 1.6), GOLD, Enum.Material.Metal)
		end
	end
	decor(parent, "CaseLid", Vector3.new(3.4, 0.2, 3.4), cf * CFrame.new(0, 7.2, 0), GOLD, Enum.Material.Metal)
	local glow = decor(parent, "CaseLight", Vector3.new(1.2, 0.05, 1.2), cf * CFrame.new(0, 7.08, 0), Color3.fromRGB(255, 240, 210), Enum.Material.Neon, { CastShadow = false })
	light(glow, "SpotLight", { Face = Enum.NormalId.Bottom, Color = WARM, Brightness = 2.2, Range = 7, Angle = 70, Shadows = false })
	K.textPlate(parent, def.title, Vector3.new(2.6, 0.7, 0.05), cf * CFrame.new(0, 2.6, -1.63), GOLD, Color3.fromRGB(30, 20, 10), Enum.Font.Fondamento, false, false)
	local model = ItemModels.build(def.item, { anchored = true, shadows = true })
	if model then
		model.Name = "Display_" .. def.id
		model.Parent = parent
		showModel(model, cf * CFrame.new(0, 5.4, 0), def.scale)
	end
	inspectPrompt(p, key, def.title)
	return p
end

-- A tall vitrine with a ghost in it, lit coldly from above.
local function vitrine(parent, cf, def)
	part(parent, "Plinth", Vector3.new(8, 1.8, 8), cf * CFrame.new(0, 0.9, 0), MARBLE_B, Enum.Material.Marble)
	decor(parent, "PlinthGilt", Vector3.new(8.2, 0.2, 8.2), cf * CFrame.new(0, 1.85, 0), GOLD, Enum.Material.Metal)
	part(parent, "VitrineGlass", Vector3.new(7.6, 9.6, 7.6), cf * CFrame.new(0, 6.6, 0), GLASS, Enum.Material.Glass, { Transparency = 0.85, Reflectance = 0.12 })
	for sx = -1, 1, 2 do
		for sz = -1, 1, 2 do
			decor(parent, "VitrineEdge", Vector3.new(0.25, 9.6, 0.25), cf * CFrame.new(sx * 3.8, 6.6, sz * 3.8), GOLD, Enum.Material.Metal)
		end
	end
	decor(parent, "VitrineCap", Vector3.new(8.2, 0.6, 8.2), cf * CFrame.new(0, 11.7, 0), WALNUT_DARK, Enum.Material.Wood)
	local lamp = decor(parent, "VitrineLight", Vector3.new(3, 0.05, 3), cf * CFrame.new(0, 11.38, 0), Color3.fromRGB(200, 220, 255), Enum.Material.Neon, { CastShadow = false })
	light(lamp, "SpotLight", { Face = Enum.NormalId.Bottom, Color = COLD, Brightness = 2.4, Range = 13, Angle = 55, Shadows = true })
	K.textPlate(parent, def.title, Vector3.new(6.4, 0.9, 0.05), cf * CFrame.new(0, 1.0, -4.03), GOLD, Color3.fromRGB(30, 20, 10), Enum.Font.Fondamento, false, false)
	local ok, body = pcall(GhostRig.build, def.kind, def.look)
	if ok and body then
		body.Name = "Exhibit_" .. def.id
		for _, d in ipairs(body:GetDescendants()) do
			if d:IsA("BasePart") and d.Name ~= "Root" then
				d.Transparency = d:GetAttribute("Alpha") or 0
			elseif d:IsA("PointLight") and d.Name == "Glow" then
				d.Enabled = true
			elseif d:IsA("ParticleEmitter") and d:GetAttribute("BaseRate") then
				d.Rate = d:GetAttribute("BaseRate") * 0.6
			end
		end
		body:PivotTo(cf * CFrame.new(0, 1.8, 0)) -- the body faces its -Z: out of the case, like cf
		-- a slight, wrong pose: head tilted, one arm reaching
		local neck = body:FindFirstChild("Neck", true)
		if neck and neck:IsA("Motor6D") then
			neck.C0 = neck.C0 * CFrame.Angles(math.rad(-18), 0, math.rad(14))
		end
		local shoulder = body:FindFirstChild("RShoulder", true)
		if shoulder and shoulder:IsA("Motor6D") then
			shoulder.C0 = shoulder.C0 * CFrame.Angles(math.rad(35), 0, 0)
		end
		body.Parent = parent
	else
		warn("[Blackwood] lobby: couldn't build the " .. tostring(def.kind) .. " exhibit")
	end
	inspectPrompt(part(parent, "VitrineFront", Vector3.new(7.6, 3, 0.3), cf * CFrame.new(0, 3.5, -3.9), GLASS, Enum.Material.Glass, { Transparency = 1, CanCollide = false }),
		"ghost:" .. def.id, def.title)
end

-- A teleporter pad with its arch and status sign. cf: the middle of the pad on the floor, facing the room.
local function pad(parent, cf, def)
	local mode = LobbyConfig.MODES[def.mode] or {}
	local color = mode.color or WARM
	local open = mode.open == true
	part(parent, "PadBase", Vector3.new(0.7, 8.2, 8.2), cf * CFrame.new(0, 0.35, 0) * UPRIGHT, STONE_DARK, Enum.Material.Slate, { Shape = Enum.PartType.Cylinder })
	decor(parent, "PadGilt", Vector3.new(0.72, 7.6, 7.6), cf * CFrame.new(0, 0.36, 0) * UPRIGHT, GOLD, Enum.Material.Metal, { Shape = Enum.PartType.Cylinder })
	local ring = decor(parent, "PadRing", Vector3.new(0.74, 7.0, 7.0), cf * CFrame.new(0, 0.38, 0) * UPRIGHT, color, Enum.Material.Neon,
		{ Shape = Enum.PartType.Cylinder, Transparency = open and 0.15 or 0.7 })
	local disc = decor(parent, "PadDisc", Vector3.new(0.76, 6.0, 6.0), cf * CFrame.new(0, 0.4, 0) * UPRIGHT, Color3.fromRGB(14, 14, 20), Enum.Material.Glass,
		{ Shape = Enum.PartType.Cylinder, Reflectance = 0.2 })
	-- runes around the rim
	for i = 1, 12 do
		local a = i / 12 * math.pi * 2
		decor(parent, "Rune", Vector3.new(0.25, 0.06, 0.6), cf * CFrame.new(math.cos(a) * 3.25, 0.79, math.sin(a) * 3.25) * CFrame.Angles(0, -a, 0), color, Enum.Material.Neon,
			{ Transparency = open and 0.2 or 0.75, CastShadow = false })
	end
	-- motes rising off the disc
	local emitterPart = decor(parent, "PadMotes", Vector3.new(5, 0.2, 5), cf * CFrame.new(0, 0.9, 0), color, Enum.Material.SmoothPlastic, { Transparency = 1, CastShadow = false })
	local motes = Instance.new("ParticleEmitter")
	motes.Name = "Motes"
	motes.Color = ColorSequence.new(color)
	motes.LightEmission = 1
	motes.LightInfluence = 0
	motes.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.15), NumberSequenceKeypoint.new(1, 0) })
	motes.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(1, 1) })
	motes.Lifetime = NumberRange.new(1.5, 2.5)
	motes.Speed = NumberRange.new(2, 4)
	motes.SpreadAngle = Vector2.new(15, 15)
	motes.Shape = Enum.ParticleEmitterShape.Box
	motes.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	motes.EmissionDirection = Enum.NormalId.Top
	motes.Rate = open and 8 or 0
	motes.Parent = emitterPart
	local glow = light(disc, "PointLight", { Color = color, Brightness = open and 1.2 or 0.3, Range = 12, Shadows = false })
	-- the arch behind it
	for s = -1, 1, 2 do
		part(parent, "ArchPillar", Vector3.new(1, 11, 1), cf * CFrame.new(s * 3.9, 5.5, 4.6), MARBLE_B, Enum.Material.Marble)
		decor(parent, "ArchPillarGilt", Vector3.new(1.2, 0.4, 1.2), cf * CFrame.new(s * 3.9, 10.8, 4.6), GOLD, Enum.Material.Metal)
		decor(parent, "ArchLamp", Vector3.new(0.5, 0.5, 0.5), cf * CFrame.new(s * 3.9, 11.4, 4.6), color, Enum.Material.Neon, { Shape = Enum.PartType.Ball, Transparency = open and 0 or 0.6 })
	end
	decor(parent, "ArchBeam", Vector3.new(8.8, 1.2, 1.4), cf * CFrame.new(0, 11.6, 4.6), MARBLE_B, Enum.Material.Marble)
	-- the sign, facing the room (cf's front is -Z)
	local signCF = cf * CFrame.new(0, 8.4, 4.0)
	decor(parent, "SignBack", Vector3.new(7.2, 5, 0.4), signCF * CFrame.new(0, 0, 0.3), WALNUT_DARK, Enum.Material.Wood)
	decor(parent, "SignFrame", Vector3.new(7.6, 5.4, 0.3), signCF * CFrame.new(0, 0, 0.45), GOLD, Enum.Material.Metal)
	local face = decor(parent, "SignFace", Vector3.new(6.8, 4.6, 0.1), signCF * CFrame.new(0, 0, 0.05), Color3.fromRGB(16, 14, 18), Enum.Material.SmoothPlastic)
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 40
	gui.LightInfluence = 0
	gui.Parent = face
	local function label(name, y, h, text, font, col)
		local t = Instance.new("TextLabel")
		t.Name = name
		t.BackgroundTransparency = 1
		t.Position = UDim2.fromScale(0.05, y)
		t.Size = UDim2.fromScale(0.9, h)
		t.Font = font
		t.TextScaled = true
		t.Text = text
		t.TextColor3 = col
		t.Parent = gui
		return t
	end
	label("Mode", 0.05, 0.2, string.upper(mode.name or def.mode), Enum.Font.Fondamento, Color3.fromRGB(236, 206, 140))
	label("Size", 0.27, 0.26, def.label, Enum.Font.GothamBlack, color)
	local count = label("Count", 0.55, 0.18, open and ("0 / " .. def.size .. (def.size == 1 and " PLAYER" or " PLAYERS")) or "COMING SOON", Enum.Font.GothamBold, Color3.fromRGB(230, 230, 230))
	local status = label("Status", 0.76, 0.17, open and "Step on to hunt" or (mode.blurb or ""), Enum.Font.Gotham, Color3.fromRGB(200, 200, 200))
	if not open then
		-- a velvet rope across it
		for s = -1, 1, 2 do
			decor(parent, "Stanchion", Vector3.new(3.2, 0.3, 0.3), cf * CFrame.new(s * 3.9, 1.6, -4.4) * UPRIGHT, GOLD, Enum.Material.Metal, { Shape = Enum.PartType.Cylinder })
			decor(parent, "StanchionTop", Vector3.new(0.5, 0.5, 0.5), cf * CFrame.new(s * 3.9, 3.3, -4.4), GOLD, Enum.Material.Metal, { Shape = Enum.PartType.Ball })
		end
		decor(parent, "Rope", Vector3.new(7.8, 0.35, 0.35), cf * CFrame.new(0, 2.8, -4.4), VELVET, Enum.Material.Fabric)
		part(parent, "RopeBlock", Vector3.new(8.6, 6, 0.4), cf * CFrame.new(0, 3, -4.4), VELVET, Enum.Material.Fabric, { Transparency = 1 })
	end
	local center = (cf * CFrame.new(0, 0.78, 0)).Position
	disc:SetAttribute("PadId", def.id)
	return { def = def, mode = mode, open = open, center = center, radius = 3.2, ring = ring, disc = disc, motes = motes, light = glow, count = count, status = status }
end

-- Build ---------------------------------------------------------------------------------------------------

local H_CEIL, WING_CEIL, DEP_CEIL = 28, 16, 14
local BALCONY_Y = 13

local function buildShell()
	-- the grounds
	boxL(root, "Grounds", Vector3.new(-220, -4, -220), Vector3.new(220, 0, 220), Color3.fromRGB(36, 44, 30), Enum.Material.Grass)
	boxL(root, "Drive", Vector3.new(-6, 0, -170), Vector3.new(6, 0.12, -46), Color3.fromRGB(96, 92, 84), Enum.Material.Pebble)
	boxL(root, "Steps", Vector3.new(-10, 0, -52), Vector3.new(10, 0.6, -46), STONE, Enum.Material.Slate)

	-- floors (the grass is under everything; these sit on it)
	-- grand hall: checkered marble
	for ix = 0, 9 do
		for iz = 0, 12 do
			local x0, z0 = -25 + ix * 5, -45 + iz * 5
			local white = (ix + iz) % 2 == 0
			boxL(root, "Tile", Vector3.new(x0, 0, z0), Vector3.new(x0 + 5, 0.2, z0 + 5), white and MARBLE_W or MARBLE_B, Enum.Material.Marble,
				{ Reflectance = 0.06 })
		end
	end
	-- the red carpet from the door to the departures arch
	boxL(fin, "Runner", Vector3.new(-3, 0.2, -44), Vector3.new(3, 0.26, 20), VELVET, Enum.Material.Fabric, { CanCollide = false, CanQuery = false, CastShadow = false })
	for s = -1, 1, 2 do
		boxL(fin, "RunnerEdge", Vector3.new(s * 3, 0.2, -44), Vector3.new(s * 3.4, 0.27, 20), GOLD, Enum.Material.Fabric, { CanCollide = false, CanQuery = false, CastShadow = false })
	end
	-- wings: dark walnut planks; departures: green marble
	for i = 0, 9 do
		local x0 = -65 + i * 4
		boxL(root, "Planks", Vector3.new(x0, 0, -45), Vector3.new(x0 + 4, 0.2, 45), i % 2 == 0 and WALNUT or Color3.fromRGB(72, 44, 28), Enum.Material.WoodPlanks)
	end
	for ix = 0, 7 do
		for iz = 0, 17 do
			local x0, z0 = 25 + ix * 5, -45 + iz * 5
			boxL(root, "Tile", Vector3.new(x0, 0, z0), Vector3.new(x0 + 5, 0.2, z0 + 5), (ix + iz) % 2 == 0 and MARBLE_B or MARBLE_GREEN, Enum.Material.Marble, { Reflectance = 0.08 })
		end
	end
	boxL(root, "DepartureFloor", Vector3.new(-25, 0, 20), Vector3.new(25, 0.2, 45), MARBLE_GREEN, Enum.Material.Marble, { Reflectance = 0.1 })
	decor(fin, "Compass", Vector3.new(0.06, 9, 9), L(0, 0.23, 27) * UPRIGHT, GOLD, Enum.Material.Metal, { Shape = Enum.PartType.Cylinder })
	decor(fin, "CompassIn", Vector3.new(0.07, 7, 7), L(0, 0.24, 27) * UPRIGHT, MARBLE_W, Enum.Material.Marble, { Shape = Enum.PartType.Cylinder })
	for i = 0, 3 do
		decor(fin, "CompassPoint", Vector3.new(0.6, 0.08, 8.4), L(0, 0.26, 27) * CFrame.Angles(0, i * math.pi / 4, 0), i % 2 == 0 and GOLD or MARBLE_B, Enum.Material.Metal)
	end

	-- outer walls (stone outside) with window openings
	local winH = { 3, 13 }
	-- south (front) wall: the hall's two windows and the wings' windows
	wall(-65, -45, 65, -45, H_CEIL, {
		{ -57, -49, winH[1], winH[2] }, { -41, -33, winH[1], winH[2] },
		{ -19, -11, 4, 18 }, { 11, 19, 4, 18 },
		{ 33, 41, winH[1], winH[2] }, { 49, 57, winH[1], winH[2] },
	}, STONE)
	wall(-65, 45, 65, 45, WING_CEIL, {
		{ -57, -49, winH[1], winH[2] }, { -41, -33, winH[1], winH[2] },
		{ 33, 41, winH[1], winH[2] }, { 49, 57, winH[1], winH[2] },
	}, STONE)
	wall(-65, -45, -65, 45, WING_CEIL, { { -36, -26, winH[1], winH[2] }, { 26, 36, winH[1], winH[2] } }, STONE)
	wall(65, -45, 65, 45, WING_CEIL, { { -36, -26, winH[1], winH[2] }, { 26, 36, winH[1], winH[2] } }, STONE)
	-- inner walls: hall <-> wings (archways near the front), hall <-> departures (the arch under the balcony)
	wall(-25, -45, -25, 45, H_CEIL, { { -38, -26, 0, 12 } }, STONE)
	wall(25, -45, 25, 45, H_CEIL, { { -38, -26, 0, 12 } }, STONE)
	wall(-25, 20, 25, 20, H_CEIL, { { -8, 8, 0, 11.5 } }, STONE)
	-- the hall's upper walls stand above the wing roofs
	-- ceilings / roofs
	boxL(root, "HallCeiling", Vector3.new(-26, H_CEIL, -46), Vector3.new(26, H_CEIL + 1.5, 21), CREAM, Enum.Material.SmoothPlastic)
	boxL(root, "WingCeiling", Vector3.new(-66, WING_CEIL, -46), Vector3.new(-24, WING_CEIL + 1.5, 46), CREAM, Enum.Material.SmoothPlastic)
	boxL(root, "WingCeiling", Vector3.new(24, WING_CEIL, -46), Vector3.new(66, WING_CEIL + 1.5, 46), CREAM, Enum.Material.SmoothPlastic)
	boxL(root, "DepartureCeiling", Vector3.new(-26, DEP_CEIL, 19), Vector3.new(26, DEP_CEIL + 1.5, 46), Color3.fromRGB(24, 30, 44), Enum.Material.SmoothPlastic)
	-- the departure hall's roof up to the hall's height (outside only)
	boxL(root, "UpperWall", Vector3.new(-26, DEP_CEIL + 1.5, 44), Vector3.new(26, H_CEIL, 46), STONE, Enum.Material.Plaster)
	boxL(root, "UpperRoof", Vector3.new(-26, H_CEIL, 19), Vector3.new(26, H_CEIL + 1.5, 46), STONE_DARK, Enum.Material.Slate)
	-- a parapet and a pitched slate roof over the hall (seen through the windows)
	for _, r in ipairs({ { -66, -24 }, { 24, 66 } }) do
		boxL(root, "Parapet", Vector3.new(r[1], WING_CEIL + 1.5, -46), Vector3.new(r[2], WING_CEIL + 3, -45), STONE_DARK, Enum.Material.Slate)
	end
	-- coffers in the hall ceiling
	for i = -2, 2 do
		decor(fin, "Beam", Vector3.new(1.2, 1.2, 66), L(i * 10, H_CEIL - 0.6, -12.5), WALNUT, Enum.Material.Wood)
	end
	for j = 0, 6 do
		decor(fin, "Beam", Vector3.new(50, 1.2, 1.2), L(0, H_CEIL - 0.6, -45 + j * 10.8), WALNUT, Enum.Material.Wood)
	end
	decor(fin, "Medallion", Vector3.new(0.4, 8, 8), L(0, H_CEIL - 0.2, -14) * UPRIGHT, GOLD, Enum.Material.Metal, { Shape = Enum.PartType.Cylinder })
end

local function buildFinishes()
	-- hall (red damask)
	finish(-24, -45, 24, -45, 1, H_CEIL, { { -19, -11, 4, 18 }, { -4.6, 4.6, 0, 13.6 }, { 11, 19, 4, 18 } }, PAPER_HALL)
	finish(-25, -44, -25, 19, 1, H_CEIL, { { -38, -26, 0, 12 } }, PAPER_HALL)
	finish(25, -44, 25, 19, -1, H_CEIL, { { -38, -26, 0, 12 } }, PAPER_HALL)
	finish(-24, 20, 24, 20, -1, H_CEIL, { { -8, 8, 0, 11.5 } }, PAPER_HALL)
	-- armory (green)
	finish(-64, -45, -26, -45, 1, WING_CEIL, { { -57, -49, 3, 13 }, { -41, -33, 3, 13 } }, PAPER_ARMORY)
	finish(-64, 45, -26, 45, -1, WING_CEIL, { { -57, -49, 3, 13 }, { -41, -33, 3, 13 } }, PAPER_ARMORY)
	finish(-65, -44, -65, 44, 1, WING_CEIL, { { -36, -26, 3, 13 }, { 26, 36, 3, 13 } }, PAPER_ARMORY)
	finish(-25, -44, -25, 44, -1, WING_CEIL, { { -38, -26, 0, 12 } }, PAPER_ARMORY)
	-- gallery (violet)
	finish(26, -45, 64, -45, 1, WING_CEIL, { { 33, 41, 3, 13 }, { 49, 57, 3, 13 } }, PAPER_GALLERY)
	finish(26, 45, 64, 45, -1, WING_CEIL, { { 33, 41, 3, 13 }, { 49, 57, 3, 13 } }, PAPER_GALLERY)
	finish(65, -44, 65, 44, -1, WING_CEIL, { { -36, -26, 3, 13 }, { 26, 36, 3, 13 } }, PAPER_GALLERY)
	finish(25, -44, 25, 44, 1, WING_CEIL, { { -38, -26, 0, 12 } }, PAPER_GALLERY)
	-- departures (midnight blue)
	finish(-24, 20, 24, 20, 1, DEP_CEIL, { { -8, 8, 0, 11.5 } }, PAPER_DEPART)
	finish(-24, 45, 24, 45, -1, DEP_CEIL, {}, PAPER_DEPART)
	finish(-25, 21, -25, 44, 1, DEP_CEIL, {}, PAPER_DEPART)
	finish(25, 21, 25, 44, -1, DEP_CEIL, {}, PAPER_DEPART)
	-- archway trims
	local function archTrim(cf, w, h)
		for s = -1, 1, 2 do
			decor(fin, "ArchTrim", Vector3.new(0.8, h, 2.6), cf * CFrame.new(s * (w / 2 + 0.4), h / 2, 0), MARBLE_W, Enum.Material.Marble)
		end
		decor(fin, "ArchTrim", Vector3.new(w + 1.6, 1, 2.6), cf * CFrame.new(0, h + 0.5, 0), MARBLE_W, Enum.Material.Marble)
		decor(fin, "Keystone", Vector3.new(1.2, 1.6, 2.8), cf * CFrame.new(0, h + 0.8, 0), GOLD, Enum.Material.Metal)
	end
	archTrim(L(-25, 0, -32) * CFrame.Angles(0, math.pi / 2, 0), 12, 12)
	archTrim(L(25, 0, -32) * CFrame.Angles(0, math.pi / 2, 0), 12, 12)
	archTrim(L(0, 0, 20), 16, 11.5)
	-- windows (glass, mullions, drapes)
	for _, x in ipairs({ -15, 15 }) do
		window(fin, L(x, 11, -44) * CFrame.Angles(0, math.pi, 0), 8, 14, VELVET)
	end
	for _, x in ipairs({ -53, -37 }) do
		window(fin, L(x, 8, -44) * CFrame.Angles(0, math.pi, 0), 8, 10, VELVET_GREEN)
		window(fin, L(x, 8, 44), 8, 10, VELVET_GREEN)
	end
	for _, x in ipairs({ 37, 53 }) do
		window(fin, L(x, 8, -44) * CFrame.Angles(0, math.pi, 0), 8, 10, Color3.fromRGB(60, 30, 70))
		window(fin, L(x, 8, 44), 8, 10, Color3.fromRGB(60, 30, 70))
	end
	for _, z in ipairs({ -31, 31 }) do
		window(fin, L(-64, 8, z) * CFrame.Angles(0, -math.pi / 2, 0), 10, 10, VELVET_GREEN)
		window(fin, L(64, 8, z) * CFrame.Angles(0, math.pi / 2, 0), 10, 10, Color3.fromRGB(60, 30, 70))
	end
	-- the front doors (shut: the storm is outside)
	for s = -1, 1, 2 do
		decor(fin, "FrontDoor", Vector3.new(4, 12, 0.6), L(s * 2.05, 6.2, -43.7), WALNUT_DARK, Enum.Material.Wood)
		for r = 0, 2 do
			decor(fin, "DoorPanel", Vector3.new(2.8, 2.8, 0.15), L(s * 2.05, 2.6 + r * 3.6, -43.35), WALNUT, Enum.Material.Wood)
		end
		decor(fin, "DoorHandle", Vector3.new(0.25, 1.4, 0.25), L(s * 0.6, 6, -43.25), GOLD, Enum.Material.Metal)
	end
	decor(fin, "DoorFrame", Vector3.new(10, 1.4, 1), L(0, 12.9, -43.5), MARBLE_W, Enum.Material.Marble)
	decor(fin, "Fanlight", Vector3.new(8, 3.4, 0.2), L(0, 15.4, -43.9), Color3.fromRGB(70, 84, 96), Enum.Material.Glass, { Transparency = 0.5 })
	for s = -1, 1, 2 do
		decor(fin, "DoorFrame", Vector3.new(1, 13.6, 1), L(s * 4.6, 6.8, -43.5), MARBLE_W, Enum.Material.Marble)
	end
end

-- The double staircase and the balcony over the departures arch.
local function buildStairs()
	local stairs = K.folder(root, "Stairs")
	local z0, z1 = -12, 8
	local steps = 16
	local rise = BALCONY_Y / steps
	local run = (z1 - z0) / steps
	for _, s in ipairs({ -1, 1 }) do
		local xIn, xOut = s * 17.5, s * 23.9
		local xc = (xIn + xOut) / 2
		local w = math.abs(xOut - xIn)
		-- the slope you actually walk on (invisible), and the treads you see
		local ramp = Instance.new("WedgePart")
		ramp.Name = "StairRamp"
		ramp.Anchored = true
		ramp.Size = Vector3.new(w, BALCONY_Y, z1 - z0)
		ramp.CFrame = L(xc, BALCONY_Y / 2, (z0 + z1) / 2)
		ramp.Transparency = 1
		ramp.CastShadow = false
		ramp.Parent = stairs
		for i = 1, steps do
			local top = i * rise
			local zf = z0 + (i - 1) * run
			decor(stairs, "Step", Vector3.new(w, rise, run + 0.3), L(xc, top - rise / 2, zf + run / 2), MARBLE_W, Enum.Material.Marble)
			decor(stairs, "StepCarpet", Vector3.new(w - 2, 0.08, run), L(xc, top + 0.04, zf + run / 2), VELVET, Enum.Material.Fabric, { CastShadow = false })
			decor(stairs, "StepNose", Vector3.new(w - 2, 0.12, 0.12), L(xc, top + 0.06, zf + 0.06), GOLD, Enum.Material.Metal, { CastShadow = false })
		end
		-- the solid side under the flight (stringer)
		decor(stairs, "Stringer", Vector3.new(0.6, BALCONY_Y, z1 - z0), L(xIn, BALCONY_Y / 2 - 0.3, (z0 + z1) / 2), WALNUT_DARK, Enum.Material.Wood)
		-- banister: balusters and a sloped rail on the open side
		for i = 1, steps, 2 do
			local top = i * rise
			local zf = z0 + (i - 0.5) * run
			decor(stairs, "Baluster", Vector3.new(0.25, 3, 0.25), L(xIn, top + 1.5, zf), CREAM, Enum.Material.Marble)
		end
		local a = Vector3.new(xIn, 3.3, z0)
		local b = Vector3.new(xIn, BALCONY_Y + 3.3, z1)
		local mid = (a + b) / 2
		part(stairs, "Handrail", Vector3.new(0.4, 0.4, (b - a).Magnitude), CFrame.lookAt(OP + mid, OP + b), WALNUT, Enum.Material.Wood)
		part(stairs, "RailBlock", Vector3.new(0.4, 3.4, (b - a).Magnitude), CFrame.lookAt(OP + mid - Vector3.new(0, 1.6, 0), OP + b - Vector3.new(0, 1.6, 0)), WALNUT, Enum.Material.Wood,
			{ Transparency = 1 })
		decor(stairs, "Newel", Vector3.new(0.9, 4.2, 0.9), L(xIn, 2.1, z0), WALNUT_DARK, Enum.Material.Wood)
		decor(stairs, "NewelCap", Vector3.new(1, 1, 1), L(xIn, 4.6, z0), GOLD, Enum.Material.Metal, { Shape = Enum.PartType.Ball })
		-- a lamp on the newel post
		local globe = decor(stairs, "NewelGlobe", Vector3.new(1.1, 1.1, 1.1), L(xIn, 5.6, z0), Color3.fromRGB(255, 230, 190), Enum.Material.Neon, { Shape = Enum.PartType.Ball, CastShadow = false })
		light(globe, "PointLight", { Color = WARM, Brightness = 0.8, Range = 14, Shadows = false })
	end
	-- the balcony
	boxL(root, "Balcony", Vector3.new(-24, BALCONY_Y - 1, z1), Vector3.new(24, BALCONY_Y, 19), WALNUT, Enum.Material.WoodPlanks)
	boxL(fin, "BalconyCarpet", Vector3.new(-16, BALCONY_Y, z1 + 1), Vector3.new(16, BALCONY_Y + 0.06, 18), VELVET, Enum.Material.Fabric, { CanCollide = false, CanQuery = false })
	boxL(fin, "BalconyFascia", Vector3.new(-24, BALCONY_Y - 1.6, z1 - 0.4), Vector3.new(24, BALCONY_Y, z1), GOLD, Enum.Material.Metal, { CanCollide = false })
	-- landings at the top of each flight are part of the balcony; the rail runs between them
	for i = 0, 23 do
		local x = -17.25 + i * 1.5
		decor(fin, "Baluster", Vector3.new(0.25, 3, 0.25), L(x, BALCONY_Y + 1.5, z1 + 0.4), CREAM, Enum.Material.Marble)
	end
	part(root, "BalconyRail", Vector3.new(35, 0.45, 0.5), L(0, BALCONY_Y + 3.2, z1 + 0.4), WALNUT, Enum.Material.Wood)
	part(root, "BalconyRailBlock", Vector3.new(35, 3, 0.4), L(0, BALCONY_Y + 1.6, z1 + 0.4), WALNUT, Enum.Material.Wood, { Transparency = 1 })
	-- balcony furniture: a reading corner and a piano
	K.place("Piano", L(-10, BALCONY_Y, 16.5), fin)
	K.place("Armchair", L(9, BALCONY_Y, 14.5) * CFrame.Angles(0, math.rad(-40), 0), fin)
	K.place("Armchair", L(14, BALCONY_Y, 14.5) * CFrame.Angles(0, math.rad(40), 0), fin)
	K.place("CoffeeTable", L(11.5, BALCONY_Y, 11), fin)
	K.place("FloorLamp", L(17, BALCONY_Y, 16.5), fin)
	-- the founder, over the arch
	painting(fin, L(0, 21.5, 18.75), 9, 10, Color3.fromRGB(50, 40, 34), true)
	sign(fin, "Silas Blackwood, 1847 - 1912", Vector3.new(6, 0.7, 0.05), L(0, 15.6, 18.7))
end

local function buildHall()
	local hall = K.folder(root, "GrandHall")
	for _, x in ipairs({ -12, 12 }) do
		for _, z in ipairs({ -36, -22 }) do
			column(hall, x, z, H_CEIL, 1.3)
		end
	end
	chandelier(hall, L(0, H_CEIL, -14), 7, 5.5, 12, 2, 55)
	chandelier(hall, L(0, H_CEIL, -34), 6, 3.5, 8, 1.4, 38)
	-- sconces and portraits along the side walls
	for _, z in ipairs({ -40, -20, 0 }) do
		sconce(hall, L(-23.8, 9, z) * CFrame.Angles(0, -math.pi / 2, 0))
		sconce(hall, L(23.8, 9, z) * CFrame.Angles(0, math.pi / 2, 0))
	end
	painting(hall, L(-23.75, 15, -10) * CFrame.Angles(0, -math.pi / 2, 0), 6, 8, Color3.fromRGB(70, 46, 40), true)
	painting(hall, L(23.75, 15, -10) * CFrame.Angles(0, math.pi / 2, 0), 6, 8, Color3.fromRGB(40, 50, 60), true)
	painting(hall, L(-23.75, 17, -32) * CFrame.Angles(0, -math.pi / 2, 0), 7, 5, Color3.fromRGB(54, 60, 44), false)
	painting(hall, L(23.75, 17, -32) * CFrame.Angles(0, math.pi / 2, 0), 7, 5, Color3.fromRGB(60, 44, 44), false)
	-- a round marble table with a vase of black roses in the middle of the hall
	part(hall, "TableFoot", Vector3.new(3, 1.6, 1.6), L(0, 1.5, -24) * UPRIGHT, GOLD, Enum.Material.Metal, { Shape = Enum.PartType.Cylinder })
	part(hall, "Table", Vector3.new(0.5, 7, 7), L(0, 3.25, -24) * UPRIGHT, MARBLE_W, Enum.Material.Marble, { Shape = Enum.PartType.Cylinder })
	decor(hall, "Vase", Vector3.new(1.4, 2.6, 1.4), L(0, 4.8, -24), Color3.fromRGB(30, 30, 40), Enum.Material.Glass, { Transparency = 0.2 })
	for i = 1, 9 do
		local a = i / 9 * math.pi * 2
		local tip = L(math.cos(a) * 0.9, 7 + rng:NextNumber(-0.3, 0.5), -24 + math.sin(a) * 0.9)
		decor(hall, "Stem", Vector3.new(0.08, 2.2, 0.08), tip * CFrame.new(0, -1, 0) * CFrame.Angles(math.sin(a) * 0.25, 0, -math.cos(a) * 0.25), Color3.fromRGB(20, 40, 20), Enum.Material.Grass)
		decor(hall, "Rose", Vector3.new(0.5, 0.45, 0.5), tip, Color3.fromRGB(26, 8, 12), Enum.Material.Fabric, { Shape = Enum.PartType.Ball })
	end
	-- the welcome stand
	part(hall, "Lectern", Vector3.new(2.6, 3.4, 1.8), L(-14, 1.9, -40), WALNUT, Enum.Material.Wood)
	local _, welcome = K.textPlate(hall, "BLACKWOOD MANOR\nArmory and shop: west wing\nGhost gallery: east wing\nDepartures: through the arch",
		Vector3.new(3, 2.2, 0.05), L(-14, 4.0, -40) * CFrame.Angles(0, math.pi, 0) * CFrame.Angles(math.rad(55), 0, 0), Color3.fromRGB(226, 214, 186), Color3.fromRGB(40, 26, 16), Enum.Font.Fondamento, false, false)
	welcome.TextWrapped = true
	-- benches against the walls
	for _, s in ipairs({ -1, 1 }) do
		K.place("Couch", L(s * 21.5, 0.2, -19) * CFrame.Angles(0, s * math.pi / 2, 0), hall)
	end
	-- room signs over the archways
	sign(hall, "ARMORY", Vector3.new(6, 1.2, 0.05), L(-23.6, 14.2, -32) * CFrame.Angles(0, -math.pi / 2, 0))
	sign(hall, "GHOST GALLERY", Vector3.new(8, 1.2, 0.05), L(23.6, 14.2, -32) * CFrame.Angles(0, math.pi / 2, 0))
	sign(hall, "DEPARTURES", Vector3.new(8, 1.2, 0.05), L(0, 10.5, 7.4))
	-- potted palms by the door
	for s = -1, 1, 2 do
		part(hall, "Planter", Vector3.new(2.6, 2.4, 2.6), L(s * 8, 1.4, -42), Color3.fromRGB(150, 140, 120), Enum.Material.Marble)
		for i = 1, 6 do
			local a = i / 6 * math.pi * 2
			decor(hall, "Frond", Vector3.new(0.3, 0.12, 3.4), L(s * 8 + math.cos(a) * 1.2, 4.2, -42 + math.sin(a) * 1.2) * CFrame.Angles(0, -a + math.pi / 2, 0) * CFrame.Angles(math.rad(-30), 0, 0),
				Color3.fromRGB(40, 70, 40), Enum.Material.Grass)
		end
	end
end

local function buildArmory()
	local armory = K.folder(root, "Armory")
	-- the fireplace lounge on the west wall
	fireplace(armory, L(-63.9, 0.2, 0) * CFrame.Angles(0, -math.pi / 2, 0))
	painting(armory, L(-63.75, 12, 0) * CFrame.Angles(0, -math.pi / 2, 0), 6, 3.4, Color3.fromRGB(60, 50, 34), false)
	rug(armory, L(-55, 0, 0), 12, 16, Color3.fromRGB(110, 30, 30), Color3.fromRGB(40, 30, 50))
	K.place("Armchair", L(-54.5, 0.2, -4.5) * CFrame.Angles(0, math.rad(120), 0), armory)
	K.place("Armchair", L(-54.5, 0.2, 4.5) * CFrame.Angles(0, math.rad(60), 0), armory)
	K.place("CoffeeTable", L(-57.8, 0.2, 0) * CFrame.Angles(0, math.pi / 2, 0), armory)
	for _, z in ipairs({ -22, 0, 22 }) do
		chandelier(armory, L(-40, WING_CEIL, z), 4, 3.2, 8, 1.3, 34)
	end
	-- the pedestals: two rows of three facing each other across an aisle (you come in from the hall at the south-east)
	local slots = {
		L(-46, 0.2, -12) * CFrame.Angles(0, -math.pi / 2, 0), L(-46, 0.2, 0) * CFrame.Angles(0, -math.pi / 2, 0), L(-46, 0.2, 12) * CFrame.Angles(0, -math.pi / 2, 0),
		L(-34, 0.2, -12) * CFrame.Angles(0, math.pi / 2, 0), L(-34, 0.2, 0) * CFrame.Angles(0, math.pi / 2, 0), L(-34, 0.2, 12) * CFrame.Angles(0, math.pi / 2, 0),
	}
	for i, def in ipairs(LobbyConfig.ARMORY) do
		local slot = slots[i]
		if slot then
			pedestal(armory, slot, def, "armory:" .. def.id)
		end
	end
	rug(armory, L(-40, 0, 0), 7, 34, Color3.fromRGB(30, 50, 40), Color3.fromRGB(120, 96, 50))
	sign(armory, "THE HUNTER'S TOOLS", Vector3.new(7, 1, 0.05), L(-40, 11.5, 43.7))
	-- a gun rack on the north wall with three revolvers on it
	part(armory, "Rack", Vector3.new(12, 6, 0.6), L(-40, 6, 43.2), WALNUT_DARK, Enum.Material.Wood)
	decor(armory, "RackGilt", Vector3.new(12.4, 0.3, 0.8), L(-40, 9.1, 43.1), GOLD, Enum.Material.Metal)
	for i = -1, 1 do
		local gun = ItemModels.build("Revolver", { anchored = true, shadows = true })
		if gun then
			gun.Parent = armory
			pcall(function()
				gun:ScaleTo(1.6)
			end)
			gun:PivotTo(L(-40 + i * 3.6, 6.2, 42.6) * CFrame.Angles(0, math.pi / 2, 0) * CFrame.Angles(0, 0, math.rad(-8)))
			for _, d in ipairs({ -0.8, 0.8 }) do
				decor(armory, "Peg", Vector3.new(0.2, 0.2, 0.8), L(-40 + i * 3.6 + d, 5.5, 42.6), GOLD, Enum.Material.Metal)
			end
		end
	end
	-- bookshelves either side of the fireplace, and a long map table
	for _, z in ipairs({ -14, 14 }) do
		K.place("Bookshelf", L(-62.6, 0.2, z) * CFrame.Angles(0, -math.pi / 2, 0), armory)
	end
	part(armory, "MapTable", Vector3.new(10, 0.4, 4), L(-54, 3.4, 32), WALNUT, Enum.Material.Wood)
	for sx = -1, 1, 2 do
		for sz = -1, 1, 2 do
			part(armory, "TableLeg", Vector3.new(0.4, 3.2, 0.4), L(-54 + sx * 4.4, 1.8, 32 + sz * 1.6), WALNUT_DARK, Enum.Material.Wood)
		end
	end
	local _, mapText = K.textPlate(armory, "BLACKWOOD\nApartments · Church · Cemetery\nHouses · Store · Park · Woods",
		Vector3.new(9, 3.4, 0.05), L(-54, 3.63, 32) * CFrame.Angles(math.rad(-90), 0, 0), Color3.fromRGB(214, 200, 160), Color3.fromRGB(60, 40, 24), Enum.Font.Fondamento, false, false)
	mapText.TextWrapped = true
	for _, x in ipairs({ -59, -49 }) do
		K.place("Chair", L(x, 0.2, 28.5), armory)
	end
	-- sconces
	for _, z in ipairs({ -42, -18, 18, 40 }) do
		sconce(armory, L(-26.2, 9, z) * CFrame.Angles(0, math.pi / 2, 0))
	end
	for _, x in ipairs({ -61, -45, -29 }) do
		sconce(armory, L(x, 9, -43.8) * CFrame.Angles(0, math.pi, 0))
	end
end

-- The shop counter in the armory's south-west corner, under the west window: a walnut and glass display
-- counter with the Ghost Laser and a flashbang turning on top, more flashbangs in the case, a banker's
-- lamp, a bell, and tall cabinets either side of the window. Prompts: Inspect = "shop:<id>".
local function buildShop()
	local shop = K.folder(root, "Shop")
	local cx, cz = -58.5, -31
	local FACE = CFrame.Angles(0, -math.pi / 2, 0) -- looking +X, into the room
	-- the counter: a wooden base, a glass case with gilt edges, a glass top
	part(shop, "Counter", Vector3.new(3, 2.1, 12), L(cx, 1.25, cz), WALNUT, Enum.Material.Wood)
	decor(shop, "CounterKick", Vector3.new(3.2, 0.3, 12.2), L(cx, 0.35, cz), WALNUT_DARK, Enum.Material.Wood)
	decor(shop, "CounterRail", Vector3.new(3.2, 0.14, 12.2), L(cx, 2.33, cz), GOLD, Enum.Material.Metal)
	for i = -2, 2 do
		decor(shop, "CounterPanel", Vector3.new(0.08, 1.3, 2), L(cx + 1.52, 1.25, cz + i * 2.3), Color3.fromRGB(80, 50, 32), Enum.Material.Wood)
	end
	part(shop, "Case", Vector3.new(3, 1.3, 12), L(cx, 3.05, cz), GLASS, Enum.Material.Glass, { Transparency = 0.85, Reflectance = 0.08 })
	decor(shop, "CaseFloor", Vector3.new(2.8, 0.06, 11.8), L(cx, 2.43, cz), VELVET, Enum.Material.Fabric)
	decor(shop, "CaseTop", Vector3.new(3.2, 0.1, 12.2), L(cx, 3.75, cz), GLASS, Enum.Material.Glass, { Transparency = 0.7, Reflectance = 0.15 })
	for sx = -1, 1, 2 do
		for sz = -1, 1, 2 do
			decor(shop, "CaseEdge", Vector3.new(0.1, 1.3, 0.1), L(cx + sx * 1.5, 3.05, cz + sz * 6), GOLD, Enum.Material.Metal)
		end
		decor(shop, "CaseEdge", Vector3.new(0.1, 0.1, 12), L(cx + sx * 1.5, 3.7, cz), GOLD, Enum.Material.Metal)
	end
	light(decor(shop, "CaseGlow", Vector3.new(0.2, 0.05, 10), L(cx, 3.66, cz), Color3.fromRGB(255, 236, 200), Enum.Material.Neon, { CastShadow = false }),
		"SurfaceLight", { Face = Enum.NormalId.Bottom, Color = WARM, Brightness = 1.2, Range = 3, Angle = 90, Shadows = false })
	-- flashbangs lying in the case on the velvet
	for i = 0, 5 do
		local fb = ItemModels.build("Flashbang", { anchored = true, shadows = true })
		if fb then
			fb.Name = "CaseFlashbang"
			fb.Parent = shop
			pcall(function()
				fb:ScaleTo(1.5)
			end)
			local z = cz - 4.6 + i * 1.84
			fb:PivotTo(L(cx + 0.55, 2.66, z) * CFrame.Angles(0, math.rad(rng:NextNumber(-20, 20)), math.pi / 2))
		end
	end
	-- what's for sale, turning on top of the counter, with brass plates on the front
	local spots = { Laser = cz - 3, Flashbang = cz + 3 }
	for _, def in ipairs(LobbyConfig.SHOP) do
		local z = spots[def.id] or cz
		local model = ItemModels.build(def.item, { anchored = true, shadows = true, laser = def.laser })
		if model then
			model.Name = "Display_" .. def.id
			model.Parent = shop
			showModel(model, L(cx, def.id == "Laser" and 4.75 or 4.65, z) * FACE, def.scale)
		end
		decor(shop, "Stand", Vector3.new(0.2, 1.4, 1.4), L(cx, 3.9, z) * UPRIGHT, GOLD, Enum.Material.Metal, { Shape = Enum.PartType.Cylinder })
		K.textPlate(shop, string.upper(def.title), Vector3.new(3.2, 0.55, 0.05), L(cx + 1.53, 1.9, z) * FACE, GOLD, Color3.fromRGB(30, 20, 10), Enum.Font.Fondamento, false, false)
		local anchor = part(shop, "ShopItem", Vector3.new(2, 2, 2), L(cx, 4.7, z), GLASS, Enum.Material.Glass, { Transparency = 1, CanCollide = false, CanQuery = false })
		local prompt = inspectPrompt(anchor, "shop:" .. def.id, def.title)
		prompt.ActionText = "Look / buy"
	end
	-- a banker's lamp and a brass bell on the counter
	decor(shop, "LampBase", Vector3.new(0.15, 0.7, 0.7), L(cx - 0.6, 3.88, cz - 5.3) * UPRIGHT, GOLD, Enum.Material.Metal, { Shape = Enum.PartType.Cylinder })
	decor(shop, "LampStem", Vector3.new(0.1, 0.9, 0.1), L(cx - 0.6, 4.4, cz - 5.3), GOLD, Enum.Material.Metal)
	local shade = decor(shop, "LampShade", Vector3.new(0.5, 0.35, 1.2), L(cx - 0.4, 4.9, cz - 5.3), Color3.fromRGB(30, 90, 50), Enum.Material.Glass, { Transparency = 0.1 })
	light(shade, "SpotLight", { Face = Enum.NormalId.Bottom, Color = WARM, Brightness = 2, Range = 8, Angle = 90, Shadows = true })
	decor(shop, "Bell", Vector3.new(0.35, 0.35, 0.35), L(cx + 0.4, 3.95, cz + 5.4), GOLD, Enum.Material.Metal, { Shape = Enum.PartType.Ball })
	decor(shop, "BellBase", Vector3.new(0.08, 0.5, 0.5), L(cx + 0.4, 3.82, cz + 5.4) * UPRIGHT, WALNUT_DARK, Enum.Material.Wood, { Shape = Enum.PartType.Cylinder })
	-- a hanging lamp over the counter
	decor(shop, "Chain", Vector3.new(0.08, 6, 0.08), L(cx, 13, cz), GOLD, Enum.Material.Metal)
	local hood = decor(shop, "Hood", Vector3.new(1.6, 0.6, 1.6), L(cx, 9.8, cz), Color3.fromRGB(40, 60, 46), Enum.Material.Metal)
	light(hood, "SpotLight", { Face = Enum.NormalId.Bottom, Color = WARM, Brightness = 3, Range = 12, Angle = 70, Shadows = true })
	decor(shop, "Bulb", Vector3.new(0.5, 0.5, 0.5), L(cx, 9.4, cz), Color3.fromRGB(255, 230, 190), Enum.Material.Neon, { Shape = Enum.PartType.Ball, CastShadow = false })
	-- tall cabinets either side of the window, with stock on the shelves
	for _, z in ipairs({ -41.2, -20.8 }) do
		part(shop, "Cabinet", Vector3.new(2.4, 10, 5), L(-62.6, 5.2, z), WALNUT_DARK, Enum.Material.Wood)
		decor(shop, "CabinetGlass", Vector3.new(0.08, 8.4, 4.2), L(-61.36, 5.6, z), GLASS, Enum.Material.Glass, { Transparency = 0.75, Reflectance = 0.1 })
		decor(shop, "CabinetCrown", Vector3.new(2.8, 0.5, 5.4), L(-62.6, 10.4, z), GOLD, Enum.Material.Metal)
		for s = 0, 3 do
			local y = 2.2 + s * 2.1
			decor(shop, "Shelf", Vector3.new(1.9, 0.12, 4.4), L(-62.3, y, z), WALNUT, Enum.Material.Wood)
			local stock = ItemModels.build(s % 2 == 0 and "AmmoIron" or "Flashbang", { anchored = true })
			if stock then
				stock.Parent = shop
				pcall(function()
					stock:ScaleTo(s % 2 == 0 and 1.3 or 1.6)
				end)
				stock:PivotTo(L(-62.2, y + 0.06, z + rng:NextNumber(-1.2, 1.2)) * FACE)
			end
		end
	end
	sign(shop, "CURIOS  &  GHOST GEAR", Vector3.new(9, 1, 0.05), L(-63.6, 14.4, cz) * FACE)
	-- a rug in front of the counter
	rug(shop, L(-53.5, 0, cz), 6, 12, Color3.fromRGB(70, 20, 24), Color3.fromRGB(150, 120, 60))
end

local function buildGallery()
	local gallery = K.folder(root, "Gallery")
	rug(gallery, L(48, 0, -14), 8, 52, Color3.fromRGB(30, 26, 40), Color3.fromRGB(70, 20, 30))
	for _, z in ipairs({ -24, 4, 28 }) do
		chandelier(gallery, L(44, WING_CEIL, z), 4, 3.2, 8, 0.75, 30, Color3.fromRGB(220, 200, 255))
	end
	-- the ghosts in vitrines: four along the east wall, the house ghosts along the west wall, facing the room
	for i, def in ipairs(LobbyConfig.GALLERY) do
		if i <= 4 then
			vitrine(gallery, L(57, 0.2, -38 + (i - 1) * 14) * CFrame.Angles(0, math.pi / 2, 0), def)
		else
			vitrine(gallery, L(33, 0.2, -16 + (i - 5) * 15) * CFrame.Angles(0, -math.pi / 2, 0), def)
		end
	end
	-- candelabras between them
	for _, z in ipairs({ -31, -17, -3 }) do
		local base = L(59, 0.2, z)
		decor(gallery, "Candelabra", Vector3.new(5, 0.3, 0.3), base * CFrame.new(0, 2.5, 0) * UPRIGHT, GOLD, Enum.Material.Metal, { Shape = Enum.PartType.Cylinder })
		decor(gallery, "CandelabraFoot", Vector3.new(0.3, 1.4, 1.4), base * CFrame.new(0, 0.15, 0) * UPRIGHT, GOLD, Enum.Material.Metal, { Shape = Enum.PartType.Cylinder })
		decor(gallery, "CandelabraArms", Vector3.new(1.6, 0.2, 0.2), base * CFrame.new(0, 4.9, 0), GOLD, Enum.Material.Metal)
		for k = -1, 1 do
			candle(gallery, base * CFrame.new(k * 0.7, 5, 0), 0.9, true)
		end
		local glow = decor(gallery, "CandleGlow", Vector3.new(0.2, 0.2, 0.2), base * CFrame.new(0, 6.2, 0), FLAME, Enum.Material.Neon, { Transparency = 1 })
		light(glow, "PointLight", { Color = FLAME, Brightness = 0.9, Range = 12, Shadows = false })
	end
	-- sconces on the west wall, between the vitrines
	for _, z in ipairs({ -22, -8.5, 6.5, 22 }) do
		sconce(gallery, L(26.2, 9, z) * CFrame.Angles(0, -math.pi / 2, 0), Color3.fromRGB(220, 200, 255))
	end
	-- the seal: a copy of the ritual circle in the north end, the relics standing around it
	local c = L(45, 0.2, 29)
	decor(gallery, "Circle", Vector3.new(0.08, 10, 10), c * CFrame.new(0, 0.05, 0) * UPRIGHT, Color3.fromRGB(120, 10, 10), Enum.Material.Neon, { Shape = Enum.PartType.Cylinder, Transparency = 0.2 })
	decor(gallery, "CircleIn", Vector3.new(0.09, 9.3, 9.3), c * CFrame.new(0, 0.06, 0) * UPRIGHT, Color3.fromRGB(26, 22, 30), Enum.Material.Marble, { Shape = Enum.PartType.Cylinder })
	for i = 0, 4 do
		local a1 = i / 5 * math.pi * 2
		local a2 = (i + 2) / 5 * math.pi * 2
		local p1 = Vector3.new(math.cos(a1), 0, math.sin(a1)) * 4.5
		local p2 = Vector3.new(math.cos(a2), 0, math.sin(a2)) * 4.5
		local mid = (p1 + p2) / 2
		decor(gallery, "Star", Vector3.new(0.18, 0.05, (p2 - p1).Magnitude), c * CFrame.lookAt(mid + Vector3.new(0, 0.1, 0), p2 + Vector3.new(0, 0.1, 0)), Color3.fromRGB(150, 14, 14), Enum.Material.Neon)
	end
	local relics = LobbyConfig.RELICS
	for i, def in ipairs(relics) do
		local a = (i - 1) / #relics * math.pi * 2 - math.pi / 2
		-- each pedestal's front looks away from the circle
		local spotCF = c * CFrame.new(math.cos(a) * 8, 0, math.sin(a) * 8) * CFrame.Angles(0, -a - math.pi / 2, 0)
		pedestal(gallery, spotCF, def, "relic:" .. def.id)
	end
	-- the book of the rite on a stand in the middle of the circle
	part(gallery, "BookStand", Vector3.new(1.2, 3.2, 1.2), c * CFrame.new(0, 1.6, 0), WALNUT_DARK, Enum.Material.Wood)
	local book = part(gallery, "RiteBook", Vector3.new(2, 0.3, 1.5), c * CFrame.new(0, 3.35, 0) * CFrame.Angles(math.rad(-20), 0, 0), Color3.fromRGB(70, 20, 20), Enum.Material.Leather)
	inspectPrompt(book, "seal", "The seal")
	sign(gallery, "THE SEAL", Vector3.new(5, 1, 0.05), L(45, 11, 43.7))
end

local function buildDepartures(pads)
	local dep = K.folder(root, "Departures")
	local banner = decor(dep, "Banner", Vector3.new(10.4, 1.6, 0.3), L(0, 12.1, 29), WALNUT_DARK, Enum.Material.Wood)
	sign(dep, "CHOOSE YOUR HUNT", Vector3.new(9.6, 1.1, 0.05), L(0, 12.1, 28.8))
	for s = -1, 1, 2 do
		decor(dep, "BannerChain", Vector3.new(0.12, 1.2, 0.12), L(s * 4.8, 13.4, 29), GOLD, Enum.Material.Metal)
	end
	banner.CastShadow = false
	for i, def in ipairs(LobbyConfig.PADS) do
		local x = -18 + (i - 1) * 9
		pads[def.id] = pad(dep, L(x, 0.2, 37), def)
	end
	-- a long low light along the ceiling
	for _, x in ipairs({ -15, 0, 15 }) do
		local lamp = decor(dep, "CeilingLamp", Vector3.new(6, 0.3, 1.2), L(x, DEP_CEIL - 0.3, 28), Color3.fromRGB(190, 210, 255), Enum.Material.Neon, { CastShadow = false })
		light(lamp, "SurfaceLight", { Face = Enum.NormalId.Bottom, Color = Color3.fromRGB(190, 210, 255), Brightness = 1.2, Range = 18, Angle = 120, Shadows = false })
	end
	for _, z in ipairs({ 24, 42 }) do
		sconce(dep, L(-23.8, 8, z) * CFrame.Angles(0, -math.pi / 2, 0), Color3.fromRGB(190, 210, 255))
		sconce(dep, L(23.8, 8, z) * CFrame.Angles(0, math.pi / 2, 0), Color3.fromRGB(190, 210, 255))
	end
	-- the hint on the floor before the pads
	local _, hint = K.textPlate(dep, "Stand on a pad with your team. When it fills up (or the timer runs out) you all go together.",
		Vector3.new(20, 1.6, 0.05), L(0, 0.27, 30.5) * CFrame.Angles(math.rad(-90), math.pi, 0), Color3.fromRGB(20, 26, 36), Color3.fromRGB(210, 220, 240), Enum.Font.GothamMedium, false, true)
	hint.TextWrapped = true
end

local function buildGrounds()
	local out = K.folder(root, "Grounds")
	-- lamp posts along the drive
	for _, z in ipairs({ -60, -90, -120, -150 }) do
		for s = -1, 1, 2 do
			local base = L(s * 9, 0, z)
			part(out, "LampPost", Vector3.new(10, 0.5, 0.5), base * CFrame.new(0, 5, 0) * UPRIGHT, Color3.fromRGB(22, 22, 24), Enum.Material.Metal, { Shape = Enum.PartType.Cylinder })
			local lantern = decor(out, "Lantern", Vector3.new(1, 1.4, 1), base * CFrame.new(0, 10.6, 0), Color3.fromRGB(255, 200, 130), Enum.Material.Neon)
			light(lantern, "PointLight", { Color = Color3.fromRGB(255, 180, 110), Brightness = 1.2, Range = 22, Shadows = false })
		end
	end
	-- the iron fence and gate
	for i = 0, 50 do
		local x = -100 + i * 4
		if math.abs(x) > 7 then
			decor(out, "FencePost", Vector3.new(0.25, 7, 0.25), L(x, 3.5, -175), Color3.fromRGB(18, 18, 20), Enum.Material.Metal)
			decor(out, "Spike", Vector3.new(0.4, 0.8, 0.4), L(x, 7.3, -175) * CFrame.Angles(0, math.rad(45), 0), Color3.fromRGB(18, 18, 20), Enum.Material.Metal)
		end
	end
	for _, y in ipairs({ 1.5, 6 }) do
		decor(out, "FenceRail", Vector3.new(93, 0.25, 0.25), L(-53.5, y, -175), Color3.fromRGB(18, 18, 20), Enum.Material.Metal)
		decor(out, "FenceRail", Vector3.new(93, 0.25, 0.25), L(53.5, y, -175), Color3.fromRGB(18, 18, 20), Enum.Material.Metal)
	end
	for s = -1, 1, 2 do
		part(out, "GatePillar", Vector3.new(2.4, 10, 2.4), L(s * 7.5, 5, -175), STONE, Enum.Material.Slate)
		decor(out, "GateLantern", Vector3.new(1, 1.2, 1), L(s * 7.5, 10.8, -175), Color3.fromRGB(255, 200, 130), Enum.Material.Neon)
	end
	-- dead trees
	for i = 1, 26 do
		local a = rng:NextNumber(0, math.pi * 2)
		local d = rng:NextNumber(85, 170)
		local x, z = math.cos(a) * d, math.sin(a) * d * 0.9
		if math.abs(x) > 14 or z > -40 then
			local h = rng:NextNumber(14, 26)
			local base = L(x, 0, z) * CFrame.Angles(0, rng:NextNumber(0, 6.28), rng:NextNumber(-0.08, 0.08))
			part(out, "Trunk", Vector3.new(h, 1.4, 1.4), base * CFrame.new(0, h / 2, 0) * UPRIGHT, Color3.fromRGB(34, 28, 24), Enum.Material.Wood, { Shape = Enum.PartType.Cylinder })
			for b = 1, 4 do
				local bh = h * rng:NextNumber(0.5, 0.95)
				local len = rng:NextNumber(4, 8)
				decor(out, "Branch", Vector3.new(0.5, 0.5, len), base * CFrame.new(0, bh, 0) * CFrame.Angles(0, b * 1.6, 0) * CFrame.Angles(math.rad(rng:NextNumber(25, 55)), 0, 0) * CFrame.new(0, 0, -len / 2),
					Color3.fromRGB(34, 28, 24), Enum.Material.Wood)
			end
		end
	end
	-- gravestones by the east lawn (the family plot)
	for i = 0, 5 do
		local x, z = 95 + (i % 3) * 7, -20 + math.floor(i / 3) * 8
		part(out, "Headstone", Vector3.new(2.6, 3.4, 0.6), L(x, 1.7, z) * CFrame.Angles(0, 0, rng:NextNumber(-0.1, 0.1)), Color3.fromRGB(110, 110, 106), Enum.Material.Slate)
	end
end

function Lobby.build()
	local old = Workspace:FindFirstChild("Lobby")
	if old then
		old:Destroy()
	end
	root = Instance.new("Folder")
	root.Name = "Lobby"
	fin = K.folder(root, "Finish")
	local pads = {}
	local steps = {
		{ "shell", buildShell }, { "finishes", buildFinishes }, { "stairs", buildStairs }, { "hall", buildHall },
		{ "armory", buildArmory }, { "shop", buildShop }, { "gallery", buildGallery }, { "departures", function() buildDepartures(pads) end },
		{ "grounds", buildGrounds },
	}
	for _, step in ipairs(steps) do
		local ok, err = pcall(step[2])
		if not ok then
			warn("[Blackwood] lobby " .. step[1] .. ": " .. tostring(err))
		end
	end
	-- finishing layers never block anyone
	for _, p in ipairs(fin:GetDescendants()) do
		if p:IsA("BasePart") then
			p.CanCollide = false
			p.CanTouch = false
			p.CastShadow = p.Name == "Drape" or p.Name == "Valance"
		end
	end
	root.Parent = Workspace
	-- spawn points just inside the front doors, facing the arch
	local spawns = {}
	for i = 0, 7 do
		local x = -7.5 + (i % 4) * 5
		local z = -36 + math.floor(i / 4) * 5
		table.insert(spawns, L(x, 3.4, z) * CFrame.Angles(0, math.pi, 0))
	end
	return { folder = root, spawns = spawns, pads = pads }
end

return Lobby
