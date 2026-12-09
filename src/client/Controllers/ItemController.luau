-- StarterPlayer > StarterPlayerScripts > Client > Controllers > ItemController
-- Your hands, in first person: the flashlight in your left hand, the revolver (or Lily's doll)
-- in your right. Draws them in front of the camera with sway, bob, recoil and a reload, and
-- sends your actions to the server.
--   F flashlight · T beam (white / UV / spirit) · 1 put the gun away · 2 draw the revolver
--   Q bullets (iron / salt / seal) · R reload · Left click shoot · Right click aim
--   (gamepad: R2 shoot, L2 aim, X reload, Y flashlight, D-pad up beam, D-pad down bullets)
-- Also plays everyone else's gunshots (GunFx) and tells the server where your light points.
-- Only while hunting (player attribute InMatch): in the manor your hands are empty.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Modules = ReplicatedStorage:WaitForChild("Modules")
local GameConfig = require(Modules:WaitForChild("GameConfig"))
local WeatherConfig = require(Modules:WaitForChild("WeatherConfig"))
local ItemModels = require(Modules:WaitForChild("ItemModels"))
local SoundConfig = require(Modules:WaitForChild("SoundConfig"))
local Remotes = require(Modules:WaitForChild("Remotes"))

local G = GameConfig.GUN
local F = GameConfig.FLASHLIGHT
local AMMO = GameConfig.AMMO
local MODES = GameConfig.LIGHT_MODES

local player = Players.LocalPlayer

local ItemController = {}

local controllers = nil
local itemRemote, shootRemote, aimRemote

local view = nil          -- the viewmodel (Model in the camera)
local viewDirty = true    -- rebuild it (new character, the laser was bought)
local parts = {}          -- leftArm, leftHand, rightArm, rightHand, flashlight, revolver, doll
local beam = nil          -- your flashlight's SpotLight
local drumRest = {}       -- revolver drum parts -> their CFrame relative to the gun's pivot
local glowFill = nil      -- a soft fill light so the beam doesn't feel like a laser
local aiming = false
local shootHeld = false
local menuSeenAt = -1      -- last time a menu, card or the keypad was up (its closing click isn't a shot)
local MENU_GRACE = 0.35
local lastShot = 0
local reloadStart = nil
local recoil = 0
local drawAlpha = 0
local dollAlpha = 0
local flashDip = 0
local sway = Vector2.zero
local lastCamCF = nil
local bobT = 0
local predictedLight = nil
local predictedUntil = 0
local lastAim = Vector3.zero
local lastAimSent = 0
local predictedMode = nil
local predictedModeUntil = 0
local shaft = nil         -- the visible blue/violet shaft of the UV and Spirit beams
local rng = Random.new()

local SLEEVE = Color3.fromRGB(38, 40, 44)
local CUFF = Color3.fromRGB(24, 25, 28)

-- Building the hands ------------------------------------------------------------------------------------------

local function newPart(name, size, color, material, shape)
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	if shape then
		p.Shape = shape
	end
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Parent = view
	return p
end

local function skinColor()
	local character = player.Character
	local hand = character and (character:FindFirstChild("RightHand") or character:FindFirstChild("Right Arm"))
	return hand and hand.Color or Color3.fromRGB(220, 180, 150)
end

local function buildView()
	if view then
		view:Destroy()
	end
	view = Instance.new("Model")
	view.Name = "Viewmodel"
	local skin = skinColor()
	parts.leftArm = newPart("LeftSleeve", Vector3.new(0.42, 0.42, 1.9), SLEEVE, Enum.Material.Fabric)
	parts.leftCuff = newPart("LeftCuff", Vector3.new(0.46, 0.46, 0.18), CUFF, Enum.Material.Fabric)
	parts.leftHand = newPart("LeftHand", Vector3.new(0.3, 0.34, 0.42), skin)
	parts.rightArm = newPart("RightSleeve", Vector3.new(0.42, 0.42, 1.9), SLEEVE, Enum.Material.Fabric)
	parts.rightCuff = newPart("RightCuff", Vector3.new(0.46, 0.46, 0.18), CUFF, Enum.Material.Fabric)
	parts.rightHand = newPart("RightHand", Vector3.new(0.3, 0.34, 0.42), skin)
	parts.flashlight = ItemModels.build("Flashlight", { anchored = true })
	parts.flashlight.Parent = view
	parts.revolver = ItemModels.build("Revolver", { anchored = true, laser = player:GetAttribute("HasLaser") == true })
	parts.revolver.Parent = view
	-- where the drum (and its chambers) sit relative to the gun's pivot
	drumRest = {}
	local drum = parts.revolver:FindFirstChild("Cylinder")
	if drum then
		local pivot = parts.revolver:GetPivot()
		drumRest[drum] = pivot:ToObjectSpace(drum.CFrame)
		for _, d in ipairs(drum:GetDescendants()) do
			if d:IsA("BasePart") then
				drumRest[d] = pivot:ToObjectSpace(d.CFrame)
			end
		end
	end
	parts.doll = ItemModels.build("Doll", { anchored = true })
	parts.doll.Parent = view
	for _, m in ipairs({ parts.flashlight, parts.revolver, parts.doll }) do
		for _, p in ipairs(m:GetDescendants()) do
			if p:IsA("BasePart") then
				p.CastShadow = false
			end
		end
	end
	local lens = parts.flashlight:FindFirstChild("Beam", true)
	local F2 = WeatherConfig.FLASHLIGHT
	beam = Instance.new("SpotLight")
	beam.Name = "Flashlight"
	beam.Face = Enum.NormalId.Front
	beam.Brightness = F2.Brightness
	beam.Range = F2.Range
	beam.Angle = F2.Angle
	beam.Color = F2.Color
	beam.Shadows = F2.Shadows
	beam.Parent = lens and lens.Parent or parts.flashlight.PrimaryPart
	if lens then
		-- the lens is a cylinder turned to lie along the flashlight: its +X (Right face) looks out of the glass
		beam.Face = Enum.NormalId.Right
	end
	glowFill = Instance.new("PointLight")
	glowFill.Name = "Spill"
	glowFill.Brightness = 0.35
	glowFill.Range = 7
	glowFill.Color = F2.Color
	glowFill.Shadows = false
	glowFill.Parent = parts.flashlight.PrimaryPart
	-- a faint visible shaft for the coloured beams (the white one is only light)
	local holder = beam.Parent
	local a0 = Instance.new("Attachment")
	a0.Name = "ShaftStart"
	a0.Parent = holder
	local a1 = Instance.new("Attachment")
	a1.Name = "ShaftEnd"
	a1.Parent = holder
	shaft = Instance.new("Beam")
	shaft.Name = "Shaft"
	shaft.Attachment0 = a0
	shaft.Attachment1 = a1
	shaft.FaceCamera = true
	shaft.LightEmission = 1
	shaft.LightInfluence = 0
	shaft.Segments = 1
	shaft.Width0 = 0.25
	shaft.Width1 = 7
	shaft.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.55), NumberSequenceKeypoint.new(1, 1) })
	shaft.Enabled = false
	shaft.Parent = holder
	view.Parent = Workspace.CurrentCamera
