-- ServerScriptService > Server > Services > CaptiveService
-- The people tied to chairs in the dark (ClueConfig.CAPTIVES, at map spots tagged "CaptiveSpot"
-- with attribute Captive = their name). They struggle and cry out through their gags.
-- Hold E to untie one: they thank you, then run for the team's van and climb in.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")
local PathfindingService = game:GetService("PathfindingService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Modules = ReplicatedStorage:WaitForChild("Modules")
local GameConfig = require(Modules:WaitForChild("GameConfig"))
local ClueConfig = require(Modules:WaitForChild("ClueConfig"))
local SoundConfig = require(Modules:WaitForChild("SoundConfig"))
local PropLibrary = require(Modules:WaitForChild("PropLibrary"))

local CaptiveService = {}

local services = nil
local folder = nil
local captives = {}
local rng = Random.new()

local ROPE = Color3.fromRGB(120, 96, 60)
local ANIMS = GameConfig.CAPTIVE_ANIMS -- (shared so the client can preload them)

-- Bodies -----------------------------------------------------------------------------------------------

local function r15Body(info)
	local desc = Instance.new("HumanoidDescription")
	desc.HeadColor = info.skin
	desc.LeftArmColor = info.skin
	desc.RightArmColor = info.skin
	desc.TorsoColor = info.shirt
	desc.LeftLegColor = info.pants
	desc.RightLegColor = info.pants
	local ok, model = pcall(function()
		return Players:CreateHumanoidModelFromDescription(desc, Enum.HumanoidRigType.R15)
	end)
	if ok and model then
		-- sleeves: colour the upper arms like the shirt
		for _, name in ipairs({ "LeftUpperArm", "RightUpperArm" }) do
			local p = model:FindFirstChild(name)
			if p then
				p.Color = info.shirt
			end
		end
		return model, "R15"
	end
	return nil
end

local function joint(name, p0, p1, c0, c1, parent)
	local m = Instance.new("Motor6D")
	m.Name = name
	m.Part0 = p0
	m.Part1 = p1
	m.C0 = c0
	m.C1 = c1
	m.Parent = parent
	return m
end

-- A classic blocky body, if the R15 body can't be loaded.
local function r6Body(info)
	local model = Instance.new("Model")
	local function block(name, size, color)
		local p = Instance.new("Part")
		p.Name = name
		p.Size = size
		p.Color = color
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		p.Parent = model
		return p
	end
	local root = block("HumanoidRootPart", Vector3.new(2, 2, 1), info.shirt)
	root.Transparency = 1
	local torso = block("Torso", Vector3.new(2, 2, 1), info.shirt)
	local head = block("Head", Vector3.new(2, 1, 1), info.skin)
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Head
	mesh.Scale = Vector3.new(1.25, 1.25, 1.25)
	mesh.Parent = head
	local la = block("Left Arm", Vector3.new(1, 2, 1), info.skin)
	local ra = block("Right Arm", Vector3.new(1, 2, 1), info.skin)
	local ll = block("Left Leg", Vector3.new(1, 2, 1), info.pants)
	local rl = block("Right Leg", Vector3.new(1, 2, 1), info.pants)
	joint("RootJoint", root, torso, CFrame.new(0, 0, 0, -1, 0, 0, 0, 0, 1, 0, 1, 0), CFrame.new(0, 0, 0, -1, 0, 0, 0, 0, 1, 0, 1, 0), root)
	joint("Neck", torso, head, CFrame.new(0, 1, 0, -1, 0, 0, 0, 0, 1, 0, 1, 0), CFrame.new(0, -0.5, 0, -1, 0, 0, 0, 0, 1, 0, 1, 0), torso)
	joint("Left Shoulder", torso, la, CFrame.new(-1, 0.5, 0, 0, 0, -1, 0, 1, 0, 1, 0, 0), CFrame.new(0.5, 0.5, 0, 0, 0, -1, 0, 1, 0, 1, 0, 0), torso)
	joint("Right Shoulder", torso, ra, CFrame.new(1, 0.5, 0, 0, 0, 1, 0, 1, 0, -1, 0, 0), CFrame.new(-0.5, 0.5, 0, 0, 0, 1, 0, 1, 0, -1, 0, 0), torso)
	joint("Left Hip", torso, ll, CFrame.new(-1, -1, 0, 0, 0, -1, 0, 1, 0, 1, 0, 0), CFrame.new(-0.5, 1, 0, 0, 0, -1, 0, 1, 0, 1, 0, 0), torso)
	joint("Right Hip", torso, rl, CFrame.new(1, -1, 0, 0, 0, 1, 0, 1, 0, -1, 0, 0), CFrame.new(0.5, 1, 0, 0, 0, 1, 0, 1, 0, -1, 0, 0), torso)
	local humanoid = Instance.new("Humanoid")
	humanoid.RigType = Enum.HumanoidRigType.R6
	local animator = Instance.new("Animator")
	animator.Parent = humanoid
	humanoid.Parent = model
	model.PrimaryPart = root
	return model, "R6"
end

local POSE_R15 = {
	LeftHip = CFrame.Angles(math.rad(88), 0, math.rad(-4)),
	RightHip = CFrame.Angles(math.rad(88), 0, math.rad(4)),
	LeftKnee = CFrame.Angles(math.rad(-88), 0, 0),
	RightKnee = CFrame.Angles(math.rad(-88), 0, 0),
	LeftShoulder = CFrame.Angles(math.rad(-30), 0, math.rad(-18)),
	RightShoulder = CFrame.Angles(math.rad(-30), 0, math.rad(18)),
	LeftElbow = CFrame.Angles(math.rad(-40), 0, 0),
	RightElbow = CFrame.Angles(math.rad(-40), 0, 0),
	Neck = CFrame.Angles(math.rad(-22), 0, 0),
}
local POSE_R6 = {
	["Left Hip"] = CFrame.Angles(0, 0, math.rad(88)),
	["Right Hip"] = CFrame.Angles(0, 0, math.rad(-88)),
	["Left Shoulder"] = CFrame.Angles(0, 0, math.rad(-30)),
	["Right Shoulder"] = CFrame.Angles(0, 0, math.rad(30)),
	Neck = CFrame.Angles(math.rad(-20), 0, 0),
}

local function pose(c, on)
	local poseTable = c.rig == "R15" and POSE_R15 or POSE_R6
	for _, m in ipairs(c.model:GetDescendants()) do
		if m:IsA("Motor6D") and poseTable[m.Name] then
			if not c.baseC0[m] then
				c.baseC0[m] = m.C0
			end
			m.C0 = on and (c.baseC0[m] * poseTable[m.Name]) or c.baseC0[m]
		end
	end
end

local function decor(parent, name, size, cf, color, material, shape)
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material or Enum.Material.Fabric
	if shape then
		p.Shape = shape
	end
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Parent = parent
	return p
end

-- Captives ---------------------------------------------------------------------------------------------

local function despawn(c)
	c.gone = true
	if c.model then
		c.model:Destroy()
	end
	if c.extras then
		c.extras:Destroy()
	end
end

local function struggle(c)
	while not c.gone and not c.freed do
		task.wait(rng:NextNumber(5, 12))
		if c.gone or c.freed then
			break
		end
		local head = c.model and c.model:FindFirstChild("Head")
		if head then
			SoundConfig.play("MuffledCry", head, 0.08)
			services.RoundService.notifyNear(head.Position, 26, "subtitle", "", "(muffled screaming)", 2.5)
			-- the head jerks side to side
			local neck = c.model:FindFirstChild("Neck", true)
			if neck and c.baseC0[neck] then
				local base = c.baseC0[neck] * (c.rig == "R15" and POSE_R15.Neck or POSE_R6.Neck)
				for i = 1, 4 do
					neck.C0 = base * CFrame.Angles(0, (i % 2 == 0 and 1 or -1) * 0.35, 0)
					task.wait(0.18)
				end
				neck.C0 = base
			end
		end
	end
end

local function walkToVan(c)
	local model = c.model
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	local root = model:FindFirstChild("HumanoidRootPart")
	if not humanoid or not root then
		despawn(c)
		services.RoundService.captiveFreed(c.info.name)
		return
	end
	local animator = humanoid:FindFirstChildOfClass("Animator") or Instance.new("Animator", humanoid)
	local track
	pcall(function()
		local anim = Instance.new("Animation")
		anim.AnimationId = ANIMS[c.rig].run
		track = animator:LoadAnimation(anim)
		track.Looped = true
		track:Play()
	end)
	humanoid.WalkSpeed = 15
	local goal = services.MapService.getVanPoint()
	local started = os.clock()
	while not c.gone and os.clock() - started < 120 do
		local path = PathfindingService:CreatePath({ AgentRadius = 1.5, AgentHeight = 5, AgentCanJump = true, WaypointSpacing = 4 })
		local ok = pcall(function()
			path:ComputeAsync(root.Position, goal)
		end)
		if not ok or path.Status ~= Enum.PathStatus.Success then
			break
		end
		local stuck = false
		for _, wp in ipairs(path:GetWaypoints()) do
			if c.gone then
				return
			end
			local door = services.HouseService.doorNear(root.Position, 6)
			if door and math.abs(services.HouseService.getDoorAngle(door)) < 30 then
				services.HouseService.moveDoor(door, 95, 0.4)
			end
			if wp.Action == Enum.PathWaypointAction.Jump then
				humanoid.Jump = true
			end
			humanoid:MoveTo(wp.Position)
			local reached = false
			local conn = humanoid.MoveToFinished:Connect(function(r)
				reached = r
			end)
			local t0 = os.clock()
			while not reached and os.clock() - t0 < 3 and not c.gone do
				task.wait(0.1)
			end
			conn:Disconnect()
			if not reached then
				root.CFrame = CFrame.new(wp.Position + Vector3.new(0, 3, 0)) * root.CFrame.Rotation
			end
		end
		if (root.Position - goal).Magnitude < 14 then
			break
		end
		if stuck then
			break
		end
	end
	if c.gone then
		return
	end
	-- into the van
	if track then
		track:Stop()
	end
	for _, p in ipairs(model:GetDescendants()) do
		if p:IsA("BasePart") then
			TweenService:Create(p, TweenInfo.new(1.2), { Transparency = 1 }):Play()
		elseif p:IsA("Decal") then
			TweenService:Create(p, TweenInfo.new(1.2), { Transparency = 1 }):Play()
		end
	end
	task.wait(1.3)
	despawn(c)
	services.RoundService.captiveFreed(c.info.name)
end

local function free(c, player)
	if c.freed then
		return
	end
	c.freed = true
	services.RoundService.stat(player, "Freed")
	local head = c.model:FindFirstChild("Head")
	SoundConfig.play("Untie", c.model.PrimaryPart)
	if c.extras then
		c.extras:Destroy()
		c.extras = nil
	end
	pose(c, false)
	local root = c.model.PrimaryPart
	root.Anchored = false
	root.CFrame = c.spot.CFrame * CFrame.new(0, 3.2, -2.2) * CFrame.Angles(0, math.pi, 0)
	for _, p in ipairs(c.model:GetDescendants()) do
		if p:IsA("BasePart") then
			p.Anchored = false
		end
	end
	if head then
		services.RoundService.notifyNear(head.Position, 40, "subtitle", c.info.name, c.info.freed, 7)
	end
	services.RoundService.notify(player, "toast", "You untied " .. c.info.name .. ". They're running for the van.")
	-- untying makes noise
	for _, g in ipairs(services.GhostService.getGhosts()) do
		if g.def.violent and g.state == "roam" and (g.pos - root.Position).Magnitude < 90 then
			g.nextAppear = math.min(g.nextAppear, os.clock() + 4)
		end
	end
	task.wait(2.5)
	if not c.gone then
		walkToVan(c)
	end
end

local function spawnCaptive(info, spot)
	local c = { info = info, spot = spot, baseC0 = {}, freed = false, gone = false }
	local model, rig = r15Body(info)
	if not model then
		model, rig = r6Body(info)
	end
	c.model = model
	c.rig = rig
	model.Name = info.name
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
		humanoid.MaxHealth = 1e6
		humanoid.Health = 1e6
		humanoid.BreakJointsOnDeath = false
	end
	for _, p in ipairs(model:GetDescendants()) do
		if p:IsA("BasePart") then
			p.Anchored = true
		end
	end
	model.PrimaryPart = model:FindFirstChild("HumanoidRootPart")
	local seat = spot.CFrame * CFrame.new(0, 0, 0)
	local chair = PropLibrary.place("Chair", seat, nil)
	c.extras = Instance.new("Model")
	c.extras.Name = info.name .. "_Bonds"
	if chair then
		chair.Parent = c.extras
	end
	pose(c, true)
	local hipHeight = rig == "R15" and 2.95 or 3.0
	model:PivotTo(seat * CFrame.new(0, hipHeight, 0.15))
	-- ropes around the chest and the chair, a gag, blood on the floor
	local root = model.PrimaryPart
	for i = 0, 2 do
		decor(c.extras, "Rope", Vector3.new(0.22, 2.3, 1.6), root.CFrame * CFrame.new(0, 0.9 - i * 0.45, 0.25) * CFrame.Angles(0, 0, math.pi / 2), ROPE, Enum.Material.Fabric, Enum.PartType.Cylinder)
	end
	decor(c.extras, "AnkleRope", Vector3.new(0.2, 1.9, 1.9), seat * CFrame.new(0, 0.7, -1.4) * CFrame.Angles(0, 0, math.pi / 2), ROPE, Enum.Material.Fabric, Enum.PartType.Cylinder)
	local head = model:FindFirstChild("Head")
	if head then
		local gag = decor(c.extras, "Gag", Vector3.new(head.Size.X * 1.08, 0.28, head.Size.Z * 1.08), head.CFrame * CFrame.new(0, -0.12, 0), Color3.fromRGB(190, 186, 170), Enum.Material.Fabric)
		local weld = Instance.new("WeldConstraint")
		weld.Part0 = head
		weld.Part1 = gag
		weld.Parent = gag
		gag.Anchored = false
		gag.Massless = true
	end
	local blood = decor(c.extras, "Blood", Vector3.new(0.05, 2.6, 2.2), seat * CFrame.new(0.6, 0.03, -0.8) * CFrame.Angles(0, rng:NextNumber(0, 6), math.pi / 2),
		Color3.fromRGB(64, 6, 6), Enum.Material.SmoothPlastic, Enum.PartType.Cylinder)
	blood.CastShadow = false
	c.extras.Parent = folder
	model.Parent = folder
	local prompt = Instance.new("ProximityPrompt")
	prompt.ObjectText = info.name
	prompt.ActionText = "Untie"
	prompt.HoldDuration = 4
	prompt.MaxActivationDistance = 7
	prompt.RequiresLineOfSight = false
	prompt.Parent = root
	prompt.Triggered:Connect(function(player)
		prompt:Destroy()
		task.spawn(free, c, player)
	end)
	table.insert(captives, c)
	task.spawn(struggle, c)
	return c
end

function CaptiveService.reset()
	for _, c in ipairs(captives) do
		despawn(c)
	end
	captives = {}
	folder:ClearAllChildren()
	local spots = {}
	for _, spot in ipairs(CollectionService:GetTagged("CaptiveSpot")) do
		spots[spot:GetAttribute("Captive") or ""] = spot
	end
	local loose = CollectionService:GetTagged("CaptiveSpot")
	for i, info in ipairs(ClueConfig.CAPTIVES) do
		local spot = spots[info.name] or loose[i]
		if spot then
			local ok, err = pcall(spawnCaptive, info, spot)
			if not ok then
				warn("[Blackwood] captive " .. info.name .. ": " .. tostring(err))
			end
		end
	end
end

function CaptiveService.devFreeAll(player)
	for _, c in ipairs(captives) do
		if not c.freed then
			task.spawn(free, c, player)
		end
	end
end

function CaptiveService.init(allServices)
	services = allServices
	folder = Workspace:FindFirstChild("Captives")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "Captives"
		folder.Parent = Workspace
	end
end

return CaptiveService
