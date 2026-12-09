-- ServerScriptService > Server > Services > ItemService
-- What each player holds and carries:
--   * The flashlight (left hand, F): on/off, its battery drains while on and refills in the van.
--     T switches the beam (character attribute LightMode, GameConfig.LIGHT_MODES): WHITE, UV (shows
--     hidden prints and writing, UVController) and SPIRIT (blue: staggers ghosts, GhostService).
--     UV and Spirit drain the battery faster. Spare batteries lie around the map (tag "BatterySpot").
--   * The revolver (right hand, 2 to draw, 1 to put away). GunService does the shooting.
--   * Lily's doll, when someone picks it up (RitualService). You can't draw the gun while carrying it.
--   * Sanity pills (tag "PillsSpot"): take them on the spot for a sanity boost.
-- Everyone sees what you hold (the models are welded into your hands and your arms are raised);
-- your own first-person view is drawn by ItemController. Players in the manor (not InMatch) carry nothing.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")
local Workspace = game:GetService("Workspace")

local Modules = ReplicatedStorage:WaitForChild("Modules")
local GameConfig = require(Modules:WaitForChild("GameConfig"))
local ItemModels = require(Modules:WaitForChild("ItemModels"))
local SoundConfig = require(Modules:WaitForChild("SoundConfig"))
local Net = require(script.Parent.Parent:WaitForChild("Net"))

local F = GameConfig.FLASHLIGHT
local MODES = GameConfig.LIGHT_MODES
local MODE_ORDER = GameConfig.LIGHT_ORDER
local TICK = 0.25

local ItemService = {}

local services = nil
local poses = {}        -- character -> { right = Motor6D, left = Motor6D, rightC0, leftC0 }
local pickups = {}      -- spawned pickup parts this night
local lastAim = {}      -- player -> os.clock()

-- Arms ---------------------------------------------------------------------------------------

local function shoulders(character)
	local pose = poses[character]
	if pose then
		return pose
	end
	local right = character:FindFirstChild("RightShoulder", true)
	local left = character:FindFirstChild("LeftShoulder", true)
	if not (right and right:IsA("Motor6D")) then
		right = character:FindFirstChild("Right Shoulder", true)
	end
	if not (left and left:IsA("Motor6D")) then
		left = character:FindFirstChild("Left Shoulder", true)
	end
	pose = {
		right = right and right:IsA("Motor6D") and right or nil,
		left = left and left:IsA("Motor6D") and left or nil,
	}
	pose.rightC0 = pose.right and pose.right.C0
	pose.leftC0 = pose.left and pose.left.C0
	poses[character] = pose
	return pose
end

local function poseArms(character)
	local pose = shoulders(character)
	local held = character:GetAttribute("Held") or ""
	if pose.right then
		local raise = (held == "Revolver" and 85) or (held == "Doll" and 45) or 0
		pose.right.C0 = pose.rightC0 * CFrame.Angles(math.rad(raise), 0, 0)
	end
	if pose.left then
		local raise = character:GetAttribute("Flashlight") and 70 or 25
		pose.left.C0 = pose.leftC0 * CFrame.Angles(math.rad(raise), 0, 0)
	end
end

-- Hand-held models -----------------------------------------------------------------------------------

local function hand(character, side)
	return character:FindFirstChild(side .. "Hand") or character:FindFirstChild(side .. " Arm")
end

local function attachModel(character, name, side)
	local old = character:FindFirstChild("Held_" .. side)
	if old then
		old:Destroy()
	end
	if not name or name == "" then
		return nil
	end
	local h = hand(character, side)
	if not h then
		return nil
	end
	local owner = Players:GetPlayerFromCharacter(character)
	local model = ItemModels.build(name, { laser = name == "Revolver" and owner ~= nil and owner:GetAttribute("HasLaser") == true })
	if not model then
		return nil
	end
	model.Name = "Held_" .. side
	model:SetAttribute("Item", name)
	local offset = ItemModels.HAND_OFFSET[name] or CFrame.new()
	if h.Name:find(" Arm") then
		offset = CFrame.new(0, -1, 0) * offset
	end
	model:PivotTo(h.CFrame * offset)
	local weld = Instance.new("Weld")
	weld.Part0 = h
	weld.Part1 = model.PrimaryPart
	weld.C0 = offset
	weld.C1 = model.PrimaryPart.CFrame:ToObjectSpace(model:GetPivot())
	weld.Parent = model.PrimaryPart
	model.Parent = character
	return model
end

