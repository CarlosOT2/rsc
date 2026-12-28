--!strict
-- Roblox Services
local Debris = game:GetService("Debris")

-- Settings
local MaxPing = 0.1 -- Max ping (network ping) that gets compensated
local MaxPredictionDistance = 6 -- Max studs the predicted position can shift
local BasePredictionTime = 0.15 -- Fixed prediction time always added on top of ping
local SlopeYMultiplier = 1.2  -- Boosts Y prediction on slopes/stairs (grounded only)


local Hitbox = {}


local function GetPredictionTime(player: Player): number
	local rtt = math.clamp(player:GetNetworkPing(), 0, MaxPing)
	return rtt + BasePredictionTime
end



function Hitbox.GetPredictedPlayerCFrame(player: Player): CFrame?
	local char = player.Character
	if not char then return nil end 
	
	local hrp = char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not hrp then return nil end 
	
	local hum = char:FindFirstChildOfClass("Humanoid")
	if not hum then return nil end

	local predictionTime = GetPredictionTime(player)
	local predictedPos = hrp.Position
	local vel = hrp.AssemblyLinearVelocity

	-- Horizontal
	local horizontal = Vector3.zero
	local flatSpeed = Vector3.new(vel.X, 0, vel.Z).Magnitude
	local speed = math.min(flatSpeed, hum.WalkSpeed)

	horizontal = hum.MoveDirection * speed * predictionTime
	if horizontal.Magnitude > MaxPredictionDistance then
		horizontal = horizontal.Unit * MaxPredictionDistance
	end

	-- Vertical
	local vertical = 0
	local inAir = hum.FloorMaterial == Enum.Material.Air
	if inAir then
		vertical = vel.Y * predictionTime - 0.5 * workspace.Gravity * predictionTime ^ 2
	elseif math.abs(vel.Y) > 1 then
		vertical = (vel.Y * predictionTime) * SlopeYMultiplier
	end
	vertical = math.clamp(vertical, -MaxPredictionDistance, MaxPredictionDistance)

	
	-- Current position + horizontal and vertical offsets
	predictedPos = hrp.Position + horizontal + Vector3.new(0, vertical, 0)
	
	-- Prevents the predicted hitbox from sinking into the ground when moving down
	if vertical < 0 then
		local params = RaycastParams.new()
		params.FilterDescendantsInstances = { char }
		params.RespectCanCollide = true
		params.FilterType = Enum.RaycastFilterType.Exclude

		local hipHeight = hum.RigType == Enum.HumanoidRigType.R6 and 2 or hum.HipHeight
		local standHeight = hipHeight + hrp.Size.Y / 2

		local feetPos = predictedPos - Vector3.new(0, standHeight, 0)
		local result = workspace:Raycast(hrp.Position, feetPos - hrp.Position, params)

		if result then
			predictedPos = Vector3.new(predictedPos.X, result.Position.Y + standHeight, predictedPos.Z)
		end
	end

	return CFrame.new(predictedPos) * hrp.CFrame.Rotation
end
function Hitbox.Debug(cframe: CFrame, size: Vector3)

	local part = Instance.new("Part") 
	part.Name = "HitboxDebug"
	part.CFrame = cframe
	part.Size = size
	
	part.Material = Enum.Material.Neon
	part.Color = Color3.new(1, 0, 0)
	
	part.Transparency = 0.8
	
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	
	part.Anchored = true
	
	part.Parent = workspace
	
	Debris:AddItem(part, 0.15)
end
function Hitbox.Cast(cframe: CFrame, size: Vector3, exclude: { Instance }?): { Model }
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = exclude or {}

	local parts = workspace:GetPartBoundsInBox(cframe, size, params)

	local processed: { [Model]: boolean } = {}
	local targets: { Model } = {}

	for _, part in parts do
		local model = part:FindFirstAncestorOfClass("Model")
		if model and not processed[model] then
			local humanoid = model:FindFirstChildOfClass("Humanoid")
			if humanoid and humanoid.Health > 0 then
				processed[model] = true
				table.insert(targets, model)
			end
		end
	end

	return targets
end

return Hitbox