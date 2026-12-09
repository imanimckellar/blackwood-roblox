-- StarterPlayer > StarterPlayerScripts > Client > Controllers > LobbyController
-- Blackwood Manor, on your screen (while the player attribute InMatch is false):
--   a warm, welcoming light instead of the storm grade the hunt uses
--   a small guide in the corner, and the pad panel (who's on your pad, when it leaves) at the bottom
--   inspect cards: E on any display (armory, seal relics, ghost gallery, the rite book) opens a card
--     with the item turning in a little window and what it does in the hunt
--   the display pieces turn slowly on their pedestals, and the fireplaces flicker
-- The server builds the manor (Map/Lobby) and runs the pads (MatchService).

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local CollectionService = game:GetService("CollectionService")
local ProximityPromptService = game:GetService("ProximityPromptService")
local Lighting = game:GetService("Lighting")
local MarketplaceService = game:GetService("MarketplaceService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Modules = ReplicatedStorage:WaitForChild("Modules")
local LobbyConfig = require(Modules:WaitForChild("LobbyConfig"))
local GameConfig = require(Modules:WaitForChild("GameConfig"))
local Remotes = require(Modules:WaitForChild("Remotes"))
local ItemModels = require(Modules:WaitForChild("ItemModels"))
local GhostRig = require(Modules:WaitForChild("GhostRig"))

local player = Players.LocalPlayer

local LobbyController = {}

local controllers = nil
local gui = nil
local R = {}
local inLobby = nil            -- nil until the first check
local saved = nil              -- the hunt's lighting, while we show the manor's
local spinning = {}            -- model -> { center = Vector3, offset = CFrame, phase = number }
local fires = {}               -- PointLight -> base brightness
local card = nil               -- { model, center, offset, openedAt, angle }
local welcomed = false
local scales = {}
local prices = {}              -- shop id -> price in Robux (false while unknown)
local buyAskedAt = 0

local GOLD = Color3.fromRGB(214, 178, 108)
local TEXT = Color3.fromRGB(236, 226, 206)
local DIM = Color3.fromRGB(170, 160, 140)
local PANEL = Color3.fromRGB(14, 10, 8)
local PAPER = Color3.fromRGB(226, 212, 180)
local INK = Color3.fromRGB(46, 34, 26)
local TITLE_FONT = Enum.Font.Garamond
local HUD_FONT = Enum.Font.Oswald
local TYPE_FONT = Enum.Font.SpecialElite

local MANOR_LIGHT = {
	Ambient = Color3.fromRGB(112, 94, 80),
	OutdoorAmbient = Color3.fromRGB(84, 90, 112),
	ExposureCompensation = 0.85,
	ColorShift_Top = Color3.fromRGB(70, 56, 40),
}
local MANOR_AIR = { Density = 0.2, Haze = 0.6 }

local SEAL_CARD = {
	title = "The seal",
	item = "Doll",
	scale = 1,
	text = "Four things bind a restless dead: salt, holy water, church candles and white sage. Somewhere in town each one waits, and the ghost's own glowing prints lead to them under the UV light. "
		.. "Learn what happened (6 clues), gather all four, then carry Lily's doll to the circle in the basement and hold out until the candles burn down. Do it together and she sleeps for good.",
}

-- Helpers -------------------------------------------------------------------------------------------------------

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
	local defaults = { BackgroundTransparency = 1, Font = HUD_FONT, TextColor3 = TEXT, TextSize = 16, TextXAlignment = Enum.TextXAlignment.Left, Text = "" }
	for k, v in pairs(props) do
		defaults[k] = v
	end
	return new("TextLabel", defaults, parent)
end

local function corner(parent, r)
	return new("UICorner", { CornerRadius = UDim.new(0, r) }, parent)
end

local function stroke(parent, color, transparency, thickness)
	return new("UIStroke", { Color = color, Transparency = transparency or 0, Thickness = thickness or 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, parent)
end

local function scaled(o)
	local u = new("UIScale", { Scale = 1 }, o)
	table.insert(scales, u)
	return o
end

local function tween(o, t, props)
	local tw = TweenService:Create(o, TweenInfo.new(t, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), props)
	tw:Play()
	return tw
end

local function root()
	local c = player.Character
	return c and c:FindFirstChild("HumanoidRootPart")
end

local function hud()
	return controllers and controllers.HUDController
end

local function find(list, id)
	for _, def in ipairs(list) do
		if def.id == id then
			return def
		end
	end
	return nil
end

-- Light --------------------------------------------------------------------------------------------------------

local function manorLight(on)
	local grade = Lighting:FindFirstChild("ManorGrade")
	if not grade then
		grade = new("ColorCorrectionEffect", { Name = "ManorGrade", Brightness = 0.02, Contrast = 0.06, Saturation = 0.08, TintColor = Color3.fromRGB(255, 244, 230), Enabled = false }, Lighting)
	end
	local dark = Lighting:FindFirstChild("DarkGrade")
	local air = Lighting:FindFirstChildOfClass("Atmosphere")
	if on then
		if not saved then
			saved = { light = {}, air = {} }
			for k in pairs(MANOR_LIGHT) do
				saved.light[k] = Lighting[k]
			end
			if air then
				for k in pairs(MANOR_AIR) do
					saved.air[k] = air[k]
				end
			end
		end
		for k, v in pairs(MANOR_LIGHT) do
			Lighting[k] = v
		end
		if air then
			for k, v in pairs(MANOR_AIR) do
				air[k] = v
			end
		end
		if dark and dark:IsA("ColorCorrectionEffect") then
			dark.Enabled = false
		end
		grade.Enabled = true
	else
		if saved then
			for k, v in pairs(saved.light) do
				Lighting[k] = v
			end
			if air then
				for k, v in pairs(saved.air) do
					air[k] = v
				end
			end
			saved = nil
		end
		if dark and dark:IsA("ColorCorrectionEffect") then
			dark.Enabled = true
		end
		grade.Enabled = false
	end
end

-- The guide and the pad panel ------------------------------------------------------------------------------------

local function buildGuide()
	local f = new("Frame", { Name = "Guide", BackgroundColor3 = PANEL, BackgroundTransparency = 0.35, Position = UDim2.fromOffset(24, 70), Size = UDim2.fromOffset(360, 172) }, gui)
	corner(f, 6)
	stroke(f, GOLD, 0.55, 1)
	new("UIPadding", { PaddingLeft = UDim.new(0, 14), PaddingRight = UDim.new(0, 12), PaddingTop = UDim.new(0, 10) }, f)
	text(f, { Name = "Title", Text = "BLACKWOOD MANOR", Font = TITLE_FONT, TextSize = 26, TextColor3 = GOLD, Size = UDim2.new(1, 0, 0, 28) })
	local touch = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
	local use = touch and "Tap" or "Press E on"
	text(f, {
		Name = "Body", RichText = true, TextWrapped = true, TextSize = 15, LineHeight = 1.12, TextYAlignment = Enum.TextYAlignment.Top,
		Position = UDim2.fromOffset(0, 32), Size = UDim2.new(1, 0, 0, 130),
		Text = "<font color=\"#d6b26c\">Armory</font> (west wing): your revolver, flashlight and bullets, and the shop.\n"
			.. "<font color=\"#d6b26c\">Gallery</font> (east wing): the ghosts, and the seal that binds them.\n"
			.. use .. " any display to learn how it works.\n"
			.. "<font color=\"#d6b26c\">Departure hall</font> (straight ahead, under the balcony): step onto a pad to hunt. "
			.. "SOLO, DUO or SQUAD.",
	})
	R.guide = scaled(f)
end

local function buildPadPanel()
	local f = new("Frame", { Name = "Pad", BackgroundColor3 = PANEL, BackgroundTransparency = 0.25, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -40), Size = UDim2.fromOffset(460, 128), Visible = false }, gui)
	corner(f, 8)
	R.padStroke = stroke(f, GOLD, 0.2, 2)
	R.padTitle = text(f, { Name = "Title", Font = TITLE_FONT, TextSize = 26, TextColor3 = GOLD, TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.fromOffset(0, 8), Size = UDim2.new(1, 0, 0, 28) })
	R.padCount = text(f, { Name = "Count", Font = HUD_FONT, TextSize = 22, TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.fromOffset(0, 40), Size = UDim2.new(1, 0, 0, 24) })
	local dots = new("Frame", { Name = "Dots", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 68), Size = UDim2.fromOffset(4 * 26, 16) }, f)
	new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Center, Padding = UDim.new(0, 10) }, dots)
	R.padDots = {}
	for i = 1, 4 do
		local d = new("Frame", { Name = "Dot" .. i, BackgroundColor3 = GOLD, Size = UDim2.fromOffset(16, 16), LayoutOrder = i }, dots)
		corner(d, 8)
		stroke(d, GOLD, 0.2, 1)
		R.padDots[i] = d
	end
	R.padStatus = text(f, { Name = "Status", Font = HUD_FONT, TextSize = 20, TextColor3 = TEXT, TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.fromOffset(0, 88), Size = UDim2.new(1, 0, 0, 22) })
	R.padHint = text(f, { Name = "Hint", TextSize = 13, TextColor3 = DIM, TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.fromOffset(0, 108), Size = UDim2.new(1, 0, 0, 16), Text = "Step off the pad to cancel." })
	R.pad = scaled(f)
