--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local waveRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Wave") :: RemoteEvent

local gui = script.Parent

local function addStroke(instance: GuiObject, color: Color3, thickness: number, transparency: number?)
	local stroke = Instance.new("UIStroke")
	stroke.Color = color
	stroke.Thickness = thickness
	stroke.Transparency = transparency or 0
	stroke.Parent = instance
	return stroke
end

local function addCorner(instance: GuiObject, radius: number)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius)
	corner.Parent = instance
	return corner
end

local function makeText(parent: Instance, name: string, text: string, position: UDim2, size: UDim2, textSize: number): TextLabel
	local label = Instance.new("TextLabel")
	label.Name = name
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.FredokaOne
	label.Position = position
	label.Size = size
	label.Text = text
	label.TextColor3 = Color3.fromRGB(255, 255, 255)
	label.TextScaled = false
	label.TextSize = textSize
	label.ZIndex = 35
	label.Parent = parent

	addStroke(label, Color3.fromRGB(0, 0, 0), math.max(2, math.floor(textSize / 9)))
	return label
end

local root = Instance.new("Frame")
root.Name = "WaveHud"
root.AnchorPoint = Vector2.new(0.5, 0)
root.BackgroundTransparency = 1
root.Position = UDim2.fromScale(0.5, 0.018)
root.Size = UDim2.fromOffset(560, 230)
root.ZIndex = 30
root.Parent = gui

local banner = Instance.new("Frame")
banner.Name = "WaveBanner"
banner.AnchorPoint = Vector2.new(0.5, 0)
banner.BackgroundColor3 = Color3.fromRGB(67, 235, 18)
banner.BorderSizePixel = 0
banner.Position = UDim2.fromScale(0.5, 0)
banner.Size = UDim2.fromOffset(470, 86)
banner.ZIndex = 31
banner.Parent = root
addCorner(banner, 4)
addStroke(banner, Color3.fromRGB(6, 18, 6), 5)

local bannerGradient = Instance.new("UIGradient")
bannerGradient.Color = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Color3.fromRGB(158, 255, 19)),
	ColorSequenceKeypoint.new(0.45, Color3.fromRGB(35, 231, 16)),
	ColorSequenceKeypoint.new(1, Color3.fromRGB(17, 162, 12)),
})
bannerGradient.Rotation = 90
bannerGradient.Parent = banner

for row = 0, 3 do
	for column = 0, 8 do
		local tile = Instance.new("Frame")
		tile.BackgroundColor3 = if (row + column) % 2 == 0 then Color3.fromRGB(112, 255, 28) else Color3.fromRGB(24, 205, 20)
		tile.BackgroundTransparency = 0.62
		tile.BorderSizePixel = 0
		tile.Position = UDim2.fromOffset(column * 54, row * 22)
		tile.Size = UDim2.fromOffset(52, 20)
		tile.ZIndex = 32
		tile.Parent = banner
	end
end

local waveLabel = makeText(banner, "WaveLabel", "WAVE 1", UDim2.fromScale(0, 0), UDim2.fromScale(1, 1), 62)

local statusBox = Instance.new("Frame")
statusBox.Name = "StatusBox"
statusBox.AnchorPoint = Vector2.new(0.5, 0)
statusBox.BackgroundColor3 = Color3.fromRGB(10, 14, 20)
statusBox.BackgroundTransparency = 0.08
statusBox.BorderSizePixel = 0
statusBox.Position = UDim2.fromOffset(280, 98)
statusBox.Size = UDim2.fromOffset(250, 62)
statusBox.ZIndex = 31
statusBox.Parent = root
addCorner(statusBox, 10)
addStroke(statusBox, Color3.fromRGB(0, 0, 0), 3)

local statusTitle = makeText(statusBox, "StatusTitle", "ZOMBIES LEFT", UDim2.fromOffset(0, 5), UDim2.new(1, 0, 0, 26), 25)
local statusValue = makeText(statusBox, "StatusValue", "0", UDim2.fromOffset(0, 30), UDim2.new(1, 0, 0, 28), 27)

local buttonRow = Instance.new("Frame")
buttonRow.Name = "ButtonRow"
buttonRow.AnchorPoint = Vector2.new(0.5, 0)
buttonRow.BackgroundTransparency = 1
buttonRow.Position = UDim2.fromOffset(280, 178)
buttonRow.Size = UDim2.fromOffset(410, 74)
buttonRow.ZIndex = 31
buttonRow.Parent = root

local skipButton = Instance.new("TextButton")
skipButton.Name = "SkipButton"
skipButton.BackgroundColor3 = Color3.fromRGB(69, 204, 12)
skipButton.BorderSizePixel = 0
skipButton.Position = UDim2.fromOffset(0, 0)
skipButton.Size = UDim2.fromOffset(190, 72)
skipButton.Text = ""
skipButton.ZIndex = 32
skipButton.Parent = buttonRow
addCorner(skipButton, 12)
addStroke(skipButton, Color3.fromRGB(0, 0, 0), 4)

local skipGradient = Instance.new("UIGradient")
skipGradient.Color = ColorSequence.new(Color3.fromRGB(95, 255, 31), Color3.fromRGB(37, 143, 4))
skipGradient.Rotation = 90
skipGradient.Parent = skipButton

