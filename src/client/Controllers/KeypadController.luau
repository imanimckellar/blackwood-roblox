-- StarterPlayer > StarterPlayerScripts > Client > Controllers > KeypadController
-- The old safe's brass keypad. The server opens it (Notify "keypad", flat) when you use the safe's
-- prompt; type four digits (click the keys, or use the number keys, Backspace and Enter) and the server
-- checks the code (remote "Objective" "safe") and answers with Notify "keypadResult".
-- Walk away, press X or the gamepad's B button to close it.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Modules = ReplicatedStorage:WaitForChild("Modules")
local Remotes = require(Modules:WaitForChild("Remotes"))
local SoundConfig = require(Modules:WaitForChild("SoundConfig"))

local player = Players.LocalPlayer

local KeypadController = {}

local controllers = nil
local gui, panel, scale, fitScale = nil, nil, nil, nil
local digitLabels = {}
local statusLabel, hintLabel = nil, nil
local firstKey = nil
local isOpen = false
local entered = ""
local waiting = false
local openedAt = nil
local token = 0

local BRASS = Color3.fromRGB(170, 132, 62)
local BRASS_DARK = Color3.fromRGB(96, 70, 30)
local IRON = Color3.fromRGB(28, 28, 30)
local LCD = Color3.fromRGB(20, 26, 18)
local LCD_TEXT = Color3.fromRGB(150, 230, 140)
local RED = Color3.fromRGB(230, 70, 60)
local MAX_DISTANCE = 14

local DIGIT_KEYS = {
	[Enum.KeyCode.Zero] = "0", [Enum.KeyCode.One] = "1", [Enum.KeyCode.Two] = "2", [Enum.KeyCode.Three] = "3",
	[Enum.KeyCode.Four] = "4", [Enum.KeyCode.Five] = "5", [Enum.KeyCode.Six] = "6", [Enum.KeyCode.Seven] = "7",
	[Enum.KeyCode.Eight] = "8", [Enum.KeyCode.Nine] = "9",
	[Enum.KeyCode.KeypadZero] = "0", [Enum.KeyCode.KeypadOne] = "1", [Enum.KeyCode.KeypadTwo] = "2",
	[Enum.KeyCode.KeypadThree] = "3", [Enum.KeyCode.KeypadFour] = "4", [Enum.KeyCode.KeypadFive] = "5",
	[Enum.KeyCode.KeypadSix] = "6", [Enum.KeyCode.KeypadSeven] = "7", [Enum.KeyCode.KeypadEight] = "8",
	[Enum.KeyCode.KeypadNine] = "9",
}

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

local function corner(parent, r)
	return new("UICorner", { CornerRadius = UDim.new(0, r) }, parent)
end

