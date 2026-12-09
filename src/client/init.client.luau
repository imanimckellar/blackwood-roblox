-- StarterPlayer > StarterPlayerScripts > Client  (the ONLY LocalScript)
-- Loads every controller, runs all init()s, then all start()s.

local controllers = {}
for _, module in ipairs(script:WaitForChild("Controllers"):GetChildren()) do
	if module:IsA("ModuleScript") then
		controllers[module.Name] = require(module)
	end
end

for name, controller in pairs(controllers) do
	if type(controller.init) == "function" then
		local ok, err = pcall(controller.init, controllers)
		if not ok then
			warn("[Blackwood] " .. name .. ".init failed: " .. tostring(err))
		end
	end
end

for _, controller in pairs(controllers) do
	if type(controller.start) == "function" then
		task.spawn(controller.start)
	end
end

