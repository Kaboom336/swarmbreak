--!strict
--[[
	PlayerData: drop-in data saving for any Roblox game.

	What it does
	  - Loads each player's data when they join, saves when they leave, autosaves on a timer,
	    and saves everyone when the server shuts down.
	  - Fills in missing fields from your Template, so adding a new stat later never breaks old saves.
	  - Retries failed DataStore calls with a short backoff.
	  - Never saves over real data with a blank profile: if a load fails, that player's data is
	    marked "not loaded" and nothing is written for them this session.
	  - Session lock: if the player's last server hasn't finished saving yet (fast server hop),
	    it waits for that save instead of loading stale data. Live servers refresh their locks
	    on every autosave, so a lock that hasn't been refreshed for LockTimeout seconds
	    (a crashed server) is taken over.
	  - Optional leaderstats: list number fields and they show on the player list, kept in sync.

	Setup (Script in ServerScriptService, this module next to it):
		local PlayerData = require(script.Parent.PlayerData)
		local store = PlayerData.new({
			StoreName = "PlayerData_v1",
			Template = { Coins = 0, Level = 1, Inventory = {} },
			Leaderstats = { "Coins", "Level" },
		})
		store:Start()

		-- anywhere on the server:
		store:Update(player, function(data)
			data.Coins += 10
		end)

	Studio: enable Game Settings > Security > "Enable Studio Access to API Services" to save in
	Studio. Without it the module still runs, with in-memory data only.
]]

local PlayerData = {}
PlayerData.__index = PlayerData

export type Data = { [string]: any }

export type Options = {
	StoreName: string,
	Template: Data,
	Leaderstats: { string }?, -- number fields to show on the player list
	AutosaveSeconds: number?, -- default 60
	LockTimeout: number?, -- seconds without a save before a lock counts as dead, default 3 autosaves + 30
	Retries: number?, -- attempts per DataStore call, default 4

	-- For tests only: stand-ins for Roblox services so the logic runs outside Studio.
	DataStore: any?,
	JobId: string?,
	Clock: (() -> number)?,
	MemoryOnly: boolean?, -- set automatically in Studio without API access
	Wait: ((number) -> ())?,
}

-- What is stored under each key. Data is the player's data; Lock says which server owns it.
type Record = {
	Data: Data,
	Lock: { JobId: string, Time: number }?,
}

type Session = {
	Data: Data,
	Loaded: boolean, -- false = load failed, so this player's data is never saved this session
	Dirty: boolean,
}

export type Store = typeof(setmetatable(
	{} :: {
		_options: Options,
		_store: any?,
		_jobId: string,
		_clock: () -> number,
		_wait: (number) -> (),
		_sessions: { [number]: Session },
		_loadedCallbacks: { (Player, Data) -> () },
		_memoryOnly: boolean?,
	},
	PlayerData
))

-- Deep copy, so every player gets their own tables from the Template.
local function deepCopy<T>(value: T): T
	if type(value) ~= "table" then
		return value
	end
	local out = {}
	for k, v in value :: any do
		out[k] = deepCopy(v)
	end
	return out :: any
end

--[[
	Fill in missing fields from the template and drop fields whose type changed.
	Extra fields not in the template are kept (so removing a field from the template
	never deletes it from saves by accident).
]]
function PlayerData.reconcile(template: Data, saved: any): Data
	if type(saved) ~= "table" then
		return deepCopy(template)
	end
	local out = deepCopy(saved)
	for key, default in template do
		local current = out[key]
		if current == nil or type(current) ~= type(default) then
			out[key] = deepCopy(default)
		elseif type(default) == "table" and next(default) ~= nil then
			-- Nested table with its own defaults (e.g. Settings = { Music = 1 }): reconcile it too.
			out[key] = PlayerData.reconcile(default, current)
		end
	end
	return out
end

--[[
	Decide whether this server may take a record on load.
	Returns true when it is free, already ours, or its lock is older than the timeout.
]]
function PlayerData.canTakeLock(record: any, jobId: string, now: number, timeout: number): boolean
	if type(record) ~= "table" or type(record.Lock) ~= "table" then
		return true
	end
	local lock = record.Lock
	return lock.JobId == jobId or now - (lock.Time or 0) >= timeout
