-- ServerScriptService > Server > Services > AbilityService
-- The shop's gear in a hunt (GameConfig.LASER, GameConfig.FLASHBANG):
--   Ghost Laser  ("laser", on): while on, a beam from your head along your aim (character attribute
--                Aim) burns and freezes the ghost it touches (GhostService.laser). Needs HasLaser and the
--                revolver in your hand. Charge: player attribute LaserCharge (0-1); character attribute
--                Laser = true while it fires (every client draws it), LaserReach = how far it gets.
--   Flashbang    ("flash", direction): takes one from your stock (ShopService), throws a real grenade,
--                and FUSE seconds later it goes off: GhostService.flashbang + "flash" to every client.
-- The client only asks; every check is made here.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Modules = ReplicatedStorage:WaitForChild("Modules")
local GameConfig = require(Modules:WaitForChild("GameConfig"))
local SoundConfig = require(Modules:WaitForChild("SoundConfig"))
local ItemModels = require(Modules:WaitForChild("ItemModels"))
local Net = require(script.Parent.Parent:WaitForChild("Net"))

local LASER = GameConfig.LASER
local FLASH = GameConfig.FLASHBANG

local AbilityService = {}

local services = nil
local firing = {}       -- player -> true while their laser is on
local charge = {}       -- player -> 0..1
local sentCharge = {}   -- player -> the LaserCharge last written
local lastThrow = {}    -- player -> os.clock()
local lastAsk = {}      -- player -> os.clock() of their last laser request
local grenades = nil
local fxRemote = nil

local function aliveInMatch(player)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local head = character and character:FindFirstChild("Head")
	if humanoid and head and humanoid.Health > 0 and player:GetAttribute("InMatch") == true then
		return character, head
	end
	return nil
end

local function notify(player, message)
	services.RoundService.notify(player, "toast", message)
end

-- The laser --------------------------------------------------------------------------------------------

local function stopLaser(player)
	firing[player] = nil
	local character = player.Character
	if character then
		character:SetAttribute("Laser", false)
	end
end

local function startLaser(player)
	local character = aliveInMatch(player)
	if not character then
		return
	end
	if player:GetAttribute("HasLaser") ~= true then
		notify(player, "The Ghost Laser is sold at the counter in the manor's armory.")
		return
	end
	if character:GetAttribute("Held") ~= "Revolver" then
		return
	end
	if (charge[player] or 1) < LASER.MIN_CHARGE then
		return
	end
	firing[player] = true
	character:SetAttribute("Laser", true)
	local gun = character:FindFirstChild("Held_Right")
	local emitter = gun and (gun:FindFirstChild("LaserEmitter", true) or gun:FindFirstChild("Muzzle", true))
	SoundConfig.play("LaserStart", emitter or character:FindFirstChild("Head"))
end

local function writeCharge(player, value)
	local rounded = math.floor(value * 50 + 0.5) / 50
	if sentCharge[player] ~= rounded then
		sentCharge[player] = rounded
		player:SetAttribute("LaserCharge", rounded)
	end
end

local function laserTick(dt)
	for _, player in ipairs(Players:GetPlayers()) do
		local c = charge[player] or 1
		if firing[player] then
			local character, head = aliveInMatch(player)
			local aim = character and character:GetAttribute("Aim")
			local aimSize = typeof(aim) == "Vector3" and aim.Magnitude or 0
			if not character or character:GetAttribute("Held") ~= "Revolver" or player:GetAttribute("HasLaser") ~= true
				or aimSize ~= aimSize or aimSize < 0.5 or c <= 0 then
				stopLaser(player)
			else
				c = math.max(0, c - dt / LASER.DURATION)
				local reach = services.GhostService.laser(player, head.Position, aim.Unit, LASER.RANGE, dt)
				character:SetAttribute("LaserReach", math.floor((reach or LASER.RANGE) * 4) / 4)
				if c <= 0 then
					stopLaser(player)
					notify(player, "The laser needs to recharge.")
				end
			end
		elseif c < 1 then
			c = math.min(1, c + dt / LASER.RECHARGE)
		end
		charge[player] = c
		if player:GetAttribute("HasLaser") then
			writeCharge(player, c)
		end
	end
end

-- Flashbangs -------------------------------------------------------------------------------------------

