-- StarterPlayer > StarterPlayerScripts > Client > Controllers > HorrorController
-- The lights, on your screen:
--   * Everyone else's flashlight: a beam from the torch in their left hand, pointing where
--     they look (character attributes Flashlight and Aim). Your own beam is ItemController's.
--   * Flickering: lights tagged "Flicker" stutter, buzz off and back on (bulbs, fluorescent
--     tubes, street lamps, candles). Unpowered lights (attribute Powered = false) stay dark.
--   * During a hunt every light near the ghost goes wrong (rooms, lamps, street lights) and
--     your own flashlight stutters (flashlightFlicker, read by ItemController).

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Modules = ReplicatedStorage:WaitForChild("Modules")
local WeatherConfig = require(Modules:WaitForChild("WeatherConfig"))
local GameConfig = require(Modules:WaitForChild("GameConfig"))
local GhostConfig = require(Modules:WaitForChild("GhostConfig"))

local FLICKER_TAG = "Flicker"
local LAMP_TAGS = { "RoomLight", "StreetLight", FLICKER_TAG }
local DEAD_COLOR = Color3.fromRGB(55, 57, 60)

local player = Players.LocalPlayer

local HorrorController = {}

local controllers = nil
local beams = {}       -- character -> { light, glow }
local flickers = {}    -- part -> state (Flicker-tagged)
local lamps = {}       -- part -> { lights } (every light a hunt can disturb)
local hunting = {}     -- { position, action } from GhostController
local disturbed = {}   -- part -> true while a hunt is messing with it
local myFlicker = 0

-- Everyone else's flashlight ---------------------------------------------------------------------------------

local function beamFor(character)
	local entry = beams[character]
	local held = character:FindFirstChild("Held_Left")
	local lensPart = held and (held:FindFirstChild("Lens", true) or held.PrimaryPart)
	if entry and entry.light.Parent and entry.held == held then
		return entry
	end
	if entry then
		entry.attachment:Destroy()
	end
	local parent = lensPart or character:FindFirstChild("Head")
	if not parent or not parent:IsA("BasePart") then
		return nil
	end
	local F = WeatherConfig.FLASHLIGHT
	local attachment = Instance.new("Attachment")
	attachment.Name = "OtherBeam"
	attachment.Parent = parent
	local light = Instance.new("SpotLight")
	light.Face = Enum.NormalId.Front
	light.Brightness = F.Brightness * 0.9
	light.Range = F.Range * 0.8
	light.Angle = F.Angle
	light.Color = F.Color
	light.Shadows = F.Shadows
	light.Parent = attachment
	entry = { attachment = attachment, light = light, held = held, parent = parent }
	beams[character] = entry
	return entry
end

local function updateBeams()
	for _, other in ipairs(Players:GetPlayers()) do
		local c = other.Character
		if other ~= player and c and c.Parent then
			local on = c:GetAttribute("Flashlight") == true
			local entry = (on or beams[c]) and beamFor(c) or nil
			if entry then
				local aim = c:GetAttribute("Aim")
				local from = entry.parent.Position
				if typeof(aim) == "Vector3" and aim.Magnitude > 0.5 then
					entry.attachment.WorldCFrame = CFrame.lookAt(from, from + aim)
				end
				entry.light.Enabled = on and (myFlicker <= 0 or math.random() > myFlicker)
				-- their beam mode (white / UV / spirit) colours it
				local mode = c:GetAttribute("LightMode") or "White"
				if entry.mode ~= mode then
					entry.mode = mode
					local F = WeatherConfig.FLASHLIGHT
					local look = GameConfig.LIGHT_MODES[mode] or {}
					entry.light.Color = look.color or F.Color
					entry.light.Brightness = F.Brightness * 0.9 * (look.brightness or 1)
					entry.light.Range = (look.range or F.Range) * 0.8
					entry.light.Angle = look.angle or F.Angle
				end
			end
		end
	end
	for character, entry in pairs(beams) do
		if not character.Parent or not entry.attachment.Parent then
			entry.attachment:Destroy()
			beams[character] = nil
		end
	end
end

-- Lamps ---------------------------------------------------------------------------------------------------------

local function lightsOf(part)
	local lights = {}
	for _, d in ipairs(part:GetDescendants()) do
		if d:IsA("Light") then
			table.insert(lights, { light = d, brightness = d.Brightness })
		end
	end
	return lights
end

local function addLamp(part)
	if lamps[part] or not part:IsA("BasePart") then
		return
	end
	lamps[part] = { lights = lightsOf(part) }
end

local function addFlicker(part)
	if flickers[part] or not part:IsA("BasePart") then
		return
	end
	addLamp(part)
	flickers[part] = {
		lights = lamps[part].lights,
		-- house lights (HouseService) say how they look when lit; the switch/fuse state is "Powered"
		color = part:GetAttribute("LitColor") or part.Color,
		material = part:GetAttribute("LitColor") and Enum.Material.Neon or part.Material,
		speed = part:GetAttribute("FlickerSpeed") or 1,
		fire = part:GetAttribute("FlickerStyle") == "fire",
		on = true,
		nextChange = os.clock() + math.random() * 3,
		seed = math.random() * 100,
	}
end

