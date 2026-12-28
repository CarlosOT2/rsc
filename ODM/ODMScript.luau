-- Discord: miranha0 | Roblox: HOMEMARANHA06

-- Services
local Players = game:GetService("Players") -- Player references are used to reject entities that have already left the server.
local RunService = game:GetService("RunService") -- PreSimulation runs the movement update immediately before physics is simulated.
local ReplicatedStorage = game:GetService("ReplicatedStorage") -- Shared storage contains the RemoteEvent used to synchronize visual effects with the owning client.
local ServerScriptService = game:GetService("ServerScriptService") -- ServerScriptService keeps authoritative session data and server-only systems inaccessible to clients.
local ServerStorage = game:GetService("ServerStorage") -- ServerStorage holds type definitions that should not replicate to clients.
-- Event
local ODMEvent = ReplicatedStorage.RE:WaitForChild("ODM") -- WaitForChild prevents this controller from capturing a missing event during startup.
-- Modules
local ODMTypes = require(ServerStorage.Types.ODM) -- This type module documents valid hook-side and lateral-movement values at compile time.
local EntityDataTypes = require(ServerStorage.Types.EntityData) -- EntityData describes the session-data shape consumed by the simulation helpers.
local SessionData = require(ServerScriptService.Data.SessionData) -- SessionData is the authoritative source for each player's character references and temporary ODM state.
local INFO = require(ServerScriptService.Systems.Modules.INFO) -- INFO centralizes tunable movement values so the simulation does not hard-code gameplay balance.

------------------------------------------------------------------------------------------------
-- Hook helpers

local function HasActiveHook(player: Player): boolean -- This check is shared by boost, hook release, and direction selection to keep hook-state rules consistent.
	local data = SessionData.Entity.Get(player) -- Resolve the player's current entity record instead of caching a potentially stale reference.
	if not data then return false end

	local hooks = data.temp.ODM.hooks -- Both hook records live in temporary session state; they are not persistent player progression.
	return hooks.Left.active or hooks.Right.active
end

local function ResetHook(player: Player, hookSide: ODMTypes.hookSide) -- Reset only the selected hook so releasing one side does not accidentally cancel the other.
	local data = SessionData.Entity.Get(player) -- Re-fetch session data because this helper may be called after a character/session transition.
	if not data then return end

	local hook = data.temp.ODM.hooks[hookSide] -- Indexing by the typed side keeps Left and Right on the same cleanup path.

	hook.active = false -- Marking inactive removes this hook from movement-direction calculations.
	hook.part = nil -- Clear the part reference so later code cannot treat the released anchor as valid.
	hook.position = nil -- Clear the world-space anchor position together with its part reference.
end

local function GetHookTargetPosition( -- Return the point the character should travel toward; nil means there is no active anchor.
	entitydata: EntityDataTypes.Data
): Vector3?
	local leftHook = entitydata.temp.ODM.hooks.Left -- Keep both records available because two hooks define a different target than one hook.
	local rightHook = entitydata.temp.ODM.hooks.Right

	if leftHook.active and rightHook.active then -- With two anchors, the midpoint gives a balanced pull direction rather than favoring either side.
		return (leftHook.position + rightHook.position) / 2 -- Use the midpoint when both hooks are active. | Averaging the world positions makes the target respond naturally when either anchor moves.
	end

	if leftHook.active then return leftHook.position end -- A single active hook remains the sole movement target.
	if rightHook.active then return rightHook.position end -- The second branch handles the opposite hook without duplicating the midpoint logic.

	return nil -- Nil is the explicit signal used by the simulation to begin deceleration.
end

------------------------------------------------------------------------------------------------
-- Movement components