end

-- A closed pad (its mode isn't ready yet) never queues you on the server; spot it here to say so.
local padDiscs = nil
local function closedPadNear()
	local r = root()
	if not r then
		return nil
	end
	if not padDiscs then
		local lobby = Workspace:FindFirstChild("Lobby")
		if not lobby then
			return nil
		end
		local found = {}
		for _, d in ipairs(lobby:GetDescendants()) do
			if d:IsA("BasePart") and d:GetAttribute("PadId") then
				table.insert(found, d)
			end
		end
		if #found == 0 then
			return nil
		end
		padDiscs = found
	end
	for _, d in ipairs(padDiscs) do
		local delta = r.Position - d.Position
		if Vector3.new(delta.X, 0, delta.Z).Magnitude < 3.6 and delta.Y > -1 and delta.Y < 8 then
			local def = find(LobbyConfig.PADS, d:GetAttribute("PadId"))
			local mode = def and LobbyConfig.MODES[def.mode]
			if mode and not mode.open then
				return def
			end
		end
	end
	return nil
end

local function updatePad()
	local id = player:GetAttribute("OnPad") or ""
	local def = id ~= "" and find(LobbyConfig.PADS, id) or nil
	local closed = nil
	if not def then
		closed = closedPadNear()
	end
	local show = def or closed
	R.pad.Visible = show ~= nil and inLobby == true
	if not show then
		return
	end
	local mode = LobbyConfig.MODES[show.mode] or {}
	local color = mode.color or GOLD
	R.padStroke.Color = color
	R.padTitle.TextColor3 = color
	R.padTitle.Text = show.label .. "   ·   " .. (mode.name or "")
	if closed then
		R.padCount.Text = "COMING SOON"
		R.padStatus.Text = mode.blurb or ""
		R.padStatus.TextSize = 15
		R.padHint.Text = "Try SOLO, DUO or SQUAD for Blackwood Apartments."
		for i, d in ipairs(R.padDots) do
			d.Visible = i <= show.size
			d.BackgroundTransparency = 1
		end
		return
	end
	local count = player:GetAttribute("PadCount") or 1
	local size = player:GetAttribute("PadSize") or show.size
	local leavesAt = player:GetAttribute("PadLeavesAt") or 0
	R.padCount.Text = string.format("%d / %d %s", count, size, size == 1 and "HUNTER" or "HUNTERS")
	for i, d in ipairs(R.padDots) do
		d.Visible = i <= size
		d.BackgroundColor3 = color
		d.BackgroundTransparency = i <= count and 0 or 1
		local s = d:FindFirstChildOfClass("UIStroke")
		if s then
			s.Color = color
		end
	end
	R.padStatus.TextSize = 20
	if leavesAt > 0 then
		local left = math.max(0, math.ceil(leavesAt - Workspace:GetServerTimeNow()))
		if count >= size then
			R.padStatus.Text = "Full!  Leaving in " .. left
		elseif size > 1 then
			R.padStatus.Text = "Leaving in " .. left .. "   (or as soon as the pad is full)"
		else
			R.padStatus.Text = "Leaving in " .. left
		end
		R.padHint.Text = size > 1 and "Wait for friends to join you, or go with who's here. Step off to cancel." or "Step off the pad to cancel."
	else
		R.padStatus.Text = "A hunt is already on in this house. Wait for it to end."
		R.padHint.Text = "Step off the pad to cancel."
	end
end

-- Inspect cards ------------------------------------------------------------------------------------------------------

local function buildCard()
	local f = new("Frame", { Name = "Card", BackgroundColor3 = PAPER, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -40, 0.5, 0), Size = UDim2.fromOffset(400, 560), Visible = false, ZIndex = 20 }, gui)
	corner(f, 6)
	stroke(f, Color3.fromRGB(120, 92, 54), 0, 2)
	new("UIGradient", { Color = ColorSequence.new(Color3.fromRGB(255, 250, 238), Color3.fromRGB(214, 198, 160)), Rotation = 90 }, f)
	local vp = new("ViewportFrame", {
		Name = "View", BackgroundColor3 = Color3.fromRGB(24, 18, 14), Position = UDim2.fromOffset(16, 16), Size = UDim2.new(1, -32, 0, 250),
		Ambient = Color3.fromRGB(150, 140, 130), LightColor = Color3.fromRGB(255, 236, 210), LightDirection = Vector3.new(-0.6, -1, 0.8), ZIndex = 21,
	}, f)
	corner(vp, 4)
	stroke(vp, Color3.fromRGB(120, 92, 54), 0.2, 2)
	R.cardCam = new("Camera", { FieldOfView = 34 }, vp)
	vp.CurrentCamera = R.cardCam
	R.cardView = vp
	R.cardTitle = text(f, { Name = "Title", Font = TITLE_FONT, TextSize = 30, TextColor3 = INK, TextWrapped = true, Position = UDim2.fromOffset(20, 276), Size = UDim2.new(1, -40, 0, 34), ZIndex = 21 })
	R.cardBody = text(f, {
		Name = "Body", Font = TYPE_FONT, TextSize = 17, TextColor3 = INK, TextWrapped = true, LineHeight = 1.15,
		TextYAlignment = Enum.TextYAlignment.Top, Position = UDim2.fromOffset(20, 316), Size = UDim2.new(1, -40, 0, 210), ZIndex = 21,
	})
	local touch = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
	text(f, { Name = "Hint", TextSize = 13, TextColor3 = Color3.fromRGB(120, 100, 80), Text = touch and "Tap X to close" or "E or X to close",
		AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 20, 1, -8), Size = UDim2.new(1, -40, 0, 16), TextXAlignment = Enum.TextXAlignment.Right, ZIndex = 21 })
	local close = new("TextButton", {
		Name = "Close", Text = "X", Font = Enum.Font.GothamBold, TextSize = 16, TextColor3 = PAPER, AutoButtonColor = true,
		BackgroundColor3 = Color3.fromRGB(70, 26, 20), AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 14, 0, -14), Size = UDim2.fromOffset(34, 34), ZIndex = 22,
	}, f)
	corner(close, 17)
	R.cardClose = close
	-- the shop's cards: what you own, and a buy button
	R.cardOwned = text(f, { Name = "Owned", Font = TYPE_FONT, TextSize = 15, TextColor3 = Color3.fromRGB(90, 60, 30), TextWrapped = true,
		AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 20, 1, -72), Size = UDim2.new(1, -40, 0, 20), ZIndex = 21, Visible = false })
	local buy = new("TextButton", {
		Name = "Buy", Text = "BUY", Font = HUD_FONT, TextSize = 20, TextColor3 = Color3.fromRGB(30, 20, 10), AutoButtonColor = true, Modal = true, -- frees the mouse even zoomed into first person
		BackgroundColor3 = GOLD, AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 20, 1, -28), Size = UDim2.new(1, -40, 0, 40), ZIndex = 22, Visible = false,
	}, f)
	corner(buy, 4)
	stroke(buy, Color3.fromRGB(120, 92, 54), 0, 2)
	R.cardBuy = buy
	R.card = scaled(f)
