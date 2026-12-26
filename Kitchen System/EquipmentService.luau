--!strict
-- Roblox Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")
local ServerScriptService = game:GetService("ServerScriptService")
-- Modules
local EquipmentSettings = require(ReplicatedStorage.Shared.Settings.Equipment)
local ConnectorsType = require(ReplicatedStorage.Shared.Types.Connectors)
local Connectors = require(ReplicatedStorage.Shared.Utils.Connectors)
local FoodService = require(ServerScriptService.Services.FoodService)
local Network = require(ReplicatedStorage.Shared.Network)
local getEquippedTool = require(ReplicatedStorage.Shared.Utils.getEquippedTool)

local Connections: ConnectorsType.ConnectionMap

local EquipmentTypes = {}
local EquipmentService = {}

function EquipmentService.hasEquipmentType(equipmentType: string): boolean
	return table.find(EquipmentTypes, equipmentType) ~= nil
end
function EquipmentService.GetAllEquipmentTypes(): { string }
	return EquipmentTypes
end
function EquipmentService:init()
	for _, equipment in CollectionService:GetTagged(EquipmentSettings.EQUIPMENT_TAG) do
		local EquipmentType = equipment:GetAttribute(EquipmentSettings.EQUIPMENT_TYPE_ATTRIBUTE)
		if typeof(EquipmentType) ~= "string" then continue end

		if not table.find(EquipmentTypes, EquipmentType) then
			table.insert(EquipmentTypes, EquipmentType)
		end
	end
end
function EquipmentService:start()
	Connectors.Disconnect(Connections)
	
	Connections = {
		Fridge = Network.Request.Fridge.OnServerEvent:Connect(function(player, categoryName, foodName)
			FoodService.giveFood(player, categoryName, foodName, 1)
		end),
		Grill = Network.Request.Grill.OnServerEvent:Connect(function(player)
			local tool = getEquippedTool(player)
			if not tool then return end

			FoodService.advanceStage(tool, "Grill")
		end),
		DeepFryer = Network.Request.DeepFryer.OnServerEvent:Connect(function(player)
			local tool = getEquippedTool(player)
			if not tool then return end

			FoodService.advanceStage(tool, "DeepFryer")
		end),
		Oven = Network.Request.Oven.OnServerEvent:Connect(function(player)
			local tool = getEquippedTool(player)
			if not tool then return end

			FoodService.advanceStage(tool, "Oven")
		end),
		Stove = Network.Request.Stove.OnServerEvent:Connect(function(player)
			local tool = getEquippedTool(player)
			if not tool then return end

			FoodService.advanceStage(tool, "Stove")
		end),
		FinishTable = Network.Request.FinishTable.OnServerEvent:Connect(function(player)
			local tool = getEquippedTool(player)
			if not tool then return end

			FoodService.advanceStage(tool, "FinishTable")
		end)
	}
end

return EquipmentService