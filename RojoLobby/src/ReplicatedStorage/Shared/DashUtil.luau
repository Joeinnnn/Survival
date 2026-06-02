--!strict

local RunService = game:GetService("RunService")

local DashUtil = {}

local WALL_BUFFER = 1.5
local activeDashes: { [Model]: boolean } = {}

-- Fast burst at start, ease out at end
local function easeOutQuad(t: number): number
	return 1 - (1 - t) * (1 - t)
end

function DashUtil.isDashing(character: Model): boolean
	return activeDashes[character] == true
end

function DashUtil.getDirection(character: Model): Vector3
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart") :: BasePart?

	if not humanoid or not root then
		return Vector3.zero
	end

	local moveDirection = humanoid.MoveDirection
	if moveDirection.Magnitude > 0.1 then
		return Vector3.new(moveDirection.X, 0, moveDirection.Z).Unit
	end

	local look = root.CFrame.LookVector
	local horizontal = Vector3.new(look.X, 0, look.Z)
	if horizontal.Magnitude < 0.1 then
		return Vector3.zero
	end

	return horizontal.Unit
end

function DashUtil.sanitizeDirection(direction: Vector3): Vector3?
	local horizontal = Vector3.new(direction.X, 0, direction.Z)
	if horizontal.Magnitude < 0.1 then
		return nil
	end

	return horizontal.Unit
end

function DashUtil.getDashDistance(speed: number, duration: number): number
	return speed * duration
end

function DashUtil.apply(character: Model, direction: Vector3, speed: number, duration: number)
	local root = character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root or activeDashes[character] then
		return
	end

	local rayParams = RaycastParams.new()
	rayParams.FilterType = Enum.RaycastFilterType.Exclude
	rayParams.FilterDescendantsInstances = { character }

	local origin = root.Position
	local distance = DashUtil.getDashDistance(speed, duration)
	local rayResult = workspace:Raycast(origin, direction * distance, rayParams)

	local travelDistance = distance
	if rayResult then
		travelDistance = math.max(0, rayResult.Distance - WALL_BUFFER)
	end

	if travelDistance <= 0 then
		return
	end

	activeDashes[character] = true

	local startCFrame = root.CFrame
	local startPosition = startCFrame.Position
	local startRotation = startCFrame.Rotation

	local velocity = root.AssemblyLinearVelocity
	root.AssemblyLinearVelocity = Vector3.new(0, velocity.Y, 0)

	local startTime = os.clock()
	local connection: RBXScriptConnection

	connection = RunService.RenderStepped:Connect(function()
		if not root.Parent then
			activeDashes[character] = nil
			connection:Disconnect()
			return
		end

		local elapsed = os.clock() - startTime
		local alpha = math.clamp(elapsed / duration, 0, 1)
		local progress = easeOutQuad(alpha)

		local newPosition = startPosition + direction * travelDistance * progress
		root.CFrame = CFrame.new(newPosition) * startRotation

		if alpha >= 1 then
			connection:Disconnect()
			activeDashes[character] = nil

			-- Small slide at the end for dash momentum feel
			local currentVel = root.AssemblyLinearVelocity
			root.AssemblyLinearVelocity = direction * (speed * 0.25) + Vector3.new(0, currentVel.Y, 0)
		end
	end)
end

return DashUtil
