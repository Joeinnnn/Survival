--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local queueRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Queue") :: RemoteEvent

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local queueLeaveGui = playerGui:WaitForChild("QueueLeave", 15)
if not queueLeaveGui or not queueLeaveGui:IsA("ScreenGui") then
	warn("QueueLeaveController could not find PlayerGui.QueueLeave.")
	return
end

local playerAmountGui = playerGui:WaitForChild("QueuePlayerAmount", 15)
if not playerAmountGui or not playerAmountGui:IsA("ScreenGui") then
	warn("QueueLeaveController could not find PlayerGui.QueuePlayerAmount.")
	return
end

queueLeaveGui.Enabled = false
playerAmountGui.Enabled = false

local connectedButton = false
for _, descendant in queueLeaveGui:GetDescendants() do
	if descendant:IsA("GuiButton") then
		connectedButton = true
		descendant.Activated:Connect(function()
			queueRemote:FireServer("LeaveQueue")
		end)
	end
end

if not connectedButton then
	warn("QueueLeaveController could not find a TextButton/ImageButton inside QueueLeave.")
end

local connectedAmountButton = false
for _, descendant in playerAmountGui:GetDescendants() do
	if descendant:IsA("GuiButton") then
		local amount = tonumber(descendant.Name)
		if amount then
			connectedAmountButton = true
			descendant.Activated:Connect(function()
				playerAmountGui.Enabled = false
				queueRemote:FireServer("SelectMaxPlayers", amount)
			end)
		end
	end
end

if not connectedAmountButton then
	warn("QueueLeaveController could not find buttons named 1-6 inside QueuePlayerAmount.")
end

queueRemote.OnClientEvent:Connect(function(action: string, payload: any?)
	if action == "ShowLeave" then
		queueLeaveGui.Enabled = true
	elseif action == "HideLeave" then
		queueLeaveGui.Enabled = false
	elseif action == "ShowPlayerAmount" then
		playerAmountGui.Enabled = true
	elseif action == "HidePlayerAmount" then
		playerAmountGui.Enabled = false
	elseif action == "TeleportDebug" then
		warn(tostring(payload))
	end
end)
