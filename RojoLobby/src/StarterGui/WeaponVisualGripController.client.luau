--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local WeaponConfig = require(ReplicatedStorage.Shared.Constants.Weapon)

local player = Players.LocalPlayer
local connectedTools: { [Tool]: boolean } = {}

local GRIP_NAME = "M4LocalGrip"
local GRIP_OFFSET = CFrame.new(0, -0.9, -0.35) * CFrame.Angles(math.rad(-90), 0, math.rad(90))

local function findRightHand(character: Model): BasePart?
	local rightHand = character:FindFirstChild("RightHand")
	if rightHand and rightHand:IsA("BasePart") then
		return rightHand
	end

	local rightArm = character:FindFirstChild("Right Arm")
	if rightArm and rightArm:IsA("BasePart") then
		return rightArm
	end

	return nil
end

local function removeGrip(character: Model?)
	if not character then
		return
	end

	for _, descendant in character:GetDescendants() do
		if descendant:IsA("Motor6D") and descendant.Name == GRIP_NAME then
			descendant:Destroy()
		end
	end
end

local function preparePart(part: BasePart)
	part.Anchored = false
	part.CanCollide = false
	part.CanQuery = false
	part.Massless = true
end

local function attachTool(tool: Tool)
	local character = player.Character
	if not character or tool.Parent ~= character then
		return
	end

	local hand = findRightHand(character)
	local handle = tool:FindFirstChild("Handle")
	if not (hand and handle and handle:IsA("BasePart")) then
		return
	end

	for _, descendant in tool:GetDescendants() do
		if descendant:IsA("BasePart") then
			preparePart(descendant)
		end
	end

	removeGrip(character)
	handle.CFrame = hand.CFrame * GRIP_OFFSET

	local grip = Instance.new("Motor6D")
	grip.Name = GRIP_NAME
	grip.Part0 = hand
	grip.Part1 = handle
	grip.C0 = GRIP_OFFSET
	grip.C1 = CFrame.identity
	grip.Parent = hand

	print("WeaponVisualGripController attached", tool:GetFullName(), "to", hand:GetFullName())
end

local function connectTool(tool: Tool)
	if connectedTools[tool] then
		return
	end

	connectedTools[tool] = true

	tool.Equipped:Connect(function()
		task.defer(function()
			attachTool(tool)
		end)
	end)

	tool.Unequipped:Connect(function()
		removeGrip(player.Character)
	end)
end

local function scanContainer(container: Instance?)
	if not container then
		return
	end

	for _, child in container:GetChildren() do
		if child:IsA("Tool") and child.Name == WeaponConfig.TOOL_NAME then
			connectTool(child)
		end
	end

	container.ChildAdded:Connect(function(child)
		if child:IsA("Tool") and child.Name == WeaponConfig.TOOL_NAME then
			connectTool(child)
		end
	end)
end

local function onCharacterAdded(character: Model)
	removeGrip(character)
	scanContainer(character)
end

local function hasGrip(character: Model, handle: BasePart): boolean
	for _, descendant in character:GetDescendants() do
		if descendant:IsA("Motor6D") and descendant.Name == GRIP_NAME and descendant.Part1 == handle then
			return true
		end
	end

	return false
end

local function repairEquippedTool()
	local character = player.Character
	if not character then
		return
	end

	local tool = character:FindFirstChild(WeaponConfig.TOOL_NAME)
	if not (tool and tool:IsA("Tool")) then
		return
	end

	local handle = tool:FindFirstChild("Handle")
	if not (handle and handle:IsA("BasePart")) then
		return
	end

	if not hasGrip(character, handle) then
		attachTool(tool)
	end
end

scanContainer(player:WaitForChild("Backpack"))

if player.Character then
	onCharacterAdded(player.Character)
end

player.CharacterAdded:Connect(onCharacterAdded)

task.spawn(function()
	while true do
		task.wait(0.25)
		repairEquippedTool()
	end
end)

print("WeaponVisualGripController connected.")
