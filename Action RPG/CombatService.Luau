--!strict
-- Roblox Services
local ServerScriptService = game:GetService("ServerScriptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
-- Modules
local Network = require(ReplicatedStorage.Shared.Network)
local Melee = require(script.Melee)

local CombatService = {}

function CombatService:init()
end
function CombatService:start()
	Network.Request.Attack.OnServerEvent:Connect(function(player)
		local char = player.Character
		if not char then return end 
		
		Melee.M1(char)
	end)
end

return CombatService