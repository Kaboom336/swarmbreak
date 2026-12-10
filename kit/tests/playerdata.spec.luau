local PlayerData = load("PlayerData")

-- A fake DataStore with UpdateAsync, and switches to make calls fail.
local function fakeStore()
	local store = { rows = {}, failNext = 0, calls = 0 }
	function store:UpdateAsync(key, fn)
		self.calls += 1
		if self.failNext > 0 then
			self.failNext -= 1
			error("DataStore request failed")
		end
		local new = fn(self.rows[key])
		if new ~= nil then
			self.rows[key] = new
		end
		return new
	end
	return store
end

local TEMPLATE = { Coins = 0, Level = 1, Inventory = {}, Settings = { Music = 1 } }
local now = 1000

local function newStore(ds, jobId)
	return PlayerData.new({
		StoreName = "Test",
		Template = TEMPLATE,
		DataStore = ds,
		JobId = jobId or "server-A",
		Clock = function()
			return now
		end,
		Wait = function() end,
	})
end

test("reconcile fills missing fields and keeps saved ones", function()
	local out = PlayerData.reconcile(TEMPLATE, { Coins = 50, Settings = {} })
	eq(out.Coins, 50, "kept coins")
	eq(out.Level, 1, "filled level")
	eq(type(out.Inventory), "table", "filled inventory")
	eq(out.Settings.Music, 1, "filled nested default")
end)

test("reconcile replaces a field whose type changed", function()
	local out = PlayerData.reconcile(TEMPLATE, { Coins = "lots" })
	eq(out.Coins, 0, "bad type reset")
end)

test("reconcile never shares tables with the template", function()
	local a = PlayerData.reconcile(TEMPLATE, nil)
	table.insert(a.Inventory, "Sword")
	eq(#TEMPLATE.Inventory, 0, "template untouched")
end)

test("a new player loads the template and saves it", function()
	local ds = fakeStore()
	local s = newStore(ds)
	local session = s:_load(1)
	eq(session.Loaded, true, "loaded")
	session.Data.Coins = 25
	session.Dirty = true
	eq(s:_save(1, true), true, "saved")
	eq(ds.rows.Player_1.Data.Coins, 25, "stored coins")
	eq(ds.rows.Player_1.Lock, nil, "lock released")
end)

test("a failed load never overwrites real data", function()
	local ds = fakeStore()
	ds.rows.Player_2 =
		{ Data = { Coins = 999, Level = 7, Inventory = {}, Settings = { Music = 1 } } }
	ds.failNext = 99
	local s = newStore(ds)
	local session = s:_load(2)
	eq(session.Loaded, false, "not loaded")
	ds.failNext = 0
	eq(s:_save(2, true), false, "save refused")
	eq(ds.rows.Player_2.Data.Coins, 999, "real data kept")
end)

test("a short DataStore outage is retried", function()
	local ds = fakeStore()
	ds.failNext = 2
	local session = newStore(ds):_load(3)
	eq(session.Loaded, true, "loaded after retries")
end)

test("a live lock from another server blocks the load", function()
	local ds = fakeStore()
	ds.rows.Player_4 = { Data = { Coins = 5 }, Lock = { JobId = "server-B", Time = now } }
	local session = newStore(ds):_load(4)
	eq(session.Loaded, false, "blocked")
	eq(ds.rows.Player_4.Lock.JobId, "server-B", "lock untouched")
end)

test("a dead lock (crashed server) is taken over", function()
	local ds = fakeStore()
	ds.rows.Player_5 = { Data = { Coins = 5 }, Lock = { JobId = "server-B", Time = now - 601 } }
	local session = newStore(ds):_load(5)
	eq(session.Loaded, true, "took over")
	eq(session.Data.Coins, 5, "kept saved coins")
	eq(ds.rows.Player_5.Lock.JobId, "server-A", "lock is ours")
end)

test("a save is refused if another server took the lock", function()
	local ds = fakeStore()
	local s = newStore(ds)
	s:_load(6)
	ds.rows.Player_6.Lock = { JobId = "server-B", Time = now }
	eq(s:_save(6, false), false, "refused")
end)

test("a lock refreshed within the timeout still counts as live", function()
	local ds = fakeStore()
	ds.rows.Player_7 = { Data = { Coins = 5 }, Lock = { JobId = "server-B", Time = now - 100 } }
	eq(newStore(ds):_load(7).Loaded, false, "still blocked")
end)

test("Studio without API access plays with in-memory data and Save reports success", function()
	local store = PlayerData.new({ StoreName = "Test", Template = TEMPLATE, MemoryOnly = true })
	local session = store:_load(7)
	eq(session.Loaded, true, "loaded in memory")
	eq(store:_save(7, false), true, "save is a no-op that succeeds")
	local live = PlayerData.new({ StoreName = "Test", Template = TEMPLATE })
	eq(live:_load(8).Loaded, false, "no store outside Studio stays not loaded")
end)