end

local function setVisible(model, on)
	for _, p in ipairs(model:GetDescendants()) do
		if p:IsA("BasePart") then
			p.LocalTransparencyModifier = on and 0 or 1
		end
	end
end

-- An arm from somewhere below/behind the screen to the hand.
local function placeArm(sleeve, cuff, hand, handCF, side)
	hand.CFrame = handCF
	local elbow = (handCF * CFrame.new(side * 0.25, -0.75, 1.55)).Position
	local wrist = (handCF * CFrame.new(0, -0.02, 0.32)).Position
	local mid = (elbow + wrist) / 2
	sleeve.Size = Vector3.new(0.42, 0.42, (wrist - elbow).Magnitude + 0.3)
	sleeve.CFrame = CFrame.lookAt(mid, wrist)
	cuff.CFrame = CFrame.lookAt(wrist, wrist + (wrist - elbow).Unit) * CFrame.new(0, 0, 0.05)
end

-- State ------------------------------------------------------------------------------------------------------

local function character()
	local c = player.Character
	local h = c and c:FindFirstChildOfClass("Humanoid")
	if h and h.Health > 0 then
		return c
	end
	return nil
end

local function held()
	local c = character()
	return c and c:GetAttribute("Held") or ""
end

local function hunting()
	return player:GetAttribute("InMatch") == true