end

-- The shop ------------------------------------------------------------------------------------------------------------

local SHOP = GameConfig.SHOP

local function shopId(def)
	return def.kind == "pass" and SHOP.LASER_PASS_ID or SHOP.FLASHBANG_PRODUCT_ID
end

local function studioFree()
	return SHOP.STUDIO_FREE == true and RunService:IsStudio()
end

-- The price from Roblox (asked once per item; the card updates when it arrives).
local function fetchPrice(def)
	local id = shopId(def)
	if id == 0 or prices[def.id] ~= nil then
		return
	end
	prices[def.id] = false
	task.spawn(function()
		local ok, info = pcall(MarketplaceService.GetProductInfo, MarketplaceService, id,
			def.kind == "pass" and Enum.InfoType.GamePass or Enum.InfoType.Product)
		if ok and type(info) == "table" and type(info.PriceInRobux) == "number" then
			prices[def.id] = info.PriceInRobux
		else
			prices[def.id] = nil
		end
		if card and card.shop == def then
			LobbyController.refreshShopCard()
		end
	end)
end

function LobbyController.refreshShopCard()
	local def = card and card.shop
	if not def then
		return
	end
	local id = shopId(def)
	local price = prices[def.id]
	local priceText = (type(price) == "number") and ("  R$ " .. price) or ""
	local owned = def.kind == "pass" and player:GetAttribute("HasLaser") == true
	local enabled = true
	if def.kind == "pass" then
		R.cardOwned.Text = owned and "Yours. Hold V with your revolver out." or "Bought once, kept for good."
		if owned then
			R.cardBuy.Text = "OWNED"
			enabled = false
		elseif studioFree() then
			R.cardBuy.Text = "GET IT (free in Studio)"
		elseif id == 0 then
			R.cardBuy.Text = "COMING SOON"
			enabled = false
		else
			R.cardBuy.Text = "BUY" .. priceText
		end
	else
		local have = player:GetAttribute("Flashbangs") or 0
		R.cardOwned.Text = string.format("You have %d flashbang%s.", have, have == 1 and "" or "s")
		if studioFree() then
			R.cardBuy.Text = string.format("GET %d (free in Studio)", SHOP.FLASHBANG_PACK)
		elseif id == 0 then
			R.cardBuy.Text = "COMING SOON"
			enabled = false
		else
			R.cardBuy.Text = string.format("BUY %d", SHOP.FLASHBANG_PACK) .. priceText
		end
	end
	R.cardBuy.Active = enabled
	R.cardBuy.AutoButtonColor = enabled
	R.cardBuy.BackgroundColor3 = enabled and GOLD or Color3.fromRGB(150, 140, 120)
