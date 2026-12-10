local WaveSystem = load("WaveSystem")

local S = WaveSystem.settings(nil)
local BOSSES = { "Brute", "Queen" }

test("wave 1 spawns the base count, later waves add more", function()
	eq(WaveSystem.plan(1, S, BOSSES).Count, 6, "wave 1")
	eq(WaveSystem.plan(4, S, BOSSES).Count, 15, "wave 4")
end)

test("a boss every 5 waves, cycling through the list", function()
	eq(WaveSystem.plan(4, S, BOSSES).Boss, nil, "no boss on 4")
	eq(WaveSystem.plan(5, S, BOSSES).Boss, "Brute", "boss 1")
	eq(WaveSystem.plan(10, S, BOSSES).Boss, "Queen", "boss 2")
	eq(WaveSystem.plan(15, S, BOSSES).Boss, "Brute", "wraps")
end)

test("endless mode scales health and count after the normal waves", function()
	local p = WaveSystem.plan(17, S, BOSSES)
	eq(p.Endless, true, "endless")
	eq(math.abs(p.HealthMult - 1.12 ^ 2) < 1e-9, true, "health x1.12^2")
	eq(p.Count, 6 + 3 * 16 + 2 * 2, "count")
	eq(WaveSystem.plan(15, S, BOSSES).HealthMult, 1, "normal wave unscaled")
end)

test("the enemy count never passes the cap", function()
	eq(WaveSystem.plan(200, S, BOSSES).Count, S.MaxCount, "capped")
end)

test("settings overrides keep the other defaults", function()
	local s = WaveSystem.settings({ BossEvery = 3 })
	eq(s.BossEvery, 3, "override")
	eq(s.BaseCount, 6, "default kept")
	eq(WaveSystem.plan(3, s, BOSSES).Boss, "Brute", "boss on 3")
end)

test("locked enemy types never spawn before their wave", function()
	local enemies = { Zombie = { Weight = 1 }, Tank = { Weight = 100, MinWave = 6 } }
	for i = 0, 9 do
		eq(WaveSystem.pickEnemy(enemies, 5, i / 10), "Zombie", "only zombies on 5")
	end
end)

test("pickEnemy follows the weights", function()
	local enemies = { A = { Weight = 1 }, B = { Weight = 3 } }
	eq(WaveSystem.pickEnemy(enemies, 1, 0.1), "A", "low roll")
	eq(WaveSystem.pickEnemy(enemies, 1, 0.5), "B", "high roll")
end)
