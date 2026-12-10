local DailyRewards = load("DailyRewards")

local DAY = 86400

-- Minimal stand-in for a PlayerData store: one player's data table.
local function fakeStore(data)
	return {
		Get = function(_, _player)
			return data
		end,
		Update = function(_, _player, fn)
			if not data then
				return false
			end
			fn(data)
			return true
		end,
	}
end

local REWARDS = { { Coins = 10 }, { Coins = 20 }, { Coins = 30 } }

local function setup(data, now)
	local clock = { now = now }
	local daily = DailyRewards.new({
		Rewards = REWARDS,
		Store = fakeStore(data),
		Grant = function(_, reward, d)
			d.Coins += reward.Coins
		end,
		Clock = function()
			return clock.now
		end,
	})
	return daily, clock
end

test("a fresh player claims day 1", function()
	local r = DailyRewards.evaluate(0, 0, 10 * DAY + 5, 3)
	eq(r.Claimable, true, "claimable")
	eq(r.NewStreak, 1, "streak")
	eq(r.Day, 1, "day")
end)

test("the next day grows the streak, a missed day resets it", function()
	eq(DailyRewards.evaluate(10, 1, 11 * DAY, 3).NewStreak, 2, "grows")
	eq(DailyRewards.evaluate(10, 5, 12 * DAY, 3).NewStreak, 1, "resets")
end)

test("the track wraps, or holds the last reward", function()
	eq(DailyRewards.rewardDay(4, 3), 1, "wraps")
	eq(DailyRewards.rewardDay(9, 3, true), 3, "holds")
end)

test("claim pays once per day", function()
	local data = { Coins = 0, LastClaimDay = 0, Streak = 0 }
	local daily, clock = setup(data, 100 * DAY)
	eq(daily:Claim(nil).Ok, true, "first claim")
	eq(daily:Claim(nil).Ok, false, "second claim same day")
	eq(data.Coins, 10, "paid once")
	clock.now += DAY
	local r = daily:Claim(nil)
	eq(r.Day, 2, "day 2 tomorrow")
	eq(data.Coins, 30, "paid day 2")
end)

test("claim before data loads pays nothing", function()
	local daily = setup(nil, 100 * DAY)
	eq(daily:Claim(nil).Ok, false, "not loaded")
end)

test("status reports the countdown to midnight UTC", function()
	local data = { Coins = 0, LastClaimDay = 0, Streak = 0 }
	local daily = setup(data, 100 * DAY + 3600)
	daily:Claim(nil)
	local s = daily:Status(nil)
	eq(s.Claimable, false, "claimed")
	eq(s.NextIn, DAY - 3600, "countdown")
end)
