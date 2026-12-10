--!strict
--[[
	Wave Survival Starter Kit installer.

	You inserted the kit from the Toolbox, so it sits in Workspace. When the game runs, this
	script moves the kit to where it belongs and starts it. Nothing is downloaded, and no code
	is loaded from outside this model.

	Prefer a permanent install? Before pressing Play, drag:
	  WaveSurvivalKit/ServerScriptService/WaveSurvivalKit  -> ServerScriptService
	  WaveSurvivalKit/StarterPlayerScripts/WaveKitHud      -> StarterPlayer > StarterPlayerScripts
	then delete this model and add a Script in ServerScriptService with:
	  require(game.ServerScriptService.WaveSurvivalKit.Game).Start()
]]
local Players = game:GetService("Players")
local ServerScriptService = game:GetService("ServerScriptService")
local StarterPlayer = game:GetService("StarterPlayer")

local root = script.Parent
local server = root:WaitForChild("ServerScriptService")
local client = root:WaitForChild("StarterPlayerScripts")

-- Server: move the kit folder out of Workspace so clients can't see the server code.
local kit = server:WaitForChild("WaveSurvivalKit")
kit.Parent = ServerScriptService

-- Client: future players get the HUD from StarterPlayerScripts; anyone already in the
-- server gets a copy in PlayerGui. The HUD itself makes sure only one copy runs.
local hud = client:WaitForChild("WaveKitHud")
local function giveHud(player: Player)
	local gui = player:WaitForChild("PlayerGui", 10)
	if gui and not gui:FindFirstChild("WaveKitHudHost") then
		-- A ScreenGui that survives respawns keeps the script (and its buttons) alive.
		local host = Instance.new("ScreenGui")
		host.Name = "WaveKitHudHost"
		host.ResetOnSpawn = false
		hud:Clone().Parent = host
		host.Parent = gui
	end
end
for _, player in Players:GetPlayers() do
	task.spawn(giveHud, player)
end
hud.Parent = StarterPlayer:WaitForChild("StarterPlayerScripts")
local Game: any = require(kit:WaitForChild("Game"))
Game.Start()

root:Destroy()
