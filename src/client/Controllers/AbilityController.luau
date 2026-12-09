-- StarterPlayer > StarterPlayerScripts > Client > Controllers > AbilityController
-- The shop's gear in a hunt, on your screen:
--   V (hold) / gamepad L1   the Ghost Laser: a red beam from the lamp under your revolver
--   G / gamepad R1          throw a flashbang
-- Draws every player's laser (character attribute Laser, aimed along their Aim, as far as the server
-- says it reaches: LaserReach), and the flashbangs going off (AbilityFx "flash"): a white-out if you
-- were looking, ringing ears if you were close. The server (AbilityService) decides what happens.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Modules = ReplicatedStorage:WaitForChild("Modules")
local GameConfig = require(Modules:WaitForChild("GameConfig"))
local SoundConfig = require(Modules:WaitForChild("SoundConfig"))
local Remotes = require(Modules:WaitForChild("Remotes"))

local LASER = GameConfig.LASER
local FLASH = GameConfig.FLASHBANG

local player = Players.LocalPlayer

local AbilityController = {}

local controllers = nil
local abilityRemote = nil
local laserWanted = false     -- the laser key is held
local laserSent = false       -- what the server was last told
local predictUntil = 0        -- show your own beam before the server confirms it
local lastThrow = 0
local lastHint = 0
local visuals = {}            -- player -> the beam's pieces
local whiteout = nil          -- { frame, blur }
local flashLevel = 0
local flashHold = 0
local rng = Random.new()

local function items()
	return controllers and controllers.ItemController
end

local function hud()
	return controllers and controllers.HUDController
end

local function alive()
	local c = player.Character
	local h = c and c:FindFirstChildOfClass("Humanoid")
	return h and h.Health > 0 and c or nil
end

local function hunting()
	return player:GetAttribute("InMatch") == true
end

local function menuOpen()
	local h = hud()
	return h and h.isMenuOpen() or false
end

local function hint(message)
	if os.clock() - lastHint < 3 then
		return
	end
	lastHint = os.clock()
	local h = hud()
	if h then
		h.toast(message)
	end
end

-- The laser --------------------------------------------------------------------------------------------

local function sendLaser(on)
	if laserSent == on or not abilityRemote then
		return
	end
	laserSent = on
	abilityRemote:FireServer("laser", on)
end

function AbilityController.setLaser(on)
	if on then
		if not hunting() or not alive() or menuOpen() then
			return
		end
		if player:GetAttribute("HasLaser") ~= true then
			hint("The Ghost Laser is sold at the counter in the manor's armory.")
			return
		end
		if (player:GetAttribute("LaserCharge") or 1) < LASER.MIN_CHARGE then
			hint("The laser is still recharging.")
			return
		end
		laserWanted = true
		local ic = items()
		if ic and ic.getHeld() ~= "Revolver" then
			ic.equip(2) -- draw the gun first; the beam starts once it's in your hand
		end
	else
		laserWanted = false
		sendLaser(false)
	end
end

function AbilityController.isFiring()
	local c = player.Character
	return (c and c:GetAttribute("Laser") == true) or (laserSent and os.clock() < predictUntil)
end

local function newAttachment()
	local a = Instance.new("Attachment")
	a.Parent = Workspace.Terrain
	return a
end

