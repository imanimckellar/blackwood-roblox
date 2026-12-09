-- StarterPlayer > StarterPlayerScripts > Client > Controllers > GhostController
-- The ghosts as YOU see and hear them. The server only moves an invisible root for each ghost
-- (Workspace > Ghosts) and says who can see it (attribute Visible = "none" / "all" / a UserId).
-- Here every ghost gets a body (GhostRig) that glides after that root, fades in and out,
-- flickers while hunting and is animated joint by joint: the Mother's head lolls to one side
-- and turns to follow you, she reaches for you when she runs; the Hollow Man takes long slow
-- strides; the Girl skips and peeks around corners.
--
-- Also here: what you hear (her humming when she's close, the hunt, your heartbeat), your
-- breath fogging when one is near, the jumpscare when she gets you, things you see when your
-- sanity is low, and the haunted props (TVs, rocking chairs, swings, the merry-go-round).
-- Looking straight at a ghost that's watching you tells the server (GhostSeen) so it vanishes.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Modules = ReplicatedStorage:WaitForChild("Modules")
local GameConfig = require(Modules:WaitForChild("GameConfig"))
local GhostConfig = require(Modules:WaitForChild("GhostConfig"))
local GhostRig = require(Modules:WaitForChild("GhostRig"))
local SoundConfig = require(Modules:WaitForChild("SoundConfig"))
local Remotes = require(Modules:WaitForChild("Remotes"))

local player = Players.LocalPlayer
local myId = tostring(player.UserId)

local GhostController = {}

local controllers = nil
local seenRemote = nil
local bodies = nil              -- local folder with the visible bodies
local entries = {}              -- server model -> entry
local byId = {}                 -- ghost id -> entry
local props = {}                -- haunted prop model -> animation
local scare = nil               -- the jumpscare in progress
local fakes = {}                -- hallucinations
local heartbeat = nil
local breath = nil
local nextBreath = 0
local nextHallucination = os.clock() + 40
local losParams = RaycastParams.new()
losParams.FilterType = Enum.RaycastFilterType.Exclude
local rng = Random.new()

local function hud()
	return controllers and controllers.HUDController
end

local function now()
	return os.clock()
end

local function flat(v)
	local f = Vector3.new(v.X, 0, v.Z)
	if f.Magnitude < 1e-3 then
		return Vector3.new(0, 0, -1)
	end
	return f.Unit
end

local function myRoot()
	local c = player.Character
	return c and c:FindFirstChild("HumanoidRootPart")
end

local function headHeight(kind)
	for _, piece in ipairs(GhostRig.PIECES[kind] or GhostRig.PIECES.woman) do
		if piece.name == "Head" then
			return piece.center.Y
		end
	end
	return 5.5
end

-- A one-off sound somewhere in the world (nothing happens if its slot has no id yet).
local function soundAt(name, position, jitter)
	if typeof(position) ~= "Vector3" then
		return SoundConfig.play(name, nil, jitter)
	end
	local a = Instance.new("Attachment")
	a.WorldPosition = position
	a.Parent = Workspace.Terrain
	local s = SoundConfig.play(name, a, jitter)
	task.delay(s and 30 or 0, function()
		a:Destroy()
	end)
	return s
end

local function mist(position, color, count, size)
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Transparency = 1
	p.Size = Vector3.new(2, 5, 2)
	p.CFrame = CFrame.new(position + Vector3.new(0, 2.5, 0))
	p.Parent = bodies
	local e = Instance.new("ParticleEmitter")
	e.Rate = 0
	e.Lifetime = NumberRange.new(0.8, 1.6)
	e.Speed = NumberRange.new(1, 4)
	e.SpreadAngle = Vector2.new(180, 180)
	e.Drag = 3
	e.Color = ColorSequence.new(color or Color3.fromRGB(190, 200, 210))
	e.LightEmission = 0.1
	e.LightInfluence = 0.6
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, (size or 1.4) * 0.5), NumberSequenceKeypoint.new(1, (size or 1.4) * 1.6) })
	e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.55), NumberSequenceKeypoint.new(1, 1) })
	e.Shape = Enum.ParticleEmitterShape.Box
	e.Parent = p
	e:Emit(count or 24)
	task.delay(2.5, function()
		p:Destroy()
	end)
end

-- Bodies ---------------------------------------------------------------------------------------------------

local function collectParts(body)
	local list = {}
	for _, d in ipairs(body:GetDescendants()) do
		if d:IsA("BasePart") and d.Name ~= "Root" then
			table.insert(list, { part = d, alpha = d:GetAttribute("Alpha") or 0 })
			d.Transparency = 1
		elseif d:IsA("Decal") or d:IsA("Texture") then
			table.insert(list, { part = d, alpha = d:GetAttribute("Alpha") or 0 })
			d.Transparency = 1
		end
	end
	return list
end

local function setAlpha(list, vis)
	for _, item in ipairs(list) do
		local a = item.alpha
		item.part.Transparency = a + (1 - a) * (1 - vis)
	end
end

local function trail(body, kind)
	-- a cold mist that hangs about her hem (the Hollow Man trails darkness)
	local root = body:FindFirstChild("Root")
	if not root then
		return nil
	end
	local a = Instance.new("Attachment")
	a.Name = "Hem"
	a.Position = Vector3.new(0, 0.4, 0)
	a.Parent = root
	local e = Instance.new("ParticleEmitter")
	e.Rate = 0
	e.Lifetime = NumberRange.new(1.2, 2)
	e.Speed = NumberRange.new(0.2, 0.8)
	e.SpreadAngle = Vector2.new(180, 20)
	e.Drag = 1
	e.Color = ColorSequence.new(kind == "shade" and Color3.fromRGB(8, 8, 10) or Color3.fromRGB(180, 190, 200))
	e.LightEmission = 0
	e.LightInfluence = kind == "shade" and 0 or 0.7
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.8), NumberSequenceKeypoint.new(1, 2.4) })
	e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, kind == "shade" and 0.45 or 0.75), NumberSequenceKeypoint.new(1, 1) })
	e.Parent = a
	return e
