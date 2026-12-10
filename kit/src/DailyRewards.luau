--!strict
--[[
	DailyRewards: a 7-day login reward track with a streak.

	How it works
	  - One claim per UTC day. Claiming on the day after the last claim grows the streak.
	  - Missing a day resets the streak to 1.
	  - The streak walks the reward list and wraps (day 8 pays day 1 again), or set
	    HoldLastReward = true to keep paying the last reward after the track ends.
	  - The server decides everything; the client can only ask "claim" and show the result.

	Setup (server Script), using the PlayerData module for saving:
		local daily = DailyRewards.new({
			Store = store, -- a started PlayerData store
			Rewards = {
				{ Coins = 50 }, { Coins = 75 }, { Coins = 100 }, { Coins = 150 },
				{ Coins = 200 }, { Coins = 300 }, { Coins = 500, Item = "Golden Sword" },
			},
			Grant = function(player, reward, data)
				data.Coins += reward.Coins or 0
				if reward.Item then table.insert(data.Inventory, reward.Item) end
			end,
		})
		daily:Start() -- creates ReplicatedStorage.DailyRewards (RemoteFunction)

	Client:
		local result = ReplicatedStorage.DailyRewards:InvokeServer("Claim")
		-- or :InvokeServer("Status") to draw the 7-day strip without claiming

	Your Template needs: LastClaimDay = 0, Streak = 0.

	Recording or testing: set TestDayOffset = 1 (server) to pretend it is tomorrow.
]]

local DailyRewards = {}
DailyRewards.__index = DailyRewards

DailyRewards.DaySeconds = 86400

export type Reward = { [string]: any }

export type Result = {
	Claimable: boolean, -- true when today's reward has not been paid yet
	NewStreak: number, -- the streak after this claim (unchanged when nothing is claimable)
	Day: number, -- 1..#Rewards, the reward this claim pays (or paid today)
	Today: number, -- today's UTC day number, saved as LastClaimDay on a claim
}

export type Options = {
	Rewards: { Reward },
	Store: any, -- PlayerData store: needs :Get(player) and :Update(player, fn)
	Grant: (Player, Reward, { [string]: any }) -> (), -- give the reward by changing data
	HoldLastReward: boolean?,
	TestDayOffset: number?, -- add days to "now"; leave nil in a live game
	Clock: (() -> number)?,
}

-- UTC day number of a unix time.
function DailyRewards.dayIndex(unix: number): number
	return math.floor(unix / DailyRewards.DaySeconds)
end

-- Which reward (1..count) a streak pays.
function DailyRewards.rewardDay(streak: number, count: number, holdLast: boolean?): number
	if holdLast then
		return math.clamp(streak, 1, count)
	end
	return ((math.max(streak, 1) - 1) % count) + 1
end

-- Decide today's claim from the saved LastClaimDay / Streak and the current time. Pure.
function DailyRewards.evaluate(
	lastClaimDay: number,
	streak: number,
	now: number,
	count: number,
	holdLast: boolean?
): Result
	local today = DailyRewards.dayIndex(now)
	if lastClaimDay == today then
		return {
			Claimable = false,
			NewStreak = streak,
			Day = DailyRewards.rewardDay(streak, count, holdLast),
			Today = today,
		}
	end
	local newStreak = if lastClaimDay == today - 1 then streak + 1 else 1
	return {
		Claimable = true,
		NewStreak = newStreak,
		Day = DailyRewards.rewardDay(newStreak, count, holdLast),
		Today = today,
	}
end

function DailyRewards.new(options: Options)
	assert(#options.Rewards > 0, "DailyRewards: Rewards must not be empty")
	return setmetatable({ _options = options }, DailyRewards)
end

function DailyRewards._now(self: any): number
	local clock = self._options.Clock or os.time
	return clock() + (self._options.TestDayOffset or 0) * DailyRewards.DaySeconds
end

-- What the client needs to draw the strip: today's state plus every reward.
function DailyRewards.Status(self: any, player: Player): { [string]: any }
	local data = self._options.Store:Get(player)
	if not data then
		return { Ok = false, Message = "Loading..." }
	end
	local o = self._options
	local r = DailyRewards.evaluate(
		data.LastClaimDay or 0,
		data.Streak or 0,
		self:_now(),
		#o.Rewards,
		o.HoldLastReward
	)
	return {
		Ok = true,
		Claimable = r.Claimable,
		Day = r.Day,
		Streak = if r.Claimable then data.Streak or 0 else r.NewStreak,
		Rewards = o.Rewards,
		-- Seconds until the next claim opens (midnight UTC), for a countdown label.
		NextIn = (r.Today + 1) * DailyRewards.DaySeconds - self:_now(),
	}
end

-- Pay today's reward if it is due. Safe to call many times: pays at most once a day.
function DailyRewards.Claim(self: any, player: Player): { [string]: any }
	local o = self._options
	local paid: Reward? = nil
	local result: Result? = nil
	o.Store:Update(player, function(data)
		local r = DailyRewards.evaluate(
			data.LastClaimDay or 0,
			data.Streak or 0,
			self:_now(),
			#o.Rewards,
			o.HoldLastReward
		)
		result = r
		if not r.Claimable then
			return
		end
		data.LastClaimDay = r.Today
		data.Streak = r.NewStreak
		paid = o.Rewards[r.Day]
		o.Grant(player, paid :: Reward, data)
	end)
	if not result then
		return { Ok = false, Message = "Loading..." }
	end
	local r = result :: Result
	if not paid then
		return { Ok = false, Message = "Already claimed today. Come back tomorrow!" }
	end
	return { Ok = true, Day = r.Day, Streak = r.NewStreak, Reward = paid }
end

-- Create the RemoteFunction the client calls. Call once from a server Script.
function DailyRewards.Start(self: any)
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local remote = Instance.new("RemoteFunction")
	remote.Name = "DailyRewards"
	remote.OnServerInvoke = function(player: Player, action: any)
		if action == "Claim" then
			return self:Claim(player)
		end
		return self:Status(player)
	end
	remote.Parent = ReplicatedStorage
end

return DailyRewards
