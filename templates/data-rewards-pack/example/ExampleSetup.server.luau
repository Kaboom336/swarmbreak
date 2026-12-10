--!strict
--[[
	Example setup for Safe Player Data + Daily Rewards.
	1. Move PlayerData, DailyRewards and this script into ServerScriptService.
	2. Enable this script (Properties > Enabled).
	3. Change the Template and Rewards below to fit your game.
]]
local ServerScriptService = game:GetService("ServerScriptService")

local PlayerData: any = require(ServerScriptService:WaitForChild("PlayerData"))
local DailyRewards: any = require(ServerScriptService:WaitForChild("DailyRewards"))

-- Saving ------------------------------------------------------------------------------------
local store = PlayerData.new({
	StoreName = "PlayerData_v1", -- change the name to start everyone fresh
	Template = {
		Coins = 0,
		Inventory = {},
		LastClaimDay = 0, -- needed by DailyRewards
		Streak = 0, -- needed by DailyRewards
	},
	Leaderstats = { "Coins" }, -- shown on the player list
	AutosaveSeconds = 60,
})
store:Start()

-- Daily rewards -----------------------------------------------------------------------------
local daily = DailyRewards.new({
	Store = store,
	Rewards = {
		{ Coins = 50 },
		{ Coins = 75 },
		{ Coins = 100 },
		{ Coins = 150 },
		{ Coins = 200 },
		{ Coins = 300 },
		{ Coins = 500, Item = "Golden Crown" },
	},
	Grant = function(_player: Player, reward: any, data: any)
		data.Coins += reward.Coins or 0
		if reward.Item then
			table.insert(data.Inventory, reward.Item)
		end
	end,
	TestDayOffset = 0, -- testing only: 1 pretends it is tomorrow
})
daily:Start()

-- Anywhere else on the server:
--   store:Update(player, function(data) data.Coins += 10 end)
--   local data = store:Get(player) -- nil until loaded
