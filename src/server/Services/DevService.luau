-- ServerScriptService > Server > Services > DevService
-- Test tools, ONLY inside Roblox Studio (the remote isn't even created in a live server).
-- The dev panel (DevPanelController, P to show/hide) sends these.

local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Modules = ReplicatedStorage:WaitForChild("Modules")
local GameConfig = require(Modules:WaitForChild("GameConfig"))
local Remotes = require(Modules:WaitForChild("Remotes"))
local Net = require(script.Parent.Parent:WaitForChild("Net"))

local DevService = {}

local services = nil

local function teleport(player, where)
	local character = player.Character
	if not character then
		return
	end
	local target = services.MapService.getLandmark(where)
	if target then
		character:PivotTo(CFrame.new(target + Vector3.new(0, 3.5, 0)))
	end
end

local handlers = {
	hunt = function(player) services.GhostService.force("hunt", player) end,
	watch = function(player) services.GhostService.force("watch", player) end,
	behind = function(player) services.GhostService.force("behind", player) end,
	manifest = function(player) services.GhostService.force("manifest", player) end,
	haunt = function(player) services.GhostService.force("haunt", player) end,
	girl = function(player) services.GhostService.force("manifest", player, "Girl") end,
	hollow = function(player) services.GhostService.force("watch", player, "Hollow") end,
	clues = function() services.RoundService.devGiveClues(GameConfig.ROUND.CLUES_FOR_RITUAL) end,
	captives = function(player) services.CaptiveService.devFreeAll(player) end,
	doll = function(player) services.RoundService.devDollTo(player) end,
	win = function() services.RoundService.devWin() end,
	night = function()
		services.RoundService.startNight()
		services.PlayerService.respawnAll()
	end,
	match = function(player)
		if services.MatchService.isRunning() then
			services.MatchService.join(player)
		else
			services.MatchService.startMatch({ player }, { mode = "Blackwood", size = 1 })
		end
	end,
	lobby = function() services.MatchService.endMatch("dev") end,
	fuses = function(player) services.ObjectiveService.devFuses(player) end,
	power = function() services.HouseService.devFuses() end,
	seal = function() services.ObjectiveService.devSeal() end,
	safe = function() services.ObjectiveService.devSafe() end,
	code = function(player)
		services.RoundService.notify(player, "toast", "Safe code: " .. services.ObjectiveService.getCode()
			.. " (written in flat " .. tostring(services.RoundService.getState():GetAttribute("SafeFlat")) .. ")")
	end,
	bind = function(player) services.GhostService.force("seal", player) end,
	ammo = function(player)
		services.GunService.give(player, "Seal", 6)
		services.GunService.give(player, "Salt", 18)
		services.GunService.give(player, "Iron", 42)
	end,
	sanity = function(player) player:SetAttribute("Sanity", 20) end,
	refill = function(player)
		services.GunService.refill(player)
		services.ItemService.refill(player)
		player:SetAttribute("Sanity", 100)
		local h = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		if h then
			h.Health = h.MaxHealth
		end
	end,
	god = function(player)
		local character = player.Character
		if character then
			local ff = character:FindFirstChild("DevShield")
			if ff then
				ff:Destroy()
			else
				ff = Instance.new("ForceField")
				ff.Name = "DevShield"
				ff.Visible = false
				ff.Parent = character
			end
		end
	end,
	tp = teleport,
}

function DevService.init(allServices)
	services = allServices
end

function DevService.start()
	if not (RunService:IsStudio() and GameConfig.DEV_TOOLS_IN_STUDIO) then
		return
	end
	local remote = Net.get(Remotes.DEV_EVENT)
	if not remote then
		return
	end
	remote.OnServerEvent:Connect(function(player, action, arg)
		local handler = handlers[action]
		if handler then
			local ok, err = pcall(handler, player, arg)
			if not ok then
				warn("[Blackwood] dev " .. tostring(action) .. ": " .. tostring(err))
			end
		end
	end)
	_G.Blackwood = services -- command-bar access while testing in Studio
	Workspace:SetAttribute("DevTools", true)
end

return DevService
