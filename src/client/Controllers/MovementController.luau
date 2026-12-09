-- StarterPlayer > StarterPlayerScripts > Client > Controllers > MovementController
-- How you move: first person, a slow careful walk, Shift to run (stamina), C to crouch,
-- a little head bob and breathing sway, and the field of view.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage:WaitForChild("Modules"):WaitForChild("GameConfig"))

local P = GameConfig.PLAYER

local player = Players.LocalPlayer

local MovementController = {}

local controllers = nil
local wantSprint = false
local crouching = false
local stamina = P.STAMINA_MAX
local lastSprint = 0
local bobTime = 0
local exhausted = false
local cameraOffset = Vector3.zero

function MovementController.isSprinting()
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	return wantSprint and not exhausted and not crouching and humanoid ~= nil and humanoid.MoveDirection.Magnitude > 0.1
end

function MovementController.isCrouching()
	return crouching
end

function MovementController.getStamina()
	return stamina / P.STAMINA_MAX
end

function MovementController.setSprint(on)
	wantSprint = on
end

function MovementController.toggleCrouch()
	crouching = not crouching
end

local function step(dt)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then
		return
	end
	local moving = humanoid.MoveDirection.Magnitude > 0.1
	local sprinting = MovementController.isSprinting()
	if sprinting then
		stamina = math.max(0, stamina - P.STAMINA_DRAIN * dt)
		lastSprint = os.clock()
		if stamina <= 0 then
			exhausted = true
		end
	elseif os.clock() - lastSprint > P.STAMINA_REGEN_DELAY then
		stamina = math.min(P.STAMINA_MAX, stamina + P.STAMINA_REGEN * dt)
		if stamina > P.STAMINA_MAX * 0.35 then
			exhausted = false
		end
	end
	local held = character:GetAttribute("Held")
	local speed = crouching and P.CROUCH_SPEED or (sprinting and P.SPRINT_SPEED or P.WALK_SPEED)
	if held == "Doll" and not sprinting then
		speed = speed * 0.92
	end
	humanoid.WalkSpeed = speed

	-- head bob and crouch height
	if moving then
		bobTime = bobTime + dt * (sprinting and 13 or (crouching and 6 or 8.5))
	end
	local amp = moving and (sprinting and 0.16 or 0.07) or 0
	local bob = Vector3.new(math.cos(bobTime * 0.5) * amp * 0.6, math.sin(bobTime) * amp, 0)
	local target = bob + Vector3.new(0, crouching and -1.6 or 0, 0)
	cameraOffset = cameraOffset:Lerp(target, math.min(1, dt * 10))
	humanoid.CameraOffset = cameraOffset

	-- field of view: wider when running, tighter when aiming
	local camera = Workspace.CurrentCamera
	if camera then
		local aiming = controllers and controllers.ItemController and controllers.ItemController.isAiming()
		local fov = aiming and P.FOV - 18 or (sprinting and P.FOV + 6 or P.FOV)
		camera.FieldOfView = camera.FieldOfView + (fov - camera.FieldOfView) * math.min(1, dt * 8)
	end
end

function MovementController.init(all)
	controllers = all
end

local function applyCamera()
	-- first person while hunting; a normal camera you can zoom out in the manor
	local hunting = player:GetAttribute("InMatch") == true
	if GameConfig.FIRST_PERSON and hunting then
		player.CameraMode = Enum.CameraMode.LockFirstPerson
	else
		player.CameraMode = Enum.CameraMode.Classic
		player.CameraMaxZoomDistance = GameConfig.MATCH.LOBBY_CAMERA_ZOOM
		-- pull the camera back out of your head, then let it zoom freely
		player.CameraMinZoomDistance = 9
		task.delay(0.2, function()
			if player:GetAttribute("InMatch") ~= true then
				player.CameraMinZoomDistance = 0.5
			end
		end)
	end
end

function MovementController.start()
	applyCamera()
	player:GetAttributeChangedSignal("InMatch"):Connect(applyCamera)
	UserInputService.InputBegan:Connect(function(input, processed)
		if processed then
			return
		end
		if input.KeyCode == Enum.KeyCode.LeftShift or input.KeyCode == Enum.KeyCode.ButtonL3 then
			wantSprint = true
		elseif input.KeyCode == Enum.KeyCode.C or input.KeyCode == Enum.KeyCode.LeftControl or input.KeyCode == Enum.KeyCode.ButtonR3 then
			crouching = not crouching
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if input.KeyCode == Enum.KeyCode.LeftShift or input.KeyCode == Enum.KeyCode.ButtonL3 then
			wantSprint = false
		end
	end)
	player.CharacterAdded:Connect(function()
		stamina = P.STAMINA_MAX
		crouching = false
		exhausted = false
	end)
	RunService.RenderStepped:Connect(function(dt)
		local ok, err = pcall(step, dt)
		if not ok then
			warn("[Blackwood] movement: " .. tostring(err))
		end
	end)
end

return MovementController