end

local function addGhost(model)
	if entries[model] or not model:IsA("Model") then
		return
	end
	local root = model:WaitForChild("Root", 10)
	if not root or entries[model] then
		return
	end
	local kind = model:GetAttribute("Kind") or "woman"
	local look = model:GetAttribute("Look")
	local body, motors = GhostRig.build(kind, look ~= "" and look or nil)
	body.Name = model.Name
	local lookFx = {}
	for _, d in ipairs(body:GetDescendants()) do
		if d:IsA("ParticleEmitter") and d:GetAttribute("BaseRate") then
			table.insert(lookFx, d)
		end
	end
	local parts = collectParts(body)
	body:PivotTo(root.CFrame)
	body.Parent = bodies
	local torso = body:FindFirstChild("Torso")
	local voice = Instance.new("Attachment")
	voice.Name = "Voice"
	voice.Position = Vector3.new(0, headHeight(kind), 0)
	voice.Parent = body.PrimaryPart
	local entry = {
		model = model,
		root = root,
		body = body,
		bodyRoot = body.PrimaryPart,
		motors = motors,
		parts = parts,
		glow = torso and torso:FindFirstChild("Glow"),
		glowBase = torso and torso:FindFirstChild("Glow") and torso.Glow.Brightness or 0.5,
		hem = trail(body, kind),
		lookFx = lookFx,
		kind = kind,
		look = look,
		id = model:GetAttribute("GhostId") or model.Name,
		def = GhostConfig.get(model:GetAttribute("GhostId") or model.Name),
		cf = root.CFrame,
		vis = 0,
		shownVis = -1,
		speed = 0,
		t = rng:NextNumber(0, 10),
		cycle = 0,
		teleport = model:GetAttribute("Teleport") or 0,
		voice = voice,
		flick = 1,
		nextFlick = 0,
		twitch = CFrame.identity,
		nextTwitch = 0,
		headYaw = 0,
		hit = 0,
		nextNoise = now() + rng:NextNumber(4, 10),
		lastSeenSent = 0,
		height = (GhostRig.PIECES[kind] or GhostRig.PIECES.woman).height,
		headY = headHeight(kind),
	}
	local presence = SoundConfig.make(model:GetAttribute("Presence") or "", voice)
	if presence then
		presence.Looped = true
		presence.Volume = 0
		entry.presence = presence
		entry.presenceVolume = SoundConfig.SOUNDS[presence.Name] and SoundConfig.SOUNDS[presence.Name].volume or 0.7
		presence:Play()
	end
	local huntLoop = SoundConfig.make("HuntLoop", voice)
	if huntLoop then
		huntLoop.Looped = true
		entry.huntLoop = huntLoop
	end
	entries[model] = entry
	byId[entry.id] = entry
	model.AncestryChanged:Connect(function(_, parent)
		if not parent and entries[model] then
			entries[model] = nil
			if byId[entry.id] == entry then
				byId[entry.id] = nil
			end
			body:Destroy()
		end
	end)
end

local function watchFolder(folder)
	for _, m in ipairs(folder:GetChildren()) do
		task.spawn(addGhost, m)
	end
	folder.ChildAdded:Connect(function(m)
		task.spawn(addGhost, m)
	end)
end

-- Animation (Motor6D.Transform, model-space axes: X right, Y up, -Z forward) ---------------------------------------------

local function A(x, y, z)
	return CFrame.Angles(x or 0, y or 0, z or 0)
end

local function setMotor(motors, name, cf)
	local m = motors[name]
	if m then
		m.Transform = cf
	end
end

