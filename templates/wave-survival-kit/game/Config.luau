--!strict
--[[
	Wave Survival Starter Kit: every setting in one place.

	Change numbers here and press Play. You never need to open the other scripts to:
	  - tune waves, bosses and endless mode
	  - add or remove enemy types
	  - change kill rewards, shop prices, daily rewards
	  - plug in your own gamepass and developer product ids

	Using your own map and enemies (optional):
	  - Enemies: put Models (each with a Humanoid and a HumanoidRootPart) in a Folder named
	    "WaveEnemies" in ServerStorage. Name them to match the Enemies and Bosses lists below.
	    If that folder is missing, the kit makes simple block enemies so it works out of the box.
	  - Map: put Parts in a Folder named "EnemySpawns" anywhere in Workspace, plus an optional Part
	    named "BossSpawn". If "EnemySpawns" is missing, the kit builds a demo arena.
]]

local Config = {}

-- Saving ------------------------------------------------------------------------------------
-- Change the name to wipe everyone's data (e.g. "WaveKit_v2"). Keep it the same to keep saves.
Config.StoreName = "WaveKit_v1"
-- Number fields shown on the player list.
Config.Leaderstats = { "Coins", "Kills", "BestWave" }
Config.AutosaveSeconds = 60

-- Waves -------------------------------------------------------------------------------------
-- Weight = how often this enemy is picked. MinWave = first wave it can appear in.
Config.Enemies = {
	Walker = { Weight = 10 },
	Runner = { Weight = 6, MinWave = 2 },
	Tank = { Weight = 3, MinWave = 4 },
}
-- Bosses spawn every Waves.BossEvery waves, in this order, then repeat.
Config.Bosses = { "Brute", "Queen" }
-- Set to false if your enemies have their own AI.
Config.ChasePlayers = true
-- Any setting from WaveSystem.DefaultSettings can go here.
Config.Waves = {
	NormalWaves = 15, -- waves before endless mode
	BaseCount = 6, -- enemies on wave 1
	CountPerWave = 3, -- extra enemies each wave
	BossEvery = 5, -- 0 = no bosses
	IntermissionSeconds = 8,
	BreakSeconds = 5,
	MaxAlive = 25,
}
-- Damage an enemy does when it touches a player (before endless scaling).
-- Enemies can override this with a "TouchDamage" number attribute on the Model.
Config.DefaultTouchDamage = 8

-- Rewards -----------------------------------------------------------------------------------
Config.CoinsPerKill = 5
Config.CoinsPerBossKill = 100
Config.CoinsPerWaveCleared = 10 -- multiplied by the wave number

-- Weapon ------------------------------------------------------------------------------------
-- The starter blaster. Set GiveBlaster = false if your game has its own weapons; kills still
-- count as long as your weapon tags the enemy Humanoid with a "creator" ObjectValue.
Config.GiveBlaster = true
Config.BlasterDamage = 20
Config.BlasterRange = 200
Config.BlasterCooldown = 0.2

-- Shop --------------------------------------------------------------------------------------
-- Coin items. OneTime items are remembered forever. Grant runs on purchase; OnSpawn runs on
-- every respawn for players who own it (good for upgrades like speed).
Config.ShopItems = {
	SpeedCoil = {
		Price = 100,
		Currency = "Coins",
		OneTime = true,
		DisplayName = "Speed Coil",
		OnSpawn = function(_player: Player, humanoid: Humanoid)
			humanoid.WalkSpeed = 24
		end,
	},
}

-- Robux. Create these in Creator Dashboard > your experience > Monetization, then paste the ids.
-- While an id is 0 the button shows a "set your id" message instead of prompting.
Config.VipGamePassId = 0
Config.VipDamageBonus = 10 -- extra blaster damage for VIP owners
Config.CoinPackProductId = 0
Config.CoinPackAmount = 500

-- Daily rewards -----------------------------------------------------------------------------
-- One claim per UTC day. Missing a day resets the streak. Day 8 starts over at day 1.
Config.DailyRewards = {
	{ Coins = 50 },
	{ Coins = 75 },
	{ Coins = 100 },
	{ Coins = 150 },
	{ Coins = 200 },
	{ Coins = 300 },
	{ Coins = 500 },
}
-- Testing only: 1 pretends it is tomorrow, 2 the day after, and so on. Keep 0 when you publish.
Config.TestDayOffset = 0

return Config
