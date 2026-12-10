--!strict
--[[
	Wave Survival Starter Kit: wires the four systems together using the settings in Config.
	  PlayerData   saves Coins, Kills, BestWave, the daily streak and purchases
	  WaveSystem   runs intermission, waves, bosses and endless mode
	  Shop         coin items, a VIP gamepass and a coin pack (Robux)
	  DailyRewards 7-day login streak

	You normally only edit Config. Game.Start() is called once, by the Start script (place
	version) or by the Installer (model version).

	Server API for your own scripts, after Start():
		local Game = require(path.to.WaveSurvivalKit.Game)
		Game.Store:Update(player, function(data) data.Coins += 25 end)
		Game.Waves.OnWaveCleared   -- already used here; wrap it if you need it too
		Game.Shop:HasPass(player, "VIP")
]]
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local StarterPack = game:GetService("StarterPack")

local Modules = script.Parent:WaitForChild("Modules")
local PlayerData = require(Modules:WaitForChild("PlayerData")) :: any
local WaveSystem = require(Modules:WaitForChild("WaveSystem")) :: any
local Shop = require(Modules:WaitForChild("Shop")) :: any
local DailyRewards = require(Modules:WaitForChild("DailyRewards")) :: any
local Config = require(script.Parent:WaitForChild("Config")) :: any
local World = require(script.Parent:WaitForChild("World")) :: any

local Game = {
	Store = nil :: any,
	Shop = nil :: any,
	Daily = nil :: any,
	Waves = nil :: any,
}

local started = false

-- Shop catalog the HUD reads (titles, prices, order). Prices are still enforced by the server.
local function buildCatalog()
	local folder = Instance.new("Folder")
	folder.Name = "WaveKitShop"
	local order = 0
	local function add(name: string, attrs: { [string]: any })
		order += 1
		local entry = Instance.new("Configuration")
		entry.Name = name
		entry:SetAttribute("Order", order)
		for k, v in attrs do
			entry:SetAttribute(k, v)
		end
		entry.Parent = folder
	end
	local names = {}
	for name in Config.ShopItems do
		table.insert(names, name)
	end
	table.sort(names, function(a, b)
		return Config.ShopItems[a].Price < Config.ShopItems[b].Price
	end)
	for _, name in names do
		local item = Config.ShopItems[name]
		add(name, {
			Title = item.DisplayName or name,
			Sub = item.Description or (if item.OneTime then "Yours forever." else ""),
			Price = string.format("%d %s", item.Price, string.lower(item.Currency)),
			Action = "Buy",
			Color = Color3.fromRGB(60, 170, 110),
		})
	end
	add("VIP", {
		Title = "VIP Pass",
		Sub = string.format("+%d blaster damage", Config.VipDamageBonus),
		Price = "Gamepass",
		Action = "Prompt",
		Color = Color3.fromRGB(60, 140, 255),
	})
	add("CoinPack", {
		Title = string.format("%d Coins", Config.CoinPackAmount),
		Sub = "Instant coin pack",
		Price = "Robux",
		Action = "Prompt",
		Color = Color3.fromRGB(255, 196, 60),
	})
	folder.Parent = ReplicatedStorage
end

-- Use the buyer's map and enemies when they exist, otherwise the built-in demo ones.
local function findWorld(): (Instance, Instance, BasePart?)
	local enemies = ServerStorage:FindFirstChild("WaveEnemies") or World.buildEnemies()
	local spawns = workspace:FindFirstChild("EnemySpawns", true)
	local bossSpawn: BasePart?
	if spawns then
		local found = workspace:FindFirstChild("BossSpawn", true)
		bossSpawn = if found and found:IsA("BasePart") then found else nil
	else
		local builtSpawns, builtBoss = World.buildArena()
		spawns, bossSpawn = builtSpawns, builtBoss
	end
	return enemies, spawns :: Instance, bossSpawn
end

