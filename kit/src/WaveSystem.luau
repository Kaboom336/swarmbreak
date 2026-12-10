--!strict
--[[
	WaveSystem: round-based enemy waves with bosses and an endless mode.

	The loop
	  waiting for players -> intermission countdown -> wave 1, 2, 3... -> game over -> repeat
	  - Each wave spawns more enemies. New enemy types unlock at the wave you choose.
	  - Every BossEvery waves a boss spawns, cycling through your Bosses list.
	  - After NormalWaves the game goes endless: more enemies, stronger every wave.
	  - The run ends when every player is dead. Dead players come back between waves.

	Any UI can read the state from attributes on ReplicatedStorage.WaveState:
	  Phase ("Waiting" | "Intermission" | "Wave" | "Break" | "GameOver"), Wave, Countdown,
	  EnemiesLeft, IsBossWave, BossName.

	Setup (server Script):
		local waves = WaveSystem.new({
			EnemyFolder = ServerStorage.Enemies,          -- Models with a Humanoid, named by type
			SpawnPoints = workspace.EnemySpawns,         -- Parts where enemies appear
			BossSpawn = workspace.BossSpawn,             -- optional Part for bosses
			Enemies = {
				Zombie = { Weight = 10 },
				Runner = { Weight = 5, MinWave = 3 },
				Tank = { Weight = 2, MinWave = 6 },
			},
			Bosses = { "Brute", "Queen" },
			ChasePlayers = true, -- simple built-in chase; turn off if your enemies have their own AI
		})
		waves.OnWaveCleared = function(wave) print("Cleared wave", wave) end
		waves:Start()
]]

local WaveSystem = {}
WaveSystem.__index = WaveSystem

export type EnemyDef = { Weight: number, MinWave: number? }

export type Settings = {
	NormalWaves: number, -- waves before endless mode
	BaseCount: number, -- enemies on wave 1
	CountPerWave: number, -- extra enemies each wave
	MaxCount: number, -- cap on enemies in one wave
	BossEvery: number, -- a boss every N waves (0 = no bosses)
	IntermissionSeconds: number,
	BreakSeconds: number, -- pause between waves
	SpawnGap: { number }, -- { min, max } seconds between spawns
	MaxAlive: number, -- never more than this many enemies at once
	EndlessHealthScale: number, -- x health per endless wave
	EndlessDamageScale: number, -- x damage per endless wave
	EndlessExtraCount: number, -- extra enemies per endless wave
}

-- Defaults you can override with Options.Settings.
WaveSystem.DefaultSettings = {
	NormalWaves = 15,
	BaseCount = 6,
	CountPerWave = 3,
	MaxCount = 80,
	BossEvery = 5,
	IntermissionSeconds = 10,
	BreakSeconds = 5,
	SpawnGap = { 0.4, 1.2 },
	MaxAlive = 25,
	EndlessHealthScale = 1.12,
	EndlessDamageScale = 1.08,
	EndlessExtraCount = 2,
} :: Settings

export type Plan = {
	Wave: number,
	Count: number, -- regular enemies to spawn
	HealthMult: number,
	DamageMult: number,
	Boss: string?, -- boss to spawn this wave, if any
	Endless: boolean,
}

export type Options = {
	EnemyFolder: Instance,
	SpawnPoints: Instance,
	BossSpawn: BasePart?,
	Enemies: { [string]: EnemyDef },
	Bosses: { string }?,
	Settings: { [string]: any }?,
	ChasePlayers: boolean?,
}

-- Fill missing settings from the defaults. Pure.
function WaveSystem.settings(overrides: { [string]: any }?): Settings
	local s = table.clone(WaveSystem.DefaultSettings) :: any
	for k, v in (overrides or {}) :: { [string]: any } do
		s[k] = v
	end
	return s
end