end

local function showShopRow(def)
	local on = def ~= nil
	R.cardBuy.Visible = on
	R.cardOwned.Visible = on
	R.cardBody.Size = UDim2.new(1, -40, 0, on and 146 or 210)
	if on then
		fetchPrice(def)
		LobbyController.refreshShopCard()
	end
end

local function onBuy()
	local def = card and card.shop
	if not def or not R.cardBuy.Active or os.clock() - buyAskedAt < 1 then
		return
	end
	buyAskedAt = os.clock()
	Remotes.get("Shop"):FireServer("buy", def.id)
end

local function clearCardModel()
	if card and card.model then
		card.model:Destroy()
	end
	card = nil
end

function LobbyController.closeCard()
	if not R.card or not R.card.Visible then
		return
	end
	clearCardModel()
	local h = hud()
	if h and h.setOverlay then
		h.setOverlay("lobbyCard", false)
	end
	local tw = tween(R.card, 0.2, { Position = UDim2.new(1, 440, 0.5, 0) })
	tw.Completed:Connect(function()
		if not card then
			R.card.Visible = false
		end
	end)
end

local function ghostModel(kind, look)
	local ok, body = pcall(GhostRig.build, kind, look)
	if not ok or not body then
		return nil
	end
	for _, d in ipairs(body:GetDescendants()) do
		if d:IsA("BasePart") then
			d.Anchored = true
			if d.Name == "Root" then
				d.Transparency = 1
			else
				d.Transparency = math.min(0.4, d:GetAttribute("Alpha") or 0)
			end
		end
	end
	return body