local function Reset(player: Player) -- Restore the character and destroy every physics object created for ODM movement.
	local data = SessionData.Entity.Get(player) -- Session data may already be unavailable during removal, so cleanup must be safe to call late.
	if not data then return end

	local char = data.references.char -- The character is stored in the entity references rather than searched globally.
	local humanoid = char and char:FindFirstChildOfClass("Humanoid") -- Humanoid settings are restored only when the current character still has a Humanoid.
	local odm = data.temp.ODM -- Keep all ODM flags grouped under one state table for a single authoritative lifecycle.

	ResetHook(player, "Left") -- Reset each hook independently so neither side retains stale target information.
	ResetHook(player, "Right") -- The second reset completes the hook-state cleanup started above.

	odm.decelerating = false -- Clear the deceleration state before destroying constraints so the next activation starts fresh.
	odm.touchingGround = false -- Ground contact belongs to the previous simulation and must not leak into the next activation.
	odm.touchingGroundTime = 0 -- Reset the timer used to track continuous ground contact.
	odm.speed = 0 -- A stopped ODM session must not retain speed from its previous run.
	odm.smoothedDirection = nil -- Direction smoothing is activation-specific; discard it to avoid steering toward an old target.
	odm.lastDirectionDecelerating = nil -- The deceleration direction is only meaningful after the final hook is released.

	-- odm.colliding = false
	-- odm.collisionDirection = nil

	if odm.LinearVelocityReference then -- Destroy the actuator before clearing its reference to avoid leaving an active force behind.
		odm.LinearVelocityReference:Destroy()
		odm.LinearVelocityReference = nil
	end

	if odm.AlignOrientationReference then -- Orientation is a separate actuator, so it must be cleaned up independently of velocity.
		odm.AlignOrientationReference:Destroy()
		odm.AlignOrientationReference = nil
	end

	if odm.AttachmentReference then -- The attachment is shared by both constraints and is destroyed last.
		odm.AttachmentReference:Destroy()
		odm.AttachmentReference = nil
	end

	if humanoid then -- Restore Humanoid control only if the character is still available.
		humanoid.AutoRotate = true -- Let Roblox handle normal facing again after the custom orientation controller is gone.
		humanoid.PlatformStand = false -- Return the Humanoid to its normal physical state.
		humanoid.JumpHeight = 7.2 -- Restore the game's default jump height after ODM disables jumping.
		humanoid:SetStateEnabled(Enum.HumanoidStateType.GettingUp, true) -- Re-enable recovery so the character can stand normally after the movement mode ends.
	end
end

