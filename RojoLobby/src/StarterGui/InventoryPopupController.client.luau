--!strict

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

print("InventoryPopupController from StarterGui is running.")

local inventoryGui = playerGui:WaitForChild("Inventory", 15)
local inventoryPopup = playerGui:WaitForChild("InventoryPopup", 15)

if not inventoryGui then
	warn("InventoryPopupController could not find PlayerGui.Inventory.")
	return
end

if not inventoryPopup then
	warn("InventoryPopupController could not find PlayerGui.InventoryPopup.")
	return
end

local inventoryOpen = inventoryGui:WaitForChild("InventoryOpen", 15)
local inventoryClose = inventoryPopup:FindFirstChild("InventoryClose", true)

while not inventoryClose do
	task.wait(0.1)
	inventoryClose = inventoryPopup:FindFirstChild("InventoryClose", true)
end

if not inventoryOpen or not inventoryOpen:IsA("GuiButton") then
	warn("InventoryPopupController could not find a GuiButton named InventoryOpen inside PlayerGui.Inventory.")
	return
end

if not inventoryClose:IsA("GuiButton") then
	warn("InventoryPopupController found InventoryClose, but it is not a TextButton/ImageButton.")
	return
end

type PopupObject = {
	object: GuiObject,
	openPosition: UDim2,
	closedPosition: UDim2,
}

local popupObjects: { PopupObject } = {}
for _, child in inventoryPopup:GetChildren() do
	if child:IsA("GuiObject") then
		table.insert(popupObjects, {
			object = child,
			openPosition = child.Position,
			closedPosition = child.Position + UDim2.fromScale(1.15, 0),
		})
	end
end

if #popupObjects == 0 then
	warn("InventoryPopupController could not find any GuiObjects inside InventoryPopup.")
	return
end

local tweenInfo = TweenInfo.new(0.28, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local activeTweens: { Tween } = {}
local isOpen = false

inventoryPopup.Enabled = false
for _, popupObject in popupObjects do
	popupObject.object.Position = popupObject.closedPosition
end

local function tweenPopup(shouldOpen: boolean)
	for _, tween in activeTweens do
		tween:Cancel()
	end
	table.clear(activeTweens)

	isOpen = shouldOpen

	if shouldOpen then
		inventoryPopup.Enabled = true
		for _, popupObject in popupObjects do
			popupObject.object.Position = popupObject.closedPosition
		end
	end

	for index, popupObject in popupObjects do
		local tween = TweenService:Create(popupObject.object, tweenInfo, {
			Position = if shouldOpen then popupObject.openPosition else popupObject.closedPosition,
		})

		table.insert(activeTweens, tween)
		tween:Play()

		if not shouldOpen and index == #popupObjects then
			tween.Completed:Once(function()
				if not isOpen then
					inventoryPopup.Enabled = false
				end
			end)
		end
	end
end

inventoryOpen.Activated:Connect(function()
	tweenPopup(not isOpen)
end)

inventoryClose.Activated:Connect(function()
	tweenPopup(false)
end)

print("InventoryPopupController connected.")