end

local function lightMode()
	if os.clock() < predictedModeUntil and predictedMode then
		return predictedMode
	end
	local c = character()
	return c and c:GetAttribute("LightMode") or "White"
end

local function lightOn()
	if os.clock() < predictedUntil and predictedLight ~= nil then
		return predictedLight
	end
	local c = character()
	return c ~= nil and c:GetAttribute("Flashlight") == true
end

function ItemController.isAiming()
	return aiming and held() == "Revolver" and not reloadStart
end

function ItemController.isReloading()
	return reloadStart ~= nil
end

-- Actions -------------------------------------------------------------------------------------------------------

function ItemController.toggleFlashlight()
	if not character() or not hunting() then
		return
	end
	if not lightOn() and (player:GetAttribute("Battery") or 0) <= 0 then
		SoundConfig.play("FlashClick")
		return
	end
	predictedLight = not lightOn()
	predictedUntil = os.clock() + 0.6
	flashDip = 1
	SoundConfig.play("FlashClick")
	itemRemote:FireServer("flashlight")
end

-- T: the next beam (white -> UV -> spirit)
function ItemController.cycleLight()
	if not character() or not hunting() then
		return
	end
	local order = GameConfig.LIGHT_ORDER
	local current = lightMode()
	local nextMode = order[1]
	for i, m in ipairs(order) do
		if m == current then
			nextMode = order[i % #order + 1]
			break
		end
	end
	predictedMode = nextMode
	predictedModeUntil = os.clock() + 0.6
	flashDip = 0.6
	SoundConfig.play("FlashClick")
	itemRemote:FireServer("mode", nextMode)
	if controllers.HUDController and controllers.HUDController.toast then
		local def = MODES[nextMode]
		local text = nextMode == "UV" and "UV light: shows hidden prints, writing and clues"
			or (nextMode == "Spirit" and "Spirit light: hold it on a ghost to make her reel back" or "White light")
		controllers.HUDController.toast(text .. ((def and def.drain and def.drain > 1) and "  (drains the battery faster)" or ""))
	end
end

-- Q: the next kind of bullet you have
function ItemController.cycleAmmo()
	if not character() or not hunting() then
		return
	end
	reloadStart = nil
	itemRemote:FireServer("ammo")
	SoundConfig.play("AmmoSwap")
end

function ItemController.lightMode()
	return lightMode()
end

function ItemController.equip(slot)
	if not character() or not hunting() then
		return
	end
	if slot == 2 and held() == "Revolver" then
		slot = 1
	end
	itemRemote:FireServer("equip", slot)
	reloadStart = nil
end

function ItemController.reload()
	if held() ~= "Revolver" or reloadStart then
		return
	end
	if (player:GetAttribute("Ammo") or 0) >= G.CLIP or (player:GetAttribute("Reserve") or 0) <= 0 then
		return
	end
	reloadStart = os.clock()
	itemRemote:FireServer("reload")   -- (the server plays the reload sound at your gun, for everyone)
end

local function kindColor(kind)
	local def = AMMO[kind or "Iron"]
	return def and def.color or Color3.fromRGB(255, 200, 120)
end

local function muzzleFlash(at, parent, kind)
	local flash = Instance.new("Part")
	flash.Name = "MuzzleFlash"
	flash.Size = Vector3.new(0.5, 0.5, 0.5)
	flash.Shape = Enum.PartType.Ball
	flash.Material = Enum.Material.Neon
	flash.Color = kindColor(kind)
	flash.Anchored = true
	flash.CanCollide = false
	flash.CanQuery = false
	flash.CanTouch = false
	flash.CastShadow = false
	flash.CFrame = at
	local light = Instance.new("PointLight")
	light.Color = kindColor(kind)
	light.Brightness = 7
	light.Range = 20
	light.Shadows = true
	light.Parent = flash
	flash.Parent = parent or Workspace
	task.delay(0.06, function()
		flash:Destroy()
	end)
end

-- a streak from the muzzle to the hit, in the bullet's colour
local function tracer(from, to, kind)
	local length = (to - from).Magnitude
	if length < 1 then
		return
	end
	local t = Instance.new("Part")
	t.Name = "Tracer"
	t.Anchored = true
	t.CanCollide = false
	t.CanQuery = false
	t.CanTouch = false
	t.CastShadow = false
	t.Material = Enum.Material.Neon
	t.Color = kindColor(kind)
	t.Size = Vector3.new(0.05, 0.05, length)
	t.CFrame = CFrame.lookAt(from, to) * CFrame.new(0, 0, -length / 2)
	t.Transparency = 0.2
	t.Parent = Workspace
	task.delay(0.04, function()
		t.Transparency = 0.6
	end)
	task.delay(0.08, function()
		t:Destroy()
	end)
end

local function impact(position, normal, ghost, kind)
	local puff = Instance.new("Part")
	puff.Size = Vector3.new(0.3, 0.3, 0.3)
	puff.Shape = Enum.PartType.Ball
	puff.Material = Enum.Material.Neon
	puff.Color = ghost and kindColor(kind) or Color3.fromRGB(255, 210, 150)
	puff.Anchored = true
	puff.CanCollide = false
	puff.CanQuery = false
	puff.CanTouch = false
	puff.CastShadow = false
	puff.CFrame = CFrame.new(position)
	puff.Parent = Workspace
	local dust = Instance.new("ParticleEmitter")
	dust.Texture = "rbxasset://textures/particles/smoke_main.dds"
	dust.Rate = 0
	dust.Lifetime = NumberRange.new(0.4, 0.9)
	dust.Speed = NumberRange.new(2, 5)
	dust.SpreadAngle = Vector2.new(35, 35)
	dust.Size = NumberSequence.new(0.3, 1.1)
	dust.Transparency = NumberSequence.new(0.5, 1)
	dust.Color = ColorSequence.new(ghost and Color3.fromRGB(170, 200, 230) or Color3.fromRGB(110, 104, 96))
	dust.EmissionDirection = Enum.NormalId.Top
	dust.Parent = puff
	if normal then
		puff.CFrame = CFrame.lookAt(position, position + normal) * CFrame.Angles(-math.pi / 2, 0, 0)
	end
	dust:Emit(8)
	if kind == "Salt" then
		-- a burst of glittering salt
		local salt = Instance.new("ParticleEmitter")
		salt.Rate = 0
		salt.Lifetime = NumberRange.new(0.3, 0.7)
		salt.Speed = NumberRange.new(6, 12)
		salt.SpreadAngle = Vector2.new(60, 60)
		salt.Size = NumberSequence.new(0.12, 0)
		salt.LightEmission = 1
		salt.Color = ColorSequence.new(Color3.fromRGB(240, 245, 255))
		salt.Acceleration = Vector3.new(0, -30, 0)
		salt.EmissionDirection = Enum.NormalId.Top
		salt.Parent = puff
		salt:Emit(20)
	elseif kind == "Seal" then
		local ring = Instance.new("Part")
		ring.Shape = Enum.PartType.Cylinder
		ring.Size = Vector3.new(0.05, 1, 1)
		ring.Material = Enum.Material.Neon
		ring.Color = kindColor("Seal")
		ring.Anchored = true
		ring.CanCollide = false
		ring.CanQuery = false
		ring.CanTouch = false
		ring.CastShadow = false
		ring.CFrame = CFrame.lookAt(position, position + (normal or Vector3.yAxis)) * CFrame.Angles(0, math.pi / 2, 0)
		ring.Parent = Workspace
		local grow = game:GetService("TweenService"):Create(ring, TweenInfo.new(0.35), { Size = Vector3.new(0.05, 5, 5), Transparency = 1 })
		grow:Play()
		task.delay(0.4, function()
			ring:Destroy()
		end)
	end
	task.delay(0.05, function()
		puff.Transparency = 1
	end)
	task.delay(1.2, function()
		puff:Destroy()
	end)
end

-- Is the fire button still physically down? (mouse, or R2 on any gamepad)
local function fireButtonDown()
	if UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton1) then
		return true
	end
	for _, pad in ipairs(UserInputService:GetConnectedGamepads()) do
		if UserInputService:IsGamepadButtonDown(pad, Enum.KeyCode.ButtonR2) then
			return true
		end
	end
	return false
