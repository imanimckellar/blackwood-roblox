-- ServerScriptService > Server > Services > GunService
-- The revolver. Your screen shows the shot straight away (ItemController); the server checks it,
-- spends the bullet, finds what it hit and tells the ghost (GhostService.hit).
-- Bullets only hurt ghosts, and only while they can be seen. Players can't shoot each other.
--
-- Three kinds of bullet (GameConfig.AMMO): Iron, Salt and Seal. Each has its own pocket
-- (player attributes Res_Iron / Res_Salt / Res_Seal); the cylinder holds one kind at a time
-- (AmmoType, Ammo). Q switches kind: the rounds in the cylinder go back in their pocket and the
-- gun is reloaded with the new kind. "Reserve" mirrors the pocket of the loaded kind (for the HUD).
-- Refill at the van's ammo crate or from boxes around the map (tag "AmmoSpot").

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")
local Workspace = game:GetService("Workspace")

local Modules = ReplicatedStorage:WaitForChild("Modules")
local GameConfig = require(Modules:WaitForChild("GameConfig"))
local SoundConfig = require(Modules:WaitForChild("SoundConfig"))
local ItemModels = require(Modules:WaitForChild("ItemModels"))
local Net = require(script.Parent.Parent:WaitForChild("Net"))

local G = GameConfig.GUN
local AMMO = GameConfig.AMMO
local ORDER = GameConfig.AMMO_ORDER

local GunService = {}

local services = nil
local lastShot = {}     -- player -> os.clock()
local reloading = {}    -- player -> token
local boxes = {}

local function aliveCharacter(player)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if humanoid and humanoid.Health > 0 and player:GetAttribute("InMatch") == true then
		return character
	end
	return nil
end

local function loaded(player)
	local kind = player:GetAttribute("AmmoType")
	if not AMMO[kind] then
		kind = "Iron"
	end
	return kind
end

local function pocket(player, kind)
	return player:GetAttribute("Res_" .. kind) or 0
end

local function setPocket(player, kind, n)
	player:SetAttribute("Res_" .. kind, math.max(0, n))
	if loaded(player) == kind then
		player:SetAttribute("Reserve", math.max(0, n))
	end
end

local function syncReserve(player)
	player:SetAttribute("Reserve", pocket(player, loaded(player)))
end

local function reload(player)
	local character = aliveCharacter(player)
	if not character or character:GetAttribute("Held") ~= "Revolver" or reloading[player] then
		return
	end
	local kind = loaded(player)
	local ammo = player:GetAttribute("Ammo") or 0
	if ammo >= G.CLIP or pocket(player, kind) <= 0 then
		return
	end
	local token = {}
	reloading[player] = token
	player:SetAttribute("Reloading", true)
	local gun = character:FindFirstChild("Held_Right")
	if gun and gun.PrimaryPart then
		SoundConfig.play("Reload", gun.PrimaryPart)
	end
	task.delay(G.RELOAD_TIME, function()
		if reloading[player] ~= token then
			return
		end
		reloading[player] = nil
		player:SetAttribute("Reloading", false)
		local c = aliveCharacter(player)
		if not c or c:GetAttribute("Held") ~= "Revolver" or loaded(player) ~= kind then
			return
		end
		local a = player:GetAttribute("Ammo") or 0
		local r = pocket(player, kind)
		local take = math.min(G.CLIP - a, r)
		player:SetAttribute("Ammo", a + take)
		setPocket(player, kind, r - take)
	end)
end

local function cancelReload(player)
	if reloading[player] then
		reloading[player] = nil
		player:SetAttribute("Reloading", false)
	end
end

