--!strict

local Players = game:GetService("Players")

local DISPLAY_SECONDS = 5
local FIND_TIMEOUT_SECONDS = 10

local localPlayer = Players.LocalPlayer
local playerGui = localPlayer:WaitForChild("PlayerGui")

local function isLoadingScreenName(name: string): boolean
	return string.find(string.lower(name), "loading") ~= nil
end

local function getLoadingScreenTargets(): { Instance }
	local targets = {}

	for _, child in playerGui:GetChildren() do
		if isLoadingScreenName(child.Name) then
			table.insert(targets, child)
		end
	end

	for _, descendant in playerGui:GetDescendants() do
		if isLoadingScreenName(descendant.Name) then
			table.insert(targets, descendant)
		end
	end

	return targets
end

local startedWaiting = os.clock()
local loadingScreenTargets = getLoadingScreenTargets()

while #loadingScreenTargets == 0 and os.clock() - startedWaiting < FIND_TIMEOUT_SECONDS do
	task.wait(0.1)
	loadingScreenTargets = getLoadingScreenTargets()
end

for _, target in loadingScreenTargets do
	if target:IsA("ScreenGui") then
		target.Enabled = true
	elseif target:IsA("GuiObject") then
		target.Visible = true
	end
end

task.wait(DISPLAY_SECONDS)

for _, target in loadingScreenTargets do
	if target:IsA("ScreenGui") then
		target.Enabled = false
	elseif target:IsA("GuiObject") then
		target.Visible = false
	end
end