local function setHeld(character, name)
	character:SetAttribute("Held", name or "")
	attachModel(character, name, "Right")
	poseArms(character)
end

-- Pickups --------------------------------------------------------------------------------------------

local function clearPickups()
	for _, p in ipairs(pickups) do
		if p.Parent then
			p:Destroy()
		end
	end
	pickups = {}
end

local function pickup(spot, name, color, size, prompt, onTaken)
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.CFrame = spot.CFrame * CFrame.new(0, size.Y / 2, 0)
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.Color = color
	part.Material = Enum.Material.SmoothPlastic
	local p = Instance.new("ProximityPrompt")
	p.ActionText = prompt
	p.ObjectText = name
	p.HoldDuration = 0.3
	p.MaxActivationDistance = 7
	p.RequiresLineOfSight = false
	p.Parent = part
	p.Triggered:Connect(function(player)
		if part.Parent and onTaken(player) ~= false then
			SoundConfig.play("Pickup", part)
			part:Destroy()
		end
	end)
	part.Parent = Workspace:FindFirstChild("Pickups") or Workspace
	table.insert(pickups, part)
	return part
end

function ItemService.resetPickups()
	clearPickups()
	local folder = Workspace:FindFirstChild("Pickups")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "Pickups"
		folder.Parent = Workspace
	end
	for _, spot in ipairs(CollectionService:GetTagged("BatterySpot")) do
		if not spot:GetAttribute("Reserved") and math.random() < 0.75 then
			local b = pickup(spot, "Battery", Color3.fromRGB(40, 40, 44), Vector3.new(0.35, 0.7, 0.35), "Take", function(player)
				player:SetAttribute("Battery", math.min(1, (player:GetAttribute("Battery") or 0) + F.BATTERY_PICKUP))
				services.RoundService.notify(player, "toast", "Battery: flashlight charged")
			end)
			b.Shape = Enum.PartType.Cylinder
			b.Size = Vector3.new(0.7, 0.35, 0.35)
			b.CFrame = spot.CFrame * CFrame.new(0, 0.18, 0) * CFrame.Angles(0, 0, 0)
			local cap = Instance.new("Part")
			cap.Size = Vector3.new(0.18, 0.36, 0.36)
			cap.Shape = Enum.PartType.Cylinder
			cap.Color = Color3.fromRGB(190, 150, 40)
			cap.Material = Enum.Material.Metal
			cap.Anchored = true
			cap.CanCollide = false
			cap.CanQuery = false
			cap.CFrame = b.CFrame * CFrame.new(0.3, 0, 0)
			cap.Parent = b
		end
	end
	for _, spot in ipairs(CollectionService:GetTagged("PillsSpot")) do
		if not spot:GetAttribute("Reserved") and math.random() < 0.7 then
			local bottle = pickup(spot, "Sanity pills", Color3.fromRGB(190, 120, 40), Vector3.new(0.4, 0.6, 0.4), "Take", function(player)
				services.SanityService.add(player, GameConfig.SANITY.PILLS)
				services.RoundService.notify(player, "toast", "You swallow the pills. Your hands stop shaking.")
			end)
			bottle.Material = Enum.Material.Glass
			bottle.Transparency = 0.2
			local lid = Instance.new("Part")
			lid.Size = Vector3.new(0.42, 0.15, 0.42)
			lid.Color = Color3.fromRGB(230, 230, 225)
			lid.Anchored = true
			lid.CanCollide = false
			lid.CanQuery = false
			lid.CFrame = bottle.CFrame * CFrame.new(0, 0.37, 0)
			lid.Parent = bottle
		end
	end
end

-- Requests from players --------------------------------------------------------------------------------

local function alive(player)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if humanoid and humanoid.Health > 0 and player:GetAttribute("InMatch") == true then
		return character
	end
	return nil
end

local function toggleFlashlight(player, force)
	local character = alive(player)
	if not character then
		return
	end
	local on = force
	if on == nil then
		on = not character:GetAttribute("Flashlight")
	end
	if on and (player:GetAttribute("Battery") or 0) <= 0 then
		on = false
	end
	character:SetAttribute("Flashlight", on)
	poseArms(character)
end