-- Load a different kind of bullet (nil = the next kind you have any of).
local function switchAmmo(player, want)
	local current = loaded(player)
	if want == nil then
		local start = table.find(ORDER, current) or 1
		for i = 1, #ORDER - 1 do
			local kind = ORDER[(start + i - 1) % #ORDER + 1]
			if pocket(player, kind) > 0 then
				want = kind
				break
			end
		end
		if want == nil then
			services.RoundService.notify(player, "toast", "You don't have any other bullets")
			return
		end
	end
	if not AMMO[want] or want == current then
		return
	end
	if pocket(player, want) <= 0 then
		services.RoundService.notify(player, "toast", "No " .. AMMO[want].name:lower() .. " left")
		return
	end
	cancelReload(player)
	-- empty the cylinder back into its pocket
	local inGun = player:GetAttribute("Ammo") or 0
	setPocket(player, current, pocket(player, current) + inGun)
	player:SetAttribute("Ammo", 0)
	player:SetAttribute("AmmoType", want)
	syncReserve(player)
	reload(player)
end

local function shoot(player, origin, direction)
	if typeof(origin) ~= "Vector3" or typeof(direction) ~= "Vector3" or direction.Magnitude < 0.5 then
		return
	end
	local character = aliveCharacter(player)
	local head = character and character:FindFirstChild("Head")
	if not head or character:GetAttribute("Held") ~= "Revolver" or reloading[player] then
		return
	end
	local now = os.clock()
	if lastShot[player] and now - lastShot[player] < G.FIRE_COOLDOWN * 0.8 then
		return
	end
	if (origin - head.Position).Magnitude > 8 then
		origin = head.Position
	end
	local ammo = player:GetAttribute("Ammo") or 0
	if ammo <= 0 then
		return
	end
	local kind = loaded(player)
	lastShot[player] = now
	player:SetAttribute("Ammo", ammo - 1)

	local ignore = {}
	for _, other in ipairs(Players:GetPlayers()) do
		if other.Character then
			table.insert(ignore, other.Character)
		end
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore
	local result = Workspace:Raycast(origin, direction.Unit * G.RANGE, params)
	local hitPos = result and result.Position or origin + direction.Unit * G.RANGE
	local ghostHit = false
	if result then
		local ghost = result.Instance:FindFirstAncestorWhichIsA("Model")
		local id = result.Instance:GetAttribute("GhostId") or (ghost and ghost:GetAttribute("GhostId"))
		if id then
			ghostHit = services.GhostService.hit(id, AMMO[kind].damage, player, hitPos, kind)
		end
	end
	Net.get("GunFx"):FireAllClients(player, origin, hitPos, ghostHit, result and result.Normal or nil, kind)
	-- a gunshot is loud: everything nearby hears it
	if services.GhostService.heardNoise then
		services.GhostService.heardNoise(origin, 60)
	end
end

-- Ammo boxes ---------------------------------------------------------------------------------------------

local BOX_MODEL = { Iron = "AmmoIron", Salt = "AmmoSalt", Seal = "AmmoSeal" }

-- Give `count` bullets of `kind` (capped). Returns how many were taken.
function GunService.give(player, kind, count)
	local def = AMMO[kind]
	if not def then
		return 0
	end
	local have = pocket(player, kind)
	local take = math.max(0, math.min(count, def.max - have))
	if take > 0 then
		setPocket(player, kind, have + take)
	end
	return take
end

local function ammoCrate(spot)
	-- the van's crate: tops up iron and salt (never seal rounds)
	local box = Instance.new("Part")
	box.Name = "AmmoCrate"
	box.Size = Vector3.new(2.2, 1.2, 1.4)
	box.CFrame = spot.CFrame * CFrame.new(0, box.Size.Y / 2, 0)
	box.Anchored = true
	box.Color = Color3.fromRGB(70, 74, 50)
	box.Material = Enum.Material.Metal
	local label = Instance.new("SurfaceGui")
	label.Face = Enum.NormalId.Top
	label.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	label.PixelsPerStud = 40
	local text = Instance.new("TextLabel")
	text.Size = UDim2.fromScale(1, 1)
	text.BackgroundTransparency = 1
	text.Text = "IRON · SALT"
	text.TextScaled = true
	text.Font = Enum.Font.GothamBlack
	text.TextColor3 = Color3.fromRGB(200, 180, 90)
	text.Parent = label
	label.Parent = box
	local prompt = Instance.new("ProximityPrompt")
	prompt.ObjectText = "Ammo crate"
	prompt.ActionText = "Take bullets"
	prompt.HoldDuration = 0.4
	prompt.MaxActivationDistance = 7
	prompt.Parent = box
	prompt.Triggered:Connect(function(player)
		local iron = GunService.give(player, "Iron", AMMO.Iron.max)
		local salt = GunService.give(player, "Salt", AMMO.Salt.max)
		if iron + salt == 0 then
			services.RoundService.notify(player, "toast", "Your pockets are full")
			return
		end
		SoundConfig.play("Pickup", box)
		services.RoundService.notify(player, "toast", string.format("Iron %d · Salt %d in your pockets", pocket(player, "Iron"), pocket(player, "Salt")))
	end)
	box.Parent = Workspace:FindFirstChild("Pickups") or Workspace
	table.insert(boxes, box)
	return box
end

local function ammoBox(spot, kind)
	local def = AMMO[kind]
	local model = ItemModels.build(BOX_MODEL[kind], { anchored = true, shadows = true })
	local handle = model.PrimaryPart
	model:PivotTo(spot.CFrame * CFrame.Angles(0, math.random() * math.pi * 2, 0))
	for _, p in ipairs(model:GetDescendants()) do
		if p:IsA("BasePart") then
			p.CanQuery = true
		end
	end
	local prompt = Instance.new("ProximityPrompt")
	prompt.ObjectText = def.name
	prompt.ActionText = "Take"
	prompt.HoldDuration = 0.4
	prompt.MaxActivationDistance = 7
	prompt.RequiresLineOfSight = false
	prompt.Parent = handle
	prompt.Triggered:Connect(function(player)
		if not model.Parent then
			return
		end
		local took = GunService.give(player, kind, def.pickup)
		if took <= 0 then
			services.RoundService.notify(player, "toast", "You can't carry more " .. def.name:lower())
			return
		end
		SoundConfig.play("Pickup", handle)
		services.RoundService.notify(player, "toast", string.format("+%d %s  (%d in your pocket)", took, def.name:lower(), pocket(player, kind)))
		model:Destroy()
	end)
	model.Parent = Workspace:FindFirstChild("Pickups") or Workspace
	table.insert(boxes, model)
	return model
end

function GunService.resetPickups()
	for _, b in ipairs(boxes) do
		if b.Parent then
			b:Destroy()
		end
	end
	boxes = {}
	for _, spot in ipairs(CollectionService:GetTagged("AmmoSpot")) do
		if spot:GetAttribute("Crate") == true then
			ammoCrate(spot)
		elseif not spot:GetAttribute("Reserved") and math.random() < 0.8 then
			local roll = math.random()
			ammoBox(spot, roll < 0.12 and "Seal" or (roll < 0.45 and "Salt" or "Iron"))
		end
	end
end

function GunService.refill(player)
	cancelReload(player)
	player:SetAttribute("AmmoType", "Iron")
	player:SetAttribute("Ammo", G.CLIP)
	for _, kind in ipairs(ORDER) do
		player:SetAttribute("Res_" .. kind, AMMO[kind].start)
	end
	syncReserve(player)
end

function GunService.onJoin(player)
	GunService.refill(player)
end

function GunService.onSpawn(player)
	cancelReload(player)
	if (player:GetAttribute("Ammo") or 0) == 0 and pocket(player, loaded(player)) == 0 then
		-- woke up with an empty gun: a fresh cylinder of iron
		player:SetAttribute("AmmoType", "Iron")
		player:SetAttribute("Ammo", G.CLIP)
		syncReserve(player)
	end
end

function GunService.init(allServices)
	services = allServices
end

function GunService.start()
	Net.get("Shoot").OnServerEvent:Connect(shoot)
	Net.get("Item").OnServerEvent:Connect(function(player, action, arg)
		if action == "reload" then
			reload(player)
		elseif action == "equip" then
			cancelReload(player)
		elseif action == "ammo" then
			if arg ~= nil and type(arg) ~= "string" then
				return
			end
			switchAmmo(player, arg)
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		lastShot[player] = nil
		reloading[player] = nil
	end)
	task.defer(GunService.resetPickups)
end

return GunService
