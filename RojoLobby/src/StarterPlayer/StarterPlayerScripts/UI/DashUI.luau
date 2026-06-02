--!strict

local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Players = game:GetService("Players")

local DashUI = {}

local UPDATE_INTERVAL = 0.1

local function isMobileDevice(): boolean
	return UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
end

function DashUI.init(getCooldownRemaining: () -> number, onDashRequested: () -> ())
	if not isMobileDevice() then
		return
	end

	local player = Players.LocalPlayer
	local playerGui = player:WaitForChild("PlayerGui")

	local screenGui = Instance.new("ScreenGui")
	screenGui.Name = "DashUI"
	screenGui.ResetOnSpawn = false
	screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	screenGui.Parent = playerGui

	local button = Instance.new("TextButton")
	button.Name = "DashButton"
	button.Size = UDim2.fromOffset(88, 88)
	button.Position = UDim2.new(1, -108, 1, -128)
	button.AnchorPoint = Vector2.new(0, 0)
	button.BackgroundColor3 = Color3.fromRGB(45, 125, 210)
	button.BorderSizePixel = 0
	button.Font = Enum.Font.GothamBold
	button.TextColor3 = Color3.new(1, 1, 1)
	button.TextScaled = true
	button.Text = "DASH"
	button.AutoButtonColor = true
	button.Parent = screenGui

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.2, 0)
	corner.Parent = button

	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.fromRGB(20, 60, 120)
	stroke.Thickness = 2
	stroke.Parent = button

	local padding = Instance.new("UIPadding")
	padding.PaddingLeft = UDim.new(0, 6)
	padding.PaddingRight = UDim.new(0, 6)
	padding.PaddingTop = UDim.new(0, 6)
	padding.PaddingBottom = UDim.new(0, 6)
	padding.Parent = button

	local function updateVisual()
		local remaining = getCooldownRemaining()
		if remaining > 0 then
			button.Active = false
			button.AutoButtonColor = false
			button.BackgroundColor3 = Color3.fromRGB(70, 70, 75)
			button.Text = string.format("%.1f", remaining)
		else
			button.Active = true
			button.AutoButtonColor = true
			button.BackgroundColor3 = Color3.fromRGB(45, 125, 210)
			button.Text = "DASH"
		end
	end

	button.Activated:Connect(function()
		if getCooldownRemaining() > 0 then
			return
		end
		onDashRequested()
	end)

	local elapsed = 0
	RunService.Heartbeat:Connect(function(dt: number)
		elapsed += dt
		if elapsed < UPDATE_INTERVAL then
			return
		end
		elapsed = 0
		updateVisual()
	end)

	updateVisual()
end

return DashUI
