-- StarterPlayer > StarterPlayerScripts > Client > Controllers > UVController
-- What the UV beam shows, on your screen only.
--   "UVOnly"  things the ghost left behind (glowing footprints, handprints, the safe code written on a
--             wall). The server keeps them invisible; while your flashlight is on and set to UV, the ones
--             inside your beam (and not behind a wall) fade in.
--   "UVGlow"  clues and seal ingredients. Your UV beam makes them glow through the dark.
-- Range and width: GameConfig.UV_REVEAL.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local CollectionService = game:GetService("CollectionService")
local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage:WaitForChild("Modules"):WaitForChild("GameConfig"))

local player = Players.LocalPlayer

local UVController = {}

local controllers = nil
local INK = Color3.fromRGB(180, 110, 255)
local GLOW_RANGE_MULT = 1.25      -- clues glow from a little further away than prints appear
local MAX_GLOWS = 12              -- Roblox draws at most 31 highlights at once
local LOS_EVERY = 0.2             -- seconds between line-of-sight checks for each print

local entries = {}                -- UVOnly instance -> { parts, labels, k, shown, los, losAt }
local glows = {}                  -- UVGlow part -> { k, highlight, los, losAt }
local params = RaycastParams.new()
params.FilterType = Enum.RaycastFilterType.Exclude
params.IgnoreWater = true

-- Collecting what to fade -----------------------------------------------------------------------------------

-- The invisible plate that carries writing stays invisible; only the ink shows. The server marks it
-- (UVPlate), and its SurfaceGui can also arrive a moment after the plate itself.
local function isPlate(inst)
	return inst:GetAttribute("UVPlate") == true or inst:FindFirstChildWhichIsA("SurfaceGui") ~= nil
end

local function dropPart(e, inst)
	for i = #e.parts, 1, -1 do
		if e.parts[i] == inst then
			table.remove(e.parts, i)
		end
	end
	inst.Transparency = 1
end

local function addPiece(e, inst)
	if inst:IsA("BasePart") then
		if isPlate(inst) then
			inst.Transparency = 1
		else
			table.insert(e.parts, inst)
			inst.Transparency = 1
		end
	elseif inst:IsA("SurfaceGui") then
		local plate = inst.Parent
		if plate and plate:IsA("BasePart") then
			dropPart(e, plate)
		end
	elseif inst:IsA("TextLabel") then
		table.insert(e.labels, inst)
		inst.TextTransparency = 1
	end
end

local function track(inst)
	if entries[inst] then
		return
	end
	local e = { parts = {}, labels = {}, k = 0, shown = 0, los = false, losAt = 0, conn = nil }
	addPiece(e, inst)
	for _, d in ipairs(inst:GetDescendants()) do
		addPiece(e, d)
	end
	e.conn = inst.DescendantAdded:Connect(function(d)
		addPiece(e, d)
	end)
	entries[inst] = e
end

local function untrack(inst)
	local e = entries[inst]
	if e then
		if e.conn then
			e.conn:Disconnect()
		end
		entries[inst] = nil
	end
end

local function trackGlow(inst)
	if inst:IsA("BasePart") and not glows[inst] then
		glows[inst] = { k = 0, highlight = nil, los = false, losAt = 0 }
	end
end

local function untrackGlow(inst)
	local g = glows[inst]
	if g then
		if g.highlight then
			g.highlight:Destroy()
		end
		glows[inst] = nil
	end
end

-- The beam ----------------------------------------------------------------------------------------------------

local function beamActive()
	if player:GetAttribute("InMatch") ~= true then
		return false
	end
	local c = player.Character
	local h = c and c:FindFirstChildOfClass("Humanoid")
	if not h or h.Health <= 0 or c:GetAttribute("Flashlight") ~= true then
		return false
	end
	if (player:GetAttribute("Battery") or 0) <= 0 then
		return false
	end
	local items = controllers and controllers.ItemController
	local mode = (items and items.lightMode and items.lightMode()) or c:GetAttribute("LightMode")
	return mode == "UV"
end

local function positionOf(inst)
	if inst:IsA("BasePart") then
		return inst.Position
	elseif inst:IsA("Model") then
		local ok, pivot = pcall(function()
			return inst:GetPivot()
		end)
		return ok and pivot.Position or nil
	end
	return nil
end

-- How strongly the beam lights a point (0..1): range and angle falloff.
local function strength(origin, look, position, range, angle)
	local d = position - origin
	local dist = d.Magnitude
	if dist > range or dist < 0.01 then
		return 0
	end
	local cos = d.Unit:Dot(look)
	local a = math.deg(math.acos(math.clamp(cos, -1, 1)))
	if a > angle then
		return 0
	end
	local r = dist / range
	local edge = a / angle
	return math.clamp((1 - r * r * 0.6) * (1 - edge * edge * 0.7), 0, 1)