-- Everything about one wave: how many enemies, how strong, which boss. Pure.
function WaveSystem.plan(wave: number, s: Settings, bosses: { string }?): Plan
	local endlessWaves = math.max(0, wave - s.NormalWaves)
	local count = s.BaseCount + s.CountPerWave * (wave - 1) + s.EndlessExtraCount * endlessWaves
	local boss = nil
	if s.BossEvery > 0 and wave % s.BossEvery == 0 and bosses and #bosses > 0 then
		boss = bosses[((wave // s.BossEvery) - 1) % #bosses + 1]
	end
	return {
		Wave = wave,
		Count = math.min(count, s.MaxCount),
		HealthMult = s.EndlessHealthScale ^ endlessWaves,
		DamageMult = s.EndlessDamageScale ^ endlessWaves,
		Boss = boss,
		Endless = endlessWaves > 0,
	}
end

-- Pick an enemy type by weight among those unlocked by this wave. roll is 0..1. Pure.
function WaveSystem.pickEnemy(enemies: { [string]: EnemyDef }, wave: number, roll: number): string?
	local names = {}
	local total = 0
	for name, def in enemies do
		if wave >= (def.MinWave or 1) then
			table.insert(names, name)
			total += def.Weight
		end
	end
	table.sort(names) -- fixed order so the same roll always gives the same enemy
	local target = roll * total
	for _, name in names do
		target -= enemies[name].Weight
		if target < 0 then
			return name
		end
	end
	return names[#names]
end

function WaveSystem.new(options: Options)
	local self = setmetatable({
		_options = options,
		_settings = WaveSystem.settings(options.Settings),
		_alive = {} :: { [Model]: boolean },
		_rng = Random.new(),
		_state = nil :: Instance?,
		-- Hooks you can set: called on the server.
		OnWaveStarted = nil :: ((number, Plan) -> ())?,
		OnWaveCleared = nil :: ((number) -> ())?,
		OnEnemyKilled = nil :: ((Model, Player?) -> ())?,
		OnGameOver = nil :: ((number) -> ())?, -- wave reached
	}, WaveSystem)
	return self
end

function WaveSystem._set(self: any, name: string, value: any)
	self._state:SetAttribute(name, value)
end

function WaveSystem._aliveCount(self: any): number
	local n = 0
	for _ in self._alive do
		n += 1
	end
	return n
end

function WaveSystem._spawn(self: any, typeName: string, at: CFrame, plan: Plan)
	local template = self._options.EnemyFolder:FindFirstChild(typeName)
	if not template or not template:IsA("Model") then
		warn("WaveSystem: no enemy model named", typeName)
		return
	end
	local model = template:Clone()
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		warn("WaveSystem: enemy has no Humanoid:", typeName)
		return
	end
	humanoid.MaxHealth *= plan.HealthMult
	humanoid.Health = humanoid.MaxHealth
	-- Your damage scripts can read this to scale hits in endless mode.
	model:SetAttribute("DamageMult", plan.DamageMult)
	model:PivotTo(at)
	model.Parent = workspace
	self._alive[model] = true

	humanoid.Died:Connect(function()
		if not self._alive[model] then
			return
		end
		self._alive[model] = nil
		self:_set("EnemiesLeft", self:_aliveCount())
		if self.OnEnemyKilled then
			-- Standard Roblox "creator" tag, set by most weapon scripts on hit.
			local tag = humanoid:FindFirstChild("creator")
			local killer = if tag and tag:IsA("ObjectValue") then tag.Value else nil
			task.spawn(
				self.OnEnemyKilled,
				model,
				if killer and killer:IsA("Player") then killer else nil
			)
		end
		task.delay(3, function()
			model:Destroy()
		end)
	end)
	return model
end

function WaveSystem._randomSpawn(self: any): CFrame
	local parts = {}
	for _, child in self._options.SpawnPoints:GetChildren() do
		if child:IsA("BasePart") then
			table.insert(parts, child)
		end
	end
	assert(#parts > 0, "WaveSystem: SpawnPoints has no Parts")
	local part = parts[self._rng:NextInteger(1, #parts)]
	return part.CFrame + Vector3.new(0, 3, 0)
end

local function aliveRoots(): { BasePart }
	local roots = {}
	for _, player in game:GetService("Players"):GetPlayers() do
		local char = player.Character
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		local root = char and char:FindFirstChild("HumanoidRootPart")
		if hum and hum.Health > 0 and root and root:IsA("BasePart") then
			table.insert(roots, root)
		end
	end
	return roots
end

-- Simple chase: every half second each enemy walks toward the nearest living player.
function WaveSystem._chaseLoop(self: any)
	while true do
		task.wait(0.5)
		local roots = aliveRoots()
		for model in self._alive do
			local hum = model:FindFirstChildOfClass("Humanoid")
			local me = model.PrimaryPart or model:FindFirstChild("HumanoidRootPart")
			if hum and me and me:IsA("BasePart") then
				local best, bestDist = nil, math.huge
				for _, root in roots do
					local d = (root.Position - me.Position).Magnitude
					if d < bestDist then
						best, bestDist = root, d
					end
				end
				if best then
					hum:MoveTo(best.Position)
				end
			end
		end
	end
end

function WaveSystem._countdown(self: any, phase: string, seconds: number)
	self:_set("Phase", phase)
	for t = seconds, 1, -1 do
		self:_set("Countdown", t)
		task.wait(1)
	end
	self:_set("Countdown", 0)
end

-- Runs one wave. Returns true if cleared, false if every player died.
function WaveSystem._runWave(self: any, wave: number): boolean
	local s = self._settings
	local plan = WaveSystem.plan(wave, s, self._options.Bosses)
	self:_set("Phase", "Wave")
	self:_set("Wave", wave)
	self:_set("IsBossWave", plan.Boss ~= nil)
	self:_set("BossName", plan.Boss or "")
	if self.OnWaveStarted then
		task.spawn(self.OnWaveStarted, wave, plan)
	end

	if plan.Boss then
		local at = if self._options.BossSpawn
			then self._options.BossSpawn.CFrame + Vector3.new(0, 5, 0)
			else self:_randomSpawn()
		self:_spawn(plan.Boss, at, plan)
	end

	for _ = 1, plan.Count do
		if #aliveRoots() == 0 then
			return false
		end
		while self:_aliveCount() >= s.MaxAlive do
			task.wait(0.5)
		end
		local name = WaveSystem.pickEnemy(self._options.Enemies, wave, self._rng:NextNumber())
		if name then
			self:_spawn(name, self:_randomSpawn(), plan)
		end
		self:_set("EnemiesLeft", self:_aliveCount())
		task.wait(self._rng:NextNumber(s.SpawnGap[1], s.SpawnGap[2]))
	end

	while self:_aliveCount() > 0 do
		if #aliveRoots() == 0 then
			return false
		end
		task.wait(0.5)
	end
	return true
end

function WaveSystem._clearEnemies(self: any)
	for model in self._alive do
		model:Destroy()
	end
	table.clear(self._alive)
end

-- Start the game loop. Call once from a server Script.
function WaveSystem.Start(self: any)
	local Players = game:GetService("Players")
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local state = Instance.new("Configuration")
	state.Name = "WaveState"
	state.Parent = ReplicatedStorage
	self._state = state
	self:_set("Phase", "Waiting")
	self:_set("Wave", 0)

	if self._options.ChasePlayers then
		task.spawn(self._chaseLoop, self)
	end

	task.spawn(function()
		while true do
			self:_set("Phase", "Waiting")
			while #Players:GetPlayers() == 0 do
				task.wait(1)
			end
			self:_countdown("Intermission", self._settings.IntermissionSeconds)

			local wave = 0
			repeat
				wave += 1
				local cleared = self:_runWave(wave)
				if cleared then
					if self.OnWaveCleared then
						task.spawn(self.OnWaveCleared, wave)
					end
					-- Bring dead players back for the next wave.
					for _, player in Players:GetPlayers() do
						local hum = player.Character
							and player.Character:FindFirstChildOfClass("Humanoid")
						if not hum or hum.Health <= 0 then
							player:LoadCharacter()
						end
					end
					self:_countdown("Break", self._settings.BreakSeconds)
				end
			until not cleared

			self:_clearEnemies()
			self:_set("Phase", "GameOver")
			if self.OnGameOver then
				task.spawn(self.OnGameOver, wave)
			end
			task.wait(5)
			for _, player in Players:GetPlayers() do
				player:LoadCharacter()
			end
		end
	end)
end

return WaveSystem
