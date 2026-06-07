--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local dailyRewardRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("DailyReward") :: RemoteFunction

print("DailyRewardPopupController is running.")

local dailyRewardGui = playerGui:WaitForChild("DailyReward", 15)
local dailyRewardPopup = playerGui:WaitForChild("DailyRewardPopup", 15)

if not dailyRewardGui then
	warn("DailyRewardPopupController could not find PlayerGui.DailyReward.")
	return
end

if not dailyRewardPopup or not dailyRewardPopup:IsA("ScreenGui") then
	warn("DailyRewardPopupController could not find PlayerGui.DailyRewardPopup.")
	return
end

type PopupObject = {
	object: GuiObject,
	openPosition: UDim2,
	closedPosition: UDim2,
}

local popupObjects: { PopupObject } = {}
for _, child in dailyRewardPopup:GetChildren() do
	if child:IsA("GuiObject") then
		table.insert(popupObjects, {
			object = child,
			openPosition = child.Position,
			closedPosition = child.Position + UDim2.fromScale(1.15, 0),
		})
	end
end

if #popupObjects == 0 then
	warn("DailyRewardPopupController could not find any GuiObjects inside DailyRewardPopup.")
	return
end

local tweenInfo = TweenInfo.new(0.28, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local activeTweens: { Tween } = {}
local isOpen = false
local isClaiming = false

dailyRewardPopup.Enabled = false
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
		dailyRewardPopup.Enabled = true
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
					dailyRewardPopup.Enabled = false
				end
			end)
		end
	end
end

local function findDayOneButton(): GuiButton?
	local popupOpenFrame = dailyRewardPopup:FindFirstChild("DailyRewardPopupOpen", true)
	local searchRoot = popupOpenFrame or dailyRewardPopup
	local dayOne = searchRoot:FindFirstChild("Day1", true)

	if dayOne and dayOne:IsA("GuiButton") then
		return dayOne
	end

	if dayOne and dayOne:IsA("GuiObject") then
		for _, descendant in dayOne:GetDescendants() do
			if descendant:IsA("GuiButton") then
				return descendant
			end
		end
	end

	warn("DailyRewardPopupController could not find a Day1 GuiButton or a GuiButton inside Day1.")
	return nil
end

local function findOrCreateStatusLabel(): TextLabel
	local popupOpenFrame = dailyRewardPopup:FindFirstChild("DailyRewardPopupOpen", true)
	local parent = if popupOpenFrame and popupOpenFrame:IsA("GuiObject") then popupOpenFrame else dailyRewardPopup

	for _, name in { "DailyRewardMessage", "RewardMessage", "ClaimMessage", "Status" } do
		local existing = parent:FindFirstChild(name, true)
		if existing and existing:IsA("TextLabel") then
			return existing
		end
	end

	local label = Instance.new("TextLabel")
	label.Name = "DailyRewardMessage"
	label.AnchorPoint = Vector2.new(0.5, 1)
	label.BackgroundTransparency = 1
	label.Position = UDim2.fromScale(0.5, 0.95)
	label.Size = UDim2.fromScale(0.86, 0.12)
	label.Font = Enum.Font.GothamBold
	label.Text = ""
	label.TextColor3 = Color3.fromRGB(255, 255, 255)
	label.TextScaled = true
	label.TextStrokeTransparency = 0.35
	label.Parent = parent

	return label
end

local dayOneButton = findDayOneButton()
local statusLabel = findOrCreateStatusLabel()

local function setDayOneAvailable(canClaim: boolean, message: string?)
	if dayOneButton then
		dayOneButton.Active = canClaim
		dayOneButton.AutoButtonColor = canClaim
	end

	if message and message ~= "" then
		statusLabel.Text = message
	end
end

local function applyRewardState(result: any)
	if type(result) ~= "table" then
		return
	end

	local canClaimDay1 = result.canClaimDay1 == true
	local claimed = result.claimed == true

	if claimed then
		setDayOneAvailable(false, if result.message ~= "" then result.message else "Day 1 reward already claimed.")
	elseif not canClaimDay1 then
		setDayOneAvailable(false, if result.message ~= "" then result.message else "Day 1 reward is no longer available.")
	else
		setDayOneAvailable(true, "")
	end
end

task.spawn(function()
	local success, result = pcall(function()
		return dailyRewardRemote:InvokeServer("GetState")
	end)

	if success then
		applyRewardState(result)
	else
		warn(`DailyRewardPopupController could not load reward state: {result}`)
	end
end)

if dayOneButton then
	dayOneButton.Activated:Connect(function()
		if isClaiming then
			return
		end

		isClaiming = true
		statusLabel.Text = "Claiming..."
		setDayOneAvailable(false)

		local success, result = pcall(function()
			return dailyRewardRemote:InvokeServer("ClaimDay1")
		end)

		isClaiming = false

		if success then
			applyRewardState(result)
		else
			warn(`DailyRewardPopupController could not claim Day1 reward: {result}`)
			statusLabel.Text = "Could not claim reward. Please try again."
			setDayOneAvailable(true)
		end
	end)
end

local connectedOpenButton = false
for _, descendant in dailyRewardGui:GetDescendants() do
	if descendant:IsA("GuiButton") then
		connectedOpenButton = true
		descendant.Activated:Connect(function()
			tweenPopup(not isOpen)
		end)
	end
end

if not connectedOpenButton then
	warn("DailyRewardPopupController could not find a TextButton/ImageButton inside PlayerGui.DailyReward.")
end

local connectedCloseButton = false
for _, descendant in dailyRewardPopup:GetDescendants() do
	if descendant:IsA("GuiButton") and descendant.Name == "DailyRewardClose" then
		connectedCloseButton = true
		descendant.Activated:Connect(function()
			tweenPopup(false)
		end)
	end
end

if not connectedCloseButton then
	warn("DailyRewardPopupController could not find a GuiButton named DailyRewardClose inside PlayerGui.DailyRewardPopup.")
end

print("DailyRewardPopupController connected.")