local function buildBeam(who)
	local v = {}
	v.a0 = newAttachment()
	v.a1 = newAttachment()
	v.core = Instance.new("Beam")
	v.core.Attachment0 = v.a0
	v.core.Attachment1 = v.a1
	v.core.FaceCamera = true
	v.core.LightEmission = 1
	v.core.LightInfluence = 0
	v.core.Segments = 1
	v.core.Color = ColorSequence.new(Color3.fromRGB(255, 220, 210), LASER.COLOR)
	v.core.Width0 = 0.07
	v.core.Width1 = 0.1
	v.core.Parent = Workspace.Terrain
	v.glow = Instance.new("Beam")
	v.glow.Attachment0 = v.a0
	v.glow.Attachment1 = v.a1
	v.glow.FaceCamera = true
	v.glow.LightEmission = 1
	v.glow.LightInfluence = 0
	v.glow.Segments = 1
	v.glow.Color = ColorSequence.new(LASER.COLOR)
	v.glow.Transparency = NumberSequence.new(0.6)
	v.glow.Width0 = 0.3
	v.glow.Width1 = 0.45
	v.glow.Parent = Workspace.Terrain
	v.light = Instance.new("PointLight")
	v.light.Color = LASER.COLOR
	v.light.Range = 9
	v.light.Brightness = 3
	v.light.Shadows = false
	v.light.Parent = v.a1
	v.glowStart = Instance.new("PointLight")
	v.glowStart.Color = LASER.COLOR
	v.glowStart.Range = 4
	v.glowStart.Brightness = 1.5
	v.glowStart.Shadows = false
	v.glowStart.Parent = v.a0
	v.sparks = Instance.new("ParticleEmitter")
	v.sparks.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	v.sparks.Color = ColorSequence.new(Color3.fromRGB(255, 200, 150), LASER.COLOR)
	v.sparks.LightEmission = 1
	v.sparks.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(1, 0) })
	v.sparks.Lifetime = NumberRange.new(0.15, 0.35)
	v.sparks.Speed = NumberRange.new(6, 14)
	v.sparks.SpreadAngle = Vector2.new(70, 70)
	v.sparks.Rate = 0
	v.sparks.Parent = v.a1
	v.sound = SoundConfig.make("LaserLoop", v.a0)
	if v.sound then
		v.sound.Looped = true
		v.sound:Play()
	end
	v.who = who
	return v
end

local function dropBeam(who)
	local v = visuals[who]
	if not v then
		return
	end
	visuals[who] = nil
	for _, key in ipairs({ "core", "glow", "sound", "a0", "a1" }) do
		if v[key] then
			v[key]:Destroy()
		end
	end
end

local mapParams = RaycastParams.new()
mapParams.FilterType = Enum.RaycastFilterType.Exclude
local nextParams = 0

local function refreshParams()
	local ignore = { Workspace.CurrentCamera }
	for _, p in ipairs(Players:GetPlayers()) do
		if p.Character then
			table.insert(ignore, p.Character)
		end
	end
	for _, name in ipairs({ "Ghosts", "GhostBodies", "Grenades", "Pickups", "Captives" }) do
		local f = Workspace:FindFirstChild(name)
		if f then
			table.insert(ignore, f)
		end
	end
	mapParams.FilterDescendantsInstances = ignore
end

local function updateBeam(who)
	local c = who.Character
	local head = c and c:FindFirstChild("Head")
	if not head then
		dropBeam(who)
		return
	end
	local camera = Workspace.CurrentCamera
	local start, origin, dir
	if who == player then
		local ic = items()
		local point = ic and ic.laserPoint()
		origin = camera.CFrame.Position
		dir = camera.CFrame.LookVector
		start = point and point.Position or (origin + dir * 1.5 + camera.CFrame.RightVector * 0.4 - camera.CFrame.UpVector * 0.4)
	else
		local aim = c:GetAttribute("Aim")
		dir = typeof(aim) == "Vector3" and aim.Magnitude > 0.5 and aim.Unit or head.CFrame.LookVector
		origin = head.Position
		local gun = c:FindFirstChild("Held_Right")
		local emitter = gun and (gun:FindFirstChild("LaserEmitter", true) or gun:FindFirstChild("Muzzle", true))
		start = emitter and emitter.WorldPosition or origin
	end
	local reach = LASER.RANGE
	local hit = Workspace:Raycast(origin, dir * LASER.RANGE, mapParams)
	if hit then
		reach = hit.Distance
	end
	local serverReach = c:GetAttribute("LaserReach")
	if type(serverReach) == "number" and c:GetAttribute("Laser") == true then
		reach = math.min(reach, serverReach + 0.5)
	end
	local finish = origin + dir * reach
	local v = visuals[who]
	if not v then
		v = buildBeam(who)
		visuals[who] = v
	end
	v.a0.WorldPosition = start
	v.a1.WorldPosition = finish
	local flicker = 1 + rng:NextNumber(-0.15, 0.15)
	v.core.Width0 = 0.06 * flicker
	v.core.Width1 = 0.09 * flicker
	v.glow.Width0 = 0.28 * flicker
	v.glow.Width1 = 0.42 * flicker
	v.light.Brightness = 2.5 + rng:NextNumber(0, 1.5)
	v.sparks.Rate = reach < LASER.RANGE - 1 and 70 or 0