-- T: White -> UV -> Spirit -> White (or straight to `want`).
local function cycleMode(player, want)
	local character = alive(player)
	if not character then
		return
	end
	local current = character:GetAttribute("LightMode") or MODE_ORDER[1]
	local nextMode = nil
	if want and MODES[want] then
		nextMode = want
	else
		for i, m in ipairs(MODE_ORDER) do
			if m == current then
				nextMode = MODE_ORDER[i % #MODE_ORDER + 1]
				break
			end
		end
	end
	nextMode = nextMode or MODE_ORDER[1]
	character:SetAttribute("LightMode", nextMode)
	local lens = character:FindFirstChild("Held_Left")
	if lens and lens.PrimaryPart then
		SoundConfig.play("FlashClick", lens.PrimaryPart)
	end
end

local function equip(player, slot)
	local character = alive(player)
	if not character then
		return
	end
	local held = character:GetAttribute("Held") or ""
	if held == "Doll" then
		return -- hands full
	end
	if slot == 2 and held ~= "Revolver" then
		setHeld(character, "Revolver")
	elseif slot == 1 or (slot == 2 and held == "Revolver") then
		setHeld(character, "")
	end
end

-- Public -------------------------------------------------------------------------------------------------

function ItemService.getHeld(player)
	local character = player.Character
	return character and character:GetAttribute("Held") or ""
end

-- Put the doll in someone's hands (nil = take it away).
function ItemService.giveDoll(player, give)
	local character = alive(player)
	if not character then
		return false
	end
	setHeld(character, give and "Doll" or "")
	return true
end

function ItemService.onJoin(player)
	player:SetAttribute("Battery", 1)
	-- bought the Ghost Laser: the gun in your hand gets it at once
	player:GetAttributeChangedSignal("HasLaser"):Connect(function()
		local character = player.Character
		if character and character:GetAttribute("Held") == "Revolver" then
			attachModel(character, "Revolver", "Right")
		end
	end)
end

function ItemService.onSpawn(player, character)
	character:WaitForChild("HumanoidRootPart", 10)
	task.wait(0.2)
	if not character.Parent then
		return
	end
	character:SetAttribute("LightMode", MODE_ORDER[1])
	if player:GetAttribute("InMatch") == true then
		attachModel(character, "Flashlight", "Left")
		setHeld(character, "")
		toggleFlashlight(player, true)
	else
		-- in the manor your hands are empty
		setHeld(character, "")
		character:SetAttribute("Flashlight", false)
		poseArms(character)
	end
end

function ItemService.onDeath(player, character)
	poses[character] = nil
	character:SetAttribute("Flashlight", false)
end

function ItemService.refill(player)
	player:SetAttribute("Battery", 1)
end

function ItemService.init(allServices)
	services = allServices
end

function ItemService.start()
	local remote = Net.get("Item")
	remote.OnServerEvent:Connect(function(player, action, arg)
		if action == "equip" and (arg == 1 or arg == 2) then
			equip(player, arg)
		elseif action == "flashlight" then
			toggleFlashlight(player)
			local character = player.Character
			local lens = character and character:FindFirstChild("Held_Left")
			if lens then
				SoundConfig.play("FlashClick", lens.PrimaryPart)
			end
		elseif action == "mode" then
			if arg ~= nil and type(arg) ~= "string" then
				return
			end
			cycleMode(player, arg)
		end
	end)
	local aim = Net.get("Aim")
	aim.OnServerEvent:Connect(function(player, look)
		if typeof(look) ~= "Vector3" then
			return
		end
		local size = look.Magnitude
		if size ~= size or size < 0.5 or size > 1.5 then -- size ~= size: NaN
			return
		end
		local now = os.clock()
		if lastAim[player] and now - lastAim[player] < 0.08 then
			return
		end
		lastAim[player] = now
		local character = player.Character
		if character then
			character:SetAttribute("Aim", look.Unit)
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		lastAim[player] = nil
	end)
	ItemService.resetPickups()

	-- battery drain / van recharge
	while true do
		task.wait(TICK)
		for _, player in ipairs(Players:GetPlayers()) do
			local character = player:GetAttribute("InMatch") == true and player.Character
			if character then
				local battery = player:GetAttribute("Battery") or 1
				local root = character:FindFirstChild("HumanoidRootPart")
				local inVan = root and services.MapService.inVan(root.Position)
				if inVan then
					battery = math.min(1, battery + F.VAN_RECHARGE * TICK)
				elseif character:GetAttribute("Flashlight") then
					local mode = MODES[character:GetAttribute("LightMode") or ""]
					battery = math.max(0, battery - TICK / F.BATTERY_SECONDS * (mode and mode.drain or 1))
					if battery <= 0 then
						toggleFlashlight(player, false)
					end
				end
				player:SetAttribute("Battery", battery)
			end
		end
	end
end

return ItemService
