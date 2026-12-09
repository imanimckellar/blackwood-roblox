-- StarterPlayer > StarterPlayerScripts > Client > Controllers > HUDController
-- Everything drawn on your screen:
--   bottom left   health, sanity and stamina
--   bottom right  your hands (flashlight / revolver / Lily's doll), ammo and battery
--   top left      the night's objectives, your team, and YOUR NIGHT (what you've done, with points)
--   top middle    the room you're in (fades in when you walk into a new one)
--   messages      toasts (right), subtitles (bottom), big banners (middle), clue pages
--   screens       the intro, "you died", the end of the night
--   the journal   J (or the gamepad's Back button): every clue found, every ghost met, notes
-- plus the low-sanity screen (colour drains, the edges darken), damage flashes, the crosshair
-- and touch buttons on phones and tablets.
-- In the manor (player attribute InMatch false) only the messages show; LobbyController draws the rest.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterGui = game:GetService("StarterGui")
local TweenService = game:GetService("TweenService")
local GuiService = game:GetService("GuiService")
local Lighting = game:GetService("Lighting")
local Workspace = game:GetService("Workspace")

local Modules = ReplicatedStorage:WaitForChild("Modules")
local GameConfig = require(Modules:WaitForChild("GameConfig"))
local ClueConfig = require(Modules:WaitForChild("ClueConfig"))
local GhostConfig = require(Modules:WaitForChild("GhostConfig"))
local SoundConfig = require(Modules:WaitForChild("SoundConfig"))
local Remotes = require(Modules:WaitForChild("Remotes"))

local player = Players.LocalPlayer

local HUDController = {}

local controllers = nil
local gameState = nil
local gui = nil
local R = {}               -- references to the pieces of the HUD
local bars = {}
local menuOpen = false
local introOpen = false
local hidden = false
local kickAmount = 0
local hitAmount = 0
local damageFlash = 0
local flashColor = Color3.new(1, 1, 1)
local flashAmount = 0
local danger = 0
local lastHealth = nil
local lastRoom = nil
local roomShownAt = 0
local bannerToken = 0
local subtitleToken = 0
local clueToken = 0
local lastAttacker = nil
local journalTab = "clues"
local journalPick = nil
local sanityFx, blurFx = nil, nil
local overlays = {}        -- other screens that take the mouse (keypad, lobby cards): name -> true
local introSeen = false
local fadeToken = 0

-- Look ------------------------------------------------------------------------------------------------------
local TEXT = Color3.fromRGB(224, 216, 198)
local DIM = Color3.fromRGB(150, 144, 130)
local PANEL = Color3.fromRGB(8, 8, 10)
local HEALTH_C = Color3.fromRGB(158, 30, 28)
local SANITY_C = Color3.fromRGB(118, 146, 196)
local STAMINA_C = Color3.fromRGB(198, 192, 172)
local BATTERY_C = Color3.fromRGB(238, 214, 140)
local GOLD = Color3.fromRGB(214, 178, 108)
local BLOODRED = Color3.fromRGB(190, 24, 20)
local PAPER = Color3.fromRGB(208, 196, 166)
local PAPER_DARK = Color3.fromRGB(188, 174, 140)
local INK = Color3.fromRGB(46, 36, 30)
local LASER_C = Color3.fromRGB(255, 70, 60)
local FLASHBANG_C = Color3.fromRGB(240, 236, 220)

local HUD_FONT = Enum.Font.Oswald
local TITLE_FONT = Enum.Font.Garamond
local TYPE_FONT = Enum.Font.SpecialElite

-- Small helpers -------------------------------------------------------------------------------------------

local function new(class, props, parent)
	local o = Instance.new(class)
	for k, v in pairs(props) do
		o[k] = v
	end
	if parent then
		o.Parent = parent
	end
	return o
end

local function text(parent, props)
	local defaults = {
		BackgroundTransparency = 1,
		Font = HUD_FONT,
		TextColor3 = TEXT,
		TextSize = 16,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Center,
		Text = "",
	}
	for k, v in pairs(props) do
		defaults[k] = v
	end
	return new("TextLabel", defaults, parent)
end

local scales = {}

-- every HUD cluster is laid out in pixels for a 1500x860 screen and scaled around its anchor
local function scaled(o)
	table.insert(scales, new("UIScale", { Scale = 1 }, o))
	return o
end

local function corner(parent, radius)
	return new("UICorner", { CornerRadius = UDim.new(0, radius or 4) }, parent)
end

local function pad(parent, x, y)
	return new("UIPadding", {
		PaddingLeft = UDim.new(0, x), PaddingRight = UDim.new(0, x),
		PaddingTop = UDim.new(0, y), PaddingBottom = UDim.new(0, y),
	}, parent)
end

local function stroke(parent, color, transparency, thickness)
	return new("UIStroke", {
		Color = color or Color3.new(0, 0, 0),
		Transparency = transparency or 0.5,
		Thickness = thickness or 1,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	}, parent)
end

local function esc(s)
	s = tostring(s or "")
	s = s:gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;")
	return s
end

local function hex(c)
	return string.format("#%02x%02x%02x", math.floor(c.R * 255), math.floor(c.G * 255), math.floor(c.B * 255))
end

local function tween(o, t, props, style)
	local tw = TweenService:Create(o, TweenInfo.new(t, style or Enum.EasingStyle.Quad, Enum.EasingDirection.Out), props)
	tw:Play()
	return tw
end

local function clock(seconds)
	seconds = math.max(0, math.floor(seconds + 0.5))
	return string.format("%d:%02d", math.floor(seconds / 60), seconds % 60)
end

local function serverNow()
	return Workspace:GetServerTimeNow()
end

local function humanoid()
	local c = player.Character
	return c and c:FindFirstChildOfClass("Humanoid")
end

local function attr(name, default)
	local v = gameState and gameState:GetAttribute(name)
	if v == nil then
		return default
	end
	return v
end

local function playUi(name)
	pcall(SoundConfig.play, name)
end

-- Bars --------------------------------------------------------------------------------------------------------

local function makeBar(parent, name, y, color, caption, height)
	local holder = new("Frame", { Name = name, BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 18), Position = UDim2.fromOffset(0, y) }, parent)
	text(holder, { Name = "Caption", Text = caption, Size = UDim2.new(0, 66, 1, 0), TextSize = 14, TextColor3 = DIM })
	local back = new("Frame", {
		Name = "Back", BackgroundColor3 = Color3.fromRGB(18, 18, 20), BackgroundTransparency = 0.25, BorderSizePixel = 0,
		Position = UDim2.new(0, 68, 0.5, -(height or 7) / 2), Size = UDim2.new(1, -112, 0, height or 7),
	}, holder)
	stroke(back, Color3.new(0, 0, 0), 0.3)
	local lag = new("Frame", { Name = "Lag", BackgroundColor3 = Color3.fromRGB(230, 214, 186), BackgroundTransparency = 0.45, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1) }, back)
	local fill = new("Frame", { Name = "Fill", BackgroundColor3 = color, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1) }, back)
	new("UIGradient", { Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.25), NumberSequenceKeypoint.new(1, 0) }) }, fill)
	local value = text(holder, { Name = "Value", Text = "100", Position = UDim2.new(1, -40, 0, 0), Size = UDim2.new(0, 40, 1, 0), TextXAlignment = Enum.TextXAlignment.Right, TextSize = 15 })
	local bar = { holder = holder, fill = fill, lag = lag, value = value, color = color, shown = 1, lagShown = 1, lagHold = 0 }
	bars[name] = bar
	return bar
end

local function setBar(bar, target, dt, valueText)
	target = math.clamp(target, 0, 1)
	bar.shown = bar.shown + (target - bar.shown) * math.min(1, dt * 12)
	if target < bar.lagShown - 0.001 then
		bar.lagHold = bar.lagHold + dt
		if bar.lagHold > 0.6 then
			bar.lagShown = math.max(target, bar.lagShown - dt * 0.35)
		end
	else
		bar.lagHold = 0
		bar.lagShown = target
	end
	bar.fill.Size = UDim2.fromScale(bar.shown, 1)
	bar.lag.Size = UDim2.fromScale(bar.lagShown, 1)
	if valueText then
		bar.value.Text = valueText
	end
end

-- Building the HUD ---------------------------------------------------------------------------------------------

local function buildVignette(parent, name, color, zindex)
	local holder = new("Frame", { Name = name, BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = zindex }, parent)
	local sides = {
		{ UDim2.fromScale(0, 0), UDim2.fromScale(1, 0.42), 90 },
		{ UDim2.fromScale(0, 0.58), UDim2.fromScale(1, 0.42), 270 },
		{ UDim2.fromScale(0, 0), UDim2.fromScale(0.34, 1), 0 },
		{ UDim2.fromScale(0.66, 0), UDim2.fromScale(0.34, 1), 180 },
	}
	local frames = {}
	for i, s in ipairs(sides) do
		local f = new("Frame", { Name = "Edge" .. i, BackgroundColor3 = color, BorderSizePixel = 0, BackgroundTransparency = 1, Position = s[1], Size = s[2], ZIndex = zindex }, holder)
		new("UIGradient", {
			Rotation = s[3],
			Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.55, 0.75), NumberSequenceKeypoint.new(1, 1) }),
		}, f)
		table.insert(frames, f)
	end
	return frames
end

local function setVignette(frames, strength, color)
	local t = 1 - math.clamp(strength, 0, 1)
	for _, f in ipairs(frames) do
		f.BackgroundTransparency = t
		if color then
			f.BackgroundColor3 = color
		end
	end
end

local function buildVitals()
	local f = new("Frame", { Name = "Vitals", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 28, 1, -26), Size = UDim2.fromOffset(300, 64) }, R.hud)
	makeBar(f, "Health", 0, HEALTH_C, "HEALTH", 8)
	makeBar(f, "Sanity", 22, SANITY_C, "SANITY", 8)
	local stamina = makeBar(f, "Stamina", 44, STAMINA_C, "STAMINA", 4)
	stamina.value.Visible = false
	R.vitals = scaled(f)
end

local function slot(parent, index, name, x)
	local s = new("Frame", { Name = "Slot" .. index, BackgroundColor3 = PANEL, BackgroundTransparency = 0.5, BorderSizePixel = 0, Position = UDim2.fromOffset(x, 0), Size = UDim2.fromOffset(92, 40) }, parent)
	corner(s, 3)
	local st = stroke(s, TEXT, 0.85, 1)
	text(s, { Name = "Key", Text = tostring(index), Position = UDim2.fromOffset(6, 2), Size = UDim2.fromOffset(14, 14), TextSize = 12, TextColor3 = DIM })
	text(s, { Name = "Name", Text = name, Position = UDim2.fromOffset(0, 10), Size = UDim2.new(1, 0, 1, -10), TextSize = 14, TextXAlignment = Enum.TextXAlignment.Center })
	return { frame = s, stroke = st }