local function stroke(parent, color, thickness, transparency)
	return new("UIStroke", { Color = color, Thickness = thickness or 1, Transparency = transparency or 0, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, parent)
end

local function root()
	local c = player.Character
	return c and c:FindFirstChild("HumanoidRootPart")
end

local function click()
	SoundConfig.play("Switch")
end

local function setStatus(text, color)
	statusLabel.Text = text
	statusLabel.TextColor3 = color or LCD_TEXT
end

local function refresh()
	for i, label in ipairs(digitLabels) do
		local ch = entered:sub(i, i)
		label.Text = ch ~= "" and ch or "_"
		label.TextTransparency = ch ~= "" and 0 or 0.6
	end
end

local function hud()
	return controllers and controllers.HUDController
end

function KeypadController.close()
	if not isOpen then
		return
	end
	isOpen = false
	waiting = false
	token = token + 1
	local h = hud()
	if h and h.setOverlay then
		h.setOverlay("keypad", false)
	end
	if GuiService.SelectedObject and GuiService.SelectedObject:IsDescendantOf(gui) then
		GuiService.SelectedObject = nil
	end
	local tw = TweenService:Create(scale, TweenInfo.new(0.15), { Scale = 0.9 })
	tw:Play()
	tw.Completed:Wait()
	if not isOpen then
		gui.Enabled = false
	end
end

local function submit()
	if waiting or #entered ~= 4 then
		return
	end
	waiting = true
	setStatus("CHECKING...", LCD_TEXT)
	Remotes.get("Objective"):FireServer("safe", entered)
	local my = token
	task.delay(3, function()
		-- no answer (too far, or too soon after the last try)
		if isOpen and waiting and my == token then
			waiting = false
			setStatus("TRY AGAIN", RED)
		end
	end)
end

local function press(key)
	if not isOpen or waiting then
		return
	end
	click()
	if key == "CLR" then
		entered = ""
		setStatus("ENTER CODE")
	elseif key == "OK" then
		submit()
		return
	elseif #entered < 4 then
		entered = entered .. key
		setStatus("ENTER CODE")
	end
	refresh()
	if #entered == 4 then
		submit()
	end
end

function KeypadController.open(flat)
	if not gui then
		return
	end
	if player:GetAttribute("InMatch") ~= true then
		return
	end
	token = token + 1
	isOpen = true
	waiting = false
	entered = ""
	refresh()
	setStatus("ENTER CODE")
	if type(flat) == "string" and flat ~= "" then
		hintLabel.Text = "Four digits. Someone wrote them on a wall in flat " .. flat .. ", only the UV light shows them."
	else
		hintLabel.Text = "Four digits, written somewhere in the building. Only the UV light shows them."
	end
	local r = root()
	openedAt = r and r.Position or nil
	gui.Enabled = true
	scale.Scale = 0.9
	TweenService:Create(scale, TweenInfo.new(0.2, Enum.EasingStyle.Back), { Scale = 1 }):Play()
	local h = hud()
	if h and h.setOverlay then
		h.setOverlay("keypad", true)
	end
	if UserInputService.GamepadEnabled and firstKey then
		GuiService.SelectedObject = firstKey
	end
end

function KeypadController.result(ok)
	if not isOpen then
		return
	end
	waiting = false
	local my = token
	if ok then
		setStatus("OPEN", LCD_TEXT)
		SoundConfig.play("FuseOn")
		task.delay(1.2, function()
			if my == token then
				KeypadController.close()
			end
		end)
	else
		setStatus("WRONG CODE", RED)
		SoundConfig.play("GunEmpty")
		local x = panel.Position
		task.spawn(function()
			for i = 1, 6 do
				panel.Position = x + UDim2.fromOffset((i % 2 == 0) and 6 or -6, 0)
				task.wait(0.03)
			end
			panel.Position = x
		end)
		task.delay(0.9, function()
			if my == token and isOpen then
				entered = ""
				refresh()
				setStatus("ENTER CODE")
			end
		end)
	end
end

function KeypadController.isOpen()
	return isOpen
end

local function build()
	gui = new("ScreenGui", { Name = "BlackwoodKeypad", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 8, Enabled = false, ZIndexBehavior = Enum.ZIndexBehavior.Sibling })
	-- a big invisible modal button frees the mouse in first person while the keypad is up
	new("TextButton", { Name = "Modal", Text = "", Modal = true, AutoButtonColor = false, BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 0.55, Size = UDim2.fromScale(1, 1), Selectable = false }, gui)
	-- the holder is scaled to fit the screen; the panel inside pops and shakes
	local holder = new("Frame", { Name = "Holder", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(330, 470) }, gui)
	fitScale = new("UIScale", { Name = "Fit", Scale = 1 }, holder)
	panel = new("Frame", { Name = "Keypad", BackgroundColor3 = IRON, Size = UDim2.fromScale(1, 1) }, holder)
	corner(panel, 14)
	stroke(panel, BRASS, 3)
	scale = new("UIScale", { Scale = 1 }, panel)
	new("UIGradient", { Color = ColorSequence.new(Color3.fromRGB(58, 56, 54), Color3.fromRGB(20, 20, 22)), Rotation = 90 }, panel)
	-- rivets
	for _, p in ipairs({ { 12, 12 }, { 306, 12 }, { 12, 446 }, { 306, 446 } }) do
		local rivet = new("Frame", { BackgroundColor3 = BRASS, Position = UDim2.fromOffset(p[1], p[2]), Size = UDim2.fromOffset(12, 12) }, panel)
		corner(rivet, 6)
	end
	new("TextLabel", { BackgroundTransparency = 1, Text = "BLACKWOOD & SONS  ·  SAFE CO.", Font = Enum.Font.Fondamento, TextSize = 18, TextColor3 = BRASS, Position = UDim2.fromOffset(0, 18), Size = UDim2.new(1, 0, 0, 22) }, panel)
	-- the little screen
	local lcd = new("Frame", { BackgroundColor3 = LCD, Position = UDim2.fromOffset(30, 50), Size = UDim2.new(1, -60, 0, 86) }, panel)
	corner(lcd, 6)
	stroke(lcd, BRASS_DARK, 2)
	for i = 1, 4 do
		digitLabels[i] = new("TextLabel", {
			BackgroundTransparency = 1, Text = "_", Font = Enum.Font.Code, TextSize = 40, TextColor3 = LCD_TEXT,
			Position = UDim2.new((i - 1) / 4, 0, 0, 6), Size = UDim2.new(0.25, 0, 0, 46),
		}, lcd)
	end
	statusLabel = new("TextLabel", { BackgroundTransparency = 1, Text = "ENTER CODE", Font = Enum.Font.Code, TextSize = 16, TextColor3 = LCD_TEXT, Position = UDim2.fromOffset(0, 54), Size = UDim2.new(1, 0, 0, 24) }, lcd)
	-- the keys
	local keys = { "1", "2", "3", "4", "5", "6", "7", "8", "9", "CLR", "0", "OK" }
	for i, key in ipairs(keys) do
		local col = (i - 1) % 3
		local row = math.floor((i - 1) / 3)
		local b = new("TextButton", {
			Name = "Key" .. key, Text = key, Font = Enum.Font.GothamBold, TextSize = (#key > 1) and 16 or 24, AutoButtonColor = true,
			TextColor3 = Color3.fromRGB(40, 28, 10), BackgroundColor3 = key == "OK" and Color3.fromRGB(120, 170, 90) or (key == "CLR" and Color3.fromRGB(190, 110, 80) or BRASS),
			Position = UDim2.fromOffset(40 + col * 88, 152 + row * 66), Size = UDim2.fromOffset(74, 56),
		}, panel)
		corner(b, 28)
		stroke(b, BRASS_DARK, 2)
		b.MouseButton1Click:Connect(function()
			press(key)
		end)
		if key == "1" then
			firstKey = b
		end
	end
	hintLabel = new("TextLabel", {
		BackgroundTransparency = 1, Text = "", Font = Enum.Font.SpecialElite, TextSize = 14, TextWrapped = true,
		TextColor3 = Color3.fromRGB(200, 190, 170), Position = UDim2.fromOffset(20, 418), Size = UDim2.new(1, -40, 0, 40),
	}, panel)
	local close = new("TextButton", {
		Name = "Close", Text = "X", Font = Enum.Font.GothamBold, TextSize = 18, TextColor3 = Color3.fromRGB(240, 230, 210),
		BackgroundColor3 = Color3.fromRGB(80, 24, 20), AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 16, 0, -16), Size = UDim2.fromOffset(36, 36),
	}, panel)
	corner(close, 18)
	close.MouseButton1Click:Connect(KeypadController.close)
	gui.Parent = player:WaitForChild("PlayerGui")
end

local function fit()
	local camera = Workspace.CurrentCamera
	if camera and fitScale then
		local v = camera.ViewportSize
		fitScale.Scale = math.clamp(math.min(v.X / 520, v.Y / 600), 0.5, 1.4)
	end
end

function KeypadController.init(all)
	controllers = all
end

function KeypadController.start()
	build()
	fit()
	local camera = Workspace.CurrentCamera
	if camera then
		camera:GetPropertyChangedSignal("ViewportSize"):Connect(fit)
	end
	UserInputService.InputBegan:Connect(function(input)
		if not isOpen then
			return
		end
		local key = input.KeyCode
		local digit = DIGIT_KEYS[key]
		if digit then
			press(digit)
		elseif key == Enum.KeyCode.Backspace then
			if not waiting and #entered > 0 then
				entered = entered:sub(1, #entered - 1)
				refresh()
				click()
			end
		elseif key == Enum.KeyCode.Return or key == Enum.KeyCode.KeypadEnter then
			submit()
		elseif key == Enum.KeyCode.ButtonB then
			KeypadController.close()
		end
	end)
	RunService.Heartbeat:Connect(function()
		if not isOpen then
			return
		end
		local r = root()
		local h = r and r.Parent and r.Parent:FindFirstChildOfClass("Humanoid")
		if not r or not h or h.Health <= 0 or player:GetAttribute("InMatch") ~= true
			or (openedAt and (r.Position - openedAt).Magnitude > MAX_DISTANCE) then
			task.spawn(KeypadController.close)
		end
	end)
	player:GetAttributeChangedSignal("InMatch"):Connect(function()
		task.spawn(KeypadController.close)
	end)
end

return KeypadController
