--!strict
-- Roblox Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")
-- Mpdules
local EquipmentSettings = require(ReplicatedStorage.Shared.Settings.Equipment)
-- References
local LocalPlayer = Players.LocalPlayer
local EquipmentFolder = script.Parent:WaitForChild("Equipment")


-- States
local handlers: { 
	[string]: { 
		interact: (equipment: Instance, prompt: ProximityPrompt) -> () 
	} 
} = {}


local KitchenController = {}

local function getEquipmentType(equipment: Instance): string?
	local equipmentType = equipment:GetAttribute(EquipmentSettings.EQUIPMENT_TYPE_ATTRIBUTE)
	if typeof(equipmentType) ~= "string" then return nil end
	
	return equipmentType
end

local function onEquipmentTriggered(player: Player, equipment: Instance, prompt: ProximityPrompt)
	local equipmentType = getEquipmentType(equipment)
	if not equipmentType then return end

	local handler = handlers[equipmentType]
	if not handler then
		warn("No handler for type:", equipmentType)
		return
	end
	
	handler.interact(equipment, prompt)
end

local function setupPrompt(equipment: Instance, prompt: Instance)
	if not prompt:IsA("ProximityPrompt") then return end 

	prompt.Triggered:Connect(function(player: Player)
		if not (player == LocalPlayer) then return end

		onEquipmentTriggered(player, equipment, prompt)
	end)
end

local function setupEquipment(equipment: Instance)
	for _, descendant in equipment:GetDescendants() do
		if descendant:IsA("ProximityPrompt") then 
			setupPrompt(equipment, descendant)
		end
	end

	equipment.DescendantAdded:Connect(function(descendant)
		if descendant:IsA("ProximityPrompt") then 
			setupPrompt(equipment, descendant)
		end
	end)
end

function KitchenController:init()
	for _, module in EquipmentFolder:GetChildren() do
		if module:IsA("ModuleScript") then
			handlers[module.Name] = require(module) :: any
		end
	end
end

function KitchenController:start()
	for _, equipment in CollectionService:GetTagged(EquipmentSettings.EQUIPMENT_TAG) do
		setupEquipment(equipment)
	end
	CollectionService:GetInstanceAddedSignal(EquipmentSettings.EQUIPMENT_TAG):Connect(function(equipment)
		setupEquipment(equipment)
	end)
end

return KitchenController