end

local function buildGear()
	local f = new("Frame", { Name = "Gear", BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -28, 1, -26), Size = UDim2.fromOffset(380, 142) }, R.hud)
	local slots = new("Frame", { Name = "Slots", BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 40), Position = UDim2.fromOffset(0, 0) }, f)
	R.slots = {
		slot(slots, 1, "FLASHLIGHT", 88),
		slot(slots, 2, "REVOLVER", 188),
		slot(slots, 3, "LILY'S DOLL", 288),
	}
	R.slots[3].frame.Visible = false
	-- ammo
	local ammo = new("Frame", { Name = "Ammo", BackgroundTransparency = 1, Position = UDim2.fromOffset(0, 48), Size = UDim2.new(1, 0, 0, 44) }, f)
	R.ammoCount = text(ammo, { Name = "Count", Text = "6", Font = HUD_FONT, TextSize = 40, Size = UDim2.new(0, 60, 1, 0), Position = UDim2.new(1, -150, 0, 0), TextXAlignment = Enum.TextXAlignment.Right })
	R.ammoReserve = text(ammo, { Name = "Reserve", Text = "/ 18", TextSize = 20, TextColor3 = DIM, Size = UDim2.new(0, 60, 0, 24), Position = UDim2.new(1, -86, 0, 14) })
	R.pips = {}
	for i = 1, GameConfig.GUN.CLIP do
		local pip = new("Frame", { Name = "Pip" .. i, BackgroundColor3 = GOLD, BorderSizePixel = 0, Size = UDim2.fromOffset(5, 14), Position = UDim2.new(1, -160 - (GameConfig.GUN.CLIP - i + 1) * 9, 0, 16) }, ammo)
		corner(pip, 2)
		R.pips[i] = pip
	end
	R.reloading = text(ammo, { Name = "Reloading", Text = "RELOADING", TextSize = 14, TextColor3 = GOLD, Size = UDim2.new(0, 120, 0, 14), Position = UDim2.new(1, -120, 0, -4), TextXAlignment = Enum.TextXAlignment.Right, Visible = false })
	-- what's loaded, and what's in your pockets (Q switches)
	R.ammoKind = text(ammo, { Name = "Kind", Text = "IRON", Font = HUD_FONT, TextSize = 20, Position = UDim2.fromOffset(0, 2), Size = UDim2.fromOffset(160, 22) })
	R.pockets = text(ammo, { Name = "Pockets", Text = "", RichText = true, TextSize = 13, TextColor3 = DIM, Position = UDim2.fromOffset(0, 24), Size = UDim2.fromOffset(165, 16) })
	R.ammo = ammo
	-- battery
	local battery = new("Frame", { Name = "Battery", BackgroundTransparency = 1, Position = UDim2.fromOffset(0, 98), Size = UDim2.new(1, 0, 0, 22) }, f)
	R.lightState = text(battery, { Name = "State", Text = "WHITE  ON", TextSize = 14, Size = UDim2.fromOffset(110, 22), TextColor3 = DIM })
	local cell = new("Frame", { Name = "Cell", BackgroundColor3 = Color3.fromRGB(18, 18, 20), BackgroundTransparency = 0.2, BorderSizePixel = 0, Position = UDim2.fromOffset(116, 5), Size = UDim2.new(1, -170, 0, 12) }, battery)
	stroke(cell, TEXT, 0.6)
	corner(cell, 2)
	new("Frame", { Name = "Nub", BackgroundColor3 = TEXT, BackgroundTransparency = 0.4, BorderSizePixel = 0, Position = UDim2.new(1, 2, 0.5, -3), Size = UDim2.fromOffset(3, 6) }, cell)
	R.batteryFill = new("Frame", { Name = "Fill", BackgroundColor3 = BATTERY_C, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1) }, cell)
	pad(cell, 2, 2)
	R.batteryValue = text(battery, { Name = "Value", Text = "100%", TextSize = 15, Position = UDim2.new(1, -44, 0, 0), Size = UDim2.fromOffset(44, 22), TextXAlignment = Enum.TextXAlignment.Right })
	local touchOnly = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
	R.gearHint = text(f, {
		Name = "Hint", Text = touchOnly and "" or "T  change the beam      Q  change bullets", TextSize = 12, TextColor3 = DIM, TextTransparency = 0.25,
		Position = UDim2.fromOffset(0, 124), Size = UDim2.new(1, 0, 0, 16), TextXAlignment = Enum.TextXAlignment.Right,
	})
	R.gear = scaled(f)
end

-- The shop's gear: the Ghost Laser's charge and how many flashbangs you carry (only if you have them).
local function abilityPill(parent, name, color, key)
	local f = new("Frame", { Name = name, BackgroundColor3 = PANEL, BackgroundTransparency = 0.45, BorderSizePixel = 0, Size = UDim2.fromOffset(186, 34), Visible = false }, parent)
	corner(f, 4)
	local st = stroke(f, color, 0.6, 1)
	local touchOnly = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
	text(f, { Name = "Key", Text = touchOnly and "" or key, TextSize = 13, TextColor3 = DIM, Position = UDim2.fromOffset(9, 0), Size = UDim2.fromOffset(16, 34) })
	local label = text(f, { Name = "Label", Text = "", TextSize = 15, TextColor3 = color, Position = UDim2.fromOffset(touchOnly and 10 or 26, 0), Size = UDim2.new(1, -34, 1, 0) })
	return { frame = f, stroke = st, label = label }
end

local function buildAbilities()
	local f = new("Frame", { Name = "Abilities", BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -28, 1, -176), Size = UDim2.fromOffset(380, 34) }, R.hud)
	R.laserPill = abilityPill(f, "Laser", LASER_C, "V")
	R.laserPill.label.Text = "LASER"
	local cell = new("Frame", { Name = "Charge", BackgroundColor3 = Color3.fromRGB(18, 18, 20), BackgroundTransparency = 0.2, BorderSizePixel = 0, Position = UDim2.new(1, -96, 0.5, -5), Size = UDim2.fromOffset(86, 10) }, R.laserPill.frame)
	corner(cell, 2)
	R.laserFill = new("Frame", { Name = "Fill", BackgroundColor3 = LASER_C, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1) }, cell)
	corner(R.laserFill, 2)
	R.flashPill = abilityPill(f, "Flashbang", FLASHBANG_C, "G")
	R.flashPill.frame.Position = UDim2.fromOffset(194, 0)
	R.abilities = scaled(f)
end

local function updateAbilities(character)
	local hasLaser = player:GetAttribute("HasLaser") == true
	local bangs = player:GetAttribute("Flashbangs") or 0
	R.laserPill.frame.Visible = hasLaser
	R.laserPill.frame.Position = UDim2.fromOffset(bangs > 0 and 0 or 194, 0)
	if hasLaser then
		local charge = math.clamp(player:GetAttribute("LaserCharge") or 1, 0, 1)
		local firing = character ~= nil and character:GetAttribute("Laser") == true
		R.laserFill.Size = UDim2.fromScale(charge, 1)
		R.laserFill.BackgroundColor3 = charge < GameConfig.LASER.MIN_CHARGE and DIM or LASER_C
		R.laserPill.stroke.Transparency = firing and 0 or 0.6
		R.laserPill.frame.BackgroundTransparency = firing and 0.2 or 0.45
	end
	R.flashPill.frame.Visible = bangs > 0
	R.flashPill.label.Text = "FLASHBANG  x" .. tostring(bangs)
	if R.touchLaser then
		R.touchLaser.Visible = hasLaser
		R.touchBang.Visible = bangs > 0
	end
end

local function buildObjectives()
	local f = new("Frame", { Name = "Objectives", BackgroundTransparency = 1, Position = UDim2.fromOffset(28, 74), Size = UDim2.fromOffset(420, 330) }, R.hud)
	R.night = text(f, { Name = "Night", Text = "NIGHT 1", TextSize = 22, Font = TITLE_FONT, TextColor3 = GOLD, Size = UDim2.new(1, 0, 0, 26) })
	R.objectiveList = text(f, {
		Name = "List", RichText = true, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, TextSize = 16, LineHeight = 1.15,
		Position = UDim2.fromOffset(0, 30), Size = UDim2.new(1, 0, 0, 220),
	})
	new("UIStroke", { Color = Color3.new(0, 0, 0), Transparency = 0.55, Thickness = 1 }, R.objectiveList)
	R.team = text(f, {
		Name = "Team", RichText = true, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, TextSize = 14, TextColor3 = DIM,
		Position = UDim2.fromOffset(0, 256), Size = UDim2.new(1, 0, 0, 74),
	})
	-- YOUR NIGHT: what you've done this night (player attributes Stat_<key>, GameConfig.STATS)
	local yn = new("Frame", {
		Name = "YourNight", BackgroundColor3 = PANEL, BackgroundTransparency = 0.5, BorderSizePixel = 0,
		Position = UDim2.fromOffset(0, 338), Size = UDim2.fromOffset(310, 0), AutomaticSize = Enum.AutomaticSize.Y,
	}, f)
	corner(yn, 6)
	pad(yn, 10, 7)
	stroke(yn, GOLD, 0.78, 1)
	text(yn, { Name = "Title", Text = "YOUR NIGHT", Font = TITLE_FONT, TextSize = 18, TextColor3 = GOLD, Size = UDim2.new(1, 0, 0, 20) })
	R.nightScore = text(yn, { Name = "Score", Text = "0", Font = HUD_FONT, TextSize = 18, TextColor3 = GOLD, Size = UDim2.new(1, 0, 0, 20), TextXAlignment = Enum.TextXAlignment.Right })
	local grid = new("Frame", { Name = "Stats", BackgroundTransparency = 1, Position = UDim2.fromOffset(0, 24), Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y }, yn)
	new("UIGridLayout", { CellSize = UDim2.new(0.5, -5, 0, 18), CellPadding = UDim2.fromOffset(10, 2), SortOrder = Enum.SortOrder.LayoutOrder }, grid)
	R.nightGrid = grid
	R.nightCells = {}
	for i, def in ipairs(GameConfig.STATS) do
		local cell = new("Frame", { Name = def.key, BackgroundTransparency = 1, LayoutOrder = i, Visible = not def.hideZero }, grid)
		local label = text(cell, { Name = "Label", Text = def.label, TextSize = 14, TextColor3 = DIM, Size = UDim2.new(1, -28, 1, 0), TextTruncate = Enum.TextTruncate.AtEnd })
		local value = text(cell, { Name = "Value", Text = "0", TextSize = 15, TextColor3 = DIM, Position = UDim2.new(1, -28, 0, 0), Size = UDim2.new(0, 28, 1, 0), TextXAlignment = Enum.TextXAlignment.Right })
		R.nightCells[def.key] = { cell = cell, label = label, value = value, def = def, shown = -1 }
	end
	R.yourNight = yn
	-- the feed: what you just did and what it was worth, under the panel
	R.feed = new("Frame", { Name = "Feed", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0, 0), Position = UDim2.fromOffset(0, 520), Size = UDim2.fromOffset(340, 96) }, f)
	new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, VerticalAlignment = Enum.VerticalAlignment.Top, Padding = UDim.new(0, 2) }, R.feed)
	R.objectives = scaled(f)
	-- the room you're in
	R.room = text(R.hud, {
		Name = "Room", Text = "", Font = TITLE_FONT, TextSize = 22, TextColor3 = TEXT, TextTransparency = 1, AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 26), Size = UDim2.fromOffset(600, 28), TextXAlignment = Enum.TextXAlignment.Center,
	})
	new("UIStroke", { Color = Color3.new(0, 0, 0), Transparency = 0.4 }, R.room)
	scaled(R.room)
	-- the last minute
	R.survive = text(R.hud, {
		Name = "Survive", Text = "", Font = TITLE_FONT, TextSize = 40, TextColor3 = BLOODRED, AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 58), Size = UDim2.fromOffset(500, 44), TextXAlignment = Enum.TextXAlignment.Center, Visible = false,
	})
	new("UIStroke", { Color = Color3.new(0, 0, 0), Transparency = 0.2 }, R.survive)
	scaled(R.survive)