end

local function clearView(origin, position, own)
	local d = position - origin
	local dist = d.Magnitude
	if dist < 1 then
		return true
	end
	local hit = Workspace:Raycast(origin, d.Unit * (dist - 0.7), params)
	if not hit then
		return true
	end
	local inst = hit.Instance
	if own and inst:IsDescendantOf(own) then
		return true
	end
	-- glass, invisible room volumes and the like don't block the light
	return inst.Transparency > 0.6 or not inst.CanCollide
end

local function apply(e)
	local k = e.k
	for _, p in ipairs(e.parts) do
		p.Transparency = 1 - k * 0.92
	end
	for _, l in ipairs(e.labels) do
		l.TextTransparency = 1 - k
	end
	e.shown = k
end

local function update(dt)
	local camera = Workspace.CurrentCamera
	if not camera then
		return
	end
	local active = beamActive()
	local origin = camera.CFrame.Position
	local look = camera.CFrame.LookVector
	local now = os.clock()
	local range, angle = GameConfig.UV_REVEAL.RANGE, GameConfig.UV_REVEAL.ANGLE
	if active then
		local c = player.Character
		params.FilterDescendantsInstances = c and { c, camera } or { camera }
	end

	-- prints and writing
	for inst, e in pairs(entries) do
		local target = 0
		if active then
			local position = positionOf(inst)
			local s = position and strength(origin, look, position, range, angle) or 0
			if s > 0 then
				if now >= e.losAt then
					e.losAt = now + LOS_EVERY
					e.los = clearView(origin, position, inst)
				end
				if e.los then
					target = s
				end
			end
		end
		local rate = target > e.k and 7 or 2.5
		e.k = e.k + (target - e.k) * math.min(1, dt * rate)
		if e.k < 0.01 and target == 0 then
			e.k = 0
		end
		if math.abs(e.k - e.shown) > 0.015 or (e.k == 0 and e.shown ~= 0) then
			apply(e)
		end
	end

	-- clues and ingredients glow (the nearest few)
	local lit = {}
	for part, g in pairs(glows) do
		if not part.Parent then
			untrackGlow(part)
		else
			local target = 0
			if active then
				local s = strength(origin, look, part.Position, range * GLOW_RANGE_MULT, angle * 1.2)
				if s > 0 then
					if now >= g.losAt then
						g.losAt = now + LOS_EVERY
						g.los = clearView(origin, part.Position, part.Parent)
					end
					if g.los then
						target = math.max(0.35, s)
						table.insert(lit, { part = part, d = (part.Position - origin).Magnitude })
					end
				end
			end
			g.target = target
		end
	end
	table.sort(lit, function(a, b)
		return a.d < b.d
	end)
	local allowed = {}
	for i = 1, math.min(#lit, MAX_GLOWS) do
		allowed[lit[i].part] = true
	end
	for part, g in pairs(glows) do
		local target = allowed[part] and g.target or 0
		local rate = target > g.k and 6 or 3
		g.k = g.k + (target - g.k) * math.min(1, dt * rate)
		if g.k > 0.02 then
			if not g.highlight then
				local hl = Instance.new("Highlight")
				hl.Name = "UVGlow"
				hl.FillColor = INK
				hl.OutlineColor = Color3.fromRGB(225, 190, 255)
				hl.DepthMode = Enum.HighlightDepthMode.Occluded
				hl.Adornee = part
				hl.Parent = part
				g.highlight = hl
			end
			g.highlight.FillTransparency = 1 - g.k * 0.55
			g.highlight.OutlineTransparency = 1 - g.k * 0.9
		elseif g.highlight then
			g.highlight:Destroy()
			g.highlight = nil
			g.k = 0
		end
	end
end

-- Lifecycle ----------------------------------------------------------------------------------------------------

function UVController.init(all)
	controllers = all
end

function UVController.start()
	for _, inst in ipairs(CollectionService:GetTagged("UVOnly")) do
		track(inst)
	end
	CollectionService:GetInstanceAddedSignal("UVOnly"):Connect(track)
	CollectionService:GetInstanceRemovedSignal("UVOnly"):Connect(untrack)
	for _, inst in ipairs(CollectionService:GetTagged("UVGlow")) do
		trackGlow(inst)
	end
	CollectionService:GetInstanceAddedSignal("UVGlow"):Connect(trackGlow)
	CollectionService:GetInstanceRemovedSignal("UVGlow"):Connect(untrackGlow)
	RunService.RenderStepped:Connect(function(dt)
		local ok, err = pcall(update, dt)
		if not ok then
			warn("[Blackwood] uv: " .. tostring(err))
		end
	end)
end

return UVController