local function CreateMovementComponents(player: Player): true? -- Create the attachment and constraints once; Start() reuses them while an ODM session is active.
	local data = SessionData.Entity.Get(player) -- Resolve current state at creation time so constraints are attached to the active character.
	if not data then return nil end

	local char = data.references.char -- A missing character means there is no valid assembly to control.
	if not char then return nil end

	local root = char:FindFirstChild("HumanoidRootPart") -- LinearVelocity and AlignOrientation both act on the HumanoidRootPart assembly.
	local humanoid = char:FindFirstChildOfClass("Humanoid")

	if not root or not humanoid then return nil end -- Validate both dependencies before changing Humanoid settings or creating instances.

	local odm = data.temp.ODM -- Store created references in the same state object that the simulation reads each frame.

	humanoid.AutoRotate = false -- Disable automatic rotation because AlignOrientation becomes the sole facing controller.
	humanoid.PlatformStand = false -- Keep the Humanoid out of PlatformStand; movement is driven by constraints, not ragdoll mode.
	humanoid.JumpHeight = 0 -- Jumping is disabled because ODM movement owns vertical motion while active.

	humanoid:SetStateEnabled(Enum.HumanoidStateType.GettingUp, false) -- Prevent the Humanoid from automatically getting up while using ODM. | Prevent the default getting-up transition from fighting the custom movement state.

	local attachment = Instance.new("Attachment") -- Both constraints use one attachment, keeping their force and orientation reference frame aligned.
	attachment.Name = "ODMAttachment"
	attachment.Parent = root

	local linearVelocity = Instance.new("LinearVelocity") -- Velocity controls movement; orientation controls the body's rotation. | LinearVelocity provides direct control over the assembly's target velocity.
	linearVelocity.Name = "ODMLinearVelocity"
	linearVelocity.Attachment0 = attachment -- Attachment0 makes the constraint act through the root's attachment rather than world space.
	linearVelocity.VectorVelocity = Vector3.zero -- Start from zero so a newly created actuator does not inherit an unintended target velocity.
	linearVelocity.ForceLimitsEnabled = false -- Unlimited force lets the controller reach the requested velocity without a configured force cap.
	linearVelocity.RelativeTo = Enum.ActuatorRelativeTo.World -- World-relative velocity keeps direction vectors in world coordinates, matching hook positions.
	linearVelocity.Parent = root

	local alignOrientation = Instance.new("AlignOrientation") -- AlignOrientation controls facing separately from translational movement.
	alignOrientation.Name = "ODMAlignOrientation"
	alignOrientation.Attachment0 = attachment -- Sharing Attachment0 keeps orientation and velocity tied to the same root assembly.
	alignOrientation.Mode = Enum.OrientationAlignmentMode.OneAttachment -- OneAttachment mode lets CFrame specify the desired world-facing orientation directly.
	alignOrientation.Enabled = true
	alignOrientation.RigidityEnabled = false -- Non-rigid alignment allows the solver to rotate the character smoothly instead of snapping.
	alignOrientation.Responsiveness = 80 -- Responsiveness controls how quickly the body follows the target orientation.
	alignOrientation.MaxTorque = math.huge -- No practical torque cap is applied, so the orientation controller can overcome normal assembly resistance.
	alignOrientation.MaxAngularVelocity = math.huge -- The angular-speed cap is removed to avoid limiting quick direction changes.
	alignOrientation.Parent = root

	odm.AttachmentReference = attachment -- Store the attachment so Reset() can destroy the shared dependency after both constraints.
	odm.LinearVelocityReference = linearVelocity -- The simulation reads this exact actuator to update the character's velocity every frame.
	odm.AlignOrientationReference = alignOrientation -- The simulation updates this actuator to make the character face its travel direction.

	return true
end

------------------------------------------------------------------------------------------------
-- Methods

function Start( -- Activate or replace one hook while preserving the other hook's state.
	player: Player,
	hookSide: ODMTypes.hookSide,
	hookPart: BasePart,
	hookPosition: Vector3
)
	local data = SessionData.Entity.Get(player) -- Read the same authoritative entity record used by the simulation loop.
	if not data then return end

	local odm = data.temp.ODM -- Keep the state reference local to make the activation changes operate on one consistent record.
	local hook = odm.hooks[hookSide] -- The typed side selects the corresponding hook record without branching on Left/Right.

	if not odm.LinearVelocityReference -- Reuse existing components while decelerating. | A complete set of three references is required; partial creation would leave the simulation inconsistent.
		or not odm.AlignOrientationReference
		or not odm.AttachmentReference then
		local created = CreateMovementComponents(player) -- Build the physics components only when this is the first hook of the current movement session.

		if not created then -- If the character cannot be prepared, undo the attempted hook activation.
			ResetHook(player, hookSide)
			return
		end
	end

	hook.active = true -- Activate this anchor only after the movement components are ready.
	hook.part = hookPart -- Retain the hit part for later validation or client-side hook presentation.
	hook.position = hookPosition -- Store the exact world-space hit point used by GetHookTargetPosition().

	odm.speed = INFO.ODM.Speed -- Every fresh hook activation restores the configured base movement speed.
	odm.decelerating = false -- A new anchor cancels the previous release/deceleration phase.
	odm.touchingGround = false -- New hook travel starts airborne for the purposes of the deceleration ground check.
	odm.touchingGroundTime = 0 -- Reset contact duration because this is a new movement phase.

	odm.smoothedDirection = nil -- Clear the previous direction to turn toward the new hook. | Recalculate steering from the new anchor instead of blending from an unrelated old target.
	odm.lastDirectionDecelerating = nil -- The stored release direction must not override the newly attached hook.

	ODMEvent:FireClient(player, "Start", data.references.char, { -- The server owns movement state; this event only tells the owning client to update presentation.
		hookSide = hookSide, -- Identify which visual hook was activated so the client can update the correct side.
		hookPosition = hookPosition, -- Send the anchor position so client effects can align with the server's hit result.
		hookPart = hookPart, -- Send the hit part for effects that need the anchored instance.
	})
