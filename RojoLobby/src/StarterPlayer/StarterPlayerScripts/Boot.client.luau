local Controllers = script.Parent.Controllers

for _, module in Controllers:GetChildren() do
	if module:IsA("ModuleScript") then
		local success, controllerOrError = pcall(require, module)
		if not success then
			warn(`Failed to load controller {module.Name}: {controllerOrError}`)
			continue
		end

		local controller = controllerOrError
		if type(controller.init) == "function" then
			local initSuccess, initError = pcall(controller.init)
			if not initSuccess then
				warn(`Failed to init controller {module.Name}: {initError}`)
			end
		end
	end
end

print("Client started!")

task.spawn(function()
	local Players = game:GetService("Players")

	local player = Players.LocalPlayer
	local playerGui = player:WaitForChild("PlayerGui")

	local inventoryGui = playerGui:WaitForChild("Inventory", 15)
	local inventoryPopup = playerGui:WaitForChild("InventoryPopup", 15)

	if not inventoryGui then
		warn("Inventory script could not find PlayerGui.Inventory.")
		return
	end

	if not inventoryPopup then
		warn("Inventory script could not find PlayerGui.InventoryPopup.")
		return
	end

	local inventoryOpen = inventoryGui:WaitForChild("InventoryOpen", 15)
	local inventoryClose = inventoryPopup:FindFirstChild("InventoryClose", true)

	while not inventoryClose do
		task.wait(0.1)
		inventoryClose = inventoryPopup:FindFirstChild("InventoryClose", true)
	end

	if not inventoryOpen or not inventoryOpen:IsA("GuiButton") then
		warn("Inventory script could not find a GuiButton named InventoryOpen inside PlayerGui.Inventory.")
		return
	end

	if not inventoryClose:IsA("GuiButton") then
		warn("Inventory script found InventoryClose, but it is not a TextButton/ImageButton.")
		return
	end

	inventoryPopup.Enabled = false

	inventoryOpen.Activated:Connect(function()
		print("InventoryOpen clicked from Boot.client.")
		inventoryPopup.Enabled = true
	end)

	inventoryClose.Activated:Connect(function()
		print("InventoryClose clicked from Boot.client.")
		inventoryPopup.Enabled = false
	end)

	print("Inventory open/close connected from Boot.client.")
end)