end

-- What a key ("armory:Revolver", "relic:Salt", "ghost:Mother", "seal") shows: title, text, and a model.
local function describe(key)
	local kind, id = string.match(key, "^(%a+):(.+)$")
	if key == "seal" then
		return SEAL_CARD.title, SEAL_CARD.text, ItemModels.build(SEAL_CARD.item, { anchored = true })
	elseif kind == "armory" then
		local def = find(LobbyConfig.ARMORY, id)
		if def then
			return def.title, def.text, ItemModels.build(def.item, { anchored = true })
		end
	elseif kind == "relic" then
		local def = find(LobbyConfig.RELICS, id)
		if def then
			return def.title, def.text, ItemModels.build(def.item, { anchored = true })
		end
	elseif kind == "ghost" then
		local def = find(LobbyConfig.GALLERY, id)
		if def then
			return def.title, def.text, ghostModel(def.kind, def.look)
		end
	elseif kind == "shop" then
		local def = find(LobbyConfig.SHOP, id)
		if def then
			return def.title, def.text, ItemModels.build(def.item, { anchored = true, laser = def.laser }), def
		end
	end
	return nil
end

function LobbyController.openCard(key)
	local title, body, model, shopDef = describe(key)
	if not title then
		if model then
			model:Destroy()
		end
		return
	end
	clearCardModel()
	R.cardTitle.Text = title
	R.cardBody.Text = body
	local r = root()
	card = { openedAt = r and r.Position or nil, angle = 0, justOpened = true, shop = shopDef }
	showShopRow(shopDef)
	local this = card
	task.delay(0.3, function()
		this.justOpened = false
	end)
	if model then
		model.Parent = R.cardView
		local ok, cf, size = pcall(function()
			return model:GetBoundingBox()
		end)
		if ok and cf then
			local center = cf.Position
			local radius = math.max(0.5, size.Magnitude * 0.5)
			local distance = radius / math.tan(math.rad(R.cardCam.FieldOfView * 0.5)) * 1.05
			card.model = model
			card.center = center
			card.offset = CFrame.new(center):Inverse() * model:GetPivot()
			-- the models face -Z, so look at them from that side, a little from above
			R.cardCam.CFrame = CFrame.lookAt(center + Vector3.new(0, radius * 0.35, -distance), center)
		else
			model:Destroy()
		end
	end
	R.card.Visible = true
	R.card.Position = UDim2.new(1, 440, 0.5, 0)
	tween(R.card, 0.3, { Position = UDim2.new(1, -40, 0.5, 0) })
	local h = hud()
	if h and h.setOverlay then
		h.setOverlay("lobbyCard", true)
	end