local function giveBlaster()
	local tool = Instance.new("Tool")
	tool.Name = "Blaster"
	tool.CanBeDropped = false
	local handle = Instance.new("Part")
	handle.Name = "Handle"
	handle.Size = Vector3.new(0.5, 0.6, 2)
	handle.Color = Color3.fromRGB(80, 200, 255)
	handle.Material = Enum.Material.Neon
	handle.Parent = tool
	tool.Parent = StarterPack
	-- Players who spawned before the tool existed get one now.
	for _, player in Players:GetPlayers() do
		local backpack = player:FindFirstChildOfClass("Backpack")
		if backpack and not backpack:FindFirstChild("Blaster") then
			tool:Clone().Parent = backpack
		end
	end
end

function Game.Start()
	if started then
		return
	end
	started = true

	-- 1. Saving ----------------------------------------------------------------------------
	local store = PlayerData.new({
		StoreName = Config.StoreName,
		Template = {
			Coins = 0,
			Kills = 0,
			BestWave = 0,
			LastClaimDay = 0,
			Streak = 0,
			Receipts = {},
			Owned = {},
		},
		Leaderstats = Config.Leaderstats,
		AutosaveSeconds = Config.AutosaveSeconds,
	})
	store:Start()
	Game.Store = store

	-- 2. Shop ------------------------------------------------------------------------------
	local items = {}
	for name, item in Config.ShopItems do
		items[name] = {
			Price = item.Price,
			Currency = item.Currency,
			OneTime = item.OneTime,
			Grant = function(player: Player, data: any)
				if item.Grant then
					item.Grant(player, data)
				end
				local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
				if hum and item.OnSpawn then
					item.OnSpawn(player, hum)
				end
			end,
		}
	end
	local shop = Shop.new({
		Store = store,
		Items = items,
		GamePasses = {
			VIP = {
				Id = Config.VipGamePassId,
				OnOwned = function(player: Player)
					player:SetAttribute("VIP", true)
				end,
			},
		},
		Products = {
			CoinPack = {
				Id = Config.CoinPackProductId,
				Grant = function(_, data: any)
					data.Coins += Config.CoinPackAmount
				end,
			},
		},
	})
	shop:Start()
	Game.Shop = shop
	buildCatalog()

	-- 3. Daily rewards ---------------------------------------------------------------------
	local daily = DailyRewards.new({
		Store = store,
		Rewards = Config.DailyRewards,
		Grant = function(_, reward: any, data: any)
			data.Coins += reward.Coins or 0
		end,
		TestDayOffset = Config.TestDayOffset,
	})
	daily:Start()
	Game.Daily = daily

	-- 4. Waves -----------------------------------------------------------------------------
	local enemyFolder, spawns, bossSpawn = findWorld()
	local bossNames = {}
	for _, name in Config.Bosses do
		bossNames[name] = true
	end
	local waves = WaveSystem.new({
		EnemyFolder = enemyFolder,
		SpawnPoints = spawns,
		BossSpawn = bossSpawn,
		Enemies = Config.Enemies,
		Bosses = Config.Bosses,
		ChasePlayers = Config.ChasePlayers,
		Settings = Config.Waves,
	})
	Game.Waves = waves

	waves.OnEnemyKilled = function(model: Model, killer: Player?)
		if killer then
			local reward = if bossNames[model.Name]
				then Config.CoinsPerBossKill
				else Config.CoinsPerKill
			store:Update(killer, function(data: any)
				data.Coins += reward
				data.Kills += 1
			end)
		end
	end

	waves.OnWaveCleared = function(wave: number)
		for _, player in Players:GetPlayers() do
			store:Update(player, function(data: any)
				data.Coins += Config.CoinsPerWaveCleared * wave
				data.BestWave = math.max(data.BestWave, wave)
			end)
		end
	end

	-- Enemies hurt players they touch (scaled in endless mode), once per second each.
	local lastHit: { [Model]: number } = {}
	local function hookEnemyRoot(inst: Instance)
		if inst.Name ~= "HumanoidRootPart" or not inst:IsA("BasePart") then
			return
		end
		local parent = inst.Parent
		if not parent or not parent:IsA("Model") or parent:GetAttribute("WaveEnemy") == nil then
			return
		end
		local model = parent :: Model
		inst.Touched:Connect(function(hit)
			local hum = hit.Parent and hit.Parent:FindFirstChildOfClass("Humanoid")
			local player = hit.Parent and Players:GetPlayerFromCharacter(hit.Parent)
			local now = os.clock()
			if not hum or not player or now - (lastHit[model] or 0) < 1 then
				return
			end
			lastHit[model] = now
			local damage = (model:GetAttribute("TouchDamage") :: number?)
				or Config.DefaultTouchDamage
			local mult = (model:GetAttribute("DamageMult") :: number?) or 1
			hum:TakeDamage(damage * mult)
		end)
		model.Destroying:Connect(function()
			lastHit[model] = nil
		end)
	end
	-- Tag every enemy template so touch damage also works for the buyer's own models.
	for _, template in enemyFolder:GetChildren() do
		template:SetAttribute("WaveEnemy", true)
	end
	workspace.DescendantAdded:Connect(hookEnemyRoot)

	waves:Start()

	-- 5. Starter weapon --------------------------------------------------------------------
	-- Server-checked: the client sends where it aimed, the server raycasts from the player's
	-- own position, so a cheater can't hit through walls or across the map.
	local fire = Instance.new("RemoteEvent")
	fire.Name = "WaveKitFire"
	fire.Parent = ReplicatedStorage
	local shotFx = Instance.new("RemoteEvent")
	shotFx.Name = "WaveKitShotFx"
	shotFx.Parent = ReplicatedStorage

	local lastShot: { [Player]: number } = {}
	if Config.GiveBlaster then
		giveBlaster()
		fire.OnServerEvent:Connect(function(player, aim)
			local char = player.Character
			if typeof(aim) ~= "Vector3" or not char or not char:FindFirstChild("Blaster") then
				return
			end
			local root = char:FindFirstChild("HumanoidRootPart") :: BasePart?
			if not root then
				return
			end
			local now = os.clock()
			if now - (lastShot[player] or 0) < Config.BlasterCooldown then
				return -- fire-rate limit
			end
			lastShot[player] = now

			local origin = root.Position + Vector3.new(0, 1.5, 0)
			local dir = (aim - origin).Unit * Config.BlasterRange
			local params = RaycastParams.new()
			params.FilterDescendantsInstances = { char }
			local result = workspace:Raycast(origin, dir, params)
			local hitPos = if result then result.Position else origin + dir
			shotFx:FireAllClients(origin, hitPos)

			local model = result and result.Instance:FindFirstAncestorOfClass("Model")
			local hum = model and model:FindFirstChildOfClass("Humanoid")
			if model and hum and hum.Health > 0 and not Players:GetPlayerFromCharacter(model) then
				local tag = hum:FindFirstChild("creator") :: ObjectValue?
					or Instance.new("ObjectValue")
				tag.Name = "creator"
				tag.Value = player
				tag.Parent = hum
				local bonus = if player:GetAttribute("VIP") then Config.VipDamageBonus else 0
				hum:TakeDamage(Config.BlasterDamage + bonus)
			end
		end)
	end

	-- 6. Owned items apply on every spawn ---------------------------------------------------
	local function onCharacter(player: Player, char: Model)
		local hum = char:WaitForChild("Humanoid") :: Humanoid
		-- The first spawn usually happens before the save has loaded, so wait for it briefly.
		local data = store:Get(player)
		local waited = 0
		while not data and waited < 15 and player.Parent do
			waited += task.wait(0.5)
			data = store:Get(player)
		end
		if not data or hum.Parent ~= char then
			return
		end
		for name, item in Config.ShopItems do
			if item.OnSpawn and data.Owned[name] then
				item.OnSpawn(player, hum)
			end
		end
	end
	local function onPlayer(player: Player)
		player.CharacterAdded:Connect(function(char)
			onCharacter(player, char)
		end)
		if player.Character then
			task.spawn(onCharacter, player, player.Character)
		end
	end
	Players.PlayerAdded:Connect(onPlayer)
	for _, player in Players:GetPlayers() do
		onPlayer(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		lastShot[player] = nil
	end)
end

return Game