local function setLit(part, st, level)
	for _, entry in ipairs(st.lights) do
		entry.light.Brightness = entry.brightness * level
	end
	if not st.fire then
		if level > 0.2 then
			part.Material = st.material
			part.Color = st.color
		else
			part.Material = Enum.Material.SmoothPlastic
			part.Color = DEAD_COLOR
		end
	end
end

local function updateFlickers()
	local now = os.clock()
	for part, st in pairs(flickers) do
		if not part.Parent then
			flickers[part] = nil
		elseif disturbed[part] then
			-- a hunt is handling this one
			st.dead = false
		elseif part:GetAttribute("Powered") == false then
			if not st.dead then
				st.dead = true
				st.on = false
				setLit(part, st, 0)
			end
		elseif st.fire then
			local wobble = 0.8 + 0.2 * math.sin(now * 9 + st.seed) + 0.1 * math.sin(now * 23 + st.seed)
			setLit(part, st, wobble)
		elseif st.dead or now >= st.nextChange then
			st.dead = false
			-- fluorescent: long stretches on, then a burst of stutters, sometimes a long blackout
			if st.on then
				st.on = false
				st.nextChange = now + (math.random() < 0.15 and math.random() * 2.5 + 0.5 or math.random() * 0.12 + 0.03)
				setLit(part, st, math.random() < 0.3 and 0.25 or 0)
			else
				st.on = true
				local burst = math.random() < 0.6
				st.nextChange = now + (burst and math.random() * 0.15 + 0.04 or (math.random() * 4 + 1) / st.speed)
				setLit(part, st, 1)
			end
		end
	end
end

-- Hunts make the lights go wrong ----------------------------------------------------------------------------------------

local function restoreLamp(part)
	disturbed[part] = nil
	local lamp = lamps[part]
	if not lamp then
		return
	end
	for _, entry in ipairs(lamp.lights) do
		entry.light.Brightness = entry.brightness
	end
	local st = flickers[part]
	if st then
		st.nextChange = 0
		if not st.fire and part:GetAttribute("Powered") ~= false then
			setLit(part, st, 1)
		end
	elseif part:GetAttribute("LitColor") then
		local lit = part:GetAttribute("Powered") ~= false
		part.Material = lit and Enum.Material.Neon or Enum.Material.Glass
	end
end

local function nearHunt(position)
	local best = math.huge
	for _, h in ipairs(hunting) do
		local d = (h.position - position).Magnitude
		if d < best then
			best = d
		end
	end
	return best
end

local function updateHuntLights()
	local radius = GhostConfig.FLICKER_RADIUS
	if #hunting == 0 then
		for part in pairs(disturbed) do
			restoreLamp(part)
		end
		return
	end
	for part, lamp in pairs(lamps) do
		if not part.Parent then
			lamps[part] = nil
			disturbed[part] = nil
		else
			local d = nearHunt(part.Position)
			if d < radius then
				disturbed[part] = true
				-- the closer she is, the worse it gets
				local chaos = 1 - d / radius
				local level = (math.random() < 0.35 + chaos * 0.5) and (math.random() < 0.5 and 0 or 0.15) or 1
				for _, entry in ipairs(lamp.lights) do
					entry.light.Brightness = entry.brightness * level
				end
				local st = flickers[part]
				if st and not st.fire then
					setLit(part, st, level)
				elseif part:GetAttribute("LitColor") and part:GetAttribute("Powered") ~= false then
					part.Material = level > 0.2 and Enum.Material.Neon or Enum.Material.Glass
				end
			elseif disturbed[part] then
				restoreLamp(part)
			end
		end
	end
end

-- Public --------------------------------------------------------------------------------------------------------------

-- 0 = your flashlight is fine, 1 = it's cutting out constantly (a hunting ghost is close).
function HorrorController.flashlightFlicker()
	return myFlicker
end

-- Lifecycle -------------------------------------------------------------------------------------------------------------

function HorrorController.init(all)
	controllers = all
end

function HorrorController.start()
	for _, tag in ipairs(LAMP_TAGS) do
		for _, part in ipairs(CollectionService:GetTagged(tag)) do
			if tag == FLICKER_TAG then
				addFlicker(part)
			else
				addLamp(part)
			end
		end
		CollectionService:GetInstanceAddedSignal(tag):Connect(function(part)
			if tag == FLICKER_TAG then
				addFlicker(part)
			else
				addLamp(part)
			end
		end)
	end

	local sinceHunt = 0
	RunService.RenderStepped:Connect(function(dt)
		sinceHunt = sinceHunt + dt
		if sinceHunt >= 0.07 then
			sinceHunt = 0
			local ghosts = controllers and controllers.GhostController
			hunting = ghosts and ghosts.getHunting() or {}
			local character = player.Character
			local root = character and character:FindFirstChild("HumanoidRootPart")
			myFlicker = 0
			if root then
				local d = nearHunt(root.Position)
				if d < GhostConfig.FLICKER_RADIUS then
					myFlicker = 0.15 + 0.6 * (1 - d / GhostConfig.FLICKER_RADIUS)
				end
			end
			local ok, err = pcall(updateHuntLights)
			if not ok then
				warn("[Blackwood] hunt lights: " .. tostring(err))
			end
		end
		local ok, err = pcall(updateBeams)
		if not ok then
			warn("[Blackwood] beams: " .. tostring(err))
		end
		ok, err = pcall(updateFlickers)
		if not ok then
			warn("[Blackwood] flicker: " .. tostring(err))
		end
	end)
end

return HorrorController