end

function PlayerData.new(options: Options): Store
	assert(type(options.StoreName) == "string", "PlayerData: StoreName is required")
	assert(type(options.Template) == "table", "PlayerData: Template is required")

	local self = setmetatable({
		_options = options,
		_store = options.DataStore,
		_jobId = options.JobId or "",
		_clock = options.Clock or os.time,
		_wait = options.Wait or function(seconds: number)
			task.wait(seconds)
		end,
		_sessions = {},
		_loadedCallbacks = {},
		_memoryOnly = options.MemoryOnly,
	}, PlayerData)
	return self
end

-- Run a DataStore call, retrying with backoff. Returns ok, result.
function PlayerData._retry(self: Store, fn: () -> any): (boolean, any)
	local attempts = self._options.Retries or 4
	local lastErr = nil
	for attempt = 1, attempts do
		local ok, result = pcall(fn)
		if ok then
			return true, result
		end
		lastErr = result
		if attempt < attempts then
			self._wait(attempt * 2) -- 2s, 4s, 6s...
		end
	end
	return false, lastErr
end

--[[
	Load one player's data by UserId. Safe to call from tests without a Player.
	Returns the session; check session.Loaded before trusting it.
]]
function PlayerData._load(self: Store, userId: number): Session
	local template = self._options.Template
	local session: Session = { Data = deepCopy(template), Loaded = false, Dirty = false }
	self._sessions[userId] = session

	local store = self._store
	if not store then
		-- No DataStore. In Studio without API access, play with fresh in-memory data so the
		-- game is still testable; anywhere else, stay "not loaded" so nothing is overwritten.
		session.Loaded = self._memoryOnly == true
		return session
	end

	local key = "Player_" .. userId
	local timeout = self._options.LockTimeout or (self._options.AutosaveSeconds or 60) * 3 + 30

	-- Try to take the lock. If another server still holds it, wait and try again:
	-- that server is usually mid-save after the player hopped servers.
	for _ = 1, 6 do
		local blocked = false
		local ok, record = self:_retry(function()
			return store:UpdateAsync(key, function(old: any): Record?
				local now = self._clock()
				if not PlayerData.canTakeLock(old, self._jobId, now, timeout) then
					blocked = true
					return nil -- returning nil cancels the write
				end
				local data = if type(old) == "table" and type(old.Data) == "table"
					then old.Data
					else nil
				return {
					Data = PlayerData.reconcile(template, data),
					Lock = { JobId = self._jobId, Time = now },
				} :: Record
			end)
		end)

		if not ok then
			warn("PlayerData: load failed for", userId, record)
			return session -- Loaded stays false, so we never overwrite their real data
		end
		if not blocked and type(record) == "table" then
			session.Data = record.Data
			session.Loaded = true
			return session
		end
		self._wait(5)
	end

	warn("PlayerData: data is still locked by another server for", userId)
	return session
end

--[[
	Save one player's data. release = true also frees the session lock (player left).
	Skips players whose load failed, and refuses to write if another server took the lock.
]]
function PlayerData._save(self: Store, userId: number, release: boolean): boolean
	local session = self._sessions[userId]
	local store = self._store
	if self._memoryOnly and session and session.Loaded then
		return true -- Studio without API access: nothing to save to, so "saved" is true
	end
	if not session or not session.Loaded or not store then
		return false
	end

	local stolen = false
	local ok, err = self:_retry(function()
		return store:UpdateAsync("Player_" .. userId, function(old: any): Record?
			if
				type(old) == "table"
				and type(old.Lock) == "table"
				and old.Lock.JobId ~= self._jobId
			then
				stolen = true
				return nil
			end
			return {
				Data = session.Data,
				Lock = if release then nil else { JobId = self._jobId, Time = self._clock() },
			} :: Record
		end)
	end)

	if not ok then
		warn("PlayerData: save failed for", userId, err)
		return false
	end
	if stolen then
		warn("PlayerData: another server owns", userId, "- not saving here")
		session.Loaded = false
		return false
	end
	session.Dirty = false
	return true
end