end

function ItemController.shoot()
	if held() ~= "Revolver" or reloadStart or not hunting() then
		return
	end
	if controllers.HUDController and controllers.HUDController.isMenuOpen() then
		return
	end
	if os.clock() - lastShot < G.FIRE_COOLDOWN then
		return
	end
	lastShot = os.clock()
	local ammo = player:GetAttribute("Ammo") or 0
	if ammo <= 0 then
		SoundConfig.play("GunEmpty")
		if (player:GetAttribute("Reserve") or 0) > 0 then
			task.delay(0.25, ItemController.reload)
		end
		return
	end
	local camera = Workspace.CurrentCamera
	local c = character()
	local humanoid = c and c:FindFirstChildOfClass("Humanoid")
	local spread = G.SPREAD * (ItemController.isAiming() and 0.35 or 1) * ((humanoid and humanoid.MoveDirection.Magnitude > 0.1) and 1.8 or 1)
	local look = camera.CFrame.LookVector
	local dir = (CFrame.lookAt(Vector3.zero, look) * CFrame.Angles(rng:NextNumber(-spread, spread), rng:NextNumber(-spread, spread), 0)).LookVector
	local origin = camera.CFrame.Position
	shootRemote:FireServer(origin, dir)
	recoil = 1
	SoundConfig.play("Gunshot", nil, 0.04)
	local kind = player:GetAttribute("AmmoType") or "Iron"
	local muzzle = parts.revolver and parts.revolver:FindFirstChild("Muzzle", true)
	if muzzle then
		muzzleFlash(muzzle.WorldCFrame, view, kind)
	end
	-- show where it hit straight away
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { c, camera }
	local result = Workspace:Raycast(origin, dir * G.RANGE, params)
	local hitAt = result and result.Position or (origin + dir * 120)
	if muzzle then
		tracer(muzzle.WorldPosition, hitAt, kind)
	end
	if result then
		local ghost = result.Instance:GetAttribute("GhostId") ~= nil
		impact(result.Position, result.Normal, ghost, kind)
	end
	if controllers.HUDController then
		controllers.HUDController.kick()
	end