end

function StartBoost(player: Player) -- Enable the gas multiplier only during an active hook or the remaining deceleration phase.
	local data = SessionData.Entity.Get(player)
	if not data then return end

	if not HasActiveHook(player) and not data.temp.ODM.decelerating then -- Reject boost while idle; allowing it then would create a client effect without valid movement.
		return
	end

	data.temp.ODM.gasBoosting = true -- Store boost state on the server because GetTargetVelocity() uses it to calculate authoritative speed.
	ODMEvent:FireClient(player, "StartBoost", data.references.char) -- The client event mirrors the state change for effects; it does not decide the movement speed.
end

function SideMovement( -- Store lateral input as state; the PreSimulation loop consumes it when building target velocity.
	player: Player,
	sideMovementDirection: ODMTypes.sideMovementDirection
)
	local data = SessionData.Entity.Get(player) -- Resolve the current entity before changing its temporary input state.
	if not data then return end

	if sideMovementDirection == "Stop" then -- Stop is represented by nil so the simulation can distinguish no input from either direction.
		data.temp.ODM.sideMovement = nil
	else
		data.temp.ODM.sideMovement = sideMovementDirection -- Preserve the requested side until another input update replaces it.
	end
end

function Decelerate(player: Player) -- Begin a controlled release only after the final active hook has been removed.
	local data = SessionData.Entity.Get(player)
	if not data then return end

	local odm = data.temp.ODM

	if HasActiveHook(player) then return end -- Releasing one hook must not decelerate while the opposite hook still pulls the character.
	if odm.decelerating then return end -- This guard makes the transition idempotent when multiple release paths call it.

	local char = data.references.char -- The root's assembly velocity is the actual current movement, including physics influence.
	local root = char and char:FindFirstChild("HumanoidRootPart")

	if root then -- Store the actual movement direction when releasing the last hook. | Capture direction once at release so the character keeps its momentum instead of steering toward a removed hook.
		local velocity = root.AssemblyLinearVelocity

		if velocity.Magnitude > 0.001 then -- Avoid normalizing a near-zero vector, which would produce an unstable direction.
			odm.lastDirectionDecelerating = velocity.Unit -- Preserve momentum direction as the first choice for the deceleration phase.
		else
			local look = root.CFrame.LookVector -- If velocity is nearly zero, use facing direction as a sensible fallback.

			odm.lastDirectionDecelerating = -- The fallback chain guarantees a usable unit direction for the simulation.
				if look.Magnitude > 0.001 -- Normalize facing so later calculations receive a direction rather than a scaled vector.
				then look.Unit
				else Vector3.new(0, 0, -1) -- A fixed world direction is the final safeguard against a zero-length look vector.
		end
	end

	odm.decelerating = true -- The simulation now owns the release phase and gradually reduces odm.speed.

	ODMEvent:FireClient(player, "Decelerate", data.references.char) -- Notify the client to stop hook-related presentation while server physics continues decelerating.
end