end

-- Flashbangs ---------------------------------------------------------------------------------------------

function AbilityController.throw()
	if not hunting() or not alive() or menuOpen() or not abilityRemote then
		return
	end
	if (player:GetAttribute("Flashbangs") or 0) <= 0 then
		hint("No flashbangs. Buy them at the counter in the manor's armory.")
		return
	end
	if os.clock() - lastThrow < FLASH.COOLDOWN then
		return
	end
	lastThrow = os.clock()
	abilityRemote:FireServer("flash", Workspace.CurrentCamera.CFrame.LookVector)
end

local function buildWhiteout()
	local gui = Instance.new("ScreenGui")
	gui.Name = "BlackwoodFlash"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 50
	local frame = Instance.new("Frame")
	frame.BackgroundColor3 = Color3.new(1, 1, 1)
	frame.BackgroundTransparency = 1
	frame.BorderSizePixel = 0
	frame.Size = UDim2.fromScale(1, 1)
	frame.Parent = gui
	gui.Parent = player:WaitForChild("PlayerGui")
	local blur = Instance.new("BlurEffect")
	blur.Name = "FlashBlur"
	blur.Size = 0
	blur.Enabled = false
	blur.Parent = Lighting
	whiteout = { frame = frame, blur = blur }
end

local function boom(position)
	if typeof(position) ~= "Vector3" then
		return
	end
	-- the bang, a burst of light, smoke and sparks where it went off
	local a = Instance.new("Attachment")
	a.Parent = Workspace.Terrain
	a.WorldPosition = position
	SoundConfig.play("FlashBang", a)
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 252, 240)
	light.Range = 50
	light.Brightness = 18
	light.Shadows = false
	light.Parent = a
	local smoke = Instance.new("ParticleEmitter")
	smoke.Texture = "rbxasset://textures/particles/smoke_main.dds"
	smoke.Color = ColorSequence.new(Color3.fromRGB(220, 220, 220))
	smoke.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.4), NumberSequenceKeypoint.new(1, 1) })
	smoke.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.5), NumberSequenceKeypoint.new(1, 7) })
	smoke.Lifetime = NumberRange.new(1.5, 3)
	smoke.Speed = NumberRange.new(2, 6)
	smoke.SpreadAngle = Vector2.new(180, 180)
	smoke.Rate = 0
	smoke.Parent = a
	smoke:Emit(16)
	local sparks = Instance.new("ParticleEmitter")
	sparks.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	sparks.Color = ColorSequence.new(Color3.fromRGB(255, 250, 230))
	sparks.LightEmission = 1
	sparks.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.6), NumberSequenceKeypoint.new(1, 0) })
	sparks.Lifetime = NumberRange.new(0.2, 0.5)
	sparks.Speed = NumberRange.new(20, 40)
	sparks.SpreadAngle = Vector2.new(180, 180)
	sparks.Rate = 0
	sparks.Parent = a
	sparks:Emit(40)
	task.spawn(function()
		for i = 1, 12 do
			task.wait(0.05)
			light.Brightness = 18 * (1 - i / 12) ^ 2
		end
		light.Enabled = false
		task.wait(3)
		a:Destroy()
	end)

	-- were you looking at it?
	local camera = Workspace.CurrentCamera
	local to = position - camera.CFrame.Position
	local d = to.Magnitude
	if d < FLASH.BLIND_RADIUS then
		local block = d > 0.5 and Workspace:Raycast(camera.CFrame.Position, to, mapParams) or nil
		local seen = block == nil
		if seen then
			local facing = d > 0.5 and math.max(0, camera.CFrame.LookVector:Dot(to.Unit)) or 1
			local k = (1 - d / FLASH.BLIND_RADIUS) ^ 0.6 * (0.2 + 0.8 * facing)
			flashLevel = math.max(flashLevel, math.min(1, k * 1.5))
			flashHold = math.max(flashHold, k * 1.6)
		end
		if d < FLASH.RING_RADIUS then
			local ring = SoundConfig.play("EarRing")
			if ring then
				ring.Volume = ring.Volume * (seen and 1 or 0.5) * (1 - d / FLASH.RING_RADIUS + 0.3)
			end
		end
	end
	local h = hud()
	if h then
		h.kick()
	end