end

-- Everyone else's gunshots
local function onGunFx(shooter, origin, hitPos, ghostHit, normal, kind)
	if shooter == player then
		if ghostHit and controllers.HUDController then
			controllers.HUDController.hitmarker()
		end
		return
	end
	local c = shooter and shooter.Character
	local gun = c and c:FindFirstChild("Held_Right")
	local muzzle = gun and gun:FindFirstChild("Muzzle", true)
	if muzzle then
		muzzleFlash(muzzle.WorldCFrame, nil, kind)
		SoundConfig.play("Gunshot", muzzle.Parent, 0.05)
		if typeof(hitPos) == "Vector3" then
			tracer(muzzle.WorldPosition, hitPos, kind)
		end
	elseif typeof(origin) == "Vector3" then
		local a = Instance.new("Attachment")
		a.WorldPosition = origin
		a.Parent = Workspace.Terrain
		SoundConfig.play("Gunshot", a, 0.05)
		task.delay(5, function()
			a:Destroy()
		end)
	end
	if typeof(hitPos) == "Vector3" then
		impact(hitPos, normal, ghostHit, kind)
	end
end

-- Every frame ------------------------------------------------------------------------------------------------------

local function update(dt)
	local camera = Workspace.CurrentCamera
	local c = character()
	-- built once per character (not every frame: in the manor the hands are put away, not rebuilt)
	if c and (viewDirty or not view) then
		viewDirty = false
		buildView()
	end
	if not view then
		return
	end
	if not c or not hunting() then
		view.Parent = nil
		shootHeld = false
		return
	end
	if view.Parent ~= camera then
		-- (a viewmodel destroyed with an old camera can't be moved: build a new one)
		if not pcall(function()
			view.Parent = camera
		end) then
			viewDirty = true
			return
		end
	end
	local h = held()
	local humanoid = c:FindFirstChildOfClass("Humanoid")
	local moving = humanoid and humanoid.MoveDirection.Magnitude > 0.1
	local movement = controllers.MovementController
	local sprinting = movement and movement.isSprinting()
	local sanity = player:GetAttribute("Sanity") or 100

	-- sway: the hands lag behind the camera when you turn
	local camCF = camera.CFrame
	if lastCamCF then
		local rel = lastCamCF:ToObjectSpace(camCF)
		local rx, ry = rel:ToOrientation()
		sway = sway:Lerp(Vector2.new(math.clamp(ry * 6, -0.25, 0.25), math.clamp(rx * 6, -0.25, 0.25)), math.min(1, dt * 12))
	end
	lastCamCF = camCF
	sway = sway:Lerp(Vector2.zero, math.min(1, dt * 6))
	if moving then
		bobT = bobT + dt * (sprinting and 12 or 7.5)
	end
	local bobAmp = moving and (sprinting and 0.06 or 0.025) or 0
	local breathe = math.sin(os.clock() * 1.6) * 0.012
	local shake = sanity < 30 and (30 - sanity) / 30 * 0.012 or 0
	local tremor = Vector3.new(rng:NextNumber(-shake, shake), rng:NextNumber(-shake, shake), 0)
	local base = camCF * CFrame.new(Vector3.new(math.cos(bobT * 0.5) * bobAmp, math.sin(bobT) * bobAmp + breathe, 0) + tremor)
		* CFrame.Angles(sway.Y * 0.5, sway.X * 0.5, sway.X * 0.4)

	recoil = math.max(0, recoil - dt * 7)
	flashDip = math.max(0, flashDip - dt * 5)
	drawAlpha = drawAlpha + (((h == "Revolver") and 1 or 0) - drawAlpha) * math.min(1, dt * 10)
	dollAlpha = dollAlpha + (((h == "Doll") and 1 or 0) - dollAlpha) * math.min(1, dt * 8)
	local aim = ItemController.isAiming() and 1 or 0
	ItemController._aimAlpha = (ItemController._aimAlpha or 0) + (aim - (ItemController._aimAlpha or 0)) * math.min(1, dt * 12)
	local aimA = ItemController._aimAlpha
	local sprintTilt = sprinting and 1 or 0
	ItemController._sprintA = (ItemController._sprintA or 0) + (sprintTilt - (ItemController._sprintA or 0)) * math.min(1, dt * 8)
	local sprintA = ItemController._sprintA

	-- left hand: the flashlight (under the gun when aiming)
	local leftPos = Vector3.new(-0.78, -0.82, -1.55):Lerp(Vector3.new(0.02, -0.72, -1.38), aimA * drawAlpha)
	local leftCF = base * CFrame.new(leftPos + Vector3.new(0, -flashDip * 0.08 - sprintA * 0.25, sprintA * 0.15))
		* CFrame.Angles(math.rad(4) - sprintA * 0.5, math.rad(6) * (1 - aimA), math.rad(-8) * (1 - aimA))
	parts.flashlight:PivotTo(leftCF * CFrame.new(0, 0.02, -0.12))
	placeArm(parts.leftArm, parts.leftCuff, parts.leftHand, leftCF * CFrame.new(0, -0.04, 0.12), -1)

	-- right hand: revolver / doll / nothing
	local reloadA = 0
	if reloadStart then
		local t = (os.clock() - reloadStart) / G.RELOAD_TIME
		if t >= 1 or h ~= "Revolver" then
			reloadStart = nil
		else
			reloadA = math.sin(math.min(t, 1) * math.pi)
		end
	end
	local rightPos = Vector3.new(0.72, -0.78, -1.7):Lerp(Vector3.new(0, -0.5, -1.45), aimA)
	rightPos = rightPos + Vector3.new(-reloadA * 0.25, -reloadA * 0.22 - (1 - math.max(drawAlpha, dollAlpha)) * 1.4 - sprintA * 0.3, recoil * 0.22)
	local rightCF = base * CFrame.new(rightPos)
		* CFrame.Angles(recoil * 0.32 + reloadA * 0.35 - sprintA * 0.6, math.rad(-3) * (1 - aimA) + sprintA * 0.5, reloadA * 1.1)
	if drawAlpha > 0.02 then
		parts.revolver:PivotTo(rightCF)
		-- the drum swings out and spins while reloading; placed from its rest pose every frame
		local drum = parts.revolver:FindFirstChild("Cylinder")
		if drum and drumRest[drum] then
			local spin = reloadA > 0.05 and (os.clock() * 14 % (math.pi * 2)) or 0
			local offset
			if drum:GetAttribute("SpinAxis") == "Z" then
				offset = CFrame.new(reloadA * 0.25, 0, 0) * CFrame.Angles(0, 0, spin)
			else
				offset = CFrame.new(-reloadA * 0.25, 0, 0) * CFrame.Angles(spin, 0, 0)
			end
			local moved = rightCF * drumRest[drum] * offset
			for p, rest in pairs(drumRest) do
				p.CFrame = moved * drumRest[drum]:ToObjectSpace(rest)
			end
		end
	end
	setVisible(parts.revolver, drawAlpha > 0.02)
	if dollAlpha > 0.02 then
		parts.doll:PivotTo(base * CFrame.new(0.55, -0.85 - (1 - dollAlpha) * 1.2, -1.6) * CFrame.Angles(0.15, math.pi + 0.3, 0.1))
	end
	setVisible(parts.doll, dollAlpha > 0.02)
	local showRight = drawAlpha > 0.02 or dollAlpha > 0.02
	placeArm(parts.rightArm, parts.rightCuff, parts.rightHand, rightCF * CFrame.new(0, -0.32, 0.18), 1)
	for _, p in ipairs({ parts.rightArm, parts.rightCuff, parts.rightHand }) do
		p.LocalTransparencyModifier = showRight and 0 or 1
	end

	-- the beam
	local battery = player:GetAttribute("Battery") or 1
	local on = lightOn()
	local huntFlicker = controllers.HorrorController and controllers.HorrorController.flashlightFlicker() or 0
	local level = 1
	if battery < F.LOW then
		level = (rng:NextNumber() < 0.08) and 0.1 or (0.55 + battery / F.LOW * 0.45)
	end
	if huntFlicker > 0 and rng:NextNumber() < huntFlicker then
		level = rng:NextNumber() < 0.5 and 0 or 0.25
	end
	local F2 = WeatherConfig.FLASHLIGHT
	local mode = lightMode()
	local look = MODES[mode] or {}
	local color = look.color or F2.Color
	beam.Enabled = on and level > 0.02
	beam.Brightness = F2.Brightness * (look.brightness or 1) * level
	beam.Color = color
	beam.Range = look.range or F2.Range
	beam.Angle = look.angle or F2.Angle
	glowFill.Enabled = beam.Enabled
	glowFill.Color = color
	local lens = parts.flashlight:FindFirstChild("LensGlass") or parts.flashlight:FindFirstChild("Lens")
	if lens then
		lens.Material = beam.Enabled and Enum.Material.Neon or Enum.Material.Glass
		lens:SetAttribute("BaseColor", lens:GetAttribute("BaseColor") or lens.Color)
		lens.Color = (beam.Enabled and look.color) or lens:GetAttribute("BaseColor")
	end
	if shaft then
		local coloured = mode ~= "White" and beam.Enabled
		shaft.Enabled = coloured
		if coloured then
			local start = shaft.Attachment0
			local finish = shaft.Attachment1
			-- along the beam: the light's face is the holder's Right (+X) when there's a lens, else Front (-Z)
			local axis = beam.Face == Enum.NormalId.Right and Vector3.new(1, 0, 0) or Vector3.new(0, 0, -1)
			start.Position = axis * 0.1
			finish.Position = axis * math.min(beam.Range, 24)
			shaft.Color = ColorSequence.new(color)
			local alpha = mode == "Spirit" and 0.55 or 0.75
			shaft.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, alpha), NumberSequenceKeypoint.new(1, 1) })
			shaft.Width1 = mode == "Spirit" and 6 or 9
		end
	end

	-- keep shooting while the button is held (one shot per cooldown). If the release never reached
	-- the game (a menu opened, the window lost focus), stop: the button isn't down any more.
	if controllers.HUDController and controllers.HUDController.isMenuOpen() then
		menuSeenAt = os.clock()
		shootHeld = false
	end
	if shootHeld and not fireButtonDown() then
		shootHeld = false
	end
	if shootHeld then
		ItemController.shoot()
	end

	-- tell the server where your light points (others see your beam move; the Spirit beam is judged by it)
	local lookDir = camCF.LookVector
	if os.clock() - lastAimSent > 0.12 and lookDir:Dot(lastAim) < 0.9994 then
		lastAimSent = os.clock()
		lastAim = lookDir
		aimRemote:FireServer(lookDir)
	end