function StopHook(player: Player, hookSide: ODMTypes.hookSide) -- Release one hook, then decide whether the remaining hook still requires active pulling.
	local data = SessionData.Entity.Get(player)
	if not data then return end

	local hook = data.temp.ODM.hooks[hookSide] -- Resolve only the requested side so the other hook remains untouched.
	if not hook.active then return end -- Ignore duplicate release requests to avoid repeating client effects or state transitions.

	ResetHook(player, hookSide) -- Clear the server-side anchor before checking whether another anchor remains active.

	ODMEvent:FireClient(player, "StopHook", data.references.char, { -- Mirror the release to the owning client for side-specific visual cleanup.
		hookSide = hookSide, -- Tell the client exactly which hook presentation should be removed.
	})

	if HasActiveHook(player) then return end -- Continue moving if the other hook is still active. | Keep pulling toward the remaining hook; deceleration begins only after both are inactive.

	Decelerate(player) -- No hooks remain, so preserve current momentum and enter the release simulation.
end

function StopBoost(player: Player) -- End boost independently of hook state; releasing boost does not release an anchor.
	local data = SessionData.Entity.Get(player)
	if not data then return end

	data.temp.ODM.gasBoosting = false -- Clear the authoritative multiplier flag before notifying the client.
	ODMEvent:FireClient(player, "StopBoost", data.references.char) -- The client can stop boost effects while the server immediately returns to normal speed.
end

function Stop(player: Player) -- Fully terminate the ODM movement session and restore normal character control.
	local data = SessionData.Entity.Get(player)
	if not data then return end

	Reset(player) -- Reset handles state, constraints, and Humanoid settings in one shared cleanup path.

	ODMEvent:FireClient(player, "Stop", data.references.char) -- Notify the owning client after server cleanup so presentation follows the authoritative state.
end

------------------------------------------------------------------------------------------------
-- Simulation helpers

local function IsCollidableResult(result: RaycastResult?): boolean -- A raycast hit counts as ground only when it is a collidable BasePart.
	return result ~= nil -- A nil result means the ray did not hit anything and therefore cannot represent ground contact.
		and result.Instance:IsA("BasePart") -- Terrain or other non-part results are excluded by this controller's chosen ground definition.
		and result.Instance.CanCollide -- Non-collidable parts should not stop the character's falling/deceleration behavior.
end

local function GetMovementDirection( -- Choose either the active hook target or the saved momentum direction during release.
	entitydata: EntityDataTypes.Data,
	root: BasePart
): Vector3?
	local odm = entitydata.temp.ODM

	if odm.decelerating then -- Once released, anchor positions are no longer valid steering targets.
		local direction = -- Maintain the movement direction from when the last hook was released. | Prefer the velocity captured at release; use smoothed/facing direction only as fallbacks.
			odm.lastDirectionDecelerating
			or odm.smoothedDirection
			or root.CFrame.LookVector

		return if direction.Magnitude > 0.001 -- Return a normalized direction so speed can be applied independently of vector magnitude.
			then direction.Unit -- Unit direction prevents the original vector's magnitude from changing configured speed.
			else Vector3.new(0, 0, -1) -- Prevent a zero vector from reaching orientation and velocity calculations.
	end

	local hookTargetPosition = GetHookTargetPosition(entitydata) -- While attached, the target comes from the active hook or the midpoint between both hooks.
	if not hookTargetPosition then return nil end -- No target means there is no valid pull direction, which the caller interprets as release.

	local difference = hookTargetPosition - root.Position -- Subtract root position from the anchor to obtain a vector pointing from character to target.

	return if difference.Magnitude <= 0.001 -- Avoid normalizing a tiny difference when the root is already at the target point.
		then odm.smoothedDirection or root.CFrame.LookVector -- Reuse the previous direction to prevent jitter when target and root positions nearly coincide.
		else difference.Unit -- Unit direction is required because odm.speed is applied separately.
end