end

-- Every frame ---------------------------------------------------------------------------------------------------------

local function trackSpin(model)
	if model:IsA("Model") and not spinning[model] then
		local center = model:GetAttribute("SpinCenter")
		if typeof(center) ~= "Vector3" then
			local ok, cf = pcall(function()
				return model:GetBoundingBox()
			end)
			center = ok and cf.Position or model:GetPivot().Position
		end
		spinning[model] = { center = center, offset = CFrame.new(center):Inverse() * model:GetPivot(), phase = math.random() * 6.28 }
	end
end

local function trackFire(part)
	for _, l in ipairs(part:GetDescendants()) do
		if l:IsA("PointLight") then
			fires[l] = l.Brightness
		end
	end
end

local function update(dt)
	if not inLobby then
		return
	end
	local t = os.clock()
	local camera = Workspace.CurrentCamera
	local eye = camera and camera.CFrame.Position or Vector3.zero
	-- the displays turn (only the ones near you)
	for model, s in pairs(spinning) do
		if not model.Parent then
			spinning[model] = nil
		elseif (s.center - eye).Magnitude < 70 then
			local a = t * 0.5 + s.phase
			model:PivotTo(CFrame.new(s.center + Vector3.new(0, math.sin(t * 1.3 + s.phase) * 0.08, 0)) * CFrame.Angles(0, a, 0) * s.offset)
		end
	end
	-- the fire breathes
	for l, base in pairs(fires) do
		if not l.Parent then
			fires[l] = nil
		else
			l.Brightness = base * (0.85 + 0.15 * math.noise(t * 3.1, l.Range) + 0.08 * math.sin(t * 11))
		end
	end
	-- the inspect card's model turns too
	if card and card.model then
		card.angle = card.angle + dt * 0.7
		card.model:PivotTo(CFrame.new(card.center) * CFrame.Angles(0, card.angle, 0) * card.offset)
	end
	if card and card.openedAt then
		local r = root()
		if not r or (r.Position - card.openedAt).Magnitude > 12 then
			LobbyController.closeCard()
		end
	end
	updatePad()