end

function ItemController.init(all)
	controllers = all
end

function ItemController.start()
	itemRemote = Remotes.get("Item")
	shootRemote = Remotes.get("Shoot")
	aimRemote = Remotes.get("Aim")
	Remotes.get("GunFx").OnClientEvent:Connect(onGunFx)
	UserInputService.InputBegan:Connect(function(input, processed)
		if processed then
			return
		end
		-- the keypad, the journal or a card is open: its keys aren't yours
		if controllers.HUDController and controllers.HUDController.isMenuOpen() then
			return
		end
		local key = input.KeyCode
		if key == Enum.KeyCode.F or key == Enum.KeyCode.ButtonY then
			ItemController.toggleFlashlight()
		elseif key == Enum.KeyCode.One or key == Enum.KeyCode.DPadLeft then
			ItemController.equip(1)
		elseif key == Enum.KeyCode.Two or key == Enum.KeyCode.DPadRight then
			ItemController.equip(2)
		elseif key == Enum.KeyCode.Q or key == Enum.KeyCode.DPadDown then
			ItemController.cycleAmmo()
		elseif key == Enum.KeyCode.T or key == Enum.KeyCode.DPadUp then
			ItemController.cycleLight()
		elseif key == Enum.KeyCode.R or key == Enum.KeyCode.ButtonX then
			ItemController.reload()
		elseif input.UserInputType == Enum.UserInputType.MouseButton1 or key == Enum.KeyCode.ButtonR2 then
			if held() == "Revolver" and os.clock() - menuSeenAt > MENU_GRACE then
				shootHeld = true
				ItemController.shoot()
			end
		elseif input.UserInputType == Enum.UserInputType.MouseButton2 or key == Enum.KeyCode.ButtonL2 then
			aiming = true
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.KeyCode == Enum.KeyCode.ButtonR2 then
			shootHeld = false
		elseif input.UserInputType == Enum.UserInputType.MouseButton2 or input.KeyCode == Enum.KeyCode.ButtonL2 then
			aiming = false
		end
	end)
	UserInputService.WindowFocusReleased:Connect(function()
		shootHeld = false
		aiming = false
	end)
	player.CharacterAdded:Connect(function()
		reloadStart = nil
		aiming = false
		shootHeld = false
		task.wait(0.5)
		viewDirty = true
	end)
	player:GetAttributeChangedSignal("HasLaser"):Connect(function()
		viewDirty = true
	end)
	RunService:BindToRenderStep("BlackwoodViewmodel", Enum.RenderPriority.Camera.Value + 1, function(dt)
		local ok, err = pcall(update, dt)
		if not ok then
			warn("[Blackwood] viewmodel: " .. tostring(err))
		end
	end)
end

-- For touch buttons
function ItemController.setAiming(on)
	aiming = on
end

-- What's in your right hand ("Revolver", "Doll" or "").
function ItemController.getHeld()
	return held()
end

-- Where the Ghost Laser leaves your revolver on your screen (nil when the gun isn't out).
function ItemController.laserPoint()
	if not view or not view.Parent or drawAlpha < 0.5 or not parts.revolver then
		return nil
	end
	local a = parts.revolver:FindFirstChild("LaserEmitter", true) or parts.revolver:FindFirstChild("Muzzle", true)
	return a and a.WorldCFrame or nil
end

return ItemController
