--!strict
-- Roblox Services
local CollectionService = game:GetService("CollectionService")
local ProximityPromptService = game:GetService("ProximityPromptService")
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

-- References
local LocalPlayer = Players.LocalPlayer :: Player

local PlayerGui = LocalPlayer:WaitForChild("PlayerGui")
local ScreenGui = PlayerGui:WaitForChild("ScreenGui")
local DialogueFrame = ScreenGui:WaitForChild("Dialogue") :: Frame
local ViewportFrame = DialogueFrame:WaitForChild("NPCContainer"):WaitForChild("ViewportFrame") :: ViewportFrame

local TextContainer = DialogueFrame:WaitForChild("TextContainer") :: Frame
local TextLabel = TextContainer:WaitForChild("TextLabel") :: TextLabel

local camera = ViewportFrame:FindFirstChildOfClass("Camera") :: Camera
if not camera then
	camera = Instance.new("Camera")
	camera.Parent = ViewportFrame
end

local worldModel = ViewportFrame:FindFirstChildOfClass("WorldModel") :: WorldModel
if not worldModel then
	worldModel = Instance.new("WorldModel")
	worldModel.Parent = ViewportFrame
end

-- Types
type TweenSettings = {
	Duration: number,
	EasingStyle: Enum.EasingStyle,
	EasingDirection: Enum.EasingDirection,
	Offset: UDim2,
}
type NPCConfig = {
	Dialogue: {string},
	Animation: {
		Id: string,
		Looped: boolean,
	},
	Camera: {
		FieldOfView: number,
		Distance: number,
		Height: number,
	},
	Lighting: {
		Ambient: Color3,
		LightColor: Color3,
		LightFrom: Vector3,
	},
}

-- Settings
local TYPING_SPEED = 35

local APPEAR: TweenSettings = {
	Duration = 0.7,
	EasingStyle = Enum.EasingStyle.Quint,
	EasingDirection = Enum.EasingDirection.Out,
	Offset = UDim2.fromScale(0, 1),
}
local DISAPPEAR: TweenSettings = {
	Duration = 0.7,
	EasingStyle = Enum.EasingStyle.Quint,
	EasingDirection = Enum.EasingDirection.In,
	Offset = UDim2.fromScale(0, 1),
}


-- States
local dialogueNPCs: {Instance} = {}
local finalPosition = DialogueFrame.Position
local messages: {string} = {}
local messageIndex = 0
local openedAt = 0
local typingTween: Tween? = nil

local DialogueController = {}


local function playAnimation(rig: Model, config: NPCConfig)
	local humanoid = rig:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		warn(`NPC "{rig.Name}" is missing a Humanoid`)
		return
	end

	local animator = humanoid:FindFirstChildOfClass("Animator")
	if not animator then
		animator = Instance.new("Animator")
		animator.Parent = humanoid
	end

	local animation = Instance.new("Animation")
	animation.AnimationId = config.Animation.Id

	local track = (animator :: Animator):LoadAnimation(animation)
	track.Looped = config.Animation.Looped
	track:Play()
end
local function showNPC(npc: Model, dialogueConfig: NPCConfig)
	worldModel:ClearAllChildren()

	npc.Archivable = true
	local clone = npc:Clone()
	CollectionService:RemoveTag(clone, "Dialogue")

	local prompt = clone:FindFirstChild("DialoguePrompt")
	if prompt then
		prompt:Destroy()
	end

	for _, part in clone:GetDescendants() do
		if part:IsA("BasePart") then
			part.Anchored = part.Name == "HumanoidRootPart"
		end
	end

	clone.Parent = worldModel

	local pivot = clone:GetPivot()
	local head = clone:FindFirstChild("Head") :: BasePart
	local target = head.Position + Vector3.new(0, dialogueConfig.Camera.Height - 1.5, 0)

	camera.FieldOfView = dialogueConfig.Camera.FieldOfView
	camera.CFrame = CFrame.lookAt(target + pivot.LookVector * dialogueConfig.Camera.Distance, target)
	ViewportFrame.CurrentCamera = camera

	local from = dialogueConfig.Lighting.LightFrom
	ViewportFrame.Ambient = dialogueConfig.Lighting.Ambient
	ViewportFrame.LightColor = dialogueConfig.Lighting.LightColor
	ViewportFrame.LightDirection = -(pivot.RightVector * from.X + pivot.UpVector * from.Y + pivot.LookVector * from.Z)

	playAnimation(clone, dialogueConfig)