local function UpdateOrientation( -- Smooth facing independently from velocity so steering changes do not rotate the body abruptly.
	entitydata: EntityDataTypes.Data,
	root: BasePart,
	direction: Vector3,
	deltaTime: number
)
	local odm = entitydata.temp.ODM -- The smoothed direction is shared with deceleration as a fallback for stable orientation.
	local alignOrientation = odm.AlignOrientationReference -- This is the same AlignOrientation created with the root attachment in CreateMovementComponents().

	local previousSmoothed = odm.smoothedDirection or direction -- Smooth sudden changes in direction. | The first frame uses the current target directly; later frames blend from the previous result.
	local smoothAlpha = math.clamp(12 * deltaTime, 0, 1) -- Scale interpolation by deltaTime so smoothing behaves consistently at different frame rates.
	local smoothedDirection = previousSmoothed:Lerp(direction, smoothAlpha) -- Lerp dampens abrupt hook changes without changing the target's final direction.

	smoothedDirection = if smoothedDirection.Magnitude > 0.001 -- Normalize after interpolation because Lerp can produce a vector shorter than unit length.
		then smoothedDirection.Unit
		else direction

	odm.smoothedDirection = smoothedDirection -- Save the result so the next frame starts from the current smoothed direction.

	local orientationDirection = smoothedDirection -- Keep the added falling velocity from affecting the body's orientation. | Keep orientation based on travel steering, not the extra downward velocity added during falling.

	if orientationDirection.Magnitude <= 0.001 then -- Protect CFrame.lookAt from a zero direction if upstream data becomes invalid.
		orientationDirection = root.CFrame.LookVector -- Current facing is safer than constructing a look-at frame from a zero vector.
	end

	orientationDirection = orientationDirection.Unit -- lookAt expects a direction; normalization keeps its magnitude irrelevant.

	alignOrientation.Enabled = true -- Re-enable the actuator in case another state transition disabled it.
	alignOrientation.RigidityEnabled = odm.decelerating -- Stiffer alignment during release helps preserve the saved momentum-facing direction.
	alignOrientation.CFrame = CFrame.lookAt( -- Build a rotation-only target frame; the constraint's attachment supplies the character's position.
		Vector3.zero,
		orientationDirection,
		Vector3.yAxis
	)
end

local function GetTargetVelocity( -- Combine forward pull, boost, and optional lateral input into one target velocity.
	entitydata: EntityDataTypes.Data,
	root: BasePart,
	direction: Vector3
): Vector3
	local odm = entitydata.temp.ODM -- The same temporary state drives both hook movement and boost/side modifiers.

	local targetVelocity -- Calculate the velocity that pulls the character toward the hook. | Build the base velocity first, then add independent movement modifiers below.

	if odm.gasBoosting then -- Boost multiplies the configured speed only while the server-side flag is active.
		targetVelocity = direction * (odm.speed * INFO.ODM.GasBoostMultiplier) -- Direction remains unchanged; only the magnitude is increased by the configured multiplier.
	else
		targetVelocity = direction * odm.speed -- Without boost, use the normal ODM speed.
	end

	if not odm.decelerating and odm.sideMovement ~= nil then -- Apply left or right lateral movement while using ODM. | Side input is ignored during deceleration so release momentum is not redirected by stale input.
		local sideDirection = root.CFrame.RightVector -- RightVector is relative to the character's current facing, making side movement camera/body-relative.
		local directionMultiplier = -- Convert the side label into a signed scalar so both directions share one calculation.
			if odm.sideMovement == "Left" then -1 -- Negative local-right points to the character's left.
			elseif odm.sideMovement == "Right" then 1 -- Positive local-right points to the character's right.
			else 0 -- No lateral contribution for any non-direction value.

		targetVelocity += sideDirection -- Add lateral velocity to the hook-directed velocity rather than replacing the pull direction.
			* INFO.ODM.SideSpeed
			* directionMultiplier
	end

	return targetVelocity
end

