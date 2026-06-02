--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local LevelConfig = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Constants"):WaitForChild("Level"))

local player = Players.LocalPlayer
local levelLabel = script.Parent:WaitForChild("LevelLabel") :: TextLabel

local barBackground = Instance.new("Frame")
barBackground.Name = "XPBarBackground"
barBackground.AnchorPoint = levelLabel.AnchorPoint
barBackground.BackgroundColor3 = Color3.fromRGB(20, 24, 30)
barBackground.BorderSizePixel = 0
barBackground.Position = levelLabel.Position + UDim2.fromOffset(0, 34)
barBackground.Size = UDim2.fromOffset(180, 8)
barBackground.ZIndex = levelLabel.ZIndex
barBackground.Parent = script.Parent

local barCorner = Instance.new("UICorner")
barCorner.CornerRadius = UDim.new(1, 0)
barCorner.Parent = barBackground

local barFill = Instance.new("Frame")
barFill.Name = "Fill"
barFill.BackgroundColor3 = Color3.fromRGB(70, 210, 120)
barFill.BorderSizePixel = 0
barFill.Size = UDim2.fromScale(0, 1)
barFill.ZIndex = barBackground.ZIndex + 1
barFill.Parent = barBackground

local fillCorner = Instance.new("UICorner")
fillCorner.CornerRadius = UDim.new(1, 0)
fillCorner.Parent = barFill

type LevelUpdate = {
	level: number?,
	xp: number?,
	xpRequired: number?,
}

local function setLevel(level: number, xp: number?, xpRequired: number?)
	levelLabel.Text = `Level {math.floor(level)}`

	local required = xpRequired or player:GetAttribute("LevelXPRequired") or 1
	local currentXP = xp or player:GetAttribute("LevelXP") or 0
	local progress = 0
	if type(required) == "number" and required > 0 and type(currentXP) == "number" then
		progress = math.clamp(currentXP / required, 0, 1)
	end

	barFill.Size = UDim2.fromScale(progress, 1)
end

local function setLevelFromUpdate(update: number | LevelUpdate)
	if type(update) == "number" then
		setLevel(update)
		return
	end

	setLevel(update.level or 1, update.xp, update.xpRequired)
end

task.spawn(function()
	local leaderstats = player:WaitForChild("leaderstats", 15)
	if not leaderstats then
		return
	end

	local level = leaderstats:WaitForChild(LevelConfig.STAT_NAME, 15)
	if not level or not level:IsA("IntValue") then
		return
	end

	setLevel(level.Value)
	level:GetPropertyChangedSignal("Value"):Connect(function()
		setLevel(level.Value)
	end)
end)

player:GetAttributeChangedSignal("LevelXP"):Connect(function()
	local leaderstats = player:FindFirstChild("leaderstats")
	local level = leaderstats and leaderstats:FindFirstChild(LevelConfig.STAT_NAME)
	if level and level:IsA("IntValue") then
		setLevel(level.Value)
	end
end)

local levelRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Level") :: RemoteEvent
levelRemote.OnClientEvent:Connect(setLevelFromUpdate)