end

local function buildCrosshair()
	local c = new("Frame", { Name = "Crosshair", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(60, 60) }, R.hud)
	R.dot = new("Frame", { Name = "Dot", BackgroundColor3 = TEXT, BackgroundTransparency = 0.25, BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(3, 3) }, c)
	corner(R.dot, 2)
	R.ticks = {}
	for i = 1, 4 do
		local horizontal = i <= 2
		local t = new("Frame", {
			Name = "Tick" .. i, BackgroundColor3 = TEXT, BackgroundTransparency = 0.3, BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5),
			Size = horizontal and UDim2.fromOffset(7, 2) or UDim2.fromOffset(2, 7),
		}, c)
		R.ticks[i] = t
	end
	R.hits = {}
	for i = 1, 4 do
		local h = new("Frame", {
			Name = "Hit" .. i, BackgroundColor3 = Color3.fromRGB(255, 236, 220), BackgroundTransparency = 1, BorderSizePixel = 0,
			AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(9, 2), Rotation = (i % 2 == 0) and -45 or 45,
		}, c)
		R.hits[i] = h
	end
	R.crosshair = scaled(c)
end

local function buildMessages()
	R.toasts = new("Frame", { Name = "Toasts", BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -28, 0, 24), Size = UDim2.fromOffset(380, 300) }, R.messages)
	new("UIListLayout", { Padding = UDim.new(0, 6), HorizontalAlignment = Enum.HorizontalAlignment.Right, SortOrder = Enum.SortOrder.LayoutOrder }, R.toasts)
	scaled(R.toasts)
	R.subtitle = text(R.messages, {
		Name = "Subtitle", RichText = true, TextWrapped = true, Font = Enum.Font.GothamMedium, TextSize = 20, TextXAlignment = Enum.TextXAlignment.Center,
		AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -150), Size = UDim2.fromOffset(820, 60), TextTransparency = 1,
		TextYAlignment = Enum.TextYAlignment.Bottom,
	})
	R.subtitleStroke = new("UIStroke", { Color = Color3.new(0, 0, 0), Transparency = 1, Thickness = 1.5 }, R.subtitle)
	scaled(R.subtitle)
	local banner = new("Frame", { Name = "Banner", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.36), Size = UDim2.fromOffset(900, 150) }, R.messages)
	R.bannerTitle = text(banner, { Name = "Title", Font = TITLE_FONT, TextSize = 72, TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.new(1, 0, 0, 80), TextTransparency = 1 })
	R.bannerTitleStroke = new("UIStroke", { Color = Color3.new(0, 0, 0), Transparency = 1, Thickness = 2 }, R.bannerTitle)
	R.bannerSub = text(banner, { Name = "Sub", Font = TYPE_FONT, TextSize = 22, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Center, TextYAlignment = Enum.TextYAlignment.Top, Position = UDim2.fromOffset(0, 86), Size = UDim2.new(1, 0, 0, 60), TextTransparency = 1, TextColor3 = DIM })
	R.bannerSubStroke = new("UIStroke", { Color = Color3.new(0, 0, 0), Transparency = 1 }, R.bannerSub)
	R.banner = scaled(banner)
	-- a clue you just picked up
	local card = new("TextButton", {
		Name = "ClueCard", AutoButtonColor = false, Text = "", BackgroundColor3 = PAPER, BorderSizePixel = 0, AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -40, 0.5, 0), Size = UDim2.fromOffset(360, 300), Visible = false, Rotation = 1.5,
	}, R.messages)
	new("UIGradient", { Color = ColorSequence.new(PAPER, PAPER_DARK), Rotation = 70 }, card)
	stroke(card, Color3.fromRGB(60, 46, 30), 0.4, 1)
	pad(card, 18, 16)
	R.clueTitle = text(card, { Name = "Title", Font = TYPE_FONT, TextColor3 = INK, TextSize = 20, TextWrapped = true, Size = UDim2.new(1, 0, 0, 26) })
	R.clueBody = text(card, { Name = "Body", Font = TYPE_FONT, TextColor3 = INK, TextSize = 15, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, Position = UDim2.fromOffset(0, 34), Size = UDim2.new(1, 0, 1, -58) })
	text(card, { Name = "Hint", Font = TYPE_FONT, TextColor3 = Color3.fromRGB(110, 90, 70), TextSize = 13, Text = "added to your journal (J)", AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1), Size = UDim2.new(1, 0, 0, 18), TextXAlignment = Enum.TextXAlignment.Right })
	R.clueCard = scaled(card)
end

local function tabButton(parent, name, label, x)
	local b = new("TextButton", {
		Name = name, AutoButtonColor = false, BackgroundTransparency = 1, Text = label, Font = TYPE_FONT, TextSize = 18, TextColor3 = INK,
		Position = UDim2.fromOffset(x, 0), Size = UDim2.fromOffset(110, 30),
	}, parent)
	new("Frame", { Name = "Underline", BackgroundColor3 = INK, BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.fromScale(0.5, 1), Size = UDim2.new(0.7, 0, 0, 2), Visible = false }, b)
	return b
end

local function buildJournal()
	local back = new("TextButton", {
		Name = "Journal", AutoButtonColor = false, Text = "", Modal = true, BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 0.35,
		Size = UDim2.fromScale(1, 1), Visible = false, ZIndex = 20,
	}, gui)
	local book = new("Frame", { Name = "Book", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(940, 590), ZIndex = 20 }, back)
	R.bookScale = new("UIScale", { Scale = 1 }, book)
	local cover = new("Frame", { Name = "Cover", BackgroundColor3 = Color3.fromRGB(58, 24, 20), BorderSizePixel = 0, Position = UDim2.fromOffset(-14, -14), Size = UDim2.new(1, 28, 1, 28), ZIndex = 20 }, book)
	corner(cover, 8)
	stroke(cover, Color3.new(0, 0, 0), 0.2, 2)
	local pages = {}
	for i = 1, 2 do
		local p = new("Frame", {
			Name = i == 1 and "LeftPage" or "RightPage", BackgroundColor3 = PAPER, BorderSizePixel = 0, ZIndex = 21,
			Position = UDim2.new((i - 1) * 0.5, i == 1 and 0 or 2, 0, 0), Size = UDim2.new(0.5, -2, 1, 0),
		}, book)
		new("UIGradient", { Color = ColorSequence.new(i == 1 and PAPER_DARK or PAPER, i == 1 and PAPER or PAPER_DARK), Rotation = 0 }, p)
		pad(p, 30, 24)
		pages[i] = p
	end
	new("Frame", { Name = "Spine", BackgroundColor3 = Color3.fromRGB(90, 70, 50), BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, 0), Size = UDim2.new(0, 4, 1, 0), ZIndex = 22 }, book)
	-- left page: tabs + list
	local left = pages[1]
	local tabs = new("Frame", { Name = "Tabs", BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 30), ZIndex = 22 }, left)
	R.tabs = {
		clues = tabButton(tabs, "Clues", "CLUES", 0),
		ghosts = tabButton(tabs, "Ghosts", "GHOSTS", 128),
		notes = tabButton(tabs, "Notes", "NOTES", 256),
	}
	for _, b in pairs(R.tabs) do
		b.ZIndex = 22
		b.Underline.ZIndex = 22
	end
	R.journalCount = text(left, { Name = "Count", Font = TYPE_FONT, TextColor3 = Color3.fromRGB(100, 80, 60), TextSize = 14, Position = UDim2.fromOffset(0, 36), Size = UDim2.new(1, 0, 0, 18), ZIndex = 22 })
	R.journalList = new("ScrollingFrame", {
		Name = "List", BackgroundTransparency = 1, BorderSizePixel = 0, Position = UDim2.fromOffset(0, 62), Size = UDim2.new(1, 0, 1, -62),
		CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollBarThickness = 4, ScrollBarImageColor3 = INK, ZIndex = 22,
	}, left)
	new("UIListLayout", { Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder }, R.journalList)
	-- right page: the entry
	local right = pages[2]
	R.entryTitle = text(right, { Name = "Title", Font = TYPE_FONT, TextColor3 = INK, TextSize = 24, TextWrapped = true, Size = UDim2.new(1, 0, 0, 34), ZIndex = 22 })
	R.entryMeta = text(right, { Name = "Meta", Font = TYPE_FONT, TextColor3 = Color3.fromRGB(110, 90, 70), TextSize = 14, Position = UDim2.fromOffset(0, 36), Size = UDim2.new(1, 0, 0, 18), ZIndex = 22 })
	local scroll = new("ScrollingFrame", {
		Name = "BodyScroll", BackgroundTransparency = 1, BorderSizePixel = 0, Position = UDim2.fromOffset(0, 64), Size = UDim2.new(1, 0, 1, -94),
		CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollBarThickness = 4, ScrollBarImageColor3 = INK, ZIndex = 22,
	}, right)
	R.entryBody = text(scroll, {
		Name = "Body", Font = TYPE_FONT, TextColor3 = INK, TextSize = 17, TextWrapped = true, RichText = true, LineHeight = 1.2,
		TextYAlignment = Enum.TextYAlignment.Top, Size = UDim2.new(1, -8, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, ZIndex = 22,
	})
	text(right, { Name = "Hint", Font = TYPE_FONT, TextColor3 = Color3.fromRGB(110, 90, 70), TextSize = 13, Text = "J to close", AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1), Size = UDim2.new(1, 0, 0, 18), TextXAlignment = Enum.TextXAlignment.Right, ZIndex = 22 })
	local close = new("TextButton", {
		Name = "Close", AutoButtonColor = true, Text = "X", Font = Enum.Font.GothamBold, TextSize = 16, TextColor3 = PAPER,
		BackgroundColor3 = Color3.fromRGB(58, 24, 20), AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 22, 0, -22), Size = UDim2.fromOffset(34, 34), ZIndex = 25,
	}, book)
	corner(close, 17)
	R.journalClose = close
	R.journal = back
