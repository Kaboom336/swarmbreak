--!strict
-- Demo place: all four kit modules working together, ready to record.
--   PlayerData   saves Coins, Kills, BestWave, daily streak, purchases
--   WaveSystem   runs the waves and bosses
--   Shop         coin shop + gamepass + Robux product
--   DailyRewards 7-day streak
-- Press Play (or Local Server with 2 players to show saving across rejoin).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local StarterPack = game:GetService("StarterPack")

local Kit = ServerScriptService:WaitForChild("Kit")
local PlayerData = require(Kit.PlayerData)
local WaveSystem = require(Kit.WaveSystem)
local Shop = require(Kit.Shop)
local DailyRewards = require(Kit.DailyRewards)
local Monetization = require(Kit.Monetization)
local Onboarding = require(Kit.Onboarding)
local World = require(script.Parent.World)

-- 1. Saving -------------------------------------------------------------------------------
local store = PlayerData.new({
	StoreName = "ShowcaseKit_v1",
	Template = {
		Coins = 0,
		Kills = 0,
		BestWave = 0,
		LastClaimDay = 0,
		Streak = 0,
		Receipts = {},
		Owned = {},
		OnboardingDone = false,
	},
	Leaderstats = { "Coins", "Kills", "BestWave" },
	AutosaveSeconds = 30,
})
store:Start()

-- 2. Shop ----------------------------------------------------------------------------------
-- DemoMode (an attribute on Workspace, set in the Properties window before pressing Play):
--   "Before": a typical game. Shop hidden behind a menu, "You need more coins" and nothing else,
--             no tutorial, blaster sits in the backpack, 8 second wait before anything happens.
--   "After":  the upgrade. Shop stands on the map, smart coin-pack prompt with auto-buy,
--             starter pack offer, a 5 Robux impulse item, guided first 90 seconds, auto-equip,
--             action starts in 3 seconds.
local MODE = if workspace:GetAttribute("DemoMode") == "Before" then "Before" else "After"
workspace:SetAttribute("DemoMode", MODE)
print("Demo mode:", MODE, "(change Workspace > Attributes > DemoMode, then press Play)")

-- Items both modes sell for coins.
local function giveSpeed(player: Player)
	local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if hum then
		hum.WalkSpeed = 24 -- also re-applied on every spawn below
	end
end
local function paintBlaster(player: Player)
	local tool = (player.Character and player.Character:FindFirstChild("Blaster"))
		or player:FindFirstChild("Backpack")
			and (player :: any).Backpack:FindFirstChild("Blaster")
	local handle = tool and tool:FindFirstChild("Handle") :: BasePart?
	if handle then
		handle.Color = Color3.fromRGB(255, 196, 60)
	end
end
local coinItems: { [string]: any } = {
	SpeedCoil = {
		Price = 250,
		Currency = "Coins",
		OneTime = true,
		Display = "Speed Coil",
		Grant = function(player)
			giveSpeed(player)
		end,
	},
	GoldenBlaster = {
		Price = 1000,
		Currency = "Coins",
		OneTime = true,
		Display = "Golden Blaster",
		Grant = function(player)
			paintBlaster(player)
		end,
	},
}

local shop: any, monetization: any, onboarding: any = nil, nil, nil
if MODE == "Before" then
	-- Replace the 0 ids with real ones from Creator Dashboard > Monetization to test Robux prompts.
	shop = Shop.new({
		Store = store,
		Items = coinItems,
		GamePasses = {
			VIP = {
				Id = 0,
				OnOwned = function(player)
					player:SetAttribute("VIP", true)
				end,
			},
		},
		Products = {
			Coins500 = {
				Id = 0,
				Grant = function(_, data)
					data.Coins += 500
				end,
			},
		},
	})
	shop:Start()
else
	-- Developer product ids: Creator Dashboard > your experience > Monetization > Developer Products.
	-- Left at 0, Studio simulates the purchase (clearly labelled) so you can test right away.
	monetization = Monetization.new({
		Store = store,
		Currency = "Coins",
		Items = coinItems,
		CoinPacks = {
			Coins100 = { Id = 0, Amount = 100, Robux = 25, Display = "100 Coins" },
			Coins500 = { Id = 0, Amount = 500, Robux = 99, Display = "500 Coins" },
			Coins1500 = { Id = 0, Amount = 1500, Robux = 249, Display = "1,500 Coins" },
		},
		StarterPack = {
			Id = 0,
			Robux = 49,
			Display = "Starter Pack: 500 Coins + Speed Coil",
			OfferAfterSeconds = 40,
			Grant = function(player, data)
				data.Coins += 500
				data.Owned.SpeedCoil = true
				giveSpeed(player)
			end,
		},
		Impulse = {
			Shield = {
				Id = 0,
				Robux = 5,
				Display = "Shield (15s)",
				Grant = function(player)
					local char = player.Character
					if char then
						local ff = Instance.new("ForceField")
						ff.Parent = char
						game:GetService("Debris"):AddItem(ff, 15)
					end
				end,
			},
		},
		SimulateInStudio = true,
	})
	monetization:Start()
end

-- 3. Daily rewards -------------------------------------------------------------------------
local daily = DailyRewards.new({
	Store = store,
	Rewards = {
		{ Coins = 50 },
		{ Coins = 75 },
		{ Coins = 100 },
		{ Coins = 150 },
		{ Coins = 200 },
		{ Coins = 300 },
		{ Coins = 500 },
	},
	Grant = function(_, reward, data)
		data.Coins += reward.Coins or 0
	end,
	-- Recording tip: set to 1, 2, 3... between test runs to show the streak growing.
	TestDayOffset = 0,
})
daily:Start()

