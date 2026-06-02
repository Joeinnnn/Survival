--!strict

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

print("VipShopPopupController is running.")

local vipShopGui = playerGui:WaitForChild("VipShop", 15)
local vipShopPopup = playerGui:WaitForChild("VipShopPopup", 15)

if not vipShopGui then
	warn("VipShopPopupController could not find PlayerGui.VipShop.")
	return
end

if not vipShopPopup or not vipShopPopup:IsA("ScreenGui") then
	warn("VipShopPopupController could not find PlayerGui.VipShopPopup.")
	return
end

type PopupObject = {
	object: GuiObject,
	openPosition: UDim2,
	closedPosition: UDim2,
}

local popupObjects: { PopupObject } = {}
for _, child in vipShopPopup:GetChildren() do
	if child:IsA("GuiObject") then
		table.insert(popupObjects, {
			object = child,
			openPosition = child.Position,
			closedPosition = child.Position + UDim2.fromScale(1.15, 0),
		})
	end
end

if #popupObjects == 0 then
	warn("VipShopPopupController could not find any GuiObjects inside VipShopPopup.")
	return
end

local tweenInfo = TweenInfo.new(0.28, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local activeTweens: { Tween } = {}
local isOpen = false

vipShopPopup.Enabled = false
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
		vipShopPopup.Enabled = true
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
					vipShopPopup.Enabled = false
				end
			end)
		end
	end
end

local connectedOpenButton = false
for _, descendant in vipShopGui:GetDescendants() do
	if descendant:IsA("GuiButton") then
		connectedOpenButton = true
		descendant.Activated:Connect(function()
			tweenPopup(not isOpen)
		end)
	end
end

if not connectedOpenButton then
	warn("VipShopPopupController could not find a TextButton/ImageButton inside PlayerGui.VipShop.")
end

local connectedCloseButton = false
for _, descendant in vipShopPopup:GetDescendants() do
	if descendant:IsA("GuiButton") and descendant.Name == "VipShopClose" then
		connectedCloseButton = true
		descendant.Activated:Connect(function()
			tweenPopup(false)
		end)
	end
end

if not connectedCloseButton then
	warn("VipShopPopupController could not find a GuiButton named VipShopClose inside PlayerGui.VipShopPopup.")
end

print("VipShopPopupController connected.")