local function pose(e, dt, state, action, camPos)
	local m = e.motors
	e.t = e.t + dt
	local t = e.t
	local speed = e.speed
	local moving = speed > 1.2
	e.cycle = e.cycle + dt * (moving and (2.2 + speed * 0.55) or 0)
	local c = e.cycle
	-- the head turns to follow you while she watches
	local wantYaw = 0
	if camPos and (state == "watch" or state == "behind" or state == "manifest" or action == "chase") then
		local d = e.cf:PointToObjectSpace(camPos)
		wantYaw = math.clamp(math.atan2(-d.X, -d.Z), -1.1, 1.1)
	end
	e.headYaw = e.headYaw + (wantYaw - e.headYaw) * math.min(1, dt * (state == "watch" and 1.2 or 4))
	-- every so often the head jerks
	if now() >= e.nextTwitch then
		e.nextTwitch = now() + (action == "chase" and rng:NextNumber(0.12, 0.45) or rng:NextNumber(1.5, 5))
		local s = action == "chase" and 0.5 or 0.18
		e.twitch = A(rng:NextNumber(-s, s) * 0.5, rng:NextNumber(-s, s), rng:NextNumber(-s, s))
	end
	e.twitchNow = (e.twitchNow or CFrame.identity):Lerp(e.twitch, math.min(1, dt * 25))
	e.twitch = e.twitch:Lerp(CFrame.identity, math.min(1, dt * 3))
	local headLook = A(0, e.headYaw, 0) * e.twitchNow
	local breathe = math.sin(t * 1.6) * 0.025
	local hitKick = e.hit
	e.hit = math.max(0, e.hit - dt * 3)

	if action == "sealed" then
		-- bound by a seal round: arms wrenched out, head thrown back, shaking against it
		local shiver = math.sin(t * 38) * 0.05
		setMotor(m, "Waist", A(0.18 + shiver, 0, math.sin(t * 17) * 0.04))
		setMotor(m, "Hips", CFrame.identity)
		setMotor(m, "Neck", A(0.7 + shiver * 2, 0, math.sin(t * 23) * 0.15))
		setMotor(m, "RShoulder", A(0.25, 0, 1.35 + shiver))
		setMotor(m, "LShoulder", A(0.25, 0, -1.35 - shiver))
		setMotor(m, "RElbow", A(0.15 + shiver, 0, 0))
		setMotor(m, "LElbow", A(0.15 - shiver, 0, 0))
		setMotor(m, "RHip", A(0.05, 0, 0.08))
		setMotor(m, "LHip", A(0.05, 0, -0.08))
		return
	end

	if e.kind == "woman" then
		local tilt = 0.38 + math.sin(t * 0.4) * 0.05
		if action == "chase" then
			local lunge = math.sin(c * 1.0)
			setMotor(m, "Waist", A(-0.42 + lunge * 0.04 + hitKick * 0.6, 0, math.sin(c * 0.5) * 0.06))
			setMotor(m, "Hips", A(0.25, 0, math.sin(c * 0.5) * 0.12))
			setMotor(m, "Neck", headLook * A(0.3, 0, tilt * 0.6))
			setMotor(m, "RShoulder", A(1.45 + math.sin(c) * 0.15, 0, 0.12))
			setMotor(m, "LShoulder", A(1.35 - math.sin(c) * 0.15, 0, -0.12))
			setMotor(m, "RElbow", A(0.25 + math.sin(t * 13) * 0.08, 0, 0))
			setMotor(m, "LElbow", A(0.3 + math.cos(t * 11) * 0.08, 0, 0))
		elseif action == "stunned" then
			setMotor(m, "Waist", A(0.35 + math.sin(t * 30) * 0.05, 0, 0))
			setMotor(m, "Hips", A(-0.1, 0, 0))
			setMotor(m, "Neck", A(0.6, 0, math.sin(t * 40) * 0.3))
			setMotor(m, "RShoulder", A(0.4, 0, 1.2))
			setMotor(m, "LShoulder", A(0.4, 0, -1.2))
			setMotor(m, "RElbow", A(0.8, 0, 0))
			setMotor(m, "LElbow", A(0.8, 0, 0))
		elseif action == "rest" then
			setMotor(m, "Waist", A(-0.15 + breathe, 0, 0))
			setMotor(m, "Hips", CFrame.identity)
			setMotor(m, "Neck", A(-0.55, 0, 0.1))
			setMotor(m, "RShoulder", A(0.5, 0, -0.45))
			setMotor(m, "LShoulder", A(0.5, 0, 0.45))
			setMotor(m, "RElbow", A(1.3, 0, 0))
			setMotor(m, "LElbow", A(1.3, 0, 0))
		else
			-- standing or gliding: limp arms, head lolled, a slow sway
			local glide = moving and math.sin(c) * 0.04 or 0
			setMotor(m, "Waist", A(-0.06 + breathe + glide, 0, math.sin(t * 0.7) * 0.03 + hitKick * 0.2))
			setMotor(m, "Hips", A(moving and 0.1 or 0, 0, math.sin(t * 0.7 + 1) * 0.04))
			setMotor(m, "Neck", headLook * A(-0.12, 0, tilt))
			setMotor(m, "RShoulder", A(math.sin(c) * 0.08, 0, 0.07 + math.sin(t * 0.9) * 0.02))
			setMotor(m, "LShoulder", A(-math.sin(c) * 0.08, 0, -0.07 - math.sin(t * 0.8) * 0.02))
			setMotor(m, "RElbow", A(0.08, 0, 0))
			setMotor(m, "LElbow", A(0.1, 0, 0))
		end
	elseif e.kind == "shade" then
		local stride = moving and math.sin(c) or 0
		local lean = action == "chase" and -0.3 or -0.05
		setMotor(m, "Waist", A(lean + breathe + hitKick * 0.5, 0, stride * 0.04))
		setMotor(m, "Hips", A(0, 0, -stride * 0.05))
		setMotor(m, "RHip", A(stride * (action == "chase" and 0.75 or 0.42), 0, 0))
		setMotor(m, "LHip", A(-stride * (action == "chase" and 0.75 or 0.42), 0, 0))
		setMotor(m, "Neck", headLook * A(action == "chase" and 0.25 or -0.18, 0, action == "stunned" and math.sin(t * 40) * 0.3 or 0.14))
		local reach = action == "chase" and 0.7 or 0
		setMotor(m, "RShoulder", A(-stride * 0.3 + reach, 0, 0.05))
		setMotor(m, "LShoulder", A(stride * 0.3 + reach, 0, -0.05))
		setMotor(m, "RElbow", A(0.15 + reach * 0.3, 0, 0))
		setMotor(m, "LElbow", A(0.15 + reach * 0.3, 0, 0))
	else
		-- the Girl
		local run = moving and math.sin(c * 1.3) or 0
		if action == "peek" and not moving then
			local side = (e.peekSide or 1)
			setMotor(m, "Waist", A(-0.1, 0, side * (0.45 + math.sin(t * 0.8) * 0.05)))
			setMotor(m, "Neck", headLook * A(0, 0, side * 0.35))
			setMotor(m, "RShoulder", A(0.2, 0, 0.1))
			setMotor(m, "LShoulder", A(0.2, 0, -0.1))
		else
			setMotor(m, "Waist", A(-0.08 + breathe - (moving and 0.12 or 0), 0, run * 0.05))
			setMotor(m, "Neck", headLook * A(-0.2, 0, 0.25 + math.sin(t * 0.5) * 0.05))
			setMotor(m, "RShoulder", A(-run * 0.7, 0, 0.12))
			setMotor(m, "LShoulder", A(run * 0.7, 0, -0.12))
		end
		setMotor(m, "Hips", A(0, 0, -run * 0.05))
		setMotor(m, "RHip", A(run * 0.8, 0, 0))
		setMotor(m, "LHip", A(-run * 0.8, 0, 0))
		setMotor(m, "RElbow", A(0.3 + math.abs(run) * 0.4, 0, 0))
		setMotor(m, "LElbow", A(0.3 + math.abs(run) * 0.4, 0, 0))
	end
