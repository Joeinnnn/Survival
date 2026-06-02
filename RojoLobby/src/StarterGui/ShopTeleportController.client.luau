--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local shopTeleportRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("ShopTeleport") :: RemoteEvent

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local shopGui = playerGui:WaitForChild("Shop", 15)
if not shopGui then
	warn("ShopTeleportController could not find PlayerGui.Shop.")
	return
end

local shopPopup = playerGui:WaitForChild("ShopPopup", 15)
if not shopPopup or not shopPopup:IsA("ScreenGui") then
	warn("ShopTeleportController could not find PlayerGui.ShopPopup.")
	return
end

type PopupObject = {
	object: GuiObject,
	openPosition: UDim2,
	closedPosition: UDim2,
}

local popupObjects: { PopupObject } = {}
for _, child in shopPopup:GetChildren() do
	if child:IsA("GuiObject") then
		table.insert(popupObjects, {
			object = child,
			openPosition = child.Position,
			closedPosition = child.Position + UDim2.fromScale(1.15, 0),
		})
	end
end

if #popupObjects == 0 then
	warn("ShopTeleportController could not find any GuiObjects inside ShopPopup.")
	return
end

local tweenInfo = TweenInfo.new(0.28, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local activeTweens: { Tween } = {}
local isOpen = false

shopPopup.Enabled = false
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
		shopPopup.Enabled = true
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
					shopPopup.Enabled = false
				end
			end)
		end
	end
end

local connectedButton = false
for _, descendant in shopGui:GetDescendants() do
	if descendant:IsA("GuiButton") then
		connectedButton = true
		descendant.Activated:Connect(function()
			shopTeleportRemote:FireServer("TeleportToShop")
		end)
	end
end

if not connectedButton then
	warn("ShopTeleportController could not find a TextButton/ImageButton inside PlayerGui.Shop.")
end

local connectedCloseButton = false
for _, descendant in shopPopup:GetDescendants() do
	if descendant:IsA("GuiButton") and descendant.Name == "ShopClose" then
		connectedCloseButton = true
		descendant.Activated:Connect(function()
			tweenPopup(false)
		end)
	end
end

if not connectedCloseButton then
	warn("ShopTeleportController could not find a GuiButton named ShopClose inside PlayerGui.ShopPopup.")
end

shopTeleportRemote.OnClientEvent:Connect(function(action: string)
	if action == "ShowShopPopup" then
		tweenPopup(true)
	elseif action == "HideShopPopup" then
		tweenPopup(false)
	end
end)