-- Current data for a player, or nil until it has loaded (or if loading failed).
function PlayerData.Get(self: Store, player: Player): Data?
	local session = self._sessions[player.UserId]
	if session and session.Loaded then
		return session.Data
	end
	return nil
end

-- Change a player's data. The change is saved on the next autosave or when they leave.
function PlayerData.Update(self: Store, player: Player, fn: (Data) -> ()): boolean
	local session = self._sessions[player.UserId]
	if not session or not session.Loaded then
		return false
	end
	fn(session.Data)
	session.Dirty = true
	self:_syncLeaderstats(player)
	return true
end

-- Save a player's data right now (e.g. after a Robux purchase). Returns true when saved.
function PlayerData.Save(self: Store, player: Player): boolean
	return self:_save(player.UserId, false)
end

-- Run fn(player, data) once each player's data has loaded.
function PlayerData.OnLoaded(self: Store, fn: (Player, Data) -> ())
	table.insert(self._loadedCallbacks, fn)
end

function PlayerData._syncLeaderstats(self: Store, player: Player)
	local fields = self._options.Leaderstats
	local folder = player:FindFirstChild("leaderstats")
	local data = self:Get(player)
	if not fields or not folder or not data then
		return
	end
	for _, field in fields do
		local value = folder:FindFirstChild(field)
		if value and value:IsA("NumberValue") then
			value.Value = data[field] or 0
		end
	end
end

function PlayerData._makeLeaderstats(self: Store, player: Player)
	local fields = self._options.Leaderstats
	if not fields then
		return
	end
	local folder = Instance.new("Folder")
	folder.Name = "leaderstats"
	for _, field in fields do
		local value = Instance.new("NumberValue")
		value.Name = field
		value.Parent = folder
	end
	folder.Parent = player
	self:_syncLeaderstats(player)
end

-- Hook up joins, leaves, autosave and shutdown. Call once from a server Script.
function PlayerData.Start(self: Store)
	local Players = game:GetService("Players")
	local RunService = game:GetService("RunService")
	self._jobId = if self._options.JobId then self._options.JobId else game.JobId

	if not self._store then
		local ok, store = pcall(function()
			return game:GetService("DataStoreService"):GetDataStore(self._options.StoreName)
		end)
		-- In Studio, a place without API access returns a store whose calls all fail.
		-- Probe once so Studio tests fall back to in-memory data instead of kicking you.
		if ok and RunService:IsStudio() then
			ok = pcall(function()
				return store:GetAsync("__probe")
			end)
		end
		if ok then
			self._store = store
		elseif RunService:IsStudio() then
			self._memoryOnly = true
			warn("PlayerData: no DataStore access in Studio, using in-memory data (not saved)")
		else
			warn("PlayerData: no DataStore access, data will not load or save this session")
		end
	end

	local function onJoin(player: Player)
		local session = self:_load(player.UserId)
		if not player.Parent then
			-- Left while loading: put the session back so the save can release the lock.
			self._sessions[player.UserId] = session
			self:_save(player.UserId, true)
			self._sessions[player.UserId] = nil
			return
		end
		if not session.Loaded and self._store then
			player:Kick("Your data couldn't load. Please rejoin in a minute.")
			return
		end
		self:_makeLeaderstats(player)
		for _, fn in self._loadedCallbacks do
			task.spawn(fn, player, session.Data)
		end
	end

	Players.PlayerAdded:Connect(onJoin)
	for _, player in Players:GetPlayers() do
		task.spawn(onJoin, player)
	end

	Players.PlayerRemoving:Connect(function(player)
		self:_save(player.UserId, true)
		self._sessions[player.UserId] = nil
	end)

	task.spawn(function()
		while true do
			task.wait(self._options.AutosaveSeconds or 60)
			-- Save every loaded player, changed or not: the write also refreshes their
			-- session lock, which is how other servers can tell this server is alive.
			for userId, session in self._sessions do
				if session.Loaded then
					task.spawn(self._save, self, userId, false)
				end
			end
		end
	end)

	game:BindToClose(function()
		local pending = 0
		for userId in self._sessions do
			pending += 1
			task.spawn(function()
				self:_save(userId, true)
				pending -= 1
			end)
		end
		while pending > 0 do
			task.wait()
		end
	end)
end

return PlayerData