end

local INTRO_TIPS = "You are the hunter. Restore the power, follow the UV prints, gather the seal. When the lights stutter she is hunting: salt stops her, the blue beam drives her back, a seal round binds her."

local function buildIntro()
	local f = new("TextButton", { Name = "Intro", AutoButtonColor = false, Text = "", Modal = true, BackgroundColor3 = Color3.new(0, 0, 0), BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), ZIndex = 40 }, gui)
	local inner = new("Frame", { Name = "Inner", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(900, 560), ZIndex = 40 }, f)
	R.introScale = new("UIScale", { Scale = 1 }, inner)
	R.introTitle = text(inner, { Name = "Title", Text = "B L A C K W O O D", Font = TITLE_FONT, TextSize = 86, TextColor3 = Color3.fromRGB(200, 190, 170), TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.new(1, 0, 0, 100), ZIndex = 40, TextTransparency = 1 })
	local story = table.concat(ClueConfig.INTRO.lines, "\n\n")
	R.introStory = text(inner, { Name = "Story", Text = story, Font = TYPE_FONT, TextSize = 21, TextWrapped = true, TextColor3 = DIM, TextXAlignment = Enum.TextXAlignment.Center, TextYAlignment = Enum.TextYAlignment.Top, Position = UDim2.fromOffset(60, 120), Size = UDim2.new(1, -120, 0, 120), ZIndex = 40, TextTransparency = 1 })
	local controls
	if UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled then
		controls = "Move with the left stick, look by dragging. Your flashlight, revolver, journal and the rest are the buttons on the right."
	else
		controls = "WASD move   ·   SHIFT run   ·   C crouch   ·   F flashlight   ·   T beam (white, UV, spirit)   ·   2 revolver   ·   1 put it away\n"
			.. "CLICK shoot   ·   RIGHT CLICK aim   ·   R reload   ·   Q bullets   ·   E interact (hold)   ·   J journal"
	end
	R.introControls = text(inner, { Name = "Controls", Text = controls, Font = HUD_FONT, TextSize = 19, TextWrapped = true, TextColor3 = Color3.fromRGB(150, 142, 128), TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.fromOffset(0, 300), Size = UDim2.new(1, 0, 0, 60), ZIndex = 40, TextTransparency = 1 })
	R.introTips = text(inner, {
		Name = "Tips", Font = TYPE_FONT, TextSize = 18, TextWrapped = true, TextColor3 = Color3.fromRGB(150, 60, 50), TextXAlignment = Enum.TextXAlignment.Center,
		Text = INTRO_TIPS,
		Position = UDim2.fromOffset(60, 366), Size = UDim2.new(1, -120, 0, 72), ZIndex = 40, TextTransparency = 1,
	})
	local go = new("TextButton", {
		Name = "Begin", Text = "ENTER BLACKWOOD", Font = TITLE_FONT, TextSize = 28, TextColor3 = TEXT, AutoButtonColor = true,
		BackgroundColor3 = Color3.fromRGB(70, 16, 14), BackgroundTransparency = 1, TextTransparency = 1, AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 450), Size = UDim2.fromOffset(320, 56), ZIndex = 41,
	}, inner)
	corner(go, 4)
	R.introStroke = stroke(go, Color3.fromRGB(200, 60, 50), 1, 1)
	R.introButton = go
	R.intro = f
	f.Visible = false
end

local function buildDeath()
	local f = new("Frame", { Name = "Death", BackgroundColor3 = Color3.fromRGB(14, 0, 0), BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), Visible = false, ZIndex = 30 }, gui)
	R.deathTitle = text(f, { Name = "Title", Text = "YOU DIED", Font = TITLE_FONT, TextSize = 90, TextColor3 = Color3.fromRGB(150, 20, 18), TextXAlignment = Enum.TextXAlignment.Center, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.42), Size = UDim2.fromOffset(900, 100), ZIndex = 30, TextTransparency = 1 })
	R.deathSub = text(f, { Name = "Sub", Text = "", Font = TYPE_FONT, TextSize = 22, TextColor3 = DIM, TextXAlignment = Enum.TextXAlignment.Center, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.52), Size = UDim2.fromOffset(900, 30), ZIndex = 30, TextTransparency = 1 })
	R.deathCount = text(f, { Name = "Count", Text = "", Font = HUD_FONT, TextSize = 18, TextColor3 = Color3.fromRGB(120, 110, 100), TextXAlignment = Enum.TextXAlignment.Center, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.6), Size = UDim2.fromOffset(900, 24), ZIndex = 30, TextTransparency = 1 })
	for _, o in ipairs({ R.deathTitle, R.deathSub, R.deathCount }) do
		scaled(o)
	end
	R.death = f
	R.endInfo = text(gui, { Name = "EndInfo", Text = "", Font = HUD_FONT, TextSize = 18, TextColor3 = DIM, TextXAlignment = Enum.TextXAlignment.Center, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0.36, 160), Size = UDim2.fromOffset(900, 80), Visible = false, ZIndex = 12 })
	new("UIStroke", { Color = Color3.new(0, 0, 0), Transparency = 0.3 }, R.endInfo)
	scaled(R.endInfo)
end

-- Touch buttons ---------------------------------------------------------------------------------------------------

local function touchButton(parent, name, label, position, size, onDown, onUp)
	local b = new("TextButton", {
		Name = name, Text = label, Font = HUD_FONT, TextSize = 14, TextColor3 = TEXT, AutoButtonColor = false,
		BackgroundColor3 = PANEL, BackgroundTransparency = 0.45, Position = position, Size = UDim2.fromOffset(size, size), AnchorPoint = Vector2.new(0.5, 0.5),
	}, parent)
	corner(b, size / 2)
	stroke(b, TEXT, 0.7)
	b.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.Touch then
			b.BackgroundTransparency = 0.2
			if onDown then
				onDown()
			end
		end
	end)
	b.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.Touch then
			b.BackgroundTransparency = 0.45
			if onUp then
				onUp()
			end
		end
	end)
	return b
end

local function buildTouch()
	if not UserInputService.TouchEnabled then
		return
	end
	local f = new("Frame", { Name = "Touch", BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -20, 1, -160), Size = UDim2.fromOffset(260, 260) }, R.hud)
	local items = function()
		return controllers and controllers.ItemController
	end
	local movement = function()
		return controllers and controllers.MovementController
	end
	touchButton(f, "Shoot", "SHOOT", UDim2.fromOffset(200, 190), 90, function()
		local ic = items()
		if ic then
			if player.Character and player.Character:GetAttribute("Held") ~= "Revolver" then
				ic.equip(2)
			else
				ic.shoot()
			end
		end
	end)
	touchButton(f, "Aim", "AIM", UDim2.fromOffset(96, 214), 62, function()
		local ic = items()
		if ic then
			ic.setAiming(true)
		end
	end, function()
		local ic = items()
		if ic then
			ic.setAiming(false)
		end
	end)
	touchButton(f, "Reload", "RELOAD", UDim2.fromOffset(214, 96), 58, function()
		local ic = items()
		if ic then
			ic.reload()
		end
	end)
	touchButton(f, "Light", "LIGHT", UDim2.fromOffset(120, 130), 58, function()
		local ic = items()
		if ic then
			ic.toggleFlashlight()
		end
	end)
	touchButton(f, "Beam", "BEAM", UDim2.fromOffset(120, 64), 50, function()
		local ic = items()
		if ic then
			ic.cycleLight()
		end
	end)
	-- the shop's gear (hidden until you own it)
	local abilities = function()
		return controllers and controllers.AbilityController
	end
	R.touchLaser = touchButton(f, "Laser", "LASER", UDim2.fromOffset(40, 24), 50, function()
		local ac = abilities()
		if ac then
			ac.setLaser(true)
		end
	end, function()
		local ac = abilities()
		if ac then
			ac.setLaser(false)
		end
	end)
	R.touchBang = touchButton(f, "Bang", "BANG", UDim2.fromOffset(132, 4), 46, function()
		local ac = abilities()
		if ac then
			ac.throw()
		end
	end)
	R.touchLaser.Visible = false
	R.touchBang.Visible = false
	touchButton(f, "Bullets", "AMMO", UDim2.fromOffset(40, 86), 50, function()
		local ic = items()
		if ic then
			ic.cycleAmmo()
		end
	end)
	touchButton(f, "Holster", "GUN", UDim2.fromOffset(214, 28), 50, function()
		local ic = items()
		if ic then
			ic.equip((player.Character and player.Character:GetAttribute("Held") == "Revolver") and 1 or 2)
		end
	end)
	local runOn = false
	local run
	run = touchButton(f, "Run", "RUN", UDim2.fromOffset(30, 214), 52, function()
		local mc = movement()
		runOn = not runOn
		if mc then
			mc.setSprint(runOn)
		end
		run.TextColor3 = runOn and GOLD or TEXT
	end)
	touchButton(f, "Crouch", "CROUCH", UDim2.fromOffset(30, 150), 52, function()
		local mc = movement()
		if mc then
			mc.toggleCrouch()
		end
	end)
	scaled(touchButton(R.hud, "JournalButton", "J", UDim2.new(1, -46, 0, 250), 48, function()
		HUDController.toggleJournal()
	end))
	R.touch = scaled(f)
end

-- Journal ----------------------------------------------------------------------------------------------------------

local function clearList()
	for _, c in ipairs(R.journalList:GetChildren()) do
		if c:IsA("GuiObject") then
			c:Destroy()
		end
	end
end

local function listEntry(order, title, sub, enabled, onClick, selected)
	local b = new("TextButton", {
		Name = "Entry" .. order, LayoutOrder = order, AutoButtonColor = false, Text = "", BackgroundColor3 = INK,
		BackgroundTransparency = selected and 0.85 or 1, Size = UDim2.new(1, -8, 0, sub and 44 or 30), ZIndex = 22,
	}, R.journalList)
	corner(b, 3)
	text(b, { Name = "Title", Text = title, Font = TYPE_FONT, TextSize = 17, TextColor3 = enabled and INK or Color3.fromRGB(140, 124, 100), Position = UDim2.fromOffset(8, 2), Size = UDim2.new(1, -16, 0, 24), ZIndex = 22, TextTruncate = Enum.TextTruncate.AtEnd })
	if sub then
		text(b, { Name = "Sub", Text = sub, Font = TYPE_FONT, TextSize = 13, TextColor3 = Color3.fromRGB(110, 90, 70), Position = UDim2.fromOffset(8, 24), Size = UDim2.new(1, -16, 0, 16), ZIndex = 22 })
	end
	if enabled and onClick then
		b.MouseButton1Click:Connect(onClick)
	end
	return b