end

-- Each ghost, every frame -------------------------------------------------------------------------------------------------

local function visibleToMe(model)
	local v = model:GetAttribute("Visible")
	return v == "all" or v == myId
end

local function canSeePoint(from, to)
	local result = Workspace:Raycast(from, to - from, losParams)
	return result == nil
end

local function updateGhost(e, dt, camCF, rootPos)
	local model = e.model
	local state = model:GetAttribute("State") or "roam"
	local action = model:GetAttribute("Action") or ""
	-- follow the server's root (snap on a teleport)
	local target = e.root.CFrame
	local tp = model:GetAttribute("Teleport") or 0
	local previous = e.cf.Position
	if tp ~= e.teleport then
		e.teleport = tp
		e.cf = target
		e.speed = 0
		e.peekSide = rng:NextNumber() < 0.5 and -1 or 1
	else
		e.cf = e.cf:Lerp(target, math.min(1, dt * 14))
		local moved = (e.cf.Position - previous).Magnitude / math.max(dt, 1 / 240)
		e.speed = e.speed + (moved - e.speed) * math.min(1, dt * 6)
	end
	e.bodyRoot.CFrame = e.cf
	-- how visible she is
	local want = visibleToMe(model) and 1 or 0
	local t = now()
	if want == 1 and state == "hunt" then
		if action == "chase" then
			if t >= e.nextFlick then
				e.flick = e.flick == 1 and 0 or 1
				e.nextFlick = t + (e.flick == 1 and rng:NextNumber(0.3, 1.0) or rng:NextNumber(0.06, 0.25))
			end
			want = e.flick
		elseif action == "stunned" then
			want = math.sin(t * 45) > 0 and 1 or 0.2
		end
	end
	if e.hit > 0.3 then
		want = want * (math.sin(t * 60) > 0 and 1 or 0.35)
	end
	local fadeIn = state == "hunt" and 40 or (state == "manifest" and 6 or 2.2)
	local fadeOut = state == "hunt" and 40 or 9
	local rate = want > e.vis and fadeIn or fadeOut
	e.vis = e.vis + (want - e.vis) * math.min(1, dt * rate)
	if e.vis < 0.004 and want == 0 then
		e.vis = 0
	end
	if math.abs(e.vis - e.shownVis) > 0.003 then
		e.shownVis = e.vis
		setAlpha(e.parts, e.vis)
	end
	if e.glow then
		e.glow.Enabled = e.vis > 0.25
		e.glow.Brightness = e.glowBase * e.vis * (state == "hunt" and 1.6 or 1)
	end
	if e.hem then
		e.hem.Rate = e.vis > 0.3 and 6 * e.vis or 0
	end
	for _, fx in ipairs(e.lookFx) do
		fx.Rate = e.vis > 0.3 and fx:GetAttribute("BaseRate") * e.vis or 0
	end
	local camPos = camCF.Position
	if e.vis > 0.02 then
		pose(e, dt, state, action, camPos)
	end
	-- what you hear
	local distance = rootPos and (rootPos - e.cf.Position).Magnitude or 1e6
	local calm = state == "banished" or state == "rest"
	local hunting = state == "hunt"
	if e.presence then
		local target2 = (not calm and not hunting) and e.presenceVolume or 0
		e.presence.Volume = e.presence.Volume + (target2 - e.presence.Volume) * math.min(1, dt * 2)
	end
	if e.huntLoop then
		if hunting and action ~= "warn" then
			if not e.huntLoop.IsPlaying then
				e.huntLoop:Play()
			end
		elseif e.huntLoop.IsPlaying then
			e.huntLoop:Stop()
		end
	end
	-- the little noises an unseen ghost makes as she drifts past you
	if not calm and not hunting and distance < GhostConfig.NEAR_SOUND_RADIUS + 6 and t >= e.nextNoise then
		e.nextNoise = t + rng:NextNumber(5, 12)
		local options = e.kind == "child" and { "Giggle", "Footsteps", "Creak" } or (e.kind == "shade" and { "Creak", "Footsteps", "Knock" } or { "Whisper", "Creak", "Footsteps" })
		soundAt(options[rng:NextInteger(1, #options)], e.cf.Position + Vector3.new(0, 2, 0), 0.08)
	end
	-- she's right behind you: you hear her breathing
	if state == "behind" and want == 1 and not e.breathed then
		e.breathed = true
		soundAt("Breath", e.cf.Position + Vector3.new(0, e.headY, 0))
	elseif state ~= "behind" then
		e.breathed = nil
	end
	-- you looked straight at her
	if e.vis > 0.45 and visibleToMe(model) and (state == "watch" or state == "behind" or state == "manifest" or (hunting and action == "chase")) then
		local head = e.cf.Position + Vector3.new(0, e.headY, 0)
		local to = head - camPos
		local d = to.Magnitude
		if d < 110 and d > 0.1 then
			local dot = camCF.LookVector:Dot(to / d)
			local need = d < 8 and 0.75 or (d < 25 and 0.9 or 0.96)
			if dot > need and t - e.lastSeenSent > 1.2 and canSeePoint(camPos, head) then
				e.lastSeenSent = t
				if seenRemote then
					seenRemote:FireServer(e.id)
				end
			end
		end
	end
	return state, action, distance
end

-- Your heartbeat, your breath, the danger at the edges of the screen ----------------------------------------------------------

local function updateBody(dt, camCF, nearestHunt, huntAction, nearestAny)
	local h = hud()
	local danger = 0
	if nearestHunt < GhostConfig.HEARTBEAT_RADIUS then
		danger = 1 - nearestHunt / GhostConfig.HEARTBEAT_RADIUS
		if huntAction ~= "chase" then
			danger = danger * 0.5
		end
	end
	if h then
		h.setDanger(danger)
	end
	if heartbeat then
		local want = danger > 0 and (0.25 + danger * 0.9) or 0
		heartbeat.Volume = heartbeat.Volume + (want - heartbeat.Volume) * math.min(1, dt * 3)
		heartbeat.PlaybackSpeed = 1 + danger * 0.55
		if heartbeat.Volume > 0.02 and not heartbeat.IsPlaying then
			heartbeat:Play()
		elseif heartbeat.Volume <= 0.02 and heartbeat.IsPlaying then
			heartbeat:Stop()
		end
	end
	-- cold: your breath fogs
	if breath then
		breath.Parent.CFrame = camCF * CFrame.new(0, -0.45, -1.1)
		if nearestAny < GhostConfig.COLD_RADIUS and now() >= nextBreath then
			nextBreath = now() + rng:NextNumber(2.2, 3.2)
			breath:Emit(9)
		end
	end
end

-- Hallucinations (low sanity) ----------------------------------------------------------------------------------------------------

local function groundBelow(position)
	local result = Workspace:Raycast(position + Vector3.new(0, 4, 0), Vector3.new(0, -24, 0), losParams)
	return result and result.Position or nil
end

local function hallucinate(camCF)
	local root = myRoot()
	if not root then
		return
	end
	if rng:NextNumber() < 0.5 then
		local names = { "Whisper", "Footsteps", "Knock", "Giggle", "Breath", "Creak" }
		local angle = rng:NextNumber(0, math.pi * 2)
		soundAt(names[rng:NextInteger(1, #names)], root.Position + Vector3.new(math.cos(angle) * 9, 2, math.sin(angle) * 9), 0.1)
		return
	end
	-- a figure at the edge of your vision that isn't there when you look
	local look = flat(camCF.LookVector)
	for _ = 1, 6 do
		local side = rng:NextNumber() < 0.5 and -1 or 1
		local dir = CFrame.Angles(0, side * rng:NextNumber(0.55, 0.95), 0) * look
		local spot = camCF.Position + dir * rng:NextNumber(12, 26)
		local ground = groundBelow(spot)
		if ground and canSeePoint(camCF.Position, ground + Vector3.new(0, 3, 0)) then
			local kind = rng:NextNumber() < 0.5 and "woman" or "shade"
			local body, motors = GhostRig.build(kind)
			local parts = collectParts(body)
			body:PivotTo(CFrame.lookAt(ground, ground + flat(camCF.Position - ground)))
			body.Parent = bodies
			setMotor(motors, "Neck", A(-0.1, 0, 0.4))
			table.insert(fakes, { body = body, parts = parts, born = now(), life = rng:NextNumber(1.2, 2.4), vis = 0, head = ground + Vector3.new(0, headHeight(kind), 0) })
			return
		end
	end
end

local function updateFakes(dt, camCF)
	for i = #fakes, 1, -1 do
		local f = fakes[i]
		local age = now() - f.born
		local to = f.head - camCF.Position
		local looked = to.Magnitude > 0.1 and camCF.LookVector:Dot(to.Unit) > 0.93
		if looked or age > f.life then
			f.body:Destroy()
			table.remove(fakes, i)
		else
			f.vis = math.min(0.75, f.vis + dt * 2)
			setAlpha(f.parts, f.vis)
		end
	end
end

-- Haunted props (the server says which and for how long; every screen animates it) -----------------------------------------------

local function findScreen(model)
	local best = nil
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") then
			if d.Name:lower():find("screen") then
				return d
			end
			if d.Material == Enum.Material.Glass then
				best = best or d
			end
		end
	end
	return best or model.PrimaryPart or model:FindFirstChildWhichIsA("BasePart", true)
end

local function startProp(kind, model, seconds)
	if typeof(model) ~= "Instance" or not model:IsA("Model") or not model.Parent then
		return
	end
	local old = props[model]
	if old then
		old.ends = now() + (tonumber(seconds) or 8)
		return
	end
	local anim = { kind = kind, model = model, ends = now() + (tonumber(seconds) or 8), start = now(), pivot = model:GetPivot() }
	if kind == "tv" then
		local screen = findScreen(model)
		if not screen then
			return
		end
		anim.screen = screen
		anim.color = screen.Color
		anim.material = screen.Material
		local light = Instance.new("PointLight")
		light.Name = "Static"
		light.Color = Color3.fromRGB(200, 210, 230)
		light.Range = 12
		light.Brightness = 1.2
		light.Shadows = true
		light.Parent = screen
		anim.light = light
		anim.sound = SoundConfig.make("TVStatic", screen)
		if anim.sound then
			anim.sound:Play()
		end
	elseif kind == "rock" then
		local cf, size = model:GetBoundingBox()
		anim.base = cf * CFrame.new(0, -size.Y / 2, 0)
		anim.offset = anim.base:ToObjectSpace(anim.pivot)
	end
	props[model] = anim
end

local function stopProp(anim)
	props[anim.model] = nil
	if anim.kind == "tv" then
		if anim.screen and anim.screen.Parent then
			anim.screen.Color = anim.color
			anim.screen.Material = anim.material
		end
		if anim.light then
			anim.light:Destroy()
		end
		if anim.sound then
			anim.sound:Destroy()
		end
	elseif anim.model.Parent then
		anim.model:PivotTo(anim.pivot)
	end
end

local function updateProps()
	local t = now()
	for model, anim in pairs(props) do
		if not model.Parent or t >= anim.ends then
			stopProp(anim)
		else
			local age = t - anim.start
			local fade = math.clamp(anim.ends - t, 0, 2) / 2
			if anim.kind == "tv" then
				local g = rng:NextNumber(0.35, 0.95)
				anim.screen.Material = Enum.Material.Neon
				anim.screen.Color = Color3.new(g * 0.92, g * 0.95, g)
				anim.light.Brightness = 0.6 + g * 1.2
			elseif anim.kind == "rock" then
				local a = math.sin(age * 2.4) * 0.2 * math.min(1, age) * fade
				model:PivotTo(anim.base * CFrame.Angles(a, 0, 0) * anim.offset)
			elseif anim.kind == "swing" then
				local a = math.sin(age * 2.1) * 0.55 * math.min(1, age / 2) * fade
				model:PivotTo(anim.pivot * CFrame.Angles(a, 0, 0))
			elseif anim.kind == "merry" then
				local spin = math.min(age, 4) * 0.35 + math.max(0, age - 4) * 1.4
				if fade < 1 then
					spin = anim.lastSpin or spin
				end
				anim.lastSpin = spin
				model:PivotTo(anim.pivot * CFrame.Angles(0, spin, 0))
			end
		end
	end
end

-- The jumpscare -----------------------------------------------------------------------------------------------------------------------

local function jumpscare(id)
	local e = byId[id]
	local kind = e and e.kind or "woman"
	local look = e and e.look
	if scare then
		scare.body:Destroy()
	end
	local body, motors = GhostRig.build(kind, look ~= "" and look or nil)
	local parts = collectParts(body)
	setAlpha(parts, 1)
	local torso = body:FindFirstChild("Torso")
	local glow = torso and torso:FindFirstChild("Glow")
	if glow then
		glow.Enabled = true
		glow.Brightness = 3
		glow.Range = 8
	end
	body.Parent = bodies
	scare = { body = body, motors = motors, kind = kind, born = now(), headY = headHeight(kind) }
	local h = hud()
	if h then
		h.noteAttack(id)
		h.setHidden(true)
		h.flash(Color3.new(1, 1, 1), 0.6)
	end
	if not SoundConfig.play("Scream") then
		SoundConfig.play("Sting")
	end
	task.delay(0.9, function()
		if scare and scare.body == body then
			body:Destroy()
			scare = nil
			if h then
				h.setHidden(false)
				h.flash(Color3.fromRGB(120, 0, 0), 1)
			end
		end
	end)
end

local function updateScare(camera)
	if not scare then
		return
	end
	local age = now() - scare.born
	local cam = camera.CFrame
	local dist = 2.6 - math.min(1, age / 0.12) * 1.25
	local face = cam * CFrame.new(rng:NextNumber(-0.04, 0.04), -0.15 + rng:NextNumber(-0.04, 0.04), -dist)
	local back = flat(-cam.LookVector)
	local rootPos = face.Position - Vector3.new(0, scare.headY, 0)
	scare.body:PivotTo(CFrame.lookAt(rootPos, rootPos + back))
	local m = scare.motors
	setMotor(m, "Neck", A(0.25 + rng:NextNumber(-0.15, 0.15), rng:NextNumber(-0.2, 0.2), 0.3 + rng:NextNumber(-0.25, 0.25)))
	setMotor(m, "Waist", A(-0.25, 0, 0))
	setMotor(m, "RShoulder", A(1.6, 0, 0.35))
	setMotor(m, "LShoulder", A(1.6, 0, -0.35))
	setMotor(m, "RElbow", A(0.5, 0, 0))
	setMotor(m, "LElbow", A(0.5, 0, 0))
	-- the camera shakes
	local s = 0.06 * (1 - math.min(1, age / 0.9))
	camera.CFrame = cam * CFrame.Angles(rng:NextNumber(-s, s), rng:NextNumber(-s, s), rng:NextNumber(-s, s) * 1.5)
end

-- The seal: a ring of blue light under a bound ghost, with chains of light holding her ----------------------------------------------

local sealFx = {}    -- ghost id -> { folder, ring, light, pos, born, life }
local SEAL_BLUE = Color3.fromRGB(110, 180, 255)

local function clearSeal(id)
	local fx = sealFx[id]
	if fx then
		fx.folder:Destroy()
		sealFx[id] = nil
	end
end

local function fxPart(parent, name, size, cf, color, shape)
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = Enum.Material.Neon
	if shape then
		p.Shape = shape
	end
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Parent = parent
	return p
end

local function showSeal(id, position, seconds)
	clearSeal(id)
	if typeof(position) ~= "Vector3" then
		return
	end
	local folder = Instance.new("Folder")
	folder.Name = "Seal_" .. tostring(id)
	local flatUp = CFrame.Angles(0, 0, math.pi / 2)
	local ground = CFrame.new(position + Vector3.new(0, 0.06, 0))
	local ring = fxPart(folder, "SealRing", Vector3.new(0.06, 9, 9), ground * flatUp, SEAL_BLUE, Enum.PartType.Cylinder)
	ring.Transparency = 0.25
	fxPart(folder, "SealInner", Vector3.new(0.07, 8.2, 8.2), ground * CFrame.new(0, 0.005, 0) * flatUp, Color3.fromRGB(10, 16, 30), Enum.PartType.Cylinder).Transparency = 0.35
	for i = 0, 4 do
		local a1 = i / 5 * math.pi * 2
		local a2 = (i + 2) / 5 * math.pi * 2
		local p1 = Vector3.new(math.cos(a1), 0, math.sin(a1)) * 4
		local p2 = Vector3.new(math.cos(a2), 0, math.sin(a2)) * 4
		local mid = (p1 + p2) / 2
		fxPart(folder, "SealLine", Vector3.new(0.14, 0.04, (p2 - p1).Magnitude), ground * CFrame.lookAt(mid + Vector3.new(0, 0.03, 0), p2 + Vector3.new(0, 0.03, 0)), SEAL_BLUE)
	end
	local light = Instance.new("PointLight")
	light.Color = SEAL_BLUE
	light.Range = 18
	light.Brightness = 2.5
	light.Shadows = false
	light.Parent = ring
	-- chains of light from the ring to her body
	local e = byId[id]
	local torso = e and e.body and e.body:FindFirstChild("Torso")
	if torso then
		local top = Instance.new("Attachment")
		top.Name = "SealHold"
		top.Parent = torso
		for i = 0, 3 do
			local a = i / 4 * math.pi * 2 + math.pi / 4
			local anchor = fxPart(folder, "ChainAnchor", Vector3.new(0.4, 0.4, 0.4), ground * CFrame.new(math.cos(a) * 4, 0.2, math.sin(a) * 4), SEAL_BLUE, Enum.PartType.Ball)
			local a0 = Instance.new("Attachment")
			a0.Parent = anchor
			local chain = Instance.new("Beam")
			chain.Attachment0 = a0
			chain.Attachment1 = top
			chain.Color = ColorSequence.new(SEAL_BLUE)
			chain.LightEmission = 1
			chain.LightInfluence = 0
			chain.Width0 = 0.25
			chain.Width1 = 0.12
			chain.FaceCamera = true
			chain.Transparency = NumberSequence.new(0.2)
			chain.Parent = anchor
		end
		folder.Destroying:Connect(function()
			top:Destroy()
		end)
	end
	local motes = Instance.new("ParticleEmitter")
	motes.Color = ColorSequence.new(SEAL_BLUE)
	motes.LightEmission = 1
	motes.LightInfluence = 0
	motes.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.25), NumberSequenceKeypoint.new(1, 0) })
	motes.Lifetime = NumberRange.new(0.8, 1.4)
	motes.Speed = NumberRange.new(3, 6)
	motes.Rate = 40
	motes.EmissionDirection = Enum.NormalId.Right
	motes.Parent = ring
	folder.Parent = bodies or Workspace
	sealFx[id] = { folder = folder, ring = ring, light = light, pos = position, born = now(), life = tonumber(seconds) or 8 }
	soundAt("Ignite", position)
end

local function updateSeals()
	local t = now()
	for id, fx in pairs(sealFx) do
		local age = t - fx.born
		if age > fx.life + 1 then
			clearSeal(id)
		else
			local left = fx.life - age
			-- it flickers as it wears off
			local fading = left < 2 and (math.sin(age * 30) > 0 and 0.25 or 0.7) or 0.25
			fx.ring.Transparency = fading
			fx.ring.CFrame = CFrame.new(fx.pos + Vector3.new(0, 0.06, 0)) * CFrame.Angles(0, age * 0.9, 0) * CFrame.Angles(0, 0, math.pi / 2)
			fx.light.Brightness = 2.5 * (1 - fading * 0.6)
		end
	end
end

-- Messages from the server --------------------------------------------------------------------------------------------------------------

local laserShriekAt = {}   -- ghost id -> when she last screamed in a laser

local function onGhostFx(kind, a, b, c)
	local h = hud()
	local root = myRoot()
	if kind == "huntStart" then
		local e = byId[a]
		if e then
			e.flick = 1
		end
		if root and typeof(b) == "Vector3" and (root.Position - b).Magnitude < 90 then
			SoundConfig.play("HuntStart")
			if h then
				h.flash(Color3.new(0, 0, 0), 0.5)
			end
		end
	elseif kind == "huntEnd" then
		local e = byId[a]
		if e and e.huntLoop then
			e.huntLoop:Stop()
		end
	elseif kind == "jumpscare" then
		jumpscare(a)
	elseif kind == "scream" then
		soundAt("Scream", b)
	elseif kind == "hit" then
		local e = byId[a]
		if e then
			e.hit = 1
		end
		soundAt("Shriek", b, 0.1)
		if typeof(b) == "Vector3" then
			local colors = { Salt = Color3.fromRGB(245, 248, 255), Seal = SEAL_BLUE }
			mist(b, colors[c] or Color3.fromRGB(220, 225, 235), c == "Salt" and 22 or 10, c == "Salt" and 1.1 or 0.8)
		end
	elseif kind == "lasered" then
		-- burning in someone's Ghost Laser
		local e = byId[a]
		if e then
			e.hit = 1
		end
		if typeof(b) == "Vector3" then
			mist(b, Color3.fromRGB(255, 70, 50), 6, 0.5)
			local t = os.clock()
			if t - (laserShriekAt[a] or 0) > 1.4 then
				laserShriekAt[a] = t
				soundAt("Shriek", b, 0.12)
			end
		end
	elseif kind == "sealed" then
		showSeal(a, b, c)
		if root and typeof(b) == "Vector3" and (root.Position - b).Magnitude < 60 and h then
			h.flash(SEAL_BLUE, 0.35)
		end
	elseif kind == "unsealed" then
		clearSeal(a)
		soundAt("Shriek", b, 0.1)
		if typeof(b) == "Vector3" then
			mist(b, SEAL_BLUE, 16, 1)
		end
	elseif kind == "stagger" then
		local e = byId[a]
		if e then
			e.hit = 1
		end
		soundAt("Shriek", b, 0.15)
		if typeof(b) == "Vector3" then
			mist(b, Color3.fromRGB(90, 160, 255), 24, 1.2)
			if root and (root.Position - b).Magnitude < 40 and h then
				h.flash(Color3.fromRGB(70, 150, 255), 0.25)
			end
		end
	elseif kind == "banish" then
		soundAt("Banished", b)
		if typeof(b) == "Vector3" then
			mist(b, Color3.fromRGB(20, 20, 24), 40, 2)
			if root and (root.Position - b).Magnitude < 50 and h then
				h.flash(Color3.new(1, 1, 1), 0.45)
			end
		end
	elseif kind == "vanish" then
		local e = byId[a]
		if e and e.vis > 0.15 and typeof(b) == "Vector3" then
			mist(b, nil, 18, 1.2)
		end
	elseif kind == "seen" then
		SoundConfig.play("Sting")
		if h then
			h.flash(Color3.new(0, 0, 0), 0.35)
		end
	elseif kind == "sound" then
		soundAt(a, b, 0.06)
	elseif kind == "whisper" then
		soundAt("Whisper", b)
		if h then
			h.subtitle("", tostring(a), 3.5)
		end
	elseif kind == "tv" or kind == "rock" or kind == "swing" or kind == "merry" then
		startProp(kind, a, b)
	elseif kind == "calm" then
		for id in pairs(sealFx) do
			clearSeal(id)
		end
		for _, e in pairs(entries) do
			if e.huntLoop then
				e.huntLoop:Stop()
			end
		end
		if h then
			h.setDanger(0)
			h.flash(Color3.new(1, 1, 1), 0.3)
		end
	end
end

-- Public --------------------------------------------------------------------------------------------------------------------------------

-- Ghosts that are hunting right now: { { position, action } }
function GhostController.getHunting()
	local list = {}
	for _, e in pairs(entries) do
		if e.model:GetAttribute("State") == "hunt" then
			table.insert(list, { position = e.cf.Position, action = e.model:GetAttribute("Action") or "" })
		end
	end
	return list
end

-- Lifecycle ------------------------------------------------------------------------------------------------------------------------------

local function step(dt)
	local camera = Workspace.CurrentCamera
	if not camera then
		return
	end
	local camCF = camera.CFrame
	local root = myRoot()
	local rootPos = root and root.Position
	losParams.FilterDescendantsInstances = { player.Character, camera, bodies, Workspace:FindFirstChild("Ghosts") }
	local nearestHunt, huntAction, nearestAny = 1e6, "", 1e6
	for _, e in pairs(entries) do
		local ok, state, action, distance = pcall(updateGhost, e, dt, camCF, rootPos)
		if ok then
			if state == "hunt" and distance < nearestHunt then
				nearestHunt, huntAction = distance, action
			end
			if state ~= "banished" and state ~= "rest" and distance < nearestAny then
				nearestAny = distance
			end
		else
			warn("[Blackwood] ghost view: " .. tostring(state))
		end
	end
	updateBody(dt, camCF, nearestHunt, huntAction, nearestAny)
	updateProps()
	updateFakes(dt, camCF)
	local alive = root and player.Character:FindFirstChildOfClass("Humanoid")
	local sanity = player:GetAttribute("Sanity") or 100
	if alive and alive.Health > 0 and sanity < GameConfig.SANITY.HALLUCINATE_BELOW and now() >= nextHallucination then
		nextHallucination = now() + rng:NextNumber(16, 40) * (0.45 + sanity / GameConfig.SANITY.HALLUCINATE_BELOW)
		hallucinate(camCF)
	end
end

function GhostController.init(all)
	controllers = all
end

function GhostController.start()
	seenRemote = Remotes.get("GhostSeen")
	bodies = Instance.new("Folder")
	bodies.Name = "GhostBodies"
	bodies.Parent = Workspace

	heartbeat = SoundConfig.make("Heartbeat")
	if heartbeat then
		heartbeat.Looped = true
		heartbeat.Volume = 0
	end
	local breathPart = Instance.new("Part")
	breathPart.Name = "Breath"
	breathPart.Anchored = true
	breathPart.CanCollide = false
	breathPart.CanQuery = false
	breathPart.CanTouch = false
	breathPart.Transparency = 1
	breathPart.Size = Vector3.new(0.2, 0.2, 0.2)
	breathPart.Parent = bodies
	breath = Instance.new("ParticleEmitter")
	breath.Rate = 0
	breath.Lifetime = NumberRange.new(0.9, 1.5)
	breath.Speed = NumberRange.new(1.2, 2.2)
	breath.SpreadAngle = Vector2.new(18, 18)
	breath.EmissionDirection = Enum.NormalId.Front
	breath.Drag = 2.5
	breath.Acceleration = Vector3.new(0, 0.6, 0)
	breath.Color = ColorSequence.new(Color3.fromRGB(225, 232, 240))
	breath.LightInfluence = 0.8
	breath.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.15), NumberSequenceKeypoint.new(1, 0.9) })
	breath.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.6), NumberSequenceKeypoint.new(1, 1) })
	breath.Parent = breathPart

	local folder = Workspace:FindFirstChild("Ghosts")
	if folder then
		watchFolder(folder)
	end
	Workspace.ChildAdded:Connect(function(child)
		if child.Name == "Ghosts" and child:IsA("Folder") then
			watchFolder(child)
		end
	end)
	Remotes.get("GhostFx").OnClientEvent:Connect(function(kind, a, b, c)
		local ok, err = pcall(onGhostFx, kind, a, b, c)
		if not ok then
			warn("[Blackwood] ghost fx " .. tostring(kind) .. ": " .. tostring(err))
		end
	end)
	RunService:BindToRenderStep("BlackwoodGhosts", Enum.RenderPriority.Camera.Value + 5, function(dt)
		pcall(updateSeals)
		local ok, err = pcall(step, dt)
		if not ok then
			warn("[Blackwood] ghosts: " .. tostring(err))
		end
		local camera = Workspace.CurrentCamera
		if camera then
			ok, err = pcall(updateScare, camera)
			if not ok then
				warn("[Blackwood] jumpscare: " .. tostring(err))
			end
		end
	end)
end

return GhostController