end

-- Every frame ---------------------------------------------------------------------------------------------

local function update(dt)
	if os.clock() > nextParams then
		nextParams = os.clock() + 1
		refreshParams()
	end
	-- your own laser: start once the gun is in your hand, stop when it's put away or the key lifts
	if laserWanted then
		local ic = items()
		local ok = hunting() and alive() and not menuOpen() and ic and ic.getHeld() == "Revolver"
		if ok and not laserSent then
			sendLaser(true)
			predictUntil = os.clock() + 0.5
		elseif not ok and laserSent then
			sendLaser(false)
		end
	end
	local c = player.Character
	if laserSent and c and c:GetAttribute("Laser") ~= true and os.clock() > predictUntil then
		-- the server stopped it (empty, recharging): let go so the key works again
		laserSent = false
		laserWanted = false
	end
	-- everyone's beams
	for _, who in ipairs(Players:GetPlayers()) do
		local wc = who.Character
		local on = wc ~= nil and wc:GetAttribute("Laser") == true and who:GetAttribute("InMatch") == true
		if who == player then
			on = (on or (laserSent and os.clock() < predictUntil)) and hunting()
		end
		if on then
			updateBeam(who)
		elseif visuals[who] then
			dropBeam(who)
		end
	end
	for who in pairs(visuals) do
		if not who.Parent then
			dropBeam(who)
		end
	end
	-- the white-out fades
	if whiteout then
		if flashHold > 0 then
			flashHold = flashHold - dt
		else
			flashLevel = math.max(0, flashLevel - dt * 0.45)
		end
		whiteout.frame.BackgroundTransparency = 1 - math.clamp(flashLevel, 0, 1)
		whiteout.blur.Enabled = flashLevel > 0.02
		whiteout.blur.Size = flashLevel * 28
	end
end

function AbilityController.init(all)
	controllers = all
end

function AbilityController.start()
	abilityRemote = Remotes.get("Ability")
	Remotes.get("AbilityFx").OnClientEvent:Connect(function(kind, a)
		if kind == "flash" then
			local ok, err = pcall(boom, a)
			if not ok then
				warn("[Blackwood] flashbang: " .. tostring(err))
			end
		end
	end)
	buildWhiteout()
	UserInputService.InputBegan:Connect(function(input, processed)
		if processed then
			return
		end
		local key = input.KeyCode
		if key == Enum.KeyCode.V or key == Enum.KeyCode.ButtonL1 then
			AbilityController.setLaser(true)
		elseif key == Enum.KeyCode.G or key == Enum.KeyCode.ButtonR1 then
			AbilityController.throw()
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		local key = input.KeyCode
		if key == Enum.KeyCode.V or key == Enum.KeyCode.ButtonL1 then
			AbilityController.setLaser(false)
		end
	end)
	UserInputService.WindowFocusReleased:Connect(function()
		AbilityController.setLaser(false)
	end)
	player.CharacterAdded:Connect(function()
		laserWanted = false
		laserSent = false
	end)
	RunService.RenderStepped:Connect(function(dt)
		local ok, err = pcall(update, dt)
		if not ok then
			warn("[Blackwood] abilities: " .. tostring(err))
		end
	end)
end

return AbilityController
