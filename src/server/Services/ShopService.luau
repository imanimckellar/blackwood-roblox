-- ServerScriptService > Server > Services > ShopService
-- The Robux shop (GameConfig.SHOP): the Ghost Laser game pass and packs of flashbangs.
--   Player attributes it keeps: HasLaser (bool), Flashbangs (number in stock).
--   Owning the pass is checked with Roblox on join (and set at once when someone buys it here).
--   Flashbang stock lives in a DataStore, one key per player: { flashbangs = n, receipts = { ids } }.
--     A purchase is written straight to the store (ProcessReceipt), and each receipt id is kept, so a
--     purchase Roblox sends twice is only counted once. Throwing one is saved as "n used", added to the
--     store a few seconds later, so a purchase made on another server in between is never overwritten.
-- In Studio (SHOP.STUDIO_FREE) nothing is bought or saved: you own the laser and get a few flashbangs.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local MarketplaceService = game:GetService("MarketplaceService")
local DataStoreService = game:GetService("DataStoreService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Modules = ReplicatedStorage:WaitForChild("Modules")
local GameConfig = require(Modules:WaitForChild("GameConfig"))
local Net = require(script.Parent.Parent:WaitForChild("Net"))

local SHOP = GameConfig.SHOP

local ShopService = {}

local services = nil
local store = nil
local studioFree = false
local pending = {}      -- userId -> flashbangs thrown but not yet taken off the saved stock
local flushAt = {}      -- userId -> when the next save is due
local lastAsk = {}      -- player -> os.clock() of their last buy request

local function notify(player, message)
	if services and services.RoundService then
		services.RoundService.notify(player, "toast", message)
	end
end

local function keyFor(userId)
	return "u_" .. tostring(userId)
end

local function clampStock(n)
	return math.clamp(math.floor(tonumber(n) or 0), 0, SHOP.FLASHBANG_MAX)
end

-- The pass ------------------------------------------------------------------------------------------------

local function grantLaser(player)
	player:SetAttribute("HasLaser", true)
end

local function checkPass(player)
	if studioFree then
		grantLaser(player)
		return
	end
	if SHOP.LASER_PASS_ID == 0 then
		return
	end
	for attempt = 1, 3 do
		local ok, owns = pcall(MarketplaceService.UserOwnsGamePassAsync, MarketplaceService, player.UserId, SHOP.LASER_PASS_ID)
		if ok then
			if owns and player.Parent then
				grantLaser(player)
			end
			return
		end
		task.wait(attempt * 2)
	end
	warn("[Blackwood] couldn't check the laser pass for " .. player.Name)
end

-- Flashbang stock ---------------------------------------------------------------------------------------------

local function loadStock(player)
	if studioFree then
		player:SetAttribute("Flashbangs", SHOP.STUDIO_FLASHBANGS)
		return
	end
	player:SetAttribute("Flashbangs", 0)
	if not store then
		return
	end
	for attempt = 1, 3 do
		local ok, data = pcall(function()
			return store:GetAsync(keyFor(player.UserId))
		end)
		if ok then
			local saved = type(data) == "table" and data.flashbangs or 0
			if player.Parent then
				player:SetAttribute("Flashbangs", clampStock(saved - (pending[player.UserId] or 0)))
			end
			return
		end
		task.wait(attempt * 2)
	end
	warn("[Blackwood] couldn't load the flashbangs of " .. player.Name)
end

-- Take the thrown ones off the saved stock. Safe to call any time; returns false if the store refused.
local function flush(userId)
	local used = pending[userId]
	if not used or used <= 0 or not store then
		return true
	end
	pending[userId] = 0
	local ok, err = pcall(function()
		store:UpdateAsync(keyFor(userId), function(old)
			old = type(old) == "table" and old or { flashbangs = 0, receipts = {} }
			old.flashbangs = math.max(0, (tonumber(old.flashbangs) or 0) - used)
			return old
		end)
	end)
	if not ok then
		pending[userId] = (pending[userId] or 0) + used
		flushAt[userId] = os.clock() + 15
		warn("[Blackwood] couldn't save flashbangs: " .. tostring(err))
	end
	return ok
end

-- One flashbang out of `player`'s stock. False if they have none.
function ShopService.useFlashbang(player)
	local have = player:GetAttribute("Flashbangs") or 0
	if have <= 0 then
		return false
	end
	player:SetAttribute("Flashbangs", have - 1)
	if not studioFree then
		local id = player.UserId
		pending[id] = (pending[id] or 0) + 1
		flushAt[id] = flushAt[id] or (os.clock() + 4)
	end
	return true
end

local function processReceipt(info)
	if SHOP.FLASHBANG_PRODUCT_ID == 0 or info.ProductId ~= SHOP.FLASHBANG_PRODUCT_ID or not store then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	local result = nil
	local ok, err = pcall(function()
		store:UpdateAsync(keyFor(info.PlayerId), function(old)
			old = type(old) == "table" and old or { flashbangs = 0, receipts = {} }
			old.receipts = type(old.receipts) == "table" and old.receipts or {}
			for _, id in ipairs(old.receipts) do
				if id == info.PurchaseId then
					result = "already"
					return nil -- counted before: leave the store as it is
				end
			end
			old.flashbangs = clampStock((tonumber(old.flashbangs) or 0) + SHOP.FLASHBANG_PACK)
			table.insert(old.receipts, info.PurchaseId)
			while #old.receipts > 50 do
				table.remove(old.receipts, 1)
			end
			result = "granted"
			return old
		end)
	end)
	if not ok then
		warn("[Blackwood] flashbang purchase not saved yet: " .. tostring(err))
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	if result == "granted" then
		local player = Players:GetPlayerByUserId(info.PlayerId)
		if player then
			player:SetAttribute("Flashbangs", clampStock((player:GetAttribute("Flashbangs") or 0) + SHOP.FLASHBANG_PACK))
			notify(player, string.format("+%d flashbangs. Press G in a hunt to throw one.", SHOP.FLASHBANG_PACK))
		end
	end
	return Enum.ProductPurchaseDecision.PurchaseGranted
end

-- Buying --------------------------------------------------------------------------------------------------------

local function buy(player, what)
	local t = os.clock()
	if lastAsk[player] and t - lastAsk[player] < 1 then
		return
	end
	lastAsk[player] = t
	if what == "Laser" then
		if player:GetAttribute("HasLaser") then
			notify(player, "You already own the Ghost Laser. Hold V with your revolver out.")
		elseif studioFree then
			grantLaser(player)
		elseif SHOP.LASER_PASS_ID == 0 then
			notify(player, "The Ghost Laser is coming soon.")
		else
			pcall(MarketplaceService.PromptGamePassPurchase, MarketplaceService, player, SHOP.LASER_PASS_ID)
		end
	elseif what == "Flashbang" then
		if studioFree then
			player:SetAttribute("Flashbangs", clampStock((player:GetAttribute("Flashbangs") or 0) + SHOP.FLASHBANG_PACK))
			notify(player, string.format("Studio test: +%d flashbangs (free in Studio)", SHOP.FLASHBANG_PACK))
		elseif SHOP.FLASHBANG_PRODUCT_ID == 0 or not store then
			notify(player, "Flashbangs are coming soon.")
		elseif (player:GetAttribute("Flashbangs") or 0) + SHOP.FLASHBANG_PACK > SHOP.FLASHBANG_MAX then
			notify(player, "You can't carry any more flashbangs.")
		else
			pcall(MarketplaceService.PromptProductPurchase, MarketplaceService, player, SHOP.FLASHBANG_PRODUCT_ID)
		end
	end
end

local function onJoin(player)
	task.spawn(checkPass, player)
	task.spawn(loadStock, player)
end

function ShopService.init(allServices)
	services = allServices
	studioFree = SHOP.STUDIO_FREE == true and RunService:IsStudio()
	if not studioFree then
		local ok, result = pcall(DataStoreService.GetDataStore, DataStoreService, SHOP.DATASTORE)
		if ok then
			store = result
		else
			warn("[Blackwood] shop: no DataStore (" .. tostring(result) .. ")")
		end
		MarketplaceService.ProcessReceipt = processReceipt
	end
end

function ShopService.start()
	local remote = Net.get("Shop")
	if remote then
		remote.OnServerEvent:Connect(function(player, action, what)
			if action == "buy" and (what == "Laser" or what == "Flashbang") then
				buy(player, what)
			end
		end)
	end
	MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(player, passId, purchased)
		if purchased and passId == SHOP.LASER_PASS_ID and SHOP.LASER_PASS_ID ~= 0 then
			grantLaser(player)
			notify(player, "Ghost Laser unlocked! Hold V with your revolver out.")
		end
	end)
	Players.PlayerAdded:Connect(onJoin)
	for _, player in ipairs(Players:GetPlayers()) do
		onJoin(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		lastAsk[player] = nil
		local id = player.UserId
		flushAt[id] = nil
		task.spawn(flush, id)
	end)
	game:BindToClose(function()
		if studioFree then
			return
		end
		for id, used in pairs(pending) do
			if used > 0 then
				flush(id)
			end
		end
	end)
	-- throws are saved a few seconds after they happen (several throws in a row make one save)
	task.spawn(function()
		while true do
			task.wait(1)
			local t = os.clock()
			for id, at in pairs(flushAt) do
				if t >= at then
					flushAt[id] = nil
					task.spawn(flush, id)
				end
			end
		end
	end)
end

return ShopService