-- 4. Waves ---------------------------------------------------------------------------------
local spawns, bossSpawn = World.buildArena()
local waves = WaveSystem.new({
	EnemyFolder = World.buildEnemies(),
	SpawnPoints = spawns,
	BossSpawn = bossSpawn,
	Enemies = {
		Walker = { Weight = 10 },
		Runner = { Weight = 6, MinWave = 2 },
		Tank = { Weight = 3, MinWave = 4 },
	},
	Bosses = { "Brute", "Queen" },
	ChasePlayers = true,
	Settings = { IntermissionSeconds = if MODE == "After" then 3 else 8 },
})

waves.OnEnemyKilled = function(model, killer)
	if killer then
		local reward = if model.Name == "Brute" or model.Name == "Queen" then 100 else 5
		store:Update(killer, function(data)
			data.Coins += reward
			data.Kills += 1
		end)
		if onboarding then
			onboarding:Complete(killer, "Kill")
		end
	end
end

waves.OnWaveCleared = function(wave)
	for _, player in Players:GetPlayers() do
		store:Update(player, function(data)
			data.Coins += 10 * wave
			data.BestWave = math.max(data.BestWave, wave)
		end)
	end
end

-- Enemies hurt players they touch (scaled in endless mode), once per second each.
local lastHit: { [Model]: number } = {}
workspace.DescendantAdded:Connect(function(inst: Instance)
	if inst.Name ~= "HumanoidRootPart" or not inst:IsA("BasePart") then
		return
	end
	local parent = inst.Parent
	if not parent or not parent:IsA("Model") or parent:GetAttribute("TouchDamage") == nil then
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
		local damage = (model:GetAttribute("TouchDamage") :: number?) or 8
		local mult = (model:GetAttribute("DamageMult") :: number?) or 1
		hum:TakeDamage(damage * mult)
	end)
	model.Destroying:Connect(function()
		lastHit[model] = nil
	end)
end)

waves:Start()

-- Demo weapon: a server-checked blaster. The client sends where it aimed; the server
-- raycasts from the player's own position, so a cheater can't hit through walls or across the map.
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

local fire = Instance.new("RemoteEvent")
fire.Name = "DemoFire"
fire.Parent = ReplicatedStorage
local shotFx = Instance.new("RemoteEvent")
shotFx.Name = "DemoShotFx"
shotFx.Parent = ReplicatedStorage

local lastShot: { [Player]: number } = {}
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
	if now - (lastShot[player] or 0) < 0.2 then
		return -- fire-rate limit
	end
	lastShot[player] = now

	local origin = root.Position + Vector3.new(0, 1.5, 0)
	local params = RaycastParams.new()
	params.FilterDescendantsInstances = { char }
	local result = workspace:Raycast(origin, (aim - origin).Unit * 200, params)
	local hitPos = if result then result.Position else origin + (aim - origin).Unit * 200
	shotFx:FireAllClients(origin, hitPos)

	local model = result and result.Instance:FindFirstAncestorOfClass("Model")
	local hum = model and model:FindFirstChildOfClass("Humanoid")
	if model and hum and hum.Health > 0 and not Players:GetPlayerFromCharacter(model) then
		local tag = hum:FindFirstChild("creator") :: ObjectValue? or Instance.new("ObjectValue")
		tag.Name = "creator"
		tag.Value = player
		tag.Parent = hum
		local data = store:Get(player)
		local golden = data and data.Owned.GoldenBlaster
		hum:TakeDamage(if golden then 40 elseif player:GetAttribute("VIP") then 30 else 20)
	end
end)

-- 5. The first 90 seconds (After mode) ----------------------------------------------------
if monetization then
	local events = ReplicatedStorage:WaitForChild("MonetizationEvents") :: RemoteEvent
	local coilPad, coilPrompt = World.buildShopStand(
		"SpeedCoil",
		"Speed Coil",
		"250 coins",
		Color3.fromRGB(60, 200, 120),
		Vector3.new(-14, 0, -24)
	)
	local _, goldPrompt = World.buildShopStand(
		"GoldenBlaster",
		"Golden Blaster",
		"1,000 coins",
		Color3.fromRGB(255, 196, 60),
		Vector3.new(14, 0, -24)
	)
	for itemName, prompt in { SpeedCoil = coilPrompt, GoldenBlaster = goldPrompt } do
		(prompt :: ProximityPrompt).Triggered:Connect(function(player)
			local r = monetization:Buy(player, itemName)
			events:FireClient(
				player,
				{ Type = "Result", Ok = r.Ok, Message = r.Message, Pack = r.Pack }
			)
			if r.Ok and onboarding then
				onboarding:Complete(player, "Shop")
			end
		end)
	end

	onboarding = Onboarding.new({
		Store = store,
		Steps = {
			{ Id = "Kill", Text = "Click to blast an enemy!" },
			{
				Id = "Shop",
				Text = "Spend your coins: walk to the Speed Coil",
				Target = coilPad,
				Radius = 7,
			},
		},
	})
	onboarding:Start()
end

-- Owned shop items apply on every spawn; After mode also puts the blaster in your hand.
Players.PlayerAdded:Connect(function(player)
	player.CharacterAdded:Connect(function(char)
		local hum = char:WaitForChild("Humanoid") :: Humanoid
		local data = store:Get(player)
		hum.WalkSpeed = if data and data.Owned.SpeedCoil then 24 else 16
		if MODE == "After" then
			task.spawn(Onboarding.autoEquip, player, "Blaster")
		end
		if data and data.Owned.GoldenBlaster then
			task.delay(0.5, paintBlaster, player)
		end
	end)
end)
Players.PlayerRemoving:Connect(function(player)
	lastShot[player] = nil
end)