local skipTitle = makeText(skipButton, "SkipTitle", "SKIP WAVE", UDim2.fromOffset(0, 10), UDim2.new(1, 0, 0, 30), 26)
local skipSub = makeText(skipButton, "SkipSub", "FREE", UDim2.fromOffset(0, 42), UDim2.new(1, 0, 0, 24), 20)
skipSub.TextColor3 = Color3.fromRGB(90, 255, 52)

local autoButton = Instance.new("TextButton")
autoButton.Name = "AutoSkipButton"
autoButton.BackgroundColor3 = Color3.fromRGB(250, 208, 24)
autoButton.BorderSizePixel = 0
autoButton.Position = UDim2.fromOffset(220, 0)
autoButton.Size = UDim2.fromOffset(190, 72)
autoButton.Text = ""
autoButton.ZIndex = 32
autoButton.Parent = buttonRow
addCorner(autoButton, 12)
addStroke(autoButton, Color3.fromRGB(0, 0, 0), 4)

local autoGradient = Instance.new("UIGradient")
autoGradient.Color = ColorSequence.new(Color3.fromRGB(255, 239, 34), Color3.fromRGB(232, 167, 13))
autoGradient.Rotation = 90
autoGradient.Parent = autoButton

local autoTitle = makeText(autoButton, "AutoTitle", "AUTO SKIP", UDim2.fromOffset(0, 10), UDim2.new(1, 0, 0, 30), 26)
local autoSub = makeText(autoButton, "AutoSub", "OFF", UDim2.fromOffset(45, 43), UDim2.new(0, 100, 0, 24), 20)
autoSub.BackgroundColor3 = Color3.fromRGB(80, 66, 0)
autoSub.BackgroundTransparency = 0.15
autoSub.TextColor3 = Color3.fromRGB(120, 255, 50)
addCorner(autoSub, 7)

local autoSkipEnabledByPlayer = false

local function getNumberAttribute(name: string, fallback: number): number
	local value = Workspace:GetAttribute(name)
	if type(value) == "number" then
		return value
	end

	return fallback
end

local function getBooleanAttribute(name: string, fallback: boolean): boolean
	local value = Workspace:GetAttribute(name)
	if type(value) == "boolean" then
		return value
	end

	return fallback
end

local function setSkipButtonEnabled(isEnabled: boolean)
	skipButton.Visible = isEnabled
	skipButton.Active = isEnabled
	skipButton.AutoButtonColor = isEnabled
	skipButton.BackgroundTransparency = 0
	skipTitle.TextTransparency = 0
	skipSub.TextTransparency = 0
end

local function update()
	local currentWave = getNumberAttribute("CurrentWave", 0)
	local zombiesRemaining = getNumberAttribute("ZombiesRemaining", 0)
	local zombiesTotal = getNumberAttribute("ZombiesTotal", 0)
	local isIntermission = getBooleanAttribute("WaveIntermission", false)
	local skipUnlocked = getBooleanAttribute("WaveSkipUnlocked", false)
	local skipVotes = getNumberAttribute("SkipVotes", 0)
	local requiredVotes = getNumberAttribute("SkipVotesRequired", 1)
	local autoSkipVotes = getNumberAttribute("AutoSkipVotes", 0)
	local autoSkipEnabled = getBooleanAttribute("AutoSkipEnabled", false)

	waveLabel.Text = `WAVE {currentWave}`

	if isIntermission then
		statusTitle.Text = "INTERMISSION"
		statusValue.Text = "STARTING"
	elseif zombiesRemaining <= 0 then
		statusTitle.Text = "WAVE CLEAR"
		statusValue.Text = "READY"
	else
		statusTitle.Text = "ZOMBIES LEFT"
		statusValue.Text = tostring(zombiesRemaining)
	end

	if skipUnlocked then
		setSkipButtonEnabled(true)
		skipSub.Text = `{skipVotes}/{requiredVotes}`
	else
		setSkipButtonEnabled(false)
	end

	local autoState = if autoSkipEnabledByPlayer then "ON" else "OFF"
	autoSub.Text = `{autoState} {autoSkipVotes}/{requiredVotes}`
	autoButton.BackgroundColor3 = if autoSkipEnabled or autoSkipEnabledByPlayer
		then Color3.fromRGB(250, 208, 24)
		else Color3.fromRGB(110, 110, 110)
end

skipButton.Activated:Connect(function()
	if not getBooleanAttribute("WaveSkipUnlocked", false) then
		return
	end

	waveRemote:FireServer("VoteSkip")
end)

autoButton.Activated:Connect(function()
	autoSkipEnabledByPlayer = not autoSkipEnabledByPlayer
	waveRemote:FireServer("SetAutoSkip", autoSkipEnabledByPlayer)
	update()
end)

for _, attributeName in {
	"CurrentWave",
	"ZombiesRemaining",
	"ZombiesTotal",
	"WaveIntermission",
	"WaveSkipUnlocked",
	"SkipVotes",
	"SkipVotesRequired",
	"AutoSkipVotes",
	"AutoSkipEnabled",
} do
	Workspace:GetAttributeChangedSignal(attributeName):Connect(update)
end

waveRemote.OnClientEvent:Connect(update)
update()