end

local function fit()
	local cam = Workspace.CurrentCamera
	if not cam then
		return
	end
	local v = cam.ViewportSize
	local s = math.clamp(math.min(v.X / 1500, v.Y / 860), 0.55, 1.2)
	for _, u in ipairs(scales) do
		u.Scale = s
	end
end

local function setLobby(on)
	if inLobby == on then
		return
	end
	inLobby = on
	manorLight(on)
	gui.Enabled = on
	if not on then
		LobbyController.closeCard()
		R.pad.Visible = false
	elseif not welcomed then
		welcomed = true
		task.delay(2, function()
			local h = hud()
			if h and inLobby then
				h.banner("BLACKWOOD MANOR", "Look around, then choose your hunt in the departure hall.", 6)
			end
		end)
	end
end

local function refresh()
	setLobby(player:GetAttribute("InMatch") ~= true)
end

function LobbyController.isInLobby()
	return inLobby == true
end

function LobbyController.init(all)
	controllers = all
end

function LobbyController.start()
	local old = player:WaitForChild("PlayerGui"):FindFirstChild("BlackwoodLobby")
	if old then
		old:Destroy()
	end
	gui = new("ScreenGui", { Name = "BlackwoodLobby", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 4, ZIndexBehavior = Enum.ZIndexBehavior.Sibling, Enabled = false })
	buildGuide()
	buildPadPanel()
	buildCard()
	gui.Parent = player.PlayerGui
	R.cardClose.MouseButton1Click:Connect(LobbyController.closeCard)
	R.cardBuy.MouseButton1Click:Connect(onBuy)
	for _, name in ipairs({ "HasLaser", "Flashbangs" }) do
		player:GetAttributeChangedSignal(name):Connect(function()
			if card and card.shop then
				LobbyController.refreshShopCard()
			end
		end)
	end

	for _, model in ipairs(CollectionService:GetTagged("LobbySpin")) do
		trackSpin(model)
	end
	CollectionService:GetInstanceAddedSignal("LobbySpin"):Connect(trackSpin)
	for _, part in ipairs(CollectionService:GetTagged("LobbyFire")) do
		trackFire(part)
	end
	CollectionService:GetInstanceAddedSignal("LobbyFire"):Connect(trackFire)

	ProximityPromptService.PromptTriggered:Connect(function(prompt, who)
		if who ~= player or not inLobby then
			return
		end
		local key = prompt:GetAttribute("Inspect")
		if type(key) == "string" then
			-- the same display again closes its card
			if R.card.Visible and card and card.key == key then
				LobbyController.closeCard()
				return
			end
			local ok, err = pcall(LobbyController.openCard, key)
			if not ok then
				warn("[Blackwood] inspect: " .. tostring(err))
			elseif card then
				card.key = key
			end
		end
	end)
	UserInputService.InputBegan:Connect(function(input, processed)
		if not R.card.Visible or not card then
			return
		end
		local k = input.KeyCode
		if k == Enum.KeyCode.ButtonB or k == Enum.KeyCode.Backspace or (k == Enum.KeyCode.E and not processed and not card.justOpened) then
			LobbyController.closeCard()
		end
	end)

	player:GetAttributeChangedSignal("InMatch"):Connect(refresh)
	refresh()
	local cam = Workspace.CurrentCamera
	if cam then
		cam:GetPropertyChangedSignal("ViewportSize"):Connect(fit)
	end
	fit()
	RunService.RenderStepped:Connect(function(dt)
		local ok, err = pcall(update, dt)
		if not ok then
			warn("[Blackwood] lobby: " .. tostring(err))
		end
	end)
end

return LobbyController
