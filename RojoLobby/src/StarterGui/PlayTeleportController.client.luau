--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local playTeleportRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("PlayTeleport") :: RemoteEvent

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local playGui = playerGui:WaitForChild("Play", 15)
if not playGui then
	warn("PlayTeleportController could not find PlayerGui.Play.")
	return
end

local connectedButton = false
for _, descendant in playGui:GetDescendants() do
	if descendant:IsA("GuiButton") then
		connectedButton = true
		descendant.Activated:Connect(function()
			playTeleportRemote:FireServer()
		end)
	end
end

if not connectedButton then
	warn("PlayTeleportController could not find a TextButton/ImageButton inside PlayerGui.Play.")
end
