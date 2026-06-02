--!strict

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local DashConfig = require(ReplicatedStorage.Shared.Constants.Dash)
local DashUtil = require(ReplicatedStorage.Shared.DashUtil)
local DashAnimator = require(script.Parent.Parent.Animations.DashAnimator)
local DashVFX = require(script.Parent.Parent.Effects.DashVFX)
local DashUI = require(script.Parent.Parent.UI.DashUI)

local DashController = {}

local ACTION_NAME = "SurvivalRNG_Dash"
local player = Players.LocalPlayer
local dashRemote: RemoteEvent
local cooldownEndsAt = 0

local function getCooldownRemaining(): number
	return math.max(0, cooldownEndsAt - os.clock())
end

local function startCooldown()
	cooldownEndsAt = os.clock() + DashConfig.COOLDOWN
end

local function getCharacter(): Model?
	return player.Character
end

local function requestDash()
	if getCooldownRemaining() > 0 then
		return
	end

	local character = getCharacter()
	if not character or DashUtil.isDashing(character) then
		return
	end

	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then
		return
	end

	local direction = DashUtil.getDirection(character)
	if direction.Magnitude < 0.1 then
		return
	end

	dashRemote:FireServer(direction.X, direction.Z)
end

local function onDashConfirmed(direction: Vector3, speed: number, duration: number)
	local character = getCharacter()
	if not character then
		return
	end

	startCooldown()
	DashAnimator.play(character, direction)
	DashVFX.emit(character, direction, duration)
	DashUtil.apply(character, direction, speed, duration)
end

local function onDashAction(_actionName: string, inputState: Enum.UserInputState)
	if inputState ~= Enum.UserInputState.Begin then
		return Enum.ContextActionResult.Pass
	end

	requestDash()
	return Enum.ContextActionResult.Sink
end

function DashController.init()
	dashRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Dash") :: RemoteEvent

	dashRemote.OnClientEvent:Connect(function(dirX: number, dirY: number, dirZ: number, speed: number, duration: number)
		local direction = DashUtil.sanitizeDirection(Vector3.new(dirX, dirY, dirZ))
		if direction then
			onDashConfirmed(direction, speed, duration)
		end
	end)

	ContextActionService:BindAction(ACTION_NAME, onDashAction, false, DashConfig.KEY_CODE)
	DashUI.init(getCooldownRemaining, requestDash)
end

return DashController