end

local function foundClues()
	local list = {}
	local folder = gameState and gameState:FindFirstChild("Clues")
	if folder then
		for _, v in ipairs(folder:GetChildren()) do
			table.insert(list, v)
		end
	end
	table.sort(list, function(a, b)
		return (a:GetAttribute("Order") or 0) < (b:GetAttribute("Order") or 0)
	end)
	return list
end

local function seenGhosts()
	local list = {}
	local folder = gameState and gameState:FindFirstChild("Seen")
	if folder then
		for _, def in ipairs(GhostConfig.GHOSTS) do
			local v = folder:FindFirstChild(def.id)
			if v then
				table.insert(list, { def = def, value = v })
			end
		end
	end
	return list
end

local function notesText()
	local needed = attr("CluesNeeded", GameConfig.ROUND.CLUES_FOR_RITUAL)
	local lines = {
		"<b>WHAT WE HAVE TO DO</b>",
		"1. Get the power back: find " .. GameConfig.OBJECTIVES.FUSES .. " fuses and fit them in the fuse box in the basement. She hunts less in lit rooms.",
		"2. Search Blackwood Apartments, the houses, the church and the cemetery for clues. We need " .. needed .. " before the ritual will work.",
		"3. Gather the seal: salt, holy water, candles and sage. Switch your flashlight to UV (T) and follow her glowing footprints to them.",
		"4. Find the missing explorers and untie them. They'll make their own way to the van.",
		"5. The old safe in the basement holds seal rounds. Its code is written on a wall somewhere, only UV shows it.",
		"6. Take Lily's doll from flat 304 down to the chalk circle in the basement, and hold E there.",
		"7. Survive until the candles burn down.",
		"",
		"<b>STAYING ALIVE</b>",
		"Your sanity drops in the dark, and faster with your light off. Lit rooms, pills and the van bring it back.",
		"The lower your sanity, the bolder they get.",
		"When the lights stutter and you hear her, she is hunting. Break her line of sight, put a door between you, or shoot. Bullets stun her; enough of them drive her away for a while.",
		"Every house has its own ghost, and they never leave their houses. If one hunts you, get outside: out there you're safe.",
		"If you see one standing still and watching you, look straight at it.",
		"Your beam (T): WHITE to see, UV to find what she hides, SPIRIT (blue) makes her reel back while you hold it on her.",
		"Your bullets (Q): IRON hurts her, SALT stops her dead and throws her back, SEAL binds her in place.",
		"Batteries and ammo are scattered around. The van recharges your flashlight.",
	}
	if player:GetAttribute("HasLaser") == true then
		table.insert(lines, "Your Ghost Laser (hold V): she freezes in the beam and burns; keep it on her and she's pinned in place. It recharges between bursts.")
	end
	if (player:GetAttribute("Flashbangs") or 0) > 0 then
		table.insert(lines, "Flashbangs (G): a hunting ghost caught in the flash is stunned for a few seconds. Don't look at it yourself.")
	end
	table.insert(lines, "")
	table.insert(lines, "<b>CONTROLS</b>")
	table.insert(lines, "WASD move · Shift run · C crouch · F flashlight · T beam · 2 revolver · 1 put it away · Click shoot · Right click aim · R reload · Q bullets · E interact · J journal"
		.. ((player:GetAttribute("HasLaser") == true) and " · V laser" or "") .. (((player:GetAttribute("Flashbangs") or 0) > 0) and " · G flashbang" or ""))
	return table.concat(lines, "\n")
end

local function showEntry(title, meta, body)
	R.entryTitle.Text = title or ""
	R.entryMeta.Text = meta or ""
	R.entryBody.Text = body or ""
	R.entryBody.Parent.CanvasPosition = Vector2.zero
end

