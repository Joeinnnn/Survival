--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local DashConfig = require(ReplicatedStorage.Shared.Constants.Dash)

local DashAnimator = {}

local function getDirectionName(character: Model, direction: Vector3): string
	local root = character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return "Front"
	end

	local localDirection = root.CFrame:VectorToObjectSpace(direction)
	if math.abs(localDirection.X) > math.abs(localDirection.Z) then
		return localDirection.X > 0 and "Right" or "Left"
	end

	return localDirection.Z > 0 and "Back" or "Front"
end

local function getAnimationId(character: Model, direction: Vector3): string?
	local directionName = getDirectionName(character, direction)
	local animationId = DashConfig.ANIMATION_IDS[directionName]

	if animationId == nil or animationId == "" then
		return nil
	end

	if string.find(animationId, "rbxassetid://", 1, true) then
		return animationId
	end

	return "rbxassetid://" .. animationId
end

function DashAnimator.play(character: Model, direction: Vector3)
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		warn("Dash animation could not play because the character has no Humanoid.")
		return
	end

	local animationId = getAnimationId(character, direction)
	if not animationId then
		return
	end

	local animator = humanoid:FindFirstChildOfClass("Animator")
	if not animator then
		animator = Instance.new("Animator")
		animator.Parent = humanoid
	end

	local animation = Instance.new("Animation")
	animation.AnimationId = animationId

	local success, trackOrError = pcall(function()
		return animator:LoadAnimation(animation)
	end)

	if not success then
		warn(`Dash animation failed to load: {trackOrError}`)
		animation:Destroy()
		return
	end

	local track = trackOrError
	track.Priority = Enum.AnimationPriority.Action
	track.Looped = false
	track:Play(0.05)

	track.Ended:Once(function()
		animation:Destroy()
	end)
end

return DashAnimator
