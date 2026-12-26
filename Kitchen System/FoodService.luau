--!strict
-- Roblox Services
local ServerStorage = game:GetService("ServerStorage")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
-- Modules
local Network = require(ReplicatedStorage.Shared.Network)
local Types = require(ReplicatedStorage.Shared.Types.Food)
-- References
local FoodFolder = ServerStorage:WaitForChild("Items"):WaitForChild("Food")

-- Settings
local MIN_STAGE = 1
local MAX_STAGE = 4

-- States
local FoodList: { { name: string, category: string } } = {}

local FoodService = {}

local function getTool(category: string, name: string): Tool?
	local categoryFolder = FoodFolder:FindFirstChild(category)
	if not categoryFolder then return nil end

	local tool = categoryFolder:FindFirstChild(name)
	if not tool or not tool:IsA("Tool") then return nil end
	
	return tool
end

local function setupFood(tool: Tool)
	local Handle = tool:FindFirstChild("Handle") :: Part
	if not Handle then
		warn("no handle:", tool:GetFullName())
		return
	end

	for _, part in tool:GetDescendants() do
		if part:IsA("BasePart") and part ~= Handle then
			part.CanCollide = false
			part.CanQuery = false
			part.Anchored = false
			part.Massless = true

			local weld = Instance.new("WeldConstraint")
			weld.Part0 = Handle
			weld.Part1 = part
			weld.Parent = Handle
		end
	end
end

function FoodService.applyStage(tool: Tool, stage: number)
	stage = math.clamp(stage, MIN_STAGE, MAX_STAGE)

	local function getStageNumber(instance: Instance): number?
		local number = instance.Name:match("^Stage(%d+)$")
		return if number then tonumber(number) else nil
	end

	local function weld(handle: BasePart, part: BasePart)
		part.CanCollide = false
		part.CanQuery = false
		part.Anchored = false
		part.Massless = true

		local w = Instance.new("WeldConstraint")
		w.Part0 = handle
		w.Part1 = part
		w.Parent = handle
	end

	local category = tool:GetAttribute("Category")
	local categoryFolder = FoodFolder:FindFirstChild(category)
	local template = categoryFolder and categoryFolder:FindFirstChild(tool.Name)
	if not (template and template:IsA("Tool")) then return false end

	local handle = tool:FindFirstChild("Handle")
	local templateHandle = template:FindFirstChild("Handle")
	if not (handle and handle:IsA("BasePart") and templateHandle and templateHandle:IsA("BasePart")) then return false end

	local existing: { [number]: boolean } = {}
	for _, child in tool:GetChildren() do
		local number = getStageNumber(child)
		if number then
			if number > stage then
				child:Destroy()
			else
				existing[number] = true
			end
		end
	end

	for _, templateChild in template:GetChildren() do
		local number = getStageNumber(templateChild)
		if number and number <= stage and not existing[number] and templateChild:IsA("PVInstance") then
			local clone = templateChild:Clone() :: PVInstance
			clone:PivotTo(handle.CFrame * templateHandle.CFrame:ToObjectSpace(templateChild:GetPivot()))
			clone.Parent = tool

			if clone:IsA("BasePart") then
				weld(handle, clone)
			end
			for _, descendant in clone:GetDescendants() do
				if descendant:IsA("BasePart") then
					weld(handle, descendant)
				end
			end
		end
	end

	tool:SetAttribute("Stage", stage)
	return true
end
function FoodService.advanceStage(tool: Tool, equipmentType: string)
	local finished = tool:GetAttribute("Finished")
	if finished then return end 
	
	local category = tool:GetAttribute("Category")
	local categoryFolder = FoodFolder:FindFirstChild(category)
	local template = categoryFolder and categoryFolder:FindFirstChild(tool.Name)
	if not (template and template:IsA("Tool")) then return end
	
	local cookingModule = template:FindFirstChild("Cooking")
	if not (cookingModule and cookingModule:IsA("ModuleScript")) then return end

	local cooking = require(cookingModule) :: Types.Cooking
	local stage = tool:GetAttribute("Stage")
	if typeof(stage) ~= "number" then return end 
	
	local cookingStage = cooking["Stage" .. stage]
	if not cookingStage then return end
	
	local cookingStageEquipment = cookingStage.Equipment
	if equipmentType ~= cookingStageEquipment then return end 
	
	local nextStage = stage + 1
	local nextCookingStage = cooking["Stage" .. nextStage]
	
	if not nextCookingStage then
		tool:SetAttribute("Finished", true)
		return
	end
	if nextCookingStage.Finished == true then
		tool:SetAttribute("Finished", true)
	end
	
	FoodService.applyStage(tool, nextStage)
end
function FoodService.giveFood(player: Player, category: string, name: string, stage: number): Tool?
	stage = math.clamp(stage, MIN_STAGE, MAX_STAGE)
	
	local tool = getTool(category, name)
	if not tool then return nil end 
	
	local clone = tool:Clone()
	FoodService.applyStage(clone, stage)
	clone.Parent = player.Backpack
	
	return clone
end

function FoodService:init()
	for _, categoryFolder in FoodFolder:GetChildren() do
		for _, tool in categoryFolder:GetChildren() do
			if tool:IsA("Tool") then
				table.insert(FoodList, {
					name = tool.Name,
					category = categoryFolder.Name,
				})
				tool:SetAttribute("Category", categoryFolder.Name)
				tool:SetAttribute("Stage", 0)
				tool:SetAttribute("Finished", false)
				setupFood(tool)
			end
		end
	end
end

function FoodService:start()
	Network.Request.GetFoodList.OnServerInvoke = function(player: Player)
		return FoodList
	end
end

return FoodService