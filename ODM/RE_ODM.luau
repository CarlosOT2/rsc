--!strict
-- Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService('ServerScriptService')
local ServerStorage = game:GetService("ServerStorage")
-- RE
local ODMEvent = ReplicatedStorage.RE:WaitForChild("ODM")
-- Modules
local SessionData = require(ServerScriptService.Data.SessionData)
local ODMMovement = require(ServerScriptService.Systems.Modules.ODM.Movement)
local ODMTypes = require(ServerStorage.Types.ODM)

ODMEvent.OnServerEvent:Connect(function(
	player: Player, 
	action: string, 
	info: { hookSide: ODMTypes.hookSide, hookPart: string, hookPosition: string, sideMovementDirection: ODMTypes.sideMovementDirection }
	)
	local data = SessionData.Entity.Get(player)
	if not data then return end
	

	if action == "Start" then
		if info.hookSide ~= 'Left' and info.hookSide ~= 'Right' then 
			return 
		end
		if not info.hookPart or not info.hookPosition then 
			return 
		end
		
		ODMMovement.Start(player, info.hookSide, info.hookPart, info.hookPosition)
	elseif action == "SideMovement" then
		if info.sideMovementDirection ~= 'Left' and info.sideMovementDirection ~= 'Right' and info.sideMovementDirection ~= 'Stop' then 
			return 
		end
		
		ODMMovement.SideMovement(player, info.sideMovementDirection)
	elseif action == "StartBoost" then
		ODMMovement.StartBoost(player)
	elseif action == "StopBoost" then
		ODMMovement.StopBoost(player)
	elseif action == "Stop" then
		if info.hookSide ~= 'Left' and info.hookSide ~= 'Right' then 
			return 
		end
		
		ODMMovement.StopHook(player, info.hookSide)
	else
		print("Error: RE_ODM")
	end
end)