local function explode(grenade, thrower)
	if not grenade.Parent then
		return
	end
	local position = grenade.Position
	grenade:Destroy()
	if fxRemote then
		fxRemote:FireAllClients("flash", position)
	end
	local caught = services.GhostService.flashbang(position, thrower)
	if caught > 0 and thrower and thrower.Parent then
		notify(thrower, caught == 1 and "The flash caught her!" or "The flash caught them!")
	end
end

local function throw(player, direction)
	if typeof(direction) ~= "Vector3" then
		return
	end
	local size = direction.Magnitude
	if size ~= size or size < 0.5 or size > 1.5 then -- size ~= size: NaN
		return
	end
	local character, head = aliveInMatch(player)
	if not character then
		return
	end
	local t = os.clock()
	if lastThrow[player] and t - lastThrow[player] < FLASH.COOLDOWN then
		return
	end
	if not services.ShopService.useFlashbang(player) then
		notify(player, "No flashbangs left. The manor's armory sells them.")
		return
	end
	lastThrow[player] = t
	local dir = direction.Unit
	-- start just in front of your face, never inside a wall
	local start = head.Position + dir * 1.6
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { character }
	local block = Workspace:Raycast(head.Position, dir * 1.8, params)
	if block then
		start = block.Position - dir * 0.4
	end
	local body = Instance.new("Part")
	body.Name = "Flashbang"
	body.Shape = Enum.PartType.Ball
	body.Size = Vector3.new(0.5, 0.5, 0.5)
	body.Transparency = 1
	body.CanCollide = true
	body.CanQuery = false
	body.CanTouch = false
	body.CustomPhysicalProperties = PhysicalProperties.new(1.2, 0.6, 0.25, 1, 1)
	body.CFrame = CFrame.new(start)
	local look = ItemModels.build("Flashbang")
	if look and look.PrimaryPart then
		for _, d in ipairs(look:GetDescendants()) do
			if d:IsA("BasePart") then
				d.CanQuery = false -- never blocks a laser, a shot or a ghost's line of sight
				d.CanTouch = false
			end
		end
		look:PivotTo(body.CFrame)
		local weld = Instance.new("WeldConstraint")
		weld.Part0 = body
		weld.Part1 = look.PrimaryPart
		weld.Parent = body
		look.Parent = body
	end
	body.Parent = grenades
	local root = character:FindFirstChild("HumanoidRootPart")
	local carry = root and root.AssemblyLinearVelocity or Vector3.zero
	pcall(function()
		body:SetNetworkOwner(nil)
	end)
	body.AssemblyLinearVelocity = dir * FLASH.THROW_SPEED + Vector3.new(0, 9, 0) + carry * 0.5
	body.AssemblyAngularVelocity = Vector3.new(math.random() * 16 - 8, math.random() * 16 - 8, math.random() * 16 - 8)
	SoundConfig.play("FlashPin", head)
	task.delay(FLASH.FUSE, explode, body, player)
	-- a safety net: whatever happens, it never lingers
	task.delay(FLASH.FUSE + 3, function()
		if body.Parent then
			body:Destroy()
		end
	end)
end

-- Requests --------------------------------------------------------------------------------------------------

local function onAbility(player, action, value)
	if action == "laser" then
		local t = os.clock()
		if value == true then
			if lastAsk[player] and t - lastAsk[player] < 0.15 then
				return
			end
			lastAsk[player] = t
			startLaser(player)
		else
			stopLaser(player)
		end
	elseif action == "flash" then
		throw(player, value)
	end
end

function AbilityService.init(allServices)
	services = allServices
end

function AbilityService.start()
	fxRemote = Net.get("AbilityFx")
	grenades = Workspace:FindFirstChild("Grenades")
	if not grenades then
		grenades = Instance.new("Folder")
		grenades.Name = "Grenades"
		grenades.Parent = Workspace
	end
	local remote = Net.get("Ability")
	if remote then
		remote.OnServerEvent:Connect(onAbility)
	end
	Players.PlayerRemoving:Connect(function(player)
		firing[player] = nil
		charge[player] = nil
		sentCharge[player] = nil
		lastThrow[player] = nil
		lastAsk[player] = nil
	end)
	local acc = 0
	RunService.Heartbeat:Connect(function(dt)
		acc = acc + dt
		if acc < 0.05 then
			return
		end
		local step = acc
		acc = 0
		local ok, err = pcall(laserTick, step)
		if not ok then
			warn("[Blackwood] laser: " .. tostring(err))
		end
	end)
end

return AbilityService