local function ApplyDeceleration( -- Adjust the target velocity during release using a ground raycast and a controlled falling term.
	entitydata: EntityDataTypes.Data,
	root: BasePart,
	humanoid: Humanoid,
	direction: Vector3,
	targetVelocity: Vector3,
	deltaTime: number
): Vector3
	local odm = entitydata.temp.ODM -- Read release state and the same actuator that will receive the final velocity in the main loop.
	local linearVelocity = odm.LinearVelocityReference

	local params = RaycastParams.new() -- Raycast parameters isolate the character from its own ground query.
	params.FilterType = Enum.RaycastFilterType.Exclude -- Excluding descendants prevents the character's body parts from being mistaken for the floor.
	params.FilterDescendantsInstances = { entitydata.references.char } -- The character is the only excluded assembly; the world remains eligible as ground.
	params.IgnoreWater = true -- Water is not treated as a supporting surface by this ground check.

	local currentFallSpeed = math.abs(linearVelocity.VectorVelocity.Y) -- Extend the ground check using the vertical velocity and simulation step. | Use current vertical actuator velocity to estimate how far the character may travel this frame.
	local groundCheckDistance = 3.5 + currentFallSpeed * deltaTime -- Extending the ray by fall distance reduces missed ground contacts at high downward speeds.

	local groundResult = workspace:Raycast( -- Cast straight down from the root to determine whether a collidable surface supports the character.
		root.Position, -- Root position is a consistent reference point for the character's ground test.
		Vector3.new(0, -groundCheckDistance, 0), -- A negative Y vector checks below the character without depending on its facing.
		params -- Apply the exclusion and water settings defined above.
	)

	local touchingGround = IsCollidableResult(groundResult) -- Reuse the same collidability rule so non-solid hits do not count as landing.

	if touchingGround then -- Accumulate contact time only while the ray continues to find supporting ground.
		odm.touchingGroundTime += deltaTime -- Delta time makes this duration independent of the frame rate.
	else
		odm.touchingGroundTime = 0 -- Reset the timer immediately when contact is lost; the contact must be continuous.
	end

	odm.touchingGround = touchingGround -- Publish the latest contact result for the final stop condition in the main loop.

	if touchingGround then -- On the ground, remove the vertical component so release movement becomes horizontal.
		local horizontalDirection = Vector3.new(direction.X, 0, direction.Z) -- Remove vertical velocity when grounded. | Preserve only X/Z steering; a ground-bound character should not keep a downward target velocity.

		targetVelocity = if horizontalDirection.Magnitude > 0.001 -- If there is a usable horizontal direction, retain horizontal momentum at the current deceleration speed.
			then horizontalDirection.Unit * odm.speed -- Normalize the flattened direction before applying speed.
			else Vector3.zero -- If direction is vertical, use zero rather than generating an invalid horizontal vector.

		humanoid.PlatformStand = false -- Keep the Humanoid out of PlatformStand while the constraints handle grounded movement.
	else
		local speedPercent = math.clamp(odm.speed / INFO.ODM.Speed, 0, 1) -- In the air, reduce the artificial fall term as ODM speed approaches its normal value. | Increase falling speed as ODM speed decreases. | Clamp the ratio so speed changes cannot create a negative or greater-than-one fall factor.
		local fallSpeed = INFO.ODM.FallSpeed -- Use the configured fall-speed baseline rather than an unexplained per-frame constant.
			* (1 - speedPercent) -- At full speed this factor approaches zero; as speed decays it approaches one.
			* INFO.ODM.FallMultiplier -- INFO supplies the tuning multiplier independently of the base fall speed.

		targetVelocity += Vector3.new(0, -fallSpeed, 0) -- Add downward velocity to the target; orientation still uses the separate travel direction.
	end

	return targetVelocity -- Return the composed velocity so the main simulation can apply smoothing in one place.
end

------------------------------------------------------------------------------------------------
-- Simulation connection