local function refreshJournal()
	if not R.journal or not R.journal.Visible then
		return
	end
	for name, b in pairs(R.tabs) do
		b.Underline.Visible = name == journalTab
		b.TextTransparency = name == journalTab and 0 or 0.35
	end
	clearList()
	if journalTab == "clues" then
		local found = foundClues()
		local total = attr("CluesTotal", #ClueConfig.CLUES)
		R.journalCount.Text = string.format("%d of %d found  ·  %d needed for the ritual", #found, total, attr("CluesNeeded", GameConfig.ROUND.CLUES_FOR_RITUAL))
		if journalPick == nil and #found > 0 then
			journalPick = found[#found].Name
		end
		for i, v in ipairs(found) do
			local def = ClueConfig.get(v.Name)
			local by = v:GetAttribute("By")
			listEntry(i, def and def.title or v.Value, (by and by ~= "") and ("found by " .. by) or nil, true, function()
				journalPick = v.Name
				refreshJournal()
			end, journalPick == v.Name)
		end
		for i = #found + 1, total do
			listEntry(i, "? ? ?", nil, false)
		end
		local def = journalPick and ClueConfig.get(journalPick)
		if def and gameState.Clues:FindFirstChild(def.id) then
			local v = gameState.Clues[def.id]
			local by = v:GetAttribute("By")
			showEntry(def.title, (by and by ~= "") and ("Found by " .. by) or "", esc(def.text))
		else
			showEntry("Nothing yet", "", "Search the rooms with your flashlight. Papers, diaries and photographs catch the light.")
		end
	elseif journalTab == "ghosts" then
		local seen = seenGhosts()
		R.journalCount.Text = #seen == 0 and "You haven't seen anything. Yet." or (#seen .. " of " .. #GhostConfig.GHOSTS .. " encountered")
		local pickedDef = nil
		for i, entry in ipairs(seen) do
			if journalPick == entry.def.id or pickedDef == nil then
				pickedDef = entry.def
			end
			local by = entry.value:GetAttribute("By")
			listEntry(i, entry.def.name, (by and by ~= "") and ("first seen by " .. by) or nil, true, function()
				journalPick = entry.def.id
				refreshJournal()
			end, journalPick == entry.def.id)
		end
		for i = #seen + 1, #GhostConfig.GHOSTS do
			listEntry(i, "? ? ?", nil, false)
		end
		if pickedDef then
			local knowsWho = attr("CluesFound", 0) >= 4
			local body = esc(pickedDef.journal) .. (pickedDef.where and ("\n\n<b>Haunts</b>  " .. esc(pickedDef.where)) or "") .. "\n\n<b>Who was " .. (pickedDef.kind == "shade" and "he" or "she") .. "?</b>  " .. (knowsWho and esc(pickedDef.who) or "Find more clues.")
			if not pickedDef.violent then
				body = body .. "\n\n<i>She has never hurt anyone.</i>"
			end
			showEntry(pickedDef.name, "", body)
		else
			showEntry("Nothing yet", "", "When something shows itself, write it down here.")
		end
	else
		R.journalCount.Text = "Notes"
		listEntry(1, "What we have to do", nil, true, function() end, true)
		showEntry("Night " .. tostring(attr("Night", 1)), "Blackwood Apartments", notesText())
	end
end

function HUDController.openJournal(tab, pick)
	if introOpen then
		return
	end
	journalTab = tab or journalTab
	journalPick = pick
	menuOpen = true
	R.journal.Visible = true
	R.journal.BackgroundTransparency = 1
	tween(R.journal, 0.2, { BackgroundTransparency = 0.35 })
	R.clueCard.Visible = false
	refreshJournal()
	playUi("Pickup")
	if UserInputService.GamepadEnabled then
		GuiService.SelectedObject = R.tabs[journalTab]
	end
end

function HUDController.closeJournal()
	menuOpen = false
	R.journal.Visible = false
	if GuiService.SelectedObject and GuiService.SelectedObject:IsDescendantOf(R.journal) then
		GuiService.SelectedObject = nil
	end
end

function HUDController.toggleJournal()
	if menuOpen then
		HUDController.closeJournal()
	else
		HUDController.openJournal()
	end
end

-- Messages ----------------------------------------------------------------------------------------------------------

function HUDController.toast(message)
	if not R.toasts then
		return
	end
	local count = 0
	local oldest = nil
	for _, c in ipairs(R.toasts:GetChildren()) do
		if c:IsA("TextLabel") then
			count = count + 1
			if oldest == nil or c.LayoutOrder < oldest.LayoutOrder then
				oldest = c
			end
		end
	end
	if count >= 5 and oldest then
		oldest:Destroy()
	end
	local item = text(R.toasts, {
		Name = "Toast", Text = message, TextWrapped = true, TextSize = 16, TextXAlignment = Enum.TextXAlignment.Right,
		Size = UDim2.fromOffset(380, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundColor3 = PANEL, BackgroundTransparency = 1,
		TextTransparency = 1, LayoutOrder = math.floor(os.clock() * 100),
	})
	pad(item, 10, 5)
	corner(item, 3)
	tween(item, 0.35, { TextTransparency = 0, BackgroundTransparency = 0.55 })
	task.delay(6.5, function()
		if item.Parent then
			tween(item, 0.8, { TextTransparency = 1, BackgroundTransparency = 1 })
			task.wait(0.85)
			item:Destroy()
		end
	end)
end

function HUDController.subtitle(who, message, seconds)
	subtitleToken = subtitleToken + 1
	local token = subtitleToken
	local s = ""
	if who and who ~= "" then
		s = "<font color=\"" .. hex(GOLD) .. "\">" .. esc(string.upper(who)) .. "</font>   "
	end
	R.subtitle.Text = s .. "<i>" .. esc(message) .. "</i>"
	tween(R.subtitle, 0.25, { TextTransparency = 0 })
	tween(R.subtitleStroke, 0.25, { Transparency = 0.3 })
	task.delay(seconds or 4, function()
		if token == subtitleToken then
			tween(R.subtitle, 0.6, { TextTransparency = 1 })
			tween(R.subtitleStroke, 0.6, { Transparency = 1 })
		end
	end)
end

function HUDController.banner(title, sub, seconds)
	bannerToken = bannerToken + 1
	local token = bannerToken
	R.bannerTitle.Text = title or ""
	R.bannerSub.Text = sub or ""
	R.bannerTitle.TextTransparency = 1
	R.bannerSub.TextTransparency = 1
	tween(R.bannerTitle, 1.2, { TextTransparency = 0 }, Enum.EasingStyle.Sine)
	tween(R.bannerTitleStroke, 1.2, { Transparency = 0.2 })
	task.delay(0.5, function()
		if token == bannerToken then
			tween(R.bannerSub, 1, { TextTransparency = 0 })
			tween(R.bannerSubStroke, 1, { Transparency = 0.4 })
		end
	end)
	task.delay(seconds or 5, function()
		if token == bannerToken then
			tween(R.bannerTitle, 1.6, { TextTransparency = 1 })
			tween(R.bannerTitleStroke, 1.6, { Transparency = 1 })
			tween(R.bannerSub, 1.6, { TextTransparency = 1 })
			tween(R.bannerSubStroke, 1.6, { Transparency = 1 })
		end
	end)
end

local function showClueCard(id)
	local def = ClueConfig.get(id)
	if not def then
		return
	end
	clueToken = clueToken + 1
	local token = clueToken
	R.clueTitle.Text = def.title
	R.clueBody.Text = def.text
	R.clueCard.Visible = true
	R.clueCard.Position = UDim2.new(1, 380, 0.5, 0)
	tween(R.clueCard, 0.45, { Position = UDim2.new(1, -40, 0.5, 0) }, Enum.EasingStyle.Back)
	task.delay(14, function()
		if token == clueToken and R.clueCard.Visible then
			local tw = tween(R.clueCard, 0.4, { Position = UDim2.new(1, 380, 0.5, 0) })
			tw.Completed:Wait()
			if token == clueToken then
				R.clueCard.Visible = false
			end
		end
	end)
	R.clueCardId = id
end

local function inMatch()
	return player:GetAttribute("InMatch") == true
end

-- A short fade through black (going to the map and back).
local function fadeThrough(hold)
	if not R.fade then
		return
	end
	fadeToken = fadeToken + 1
	local token = fadeToken
	R.fade.Visible = true
	tween(R.fade, 0.35, { BackgroundTransparency = 0 })
	task.delay(0.35 + (hold or 1.2), function()
		if token == fadeToken then
			local tw = tween(R.fade, 1.1, { BackgroundTransparency = 1 })
			tw.Completed:Wait()
			if token == fadeToken then
				R.fade.Visible = false
			end
		end
	end)
end

local openIntro -- (below)

local function onMatch(mode)
	fadeThrough(1.6)
	if not introSeen then
		introSeen = true
		task.delay(0.4, function()
			openIntro()
		end)
	else
		task.delay(1.4, function()
			HUDController.banner("BLACKWOOD", "The power is out. Find the fuses, follow the prints, gather the seal.", 5)
		end)
	end
end

local function onNotify(kind, a, b, c)
	if kind == "toast" then
		HUDController.toast(tostring(a))
	elseif kind == "subtitle" then
		HUDController.subtitle(a, tostring(b), c)
	elseif kind == "banner" then
		HUDController.banner(a, b, c)
	elseif kind == "clue" then
		showClueCard(a)
	elseif kind == "match" then
		onMatch(a)
	elseif kind == "lobby" then
		fadeThrough(1.4)
		task.delay(1.2, function()
			HUDController.banner("BLACKWOOD MANOR", tostring(a or ""), 5)
		end)
	elseif kind == "departing" then
		HUDController.banner("THE WAY OPENS", "To " .. tostring(a or "the hunt") .. "...", 4)
		fadeThrough(4)
	elseif kind == "keypad" then
		local keypad = controllers and controllers.KeypadController
		if keypad then
			keypad.open(a)
		end
	elseif kind == "keypadResult" then
		local keypad = controllers and controllers.KeypadController
		if keypad then
			keypad.result(a == true)
		end
	end
end

-- Screen effects -------------------------------------------------------------------------------------------------------

function HUDController.kick()
	kickAmount = 1
end

function HUDController.hitmarker()
	hitAmount = 1
end

function HUDController.setDanger(level)
	danger = math.clamp(level or 0, 0, 1)
end

function HUDController.flash(color, amount)
	flashColor = color or Color3.new(1, 1, 1)
	flashAmount = math.max(flashAmount, amount or 1)
end

function HUDController.noteAttack(ghostId)
	lastAttacker = ghostId
	damageFlash = 1
end

function HUDController.setHidden(on)
	hidden = on == true
end

function HUDController.isMenuOpen()
	if menuOpen or introOpen then
		return true
	end
	return next(overlays) ~= nil
end

-- Another screen (the keypad, a lobby card) is open: the gun and hotkeys stand down.
function HUDController.setOverlay(name, on)
	overlays[name] = on and true or nil
end

-- The intro, death and end screens ----------------------------------------------------------------------------------------

local function closeIntro()
	if not introOpen then
		return
	end
	introOpen = false
	playUi("Sting")
	tween(R.intro, 1.2, { BackgroundTransparency = 1 })
	for _, o in ipairs({ R.introTitle, R.introStory, R.introControls, R.introTips, R.introButton }) do
		tween(o, 0.8, { TextTransparency = 1 })
	end
	tween(R.introButton, 0.8, { BackgroundTransparency = 1 })
	tween(R.introStroke, 0.8, { Transparency = 1 })
	task.delay(1.25, function()
		R.intro.Visible = false
	end)
	if GuiService.SelectedObject == R.introButton then
		GuiService.SelectedObject = nil
	end
end

openIntro = function()
	if introOpen then
		return
	end
	introOpen = true
	-- the shop's gear, if you have it
	local extra = {}
	if player:GetAttribute("HasLaser") == true then
		table.insert(extra, "your Ghost Laser (hold V) pins her")
	end
	if (player:GetAttribute("Flashbangs") or 0) > 0 then
		table.insert(extra, "a flashbang (G) stuns her")
	end
	local more = table.concat(extra, " and ")
	R.introTips.Text = INTRO_TIPS .. (more ~= "" and (" " .. more:sub(1, 1):upper() .. more:sub(2) .. ".") or "")
	R.intro.Visible = true
	R.intro.BackgroundTransparency = 0
	task.spawn(function()
		tween(R.introTitle, 2.5, { TextTransparency = 0 }, Enum.EasingStyle.Sine)
		task.wait(1.2)
		tween(R.introStory, 1.6, { TextTransparency = 0 })
		task.wait(1)
		tween(R.introControls, 1.2, { TextTransparency = 0 })
		tween(R.introTips, 1.2, { TextTransparency = 0 })
		task.wait(0.6)
		tween(R.introButton, 0.8, { TextTransparency = 0, BackgroundTransparency = 0.2 })
		tween(R.introStroke, 0.8, { Transparency = 0.3 })
		if UserInputService.GamepadEnabled and introOpen then
			GuiService.SelectedObject = R.introButton
		end
	end)
end

local function onDied()
	local def = lastAttacker and GhostConfig.get(lastAttacker)
	R.deathSub.Text = def and (def.name .. " took you.") or "Blackwood took you."
	R.death.Visible = true
	R.death.BackgroundTransparency = 1
	tween(R.death, 2, { BackgroundTransparency = 0.15 })
	tween(R.deathTitle, 2.5, { TextTransparency = 0 }, Enum.EasingStyle.Sine)
	task.delay(1, function()
		tween(R.deathSub, 1.2, { TextTransparency = 0 })
		tween(R.deathCount, 1.2, { TextTransparency = 0 })
	end)
	if menuOpen then
		HUDController.closeJournal()
	end
end

local function onSpawned(character)
	lastAttacker = nil
	damageFlash = 0
	lastHealth = nil
	if R.death.Visible then
		tween(R.death, 1.2, { BackgroundTransparency = 1 })
		for _, o in ipairs({ R.deathTitle, R.deathSub, R.deathCount }) do
			tween(o, 0.8, { TextTransparency = 1 })
		end
		task.delay(1.25, function()
			local h = humanoid()
			if h and h.Health > 0 then
				R.death.Visible = false
			end
		end)
	end
	local h = character:WaitForChild("Humanoid", 10)
	if h then
		h.Died:Connect(onDied)
		h.HealthChanged:Connect(function(health)
			if lastHealth and health < lastHealth - 0.5 then
				damageFlash = math.min(1, damageFlash + 0.4 + (lastHealth - health) / 50)
			end
			lastHealth = health
		end)
		lastHealth = h.Health
	end
end

-- The room you're in ------------------------------------------------------------------------------------------------------------

local function roomAt(position)
	local map = Workspace:FindFirstChild("Map")
	local rooms = map and map:FindFirstChild("Rooms")
	if not rooms then
		return nil
	end
	local best, bestVolume = nil, math.huge
	for _, zone in ipairs(rooms:GetChildren()) do
		if zone:IsA("BasePart") then
			local p = zone.CFrame:PointToObjectSpace(position)
			local h = zone.Size * 0.5
			if math.abs(p.X) <= h.X and math.abs(p.Y) <= h.Y and math.abs(p.Z) <= h.Z then
				local v = zone.Size.X * zone.Size.Y * zone.Size.Z
				if v < bestVolume then
					best, bestVolume = zone, v
				end
			end
		end
	end
	return best
end

local function updateRoom()
	local camera = Workspace.CurrentCamera
	if not camera then
		return
	end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local zone = roomAt(root and root.Position or camera.CFrame.Position)
	local label = zone and (zone:GetAttribute("Label") or zone.Name) or ""
	if label ~= lastRoom then
		lastRoom = label
		if label ~= "" then
			R.room.Text = string.upper(label)
			R.room.TextTransparency = 1
			tween(R.room, 0.8, { TextTransparency = 0.05 })
			roomShownAt = os.clock()
		else
			tween(R.room, 0.6, { TextTransparency = 1 })
		end
	elseif label ~= "" and os.clock() - roomShownAt > 3.5 and R.room.TextTransparency < 0.5 then
		tween(R.room, 1.5, { TextTransparency = 1 })
	end
end

-- Objectives and the team -------------------------------------------------------------------------------------------------------

local function line(done, message, count)
	local colour = done and hex(DIM) or hex(TEXT)
	local bullet = done and "<font color=\"" .. hex(GOLD) .. "\">+</font>" or "<font color=\"" .. hex(DIM) .. "\">-</font>"
	local body = done and ("<s>" .. esc(message) .. "</s>") or esc(message)
	local tail = count and ("   <font color=\"" .. hex(GOLD) .. "\">" .. count .. "</font>") or ""
	return bullet .. "  <font color=\"" .. colour .. "\">" .. body .. "</font>" .. tail
end

local INGREDIENT_NAMES = { Salt = "Salt", HolyWater = "Holy water", Candles = "Candles", Sage = "Sage" }

local function sealLines(lines)
	local list = GameConfig.OBJECTIVES.INGREDIENTS
	local have = attr("SealFound", 0)
	local need = attr("SealNeeded", #list)
	table.insert(lines, line(have >= need, "Gather the seal", have .. " / " .. need))
	if have >= need then
		return
	end
	local parts = {}
	local hint = nil
	for _, id in ipairs(list) do
		local name = INGREDIENT_NAMES[id] or id
		if attr("Seal_" .. id, false) then
			table.insert(parts, "<font color=\"" .. hex(DIM) .. "\"><s>" .. esc(name) .. "</s></font>")
		else
			table.insert(parts, esc(name))
			if not hint then
				local h = attr("SealHint_" .. id, "")
				if h ~= "" then
					hint = name .. ": try " .. h
				end
			end
		end
	end
	table.insert(lines, "<font color=\"" .. hex(DIM) .. "\">      " .. table.concat(parts, "  ·  ") .. "</font>")
	if hint then
		table.insert(lines, "<font color=\"" .. hex(Color3.fromRGB(176, 130, 255)) .. "\">      " .. esc(hint) .. " (the UV beam shows the prints)</font>")
	end
end

-- YOUR NIGHT -----------------------------------------------------------------------------------------------------------

local function statValue(key)
	local v = player:GetAttribute("Stat_" .. key)
	return typeof(v) == "number" and v or 0
end

local function nightScore()
	local total = 0
	for _, def in ipairs(GameConfig.STATS) do
		total = total + statValue(def.key) * (def.points or 0)
	end
	return total
end

local function withCommas(n)
	local s = tostring(math.floor(n))
	local out = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
	return (out:gsub("^,", ""))
end

local feedOrder = 0
local function pushFeed(def, gained)
	if not R.feed or not def.feed then
		return
	end
	feedOrder = feedOrder + 1
	local points = (def.points or 0) * gained
	local label = text(R.feed, {
		Name = "Item", RichText = true, LayoutOrder = feedOrder, TextSize = 18, Size = UDim2.new(1, 0, 0, 22), TextTransparency = 1,
		Text = "<font color=\"" .. hex(GOLD) .. "\">+" .. withCommas(points) .. "</font>   " .. esc(def.feed) .. (gained > 1 and ("  x" .. gained) or ""),
	})
	new("UIStroke", { Color = Color3.new(0, 0, 0), Transparency = 0.4 }, label)
	-- only the last four
	local items = {}
	for _, c in ipairs(R.feed:GetChildren()) do
		if c:IsA("TextLabel") then
			table.insert(items, c)
		end
	end
	table.sort(items, function(a, b)
		return a.LayoutOrder < b.LayoutOrder
	end)
	for i = 1, #items - 4 do
		items[i]:Destroy()
	end
	tween(label, 0.25, { TextTransparency = 0 })
	task.delay(4, function()
		if label.Parent then
			local tw = tween(label, 0.8, { TextTransparency = 1 })
			tw.Completed:Connect(function()
				label:Destroy()
			end)
		end
	end)
	-- the stat itself flashes
	local cell = R.nightCells and R.nightCells[def.key]
	if cell then
		cell.value.TextColor3 = GOLD
		cell.value.TextSize = 19
		tween(cell.value, 0.6, { TextSize = 15 })
	end
end

local function updateYourNight()
	if not R.nightCells then
		return
	end
	for key, cell in pairs(R.nightCells) do
		local v = statValue(key)
		if v ~= cell.shown then
			cell.shown = v
			cell.value.Text = tostring(v)
			cell.value.TextColor3 = v > 0 and TEXT or DIM
			cell.label.TextColor3 = v > 0 and TEXT or DIM
			if cell.def.hideZero then
				cell.cell.Visible = v > 0
			end
		end
	end
	R.nightScore.Text = withCommas(nightScore()) .. " pts"
end

local function updateObjectives()
	updateYourNight()
	if not inMatch() then
		R.endInfo.Visible = false
		R.survive.Visible = false
		return
	end
	local phase = attr("Phase", "investigate")
	local found = attr("CluesFound", 0)
	local needed = attr("CluesNeeded", GameConfig.ROUND.CLUES_FOR_RITUAL)
	local freed = attr("CaptivesFreed", 0)
	local captives = attr("CaptivesTotal", #ClueConfig.CAPTIVES)
	local holder = attr("DollHolder", "")
	R.night.Text = "NIGHT " .. tostring(attr("Night", 1))
	local lines = {}
	table.insert(lines, line(found >= needed, "Find out what happened here", found .. " / " .. needed))
	table.insert(lines, line(freed >= captives, "Free the missing explorers", freed .. " / " .. captives))
	-- the power
	local fitted = attr("FusesFitted", 0)
	local fusesNeeded = attr("FusesNeeded", GameConfig.OBJECTIVES.FUSES)
	local power = attr("Power", false)
	table.insert(lines, line(power, "Restore the power: fuses in the basement fuse box", fitted .. " / " .. fusesNeeded))
	local carrying = player:GetAttribute("Fuses") or 0
	if not power and carrying > 0 then
		table.insert(lines, "<font color=\"" .. hex(GOLD) .. "\">      You carry " .. carrying .. (carrying == 1 and " fuse" or " fuses") .. ". Fit them in the basement.</font>")
	end
	-- the seal
	sealLines(lines)
	-- the old safe (a bonus)
	if attr("SafeOpen", false) then
		table.insert(lines, line(true, "Open the old safe"))
	else
		local flat = attr("SafeFlat", "")
		local where = flat ~= "" and ("The code is written in UV in flat " .. flat) or "The code is written somewhere in UV"
		table.insert(lines, line(false, "Open the old safe in the basement (seal rounds)"))
		table.insert(lines, "<font color=\"" .. hex(DIM) .. "\">      " .. esc(where) .. "</font>")
	end
	if phase == "ritual" then
		table.insert(lines, line(true, "Put Lily's doll in the circle"))
		table.insert(lines, line(false, "Survive until the candles burn down"))
	elseif phase == "won" then
		table.insert(lines, line(true, "Lay her to rest"))
	elseif found >= needed then
		if holder ~= "" then
			table.insert(lines, line(false, "Carry Lily's doll to the basement circle"))
			table.insert(lines, "<font color=\"" .. hex(BLOODRED) .. "\">   " .. esc(holder) .. " has the doll. She knows.</font>")
		else
			table.insert(lines, line(false, "Take Lily's doll from flat 304 to the basement circle"))
		end
	else
		table.insert(lines, "<font color=\"" .. hex(DIM) .. "\">   ...then lay her to rest</font>")
	end
	R.objectiveList.Text = table.concat(lines, "\n")
	-- the last stand
	if phase == "ritual" then
		R.survive.Visible = true
		R.survive.Text = "SURVIVE  " .. clock(attr("FinalEndsAt", 0) - serverNow())
	else
		R.survive.Visible = false
	end
	-- end of the night
	if phase == "won" or phase == "lost" then
		R.endInfo.Visible = true
		R.endInfo.Text = string.format("Clues %d / %d   ·   Explorers freed %d / %d\nYou: %s pts   ·   %d clues   ·   %d hunts survived   ·   %d ghosts driven off\nBack to the manor in %s",
			found, attr("CluesTotal", #ClueConfig.CLUES), freed, captives, withCommas(nightScore()), statValue("Clues"), statValue("Escaped"), statValue("Banished"),
			clock(attr("EndsAt", 0) - serverNow()))
	else
		R.endInfo.Visible = false
	end
	-- the team
	local team = {}
	local mates = {}
	for _, p in ipairs(Players:GetPlayers()) do
		if p:GetAttribute("InMatch") == true then
			table.insert(mates, p)
		end
	end
	for _, p in ipairs(mates) do
		local c = p.Character
		local h = c and c:FindFirstChildOfClass("Humanoid")
		local alive = h and h.Health > 0
		local name = esc(p.DisplayName)
		local status
		if not alive then
			status = "<font color=\"" .. hex(BLOODRED) .. "\">down</font>"
		elseif c:GetAttribute("Held") == "Doll" then
			status = "<font color=\"" .. hex(GOLD) .. "\">has the doll</font>"
		else
			local sanity = p:GetAttribute("Sanity")
			status = sanity and (math.floor(sanity + 0.5) .. "%") or ""
		end
		if p == player then
			name = "<b>" .. name .. "</b>"
		end
		table.insert(team, name .. "  " .. status)
	end
	R.team.Text = #team > 1 and table.concat(team, "\n") or ""
end

-- Every frame ----------------------------------------------------------------------------------------------------------------------

local function update(dt)
	local h = humanoid()
	local character = player.Character
	local alive = h ~= nil and h.Health > 0
	local hunting = inMatch()
	R.hud.Visible = alive and not hidden and not introOpen and hunting
	R.messages.Visible = not hidden
	-- vitals
	local health = h and (h.Health / math.max(1, h.MaxHealth)) or 0
	setBar(bars.Health, health, dt, tostring(math.max(0, math.ceil(h and h.Health or 0))))
	local sanity = (player:GetAttribute("Sanity") or 100) / GameConfig.SANITY.MAX
	setBar(bars.Sanity, sanity, dt, math.floor(sanity * 100 + 0.5) .. "%")
	bars.Sanity.fill.BackgroundColor3 = sanity < 0.35 and SANITY_C:Lerp(BLOODRED, 0.5 + 0.5 * math.sin(os.clock() * 4)) or SANITY_C
	local movement = controllers and controllers.MovementController
	local stamina = movement and movement.getStamina() or 1
	setBar(bars.Stamina, stamina, dt)
	bars.Stamina.holder.Visible = stamina < 0.995
	-- hands
	local held = character and character:GetAttribute("Held") or ""
	local selected = held == "Revolver" and 2 or (held == "Doll" and 3 or 1)
	R.slots[3].frame.Visible = held == "Doll"
	for i, s in ipairs(R.slots) do
		local on = i == selected
		s.stroke.Transparency = on and 0.15 or 0.85
		s.stroke.Color = on and GOLD or TEXT
		s.frame.BackgroundTransparency = on and 0.3 or 0.6
	end
	local ammo = player:GetAttribute("Ammo") or 0
	local reserve = player:GetAttribute("Reserve") or 0
	R.ammo.Visible = held == "Revolver"
	R.ammoCount.Text = tostring(ammo)
	R.ammoCount.TextColor3 = ammo == 0 and BLOODRED or TEXT
	R.ammoReserve.Text = "/ " .. tostring(reserve)
	local kind = player:GetAttribute("AmmoType") or "Iron"
	local kindDef = GameConfig.AMMO[kind] or GameConfig.AMMO.Iron
	for i, pip in ipairs(R.pips) do
		pip.BackgroundTransparency = i <= ammo and 0 or 0.8
		pip.BackgroundColor3 = kindDef.color or GOLD
	end
	R.ammoKind.Text = string.upper(kindDef.name)
	R.ammoKind.TextColor3 = kindDef.color or TEXT
	local pocketText = {}
	for _, k in ipairs(GameConfig.AMMO_ORDER) do
		local def = GameConfig.AMMO[k]
		local n = player:GetAttribute("Res_" .. k) or 0
		local piece = def.short .. " " .. n
		if k == kind then
			piece = "<font color=\"" .. hex(def.color) .. "\"><b>" .. piece .. "</b></font>"
		elseif n == 0 then
			piece = "<font transparency=\"0.5\">" .. piece .. "</font>"
		end
		table.insert(pocketText, piece)
	end
	R.pockets.Text = table.concat(pocketText, "   ")
	R.reloading.Visible = player:GetAttribute("Reloading") == true
	local battery = math.clamp(player:GetAttribute("Battery") or 1, 0, 1)
	local lightOn = character and character:GetAttribute("Flashlight") == true
	R.batteryFill.Size = UDim2.fromScale(battery, 1)
	local low = battery < GameConfig.FLASHLIGHT.LOW
	R.batteryFill.BackgroundColor3 = low and BLOODRED or BATTERY_C
	R.batteryFill.BackgroundTransparency = (low and math.sin(os.clock() * 8) > 0) and 0.6 or 0
	R.batteryValue.Text = math.floor(battery * 100 + 0.5) .. "%"
	local items = controllers and controllers.ItemController
	local mode = (items and items.lightMode and items.lightMode()) or (character and character:GetAttribute("LightMode")) or "White"
	local modeDef = GameConfig.LIGHT_MODES[mode] or GameConfig.LIGHT_MODES.White
	R.lightState.Text = battery <= 0 and "LIGHT DEAD" or (modeDef.name .. (lightOn and "  ON" or "  OFF"))
	R.lightState.TextColor3 = lightOn and (modeDef.color or BATTERY_C) or DIM
	updateAbilities(character)
	-- crosshair
	kickAmount = math.max(0, kickAmount - dt * 5)
	hitAmount = math.max(0, hitAmount - dt * 3.5)
	local aiming = controllers and controllers.ItemController and controllers.ItemController.isAiming()
	local moving = h and h.MoveDirection.Magnitude > 0.1
	local spread = (aiming and 4 or 8) + (moving and 4 or 0) + kickAmount * 12
	local gun = held == "Revolver"
	local offsets = { Vector2.new(-1, 0), Vector2.new(1, 0), Vector2.new(0, -1), Vector2.new(0, 1) }
	for i, t in ipairs(R.ticks) do
		t.Visible = gun
		t.Position = UDim2.new(0.5, offsets[i].X * spread, 0.5, offsets[i].Y * spread)
	end
	local diagonals = { Vector2.new(-1, -1), Vector2.new(1, -1), Vector2.new(1, 1), Vector2.new(-1, 1) }
	for i, hm in ipairs(R.hits) do
		hm.BackgroundTransparency = 1 - hitAmount
		hm.Position = UDim2.new(0.5, diagonals[i].X * (7 + (1 - hitAmount) * 4), 0.5, diagonals[i].Y * (7 + (1 - hitAmount) * 4))
		hm.BackgroundColor3 = Color3.fromRGB(255, 236, 220):Lerp(BLOODRED, 1 - hitAmount)
	end
	R.crosshair.Visible = not menuOpen
	R.dot.BackgroundTransparency = aiming and 0.6 or 0.25
	-- screen effects: sanity drains the colour, danger and damage close in from the edges
	damageFlash = math.max(0, damageFlash - dt * 1.1)
	flashAmount = math.max(0, flashAmount - dt * 2.5)
	local insanity = hunting and (1 - sanity) or 0
	local lowHealth = alive and health < 0.35 and (0.18 + 0.12 * math.sin(os.clock() * 3)) or 0
	local pulse = danger > 0 and (0.5 + 0.5 * math.sin(os.clock() * 7)) or 0
	setVignette(R.darkEdges, 0.25 + insanity * 0.45 + danger * (0.25 + 0.15 * pulse))
	setVignette(R.redEdges, math.max(damageFlash * 0.9, lowHealth))
	R.flash.BackgroundColor3 = flashColor
	R.flash.BackgroundTransparency = 1 - math.clamp(flashAmount, 0, 1) * 0.85
	if sanityFx then
		local target = -0.12 - insanity * 0.55 - danger * 0.2
		sanityFx.Saturation = sanityFx.Saturation + (target - sanityFx.Saturation) * math.min(1, dt * 3)
		sanityFx.Contrast = 0.04 + insanity * 0.16 + danger * 0.08
		sanityFx.TintColor = Color3.new(1 - insanity * 0.08, 1 - insanity * 0.03, 1)
	end
	if blurFx then
		local want = 0
		if menuOpen then
			want = 12
		elseif sanity < 0.2 and alive and hunting then
			want = 2 + 2 * (0.5 + 0.5 * math.sin(os.clock() * 1.7))
		end
		blurFx.Size = blurFx.Size + (want - blurFx.Size) * math.min(1, dt * 6)
	end
	-- death countdown
	if R.death.Visible then
		local at = player:GetAttribute("RespawnAt")
		R.deathCount.Text = at and ("You wake up at the van in " .. math.max(0, math.ceil(at - serverNow()))) or ""
	end
end

local function fitScale()
	local camera = Workspace.CurrentCamera
	if not camera then
		return
	end
	local v = camera.ViewportSize
	local s = math.clamp(math.min(v.X / 1500, v.Y / 860), 0.55, 1.2)
	for _, u in ipairs(scales) do
		u.Scale = s
	end
	R.bookScale.Scale = math.clamp(math.min(v.X / 1020, v.Y / 660), 0.4, 1.3)
	-- short screens (phones): YOUR NIGHT shows just the score, and the feed moves up under it
	if R.nightGrid then
		local compact = v.Y < 600
		R.nightGrid.Visible = not compact
		R.feed.Position = UDim2.fromOffset(0, compact and 380 or 520)
	end
	R.introScale.Scale = math.clamp(math.min(v.X / 980, v.Y / 620), 0.4, 1.3)
end

-- Lifecycle ---------------------------------------------------------------------------------------------------------------------------

function HUDController.init(all)
	controllers = all
end

function HUDController.start()
	for _, kind in ipairs({ Enum.CoreGuiType.Backpack, Enum.CoreGuiType.Health, Enum.CoreGuiType.EmotesMenu }) do
		pcall(function()
			StarterGui:SetCoreGuiEnabled(kind, false)
		end)
	end
	gameState = ReplicatedStorage:WaitForChild("GameState", 30)

	local old = player:WaitForChild("PlayerGui"):FindFirstChild("BlackwoodHUD")
	if old then
		old:Destroy()
	end
	gui = new("ScreenGui", { Name = "BlackwoodHUD", ResetOnSpawn = false, IgnoreGuiInset = true, ZIndexBehavior = Enum.ZIndexBehavior.Sibling, DisplayOrder = 5 })
	R.darkEdges = buildVignette(gui, "DarkEdges", Color3.new(0, 0, 0), 1)
	R.redEdges = buildVignette(gui, "RedEdges", Color3.fromRGB(120, 0, 0), 2)
	R.flash = new("Frame", { Name = "Flash", BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), ZIndex = 3 }, gui)
	R.hud = new("Frame", { Name = "HUD", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 5 }, gui)
	R.messages = new("Frame", { Name = "Messages", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 10 }, gui)
	buildVitals()
	buildGear()
	buildAbilities()
	buildObjectives()
	buildCrosshair()
	buildMessages()
	buildJournal()
	buildIntro()
	buildDeath()
	buildTouch()
	R.fade = new("Frame", { Name = "Fade", BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), ZIndex = 9, Visible = false }, gui)
	R.introButton.MouseButton1Click:Connect(closeIntro)
	gui.Parent = player.PlayerGui

	sanityFx = Lighting:FindFirstChild("BlackwoodSanity") or new("ColorCorrectionEffect", { Name = "BlackwoodSanity" }, Lighting)
	blurFx = Lighting:FindFirstChild("BlackwoodBlur") or new("BlurEffect", { Name = "BlackwoodBlur", Size = 0 }, Lighting)

	-- the journal
	for name, b in pairs(R.tabs) do
		b.MouseButton1Click:Connect(function()
			journalTab = name
			journalPick = nil
			refreshJournal()
		end)
	end
	R.journalClose.MouseButton1Click:Connect(HUDController.closeJournal)
	R.clueCard.MouseButton1Click:Connect(function()
		HUDController.openJournal("clues", R.clueCardId)
	end)
	if gameState then
		for _, name in ipairs({ "Clues", "Seen" }) do
			local folder = gameState:WaitForChild(name, 10)
			if folder then
				folder.ChildAdded:Connect(refreshJournal)
				folder.ChildRemoved:Connect(refreshJournal)
			end
		end
	end

	UserInputService.InputBegan:Connect(function(input, processed)
		local key = input.KeyCode
		if introOpen then
			if key == Enum.KeyCode.Return or key == Enum.KeyCode.Space or key == Enum.KeyCode.ButtonA or key == Enum.KeyCode.ButtonStart then
				closeIntro()
			end
			return
		end
		if key == Enum.KeyCode.J or key == Enum.KeyCode.ButtonSelect then
			if not processed or menuOpen then
				HUDController.toggleJournal()
			end
		elseif menuOpen and key == Enum.KeyCode.ButtonB then
			HUDController.closeJournal()
		end
	end)

	Remotes.get("Notify").OnClientEvent:Connect(function(kind, a, b, c)
		local ok, err = pcall(onNotify, kind, a, b, c)
		if not ok then
			warn("[Blackwood] notify: " .. tostring(err))
		end
	end)

	-- YOUR NIGHT: a line pops up for everything you do
	local statSeen = {}
	for _, def in ipairs(GameConfig.STATS) do
		statSeen[def.key] = statValue(def.key)
	end
	player.AttributeChanged:Connect(function(name)
		if name:sub(1, 5) ~= "Stat_" then
			return
		end
		local key = name:sub(6)
		local v = statValue(key)
		local old = statSeen[key] or 0
		statSeen[key] = v
		if v > old and inMatch() then
			for _, def in ipairs(GameConfig.STATS) do
				if def.key == key then
					pcall(pushFeed, def, v - old)
				end
			end
		end
		pcall(updateYourNight)
	end)

	player.CharacterAdded:Connect(onSpawned)
	if player.Character then
		task.spawn(onSpawned, player.Character)
	end

	local camera = Workspace.CurrentCamera
	if camera then
		camera:GetPropertyChangedSignal("ViewportSize"):Connect(fitScale)
	end
	fitScale()
	-- (the intro opens when you first reach the map: see onMatch)
	if inMatch() then
		introSeen = true
		openIntro()
	end

	RunService.RenderStepped:Connect(function(dt)
		local ok, err = pcall(update, dt)
		if not ok then
			warn("[Blackwood] hud: " .. tostring(err))
		end
	end)
	task.spawn(function()
		while gui.Parent do
			pcall(updateRoom)
			local ok, err = pcall(updateObjectives)
			if not ok then
				warn("[Blackwood] objectives: " .. tostring(err))
			end
			task.wait(0.25)
		end
	end)
end

return HUDController