end

local function removeNPC(instance: Instance)
	local index = table.find(dialogueNPCs, instance)
	if not index then return end

	local prompt = instance:FindFirstChild("DialoguePrompt")
	if prompt then
		prompt:Destroy()
	end
	
	table.remove(dialogueNPCs, index)
end
local function setupNPC(instance: Instance)
	if not instance:IsA("Model") then return end

	local hrp = instance:WaitForChild("HumanoidRootPart", 10)
	if not hrp then return end
	
	local head = instance:WaitForChild("Head", 10)
	if not head then return end 
	
	local dialogue = instance:FindFirstChild("Dialogue")
	if not dialogue or not dialogue:IsA("ModuleScript") then
		warn(`NPC "{instance.Name}": "Dialogue" was not found or is not a ModuleScript`)
		return
	end

	local proximityPrompt = Instance.new("ProximityPrompt")
	proximityPrompt.Name = "DialoguePrompt"
	proximityPrompt.ActionText = "Talk"
	proximityPrompt.ObjectText = instance.Name
	proximityPrompt.MaxActivationDistance = 8
	proximityPrompt.Parent = instance

	proximityPrompt.Triggered:Connect(function()
		DialogueController.Start(instance, dialogue)
	end)
end





local function playAppearEffect()
	local tweenInfo = TweenInfo.new(APPEAR.Duration, APPEAR.EasingStyle, APPEAR.EasingDirection)

	DialogueFrame.Position = finalPosition + APPEAR.Offset
	DialogueFrame.Visible = true

	TweenService:Create(DialogueFrame, tweenInfo, { Position = finalPosition }):Play()
end
local function playDisappearEffect(): Tween
	local tweenInfo = TweenInfo.new(DISAPPEAR.Duration, DISAPPEAR.EasingStyle, DISAPPEAR.EasingDirection)

	local tween = TweenService:Create(DialogueFrame, tweenInfo, { Position = finalPosition + DISAPPEAR.Offset })
	tween:Play()

	return tween
end
local function typeText(message: string)
	local length = utf8.len(message) or #message

	TextLabel.Text = message
	TextLabel.MaxVisibleGraphemes = 0

	local info = TweenInfo.new(length / TYPING_SPEED, Enum.EasingStyle.Linear)
	local tween = TweenService:Create(TextLabel, info, { MaxVisibleGraphemes = length })
	typingTween = tween
	tween:Play()
end
local function nextMessage()
	if typingTween and typingTween.PlaybackState == Enum.PlaybackState.Playing then
		typingTween:Cancel()
		TextLabel.MaxVisibleGraphemes = -1
		return
	end

	messageIndex += 1

	local message = messages[messageIndex]
	if not message then
		DialogueController.End()
		return
	end

	typeText(message)
end


function DialogueController.End()
	if messageIndex == 0 then return end 
	messageIndex = 0

	if typingTween then
		typingTween:Cancel()
	end

	playDisappearEffect().Completed:Once(function()
		DialogueFrame.Visible = false
		worldModel:ClearAllChildren()
		ProximityPromptService.Enabled = true
	end)
end
function DialogueController.Start(npc: Model, config: ModuleScript)
	local dialogueConfig = (require :: any)(config) :: NPCConfig
	if #dialogueConfig.Dialogue == 0 then return end

	showNPC(npc, dialogueConfig)
	ProximityPromptService.Enabled = false

	messages = dialogueConfig.Dialogue
	messageIndex = 0
	openedAt = os.clock()
	nextMessage()

	playAppearEffect()
end

function DialogueController:init()
	dialogueNPCs = CollectionService:GetTagged("Dialogue")
end

function DialogueController:start()
	for _, instance in dialogueNPCs do
		task.spawn(setupNPC, instance)
	end

	UserInputService.InputBegan:Connect(function(input, gameProcessed)
		if gameProcessed or messageIndex == 0 then return end

		if os.clock() - openedAt < 0.2 then return end

		if input.KeyCode == Enum.KeyCode.E
			or input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch
		then
			nextMessage()
		end
	end)
	
	CollectionService:GetInstanceAddedSignal("Dialogue"):Connect(function(instance: Instance)
		table.insert(dialogueNPCs, instance)
		setupNPC(instance)
	end)

	CollectionService:GetInstanceRemovedSignal("Dialogue"):Connect(function(instance: Instance)
		removeNPC(instance)
	end)
end

return DialogueController