RunService.PreSimulation:Connect(function(deltaTime) -- Run once per physics step so the velocity target is updated before the engine integrates motion.
	for _, entitydata in pairs(SessionData.Entity.GetAll()) do -- Iterate session entities rather than Players directly because the controller consumes the entity data model.
		if entitydata.type ~= "player" then continue end -- This system is player-specific; NPCs may have different movement controllers.

		local odm = entitydata.temp.ODM -- ODM state is optional, so entities without the system are skipped.
		if not odm then continue end

		local leftActive = odm.hooks.Left.active -- Cache both flags because the next condition determines whether this entity needs a physics update.
		local rightActive = odm.hooks.Right.active

		if not leftActive and not rightActive and not odm.decelerating then continue end -- Keep simulating after both hooks release until deceleration reaches zero on the ground. | Continue updating without active hooks while decelerating.

		local char = entitydata.references.char -- Character and Player references are supplied by SessionData.Entity.
		local player = entitydata.references.player

		if not char or not player or player.Parent ~= Players then continue end -- A removed player or missing character must not receive physics updates.

		local root = char:FindFirstChild("HumanoidRootPart") -- Resolve the assembly root each step so respawns or character replacement cannot leave a stale part reference.
		local humanoid = char:FindFirstChildOfClass("Humanoid") -- The Humanoid is needed for the grounded state adjustment in ApplyDeceleration().
		local linearVelocity = odm.LinearVelocityReference -- Reuse the actuator reference created at activation instead of searching by instance name every frame.
		local alignOrientation = odm.AlignOrientationReference -- Orientation is updated alongside velocity so both constraints remain synchronized.

		if not root or not root:IsA("BasePart") or not humanoid then continue end -- Validate the character assembly before passing these instances into physics calculations.
		if not linearVelocity or not alignOrientation then continue end -- Both constraints are required; updating only one would split movement and facing behavior.

		if odm.decelerating then -- Update movement speed. | Deceleration is applied per second, not per frame, by multiplying the rate by deltaTime.
			odm.speed = math.max( -- Clamp at zero so speed never becomes negative after a long release.
				odm.speed - INFO.ODM.Deceleration * deltaTime, -- The configured rate determines how quickly momentum is reduced.
				0 -- Zero is the lower bound for a movement speed.
			)
		else
			odm.speed = INFO.ODM.Speed -- While at least one hook is active, restore the configured pull speed each physics step.
		end

		local direction = GetMovementDirection(entitydata, root) -- Direction selection is separated from velocity composition to keep hook/release rules centralized.

		if not direction then -- A missing direction means no valid hook target or release vector remains.
			Decelerate(player) -- Enter the same release flow used when the final hook is manually stopped.
			continue
		end

		UpdateOrientation(entitydata, root, direction, deltaTime) -- Update body facing before calculating lateral velocity, because RightVector depends on current orientation.

		local targetVelocity = GetTargetVelocity(entitydata, root, direction) -- Compose pull, boost, and lateral movement before applying any release-specific adjustments.

		if odm.decelerating then -- Ground detection and falling behavior are only relevant after the final hook is released.
			targetVelocity = ApplyDeceleration( -- Replace the base target with the release-adjusted target returned by the helper.
				entitydata, -- Entity data gives the helper access to character references and ODM state.
				root, -- Root position is the origin for the ground raycast.
				humanoid, -- Humanoid state is adjusted when the character is grounded.
				direction, -- The chosen direction is flattened when ground contact is detected.
				targetVelocity, -- Pass the composed target so the helper can preserve or replace it as needed.
				deltaTime -- Delta time scales the ground probe and contact timer with the physics step.
			)
		end

		linearVelocity.VectorVelocity = linearVelocity.VectorVelocity:Lerp( -- Smooth the final velocity after boost, lateral movement and falling. | Blend from the current actuator target to avoid abrupt changes when modifiers switch on/off.
			targetVelocity, -- The newly composed velocity is the destination of the interpolation.
			math.clamp(15 * deltaTime, 0, 1) -- Clamp the interpolation factor so a large frame step cannot overshoot the target.
		)

		if odm.speed <= 0 and odm.touchingGround then -- Stop only after speed reaches zero and ground contact is confirmed; in-air release can continue falling.
			Stop(player) -- Centralized cleanup restores Humanoid settings and destroys all movement constraints.
		end
	end
end)
